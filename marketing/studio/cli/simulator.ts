// The simulators the takes are recorded on, driven through simctl and filmed through devicectl.
//
// They are the Snapfile's own, one for each deck with a preview, found by name and told apart by
// their device family - an iPhone's deck is `iPhone`, an iPad's `iPad` - so the screenshots and
// the takes are made on the same simulators. Xcode 27 has no Simulator app, so they run headless.

import { execFileSync, spawn } from "node:child_process";
import { existsSync, rmSync, statSync } from "node:fs";
import { type Deck, snapfileDevices, StudioError } from "./repo.ts";

export type Simulator = {
  readonly name: string;
  readonly udid: string;
};

const tools = new Map<string, string>();
/** An Xcode tool's own path, so a signal sent to it reaches it rather than `xcrun`. */
function tool(name: string): string {
  let found = tools.get(name);
  if (found === undefined) {
    found = execFileSync("xcrun", ["--find", name], { encoding: "utf8" }).trim();
    tools.set(name, found);
  }
  return found;
}

function simctl(args: readonly string[]): string {
  try {
    return execFileSync(tool("simctl"), args, { encoding: "utf8", stdio: ["ignore", "pipe", "pipe"] });
  } catch (error) {
    const stderr = String((error as { stderr?: unknown }).stderr ?? "").trim();
    throw new StudioError(`simctl ${args.join(" ")} failed${stderr ? `: ${stderr}` : ""}`);
  }
}

type ListedDevice = { name: string; udid: string; state: string; deviceTypeIdentifier: string };

function listedDevices(): ListedDevice[] {
  const list = JSON.parse(simctl(["list", "devices", "available", "--json"])) as {
    devices: Record<string, ListedDevice[]>;
  };
  return Object.values(list.devices).flat();
}

/**
 * The Snapfile's simulator for a deck: the one of its devices whose family is the deck's name.
 * Each name must be one installed simulator, as the Snapfile asks of the screenshot lane too.
 */
export function simulatorFor(deck: Deck): Simulator {
  const names = snapfileDevices();
  const types = JSON.parse(simctl(["list", "devicetypes", "--json"])) as {
    devicetypes: { identifier: string; productFamily: string }[];
  };
  const family = new Map(types.devicetypes.map((type) => [type.identifier, type.productFamily]));
  const named = listedDevices().filter((device) => names.includes(device.name));
  const matches = named.filter((device) => family.get(device.deviceTypeIdentifier) === deck.name);
  if (matches.length === 0) {
    throw new StudioError(
      `None of the Snapfile's devices (${names.join(", ")}) is an installed ${deck.name} simulator.`,
    );
  }
  if (matches.length > 1) {
    throw new StudioError(
      `More than one installed simulator answers to the Snapfile's ${deck.name}: ` +
        `${matches.map((device) => `${device.name} (${device.udid})`).join(", ")}. Delete the stale one.`,
    );
  }
  const [match] = matches as [ListedDevice];
  return { name: match.name, udid: match.udid };
}

const isBooted = (simulator: Simulator) =>
  listedDevices().some((device) => device.udid === simulator.udid && device.state === "Booted");

/**
 * Readies a simulator for takes: booted, Dark, its status bar at 9:41 and full, the app installed
 * and launched once. Says whether it booted the simulator, so `release` can shut it down again.
 *
 * The launch is a warm-up. The first launch after a boot is slow - simctl took the better part of
 * a minute to return from it - and the simulator stays busy with its startup a while after, so a
 * take filmed through either would carry the wait and stall more. Unfilmed, they cost nothing.
 */
export async function prepare(simulator: Simulator, app: string, bundleID: string): Promise<{ bootedHere: boolean }> {
  const bootedHere = !isBooted(simulator);
  simctl(["bootstatus", simulator.udid, "-b"]);
  // Dark, as the screenshots are. simctl sets the appearance only on a booted simulator, and on
  // iOS 27 an app sees the change only once the simulator has booted again.
  if (simctl(["ui", simulator.udid, "appearance"]).trim() !== "dark") {
    simctl(["ui", simulator.udid, "appearance", "dark"]);
    simctl(["shutdown", simulator.udid]);
    simctl(["bootstatus", simulator.udid, "-b"]);
  }
  simctl([
    "status_bar", simulator.udid, "override",
    "--time", "9:41", "--batteryState", "charged", "--batteryLevel", "100", "--wifiBars", "3", "--cellularBars", "4",
  ]);
  simctl(["install", simulator.udid, app]);
  launch(simulator, bundleID, ["-uitest-run", "YES"]);
  await new Promise((resolve) => setTimeout(resolve, 10_000));
  terminate(simulator, bundleID);
  return { bootedHere };
}

/** Leaves a simulator as `prepare` found it: the app closed, the status bar its own, shut down if it was. */
export function release(simulator: Simulator, bundleID: string, bootedHere: boolean) {
  terminate(simulator, bundleID);
  simctl(["status_bar", simulator.udid, "clear"]);
  if (bootedHere) simctl(["shutdown", simulator.udid]);
}

/**
 * Launches the app afresh with `args`, closing it first if it is running, and hands back its
 * process: a simulator's apps run as the Mac's own processes, so the recorder can tell when one
 * has quit.
 */
