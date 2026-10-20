// The simulators the takes are recorded on, driven through simctl and filmed through devicectl.
//
// They are the Snapfile's own, one for each deck with a preview, found by name and told apart by
// their device family - an iPhone's deck is `iPhone`, an iPad's `iPad` - so the screenshots and
// the takes are made on the same simulators. Xcode 27 has no Simulator app, so they run headless.

import { execFileSync, spawn } from "node:child_process";
import { existsSync, rmSync, statSync } from "node:fs";
import { cpus, loadavg } from "node:os";
import { type Deck, snapfileDevices, StudioError } from "./repo.ts";

export type Simulator = {
  readonly name: string;
  readonly udid: string;
  /** Its device family, `iPhone` or `iPad`: the deck it records for. */
  readonly family: string;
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
  return { name: match.name, udid: match.udid, family: deck.name };
}

const isBooted = (simulator: Simulator) =>
  listedDevices().some((device) => device.udid === simulator.udid && device.state === "Booted");

/**
 * The defaults key an iPad's multitasking mode lives in: false is Settings' Full Screen Apps, and
 * without it the simulators come up in Windowed Apps. There, iPadOS 27 draws a resize handle in the
 * bottom-right corner of the app's window and names the app in the status bar beside the date -
 * the Debug build's "Pixfin Dev" - so the takes, like the screenshots, are made full screen. The
 * screenshot lane sets the same key, into the preferences of the iPad it has just erased
 * (fastlane/Fastfile): its XCUITest needs a first boot after an erase, which these takes don't.
 */
const FULL_SCREEN_APPS = ["com.apple.springboard", "SBMedusaMultitaskingEnabled"] as const;

/** Whether a booted simulator is in Full Screen Apps: the key written false, not merely unset. */
function inFullScreenApps(simulator: Simulator): boolean {
  try {
    return simctl(["spawn", simulator.udid, "defaults", "read", ...FULL_SCREEN_APPS]).trim() === "0";
  } catch {
    return false;
  }
}

/**
 * 09:41 on Tuesday 9 January 2007, in the Mac's time zone, which a simulator keeps: the time every
 * status bar shows, and the date an iPad's shows beside it in place of the day the take was
 * recorded. simctl takes a date only in this form, an ISO 8601 time with its milliseconds
 * ("2007-01-09T07:41:00.000Z" in Vilnius); given "9:41" it sets the time and leaves the date.
 * The screenshot lane sets the same (fastlane/Fastfile).
 */
export const STATUS_BAR_TIME = new Date(2007, 0, 9, 9, 41).toISOString();

/**
 * The status bar full and at 09:41 on 9 January, the battery discharging rather than charged,
 * which draws a charging bolt. The time goes in a call of its own, after the
 * rest: set in the same call as the battery or the signal, an iPad's date came out "Sun 9 Jan",
 * the wrong weekday, and set alone after them it reads "Tue 9 Jan".
 */
function overrideStatusBar(simulator: Simulator) {
  simctl([
    "status_bar", simulator.udid, "override",
    "--batteryState", "discharging", "--batteryLevel", "100", "--wifiBars", "3", "--cellularBars", "4",
  ]);
  simctl(["status_bar", simulator.udid, "override", "--time", STATUS_BAR_TIME]);
}

/**
 * Readies a simulator for takes: booted, Dark, an iPad in Full Screen Apps, its status bar at 09:41
 * on 9 January and full, the app installed and launched once, and, when it booted here, settled.
 * Says whether it booted the simulator, so `release` can shut it down again.
 *
 * The launch is a warm-up. The first launch after a boot is slow - simctl took the better part of
 * a minute to return from it - and the simulator stays busy with its startup a while after, so a
 * take filmed through either would carry the wait and stall more. Unfilmed, they cost nothing.
 */
export async function prepare(
  simulator: Simulator,
  app: string,
  bundleID: string,
  note: (line: string) => void,
): Promise<{ bootedHere: boolean }> {
  const bootedHere = !isBooted(simulator);
  simctl(["bootstatus", simulator.udid, "-b"]);
  // Dark, as the screenshots are, and an iPad full screen. simctl sets either only on a booted
  // simulator, and on iOS 27 an app sees the appearance, and SpringBoard the multitasking mode,
  // only once the simulator has booted again: one boot for both.
  const dark = simctl(["ui", simulator.udid, "appearance"]).trim() === "dark";
  const fullScreen = simulator.family !== "iPad" || inFullScreenApps(simulator);
  const rebooted = !dark || !fullScreen;
  if (rebooted) {
    if (!dark) simctl(["ui", simulator.udid, "appearance", "dark"]);
    if (!fullScreen) simctl(["spawn", simulator.udid, "defaults", "write", ...FULL_SCREEN_APPS, "-bool", "false"]);
    simctl(["shutdown", simulator.udid]);
    simctl(["bootstatus", simulator.udid, "-b"]);
  }
  overrideStatusBar(simulator);
  simctl(["install", simulator.udid, app]);
  launch(simulator, bundleID, ["-uitest-run", "YES"]);
  await sleep(10_000);
  terminate(simulator, bundleID);
  if (bootedHere || rebooted) await settle(note);
  return { bootedHere };
}

const sleep = (milliseconds: number) => new Promise((resolve) => setTimeout(resolve, milliseconds));

/** The longest `settle` waits, in seconds: past it, the load is the Mac's other work, not the boot. */
const SETTLE_LIMIT = 300;

/**
 * Waits for a simulator that has just booted to settle, so its first take isn't filmed through its
 * startup: at least 20 s, then until the Mac's load average over the last minute is down to half
 * its cores (4 at least), for up to five minutes. A booting simulator's daemons held the load near
 * 40 to 60 for a minute or two in October 2026, and the iPad's first recording after a boot then
 * showed the Home Screen while the app ran its take.
 */
export async function settle(note: (line: string) => void) {
  const started = Date.now();
  const ceiling = Math.max(4, cpus().length / 2);
  const load = () => loadavg()[0] ?? 0;
  await sleep(20_000);
  while (load() > ceiling && Date.now() - started < SETTLE_LIMIT * 1000) await sleep(5_000);
  const waited = Math.round((Date.now() - started) / 1000);
  note(
    load() > ceiling
      ? `settled as far as ${SETTLE_LIMIT} s goes: the load is still ${load().toFixed(1)}, over ${ceiling}`
      : `settled in ${waited} s, the load down to ${load().toFixed(1)}`,
  );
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

/**
 * Shuts a simulator down and boots it again as `prepare` left it: its appearance and multitasking
 * mode are kept on its disk, and its status bar, which a boot clears, is set again.
 */
export function reboot(simulator: Simulator) {
  simctl(["shutdown", simulator.udid]);
  simctl(["bootstatus", simulator.udid, "-b"]);
  overrideStatusBar(simulator);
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