export function launch(simulator: Simulator, bundleID: string, args: readonly string[]): number {
  const output = simctl(["launch", "--terminate-running-process", simulator.udid, bundleID, ...args]);
  const pid = Number.parseInt(/:\s*(\d+)\s*$/.exec(output.trim())?.[1] ?? "", 10);
  if (!Number.isInteger(pid)) throw new StudioError(`simctl launched ${bundleID} but didn't say as what: ${output.trim()}`);
  return pid;
}

/** Whether a process is still running. */
export function isRunning(pid: number): boolean {
  try {
    process.kill(pid, 0);
    return true;
  } catch (error) {
    // EPERM means it's running and isn't ours to signal.
    return (error as { code?: string }).code === "EPERM";
  }
}

export function terminate(simulator: Simulator, bundleID: string) {
  try {
    simctl(["terminate", simulator.udid, bundleID]);
  } catch {
    // It wasn't running.
  }
}

/** The app's own data container on the Mac's disk. */
export const container = (simulator: Simulator, bundleID: string) =>
  simctl(["get_app_container", simulator.udid, bundleID, "data"]).trim();

/** A screen recording in progress. */
export type Recording = {
  /** The video it writes. */
  readonly file: string;
  /** Stops it and waits for the video to be written. */
  stop(): Promise<void>;
};

/**
 * Starts filming a simulator's screen, at its own size and as often as it changes: through
 * devicectl, or through simctl's recordVideo when devicectl can't. `file` is the video's path
 * without its extension, which each tool decides. Resolves once the recording has started.
 *
 * A simulator's screen takes one recording at a time. While something else holds it - a screen
 * recording left running, or a simulator panel showing the screen - devicectl waits without a
 * word and simctl says "Host recording is already in progress", which is why devicectl gets
 * only a few seconds before simctl is asked.
 */
export async function startRecording(simulator: Simulator, file: string, note: (line: string) => void): Promise<Recording> {
  let devicectlFailure: string;
  try {
    // devicectl buffers what it prints when its output isn't a terminal, so "Recording started"
    // would arrive only when it stops; Foundation's unbuffered output fixes that.
    return await record(
      tool("devicectl"),
      ["device", "capture", "screen-record", "--device", simulator.udid, "--destination", `${file}.mp4`],
      `${file}.mp4`,
      { NSUnbufferedIO: "YES" },
      10,
    );
  } catch (error) {
    devicectlFailure = (error as Error).message;
  }
  try {
    const recording = await record(
      tool("simctl"),
      ["io", simulator.udid, "recordVideo", "--codec=h264", "--mask=ignored", "--force", `${file}.mov`],
      `${file}.mov`,
      {},
      30,
    );
    note(`devicectl couldn't film ${simulator.name} (${devicectlFailure}), so simctl does`);
    return recording;
  } catch (error) {
    throw new StudioError(
      `couldn't film ${simulator.name}'s screen. devicectl: ${devicectlFailure}. simctl: ${(error as Error).message}`,
    );
  }
}

/** Shuts a simulator down and boots it again, Dark and at 9:41 as `prepare` left it. */
export function reboot(simulator: Simulator) {
  simctl(["shutdown", simulator.udid]);
  simctl(["bootstatus", simulator.udid, "-b"]);
  simctl([
    "status_bar", simulator.udid, "override",
    "--time", "9:41", "--batteryState", "charged", "--batteryLevel", "100", "--wifiBars", "3", "--cellularBars", "4",
  ]);
}

/**
 * Runs a recorder until it says it has started, and hands back how to stop it. Given `seconds`
 * to start, after which it is stopped as Ctrl-C would stop it, so it lets go of the screen.
 */
function record(
  command: string,
  args: readonly string[],
  file: string,
  env: Record<string, string>,
  seconds: number,
): Promise<Recording> {
  rmSync(file, { force: true });
  const child = spawn(command, args, { env: { ...process.env, ...env }, stdio: ["ignore", "pipe", "pipe"] });
  let output = "";
  const exited = new Promise<number | null>((resolve) => child.on("exit", (code) => resolve(code)));
  const lastLine = () => output.trim().split("\n").at(-1) || "no output";
  return new Promise<Recording>((resolve, reject) => {
    const timeout = setTimeout(() => {
      child.kill("SIGINT");
      setTimeout(() => child.kill("SIGKILL"), 5_000).unref();
      reject(new StudioError(`it hadn't started after ${seconds} s`));
    }, seconds * 1000);
    let started = false;
    // Kept reading to the end, so the recorder never blocks on a full pipe.
    const listen = (chunk: Buffer) => {
      output += chunk.toString();
      if (started || !/Recording started/.test(output)) return;
      started = true;
      clearTimeout(timeout);
      resolve({
        file,
        async stop() {
          child.kill("SIGINT");
          // Unreferenced, so a recorder that stops in time leaves nothing holding the run open.
          const slow = new Promise<"slow">((done) => setTimeout(() => done("slow"), 180_000).unref());
          const code = await Promise.race([exited, slow]);
          if (code === "slow") {
            child.kill("SIGKILL");
            throw new StudioError(`the recording of ${file} didn't finish writing`);
          }
          if (!existsSync(file) || statSync(file).size === 0) {
            throw new StudioError(`the recorder wrote no video to ${file} (exit ${code}: ${lastLine()})`);
          }
        },
      });
    };
    child.stdout.on("data", listen);
    child.stderr.on("data", listen);
    child.on("error", (error) => {
      clearTimeout(timeout);
      reject(error);
    });
    void exited.then((code) => {
      clearTimeout(timeout);
      reject(new StudioError(`it stopped before recording (exit ${code}): ${lastLine()}`));
    });
  });
}
