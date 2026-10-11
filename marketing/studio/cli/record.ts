// Recording the takes: each take launched on each preview device's simulator in each locale,
// filmed while the app runs in slow motion, checked for stalls, and sped back up into
// fastlane/takes/<locale>/<deck>/<take>.mp4, with the moments it is cut on in <take>.json. A take
// the same in every locale (`Take.shared`) is recorded once a run, into fastlane/takes/shared/<deck>/.
//
// Nothing gets tapped: a take is a state the app seeds and plays out by itself, so the app is
// launched straight through simctl, with no UI test and none of the accessibility loading that
// times out in headless runs.
//
// The app opens on the clap - its window solid magenta - and writes each moment the edit cuts on
// into its own container as it happens, timed by the Mac's clock. The recorder finds the frame
// that replaced the clap in the video, which is the app's `launch` mark, and measures every other
// mark from it, so neither the launch's latency nor when the recording started ever matters.
//
// A take is recorded again when it can't be used, up to its attempts: when the app stalled (a gap
// between frames the conform can't hide), when the recording shows no clap, and when its marks
// land off what they mark on screen. That last happens when the frame that replaced the clap
// reached the recording late - about a second of real time, by October 2026 a third of the
// iPhone's tank takes - which leaves every mark the same few frames after its moment, and no gap
// shows it. So each take's stage-up mark is checked against the picture: the frame its day line
// takes the new stage in.

import { execFileSync } from "node:child_process";
import { existsSync, mkdirSync, readdirSync, readFileSync, renameSync, rmSync, statSync, writeFileSync } from "node:fs";
import path from "node:path";
import { type RecordedTake, type Take, TAKE_LAUNCH, takeIsFor, takeLimit, TAKES, type TakeMoment } from "../src/takes.ts";
import type { PixelSize } from "../src/types.ts";
import { type LaunchVocabulary, launchVocabulary, takeMarks, takeMarksFile, type VideoLocale, videoLocaleFor } from "./app.ts";
import {
  type Band,
  changeNear,
  conform,
  frameCount,
  frameTimes,
  gapsIn,
  longestHidden,
  revealTime,
  TAKE_FPS,
  videoInfo,
} from "./footage.ts";
import { REPO, SHARED_TAKES, takeFolder } from "./paths.ts";
import { pixelsPerPoint, readRegions, type Regions } from "./regions.ts";
import { type Deck, loadDecks, localesIn, StudioError } from "./repo.ts";
import {
  container,
  isRunning,
  launch,
  prepare,
  reboot,
  type Recording,
  release,
  settle,
  type Simulator,
  simulatorFor,
  startRecording,
  terminate,
} from "./simulator.ts";

/** The Debug build, where the build command in `appProblem` leaves it. */
export const DEFAULT_APP = path.join(REPO, "build", "takes", "Build", "Products", "Debug-iphonesimulator", "Pixfin.app");

/**
 * How many times a take is recorded before the run fails on it. Five, since a take can come out
 * late (14 of the iPhone's 45 tank takes did in October 2026, and one landed on its fourth
 * attempt): at that rate five late attempts in a row are about three in a thousand, where three
 * were three in a hundred.
 */
export const DEFAULT_ATTEMPTS = 5;

/**
 * How far, in frames, a take's stage-up mark may sit from the frame its day line changes in. On
 * time a mark lands within 0.75 of a frame of it; the late takes of October 2026 landed 2.3 to 5.1
 * frames after.
 */
const MARK_TOLERANCE = 1.5;

export type RecordOptions = {
  readonly locales: readonly string[];
  readonly decks: readonly Deck[];
  readonly takeQueries: readonly string[] | null;
  readonly app: string;
  /** The takes root: <locale>/<deck>/<take>.mp4 and .json. */
  readonly out: string;
  /**
   * The screenshot captures' root: <locale>/<deck>/NN_Name.json, whose regions say where the
   * tank draws its day line, which a take's marks are checked against.
   */
  readonly captures: string;
  /** How many times a take is recorded before a stall in it, or its marks landing off, fails the run. */
  readonly attempts: number;
  /**
   * The takes themselves, in place of `takeQueries` against `TAKES`: the plan reel's, which are
   * made from its flags rather than listed.
   */
  readonly takeList?: readonly Take[];
};

/** What the app writes into its marks file (`TakeMarks`): wall-clock times, and what it ran with. */
type MarksDocument = {
  readonly language?: string;
  readonly locale: string;
  readonly timeScale: number;
  readonly marks: readonly { readonly mark: string; readonly time: number; readonly detail?: string }[];
};

const normalize = (value: string) => value.toLowerCase().replace(/[^a-z0-9]/g, "");

/** The takes a `--take` list names, by name, as loosely as the other selectors match. */
export function selectTakes(queries: readonly string[] | null): Take[] {
  if (queries === null) return [...TAKES];
  const chosen = queries.map((query) => {
    const match = TAKES.find((take) => normalize(take.name) === normalize(query));
    if (!match) throw new StudioError(`Unknown take "${query}". Available: ${TAKES.map((take) => take.name).join(", ")}`);
    return match;
  });
  return TAKES.filter((take) => chosen.includes(take));
}

/** What's wrong with the take table, read against what the app understands and writes. */
export function takeProblems(
  vocabulary: LaunchVocabulary = launchVocabulary(),
  marks = takeMarks(),
  takes: readonly Take[] = TAKES,
): string[] {
  const problems: string[] = [];
  const names = new Set<string>();
  const filmed = loadDecks().filter((deck) => deck.preview !== undefined).map((deck) => deck.name);
  for (const take of takes) {
    const where = `take ${take.name}`;
    if (!/^[a-z0-9]+(-[a-z0-9]+)*$/.test(take.name)) problems.push(`${where}: a name is lowercase words joined by hyphens`);
    if (names.has(take.name)) problems.push(`${where}: two takes share the name`);
    names.add(take.name);
    for (const [key, value] of Object.entries({ ...TAKE_LAUNCH, ...take.launch })) {
      if (!vocabulary.keys.has(key)) problems.push(`${where}: the app has no launch key "${key}"`);
      if (value.trim() === "") problems.push(`${where}: "${key}" has no value`);
    }
    const shot = take.launch["uitest-video-shot"];
    if (shot !== undefined && !vocabulary.shots.has(shot)) {
      problems.push(`${where}: the app has no video shot "${shot}" (it has ${[...vocabulary.shots].join(", ")})`);
    }
    if (!marks.has(take.until.mark)) {
      problems.push(`${where}: the app writes no "${take.until.mark}" mark (it writes ${[...marks].join(", ")})`);
    }
    if (take.until.mark === "clap" || take.until.mark === "launch") {
      problems.push(`${where}: a take runs until something after its launch`);
    }
    if (!(take.until.after >= 0)) problems.push(`${where}: until.after is seconds of the take, from 0`);
    if (!(takeLimit(take) > 0)) problems.push(`${where}: limit is seconds of the take, more than 0`);
    for (const deck of take.decks ?? []) {
      if (!filmed.includes(deck)) problems.push(`${where}: "${deck}" is no deck with a preview (${filmed.join(", ")})`);
    }
    if (take.decks !== undefined && take.decks.length === 0) problems.push(`${where}: decks names no deck`);
  }
  return problems;
}

/** Why the app at `app` can't record takes, or null. */
function appProblem(app: string): string | null {
  const plist = path.join(app, "Info.plist");
  if (existsSync(plist) && plistValue(plist, "DTPlatformName") === "iphonesimulator") return null;
  return [
    `${shown(app)} isn't a simulator build of the app. Build the Debug app for the simulator with`,
    `  xcodebuild -workspace RJLabs.iOS.Pixfin.xcworkspace -scheme Pixfin -configuration Debug \\`,
    `    -destination 'generic/platform=iOS Simulator' -derivedDataPath build/takes build`,
    `which leaves it at ${shown(DEFAULT_APP)}, or pass another with --app.`,
  ].join("\n");
}

function plistValue(plist: string, key: string): string | undefined {
  try {
    return execFileSync("plutil", ["-extract", key, "raw", "-o", "-", plist], { encoding: "utf8", stdio: ["ignore", "pipe", "ignore"] }).trim();
  } catch {
    return undefined;
  }
}

/** The launch arguments of one take on one device in one locale. */
function launchArguments(take: Take, timeScale: number, locale: VideoLocale): string[] {
  const values = { ...TAKE_LAUNCH, ...take.launch, "uitest-time-scale": String(timeScale) };
  return [
    ...Object.entries(values).flatMap(([key, value]) => [`-${key}`, value]),
    "-AppleLanguages", locale.language,
    "-AppleLocale", locale.region,
  ];
}

export async function record(options: RecordOptions) {
  const { locales, out, captures, attempts } = options;
  const app = path.resolve(options.app);
  const problem = appProblem(app);
  if (problem) throw new StudioError(problem);
  const vocabulary = launchVocabulary();
  const problems = takeProblems(vocabulary);
  if (options.takeList !== undefined) problems.push(...takeProblems(vocabulary, takeMarks(), options.takeList));
  if (problems.length > 0) {
    throw new StudioError([`${problems.length} problem(s) with the takes:`, ...problems.map((line) => `  x ${line}`)].join("\n"));
  }
  const takes = options.takeList !== undefined ? [...options.takeList] : selectTakes(options.takeQueries);
  const decks = options.decks.filter((deck) => deck.preview !== undefined);
  if (decks.length === 0) throw new StudioError("None of those decks has a preview, so none has takes.");
  // Fail on a locale with no launch arguments before booting anything.
  const videoLocales = new Map(locales.map((locale) => [locale, videoLocaleFor(locale, vocabulary)]));
  const bundleID = plistValue(path.join(app, "Info.plist"), "CFBundleIdentifier");
  if (!bundleID) throw new StudioError(`${app} has no bundle identifier.`);

  console.log(`Recording ${takes.length} take(s) in ${locales.length} locale(s) on ${decks.map((deck) => deck.name).join(" and ")}`);
  console.log(`  with ${shown(app)}, built ${statSync(app).mtime.toLocaleString()}`);
  const written: string[] = [];

  for (const deck of decks) {
    // Not every take is filmed on every device (`Take.decks`): a device none of them is for isn't booted.
    if (!takes.some((take) => takeIsFor(take, deck.name))) {
      console.log(`\n${deck.name}: none of these takes is for it`);
      continue;
    }
    const simulator = simulatorFor(deck);
    const readying = Date.now();
    console.log(`\n${deck.name}: ${simulator.name}, ${deck.preview?.timeScale}x slower`);
    const { bootedHere } = await prepare(simulator, app, bundleID, (line) => console.log(`  ${line}`));
    console.log(`  ready in ${seconds(readying)} s`);
    // A take the same in every locale is recorded once a run, in the first locale that reaches it.
    const sharedDone = new Set<string>();
    try {
      for (const locale of locales) {
        const dayLine = dayLineRegions(captures, locale, deck);
        if (dayLine === null) {
          console.log(
            `  ! ${locale}/${deck.name}: no capture under ${shown(captures)} measures the tank's day line, so its takes' marks ` +
              `aren't checked against their pictures. \`fastlane screenshots\` captures it.`,
          );
        }
        for (const take of takes) {
          if (!takeIsFor(take, deck.name)) continue;
          if (take.shared) {
            if (sharedDone.has(take.name)) continue;
            sharedDone.add(take.name);
          }
          written.push(
            await recordTake({
              simulator,
              bundleID,
              deck,
              locale,
              videoLocale: videoLocales.get(locale) as VideoLocale,
              take,
              out,
              dayLine,
              attempts,
            }),
          );
        }
      }
    } finally {
      release(simulator, bundleID, bootedHere);
    }
  }
  console.log(`\nOK - ${written.length} take(s) -> ${shown(out)}/`);
}

type TakeJob = {
  readonly simulator: Simulator;
  readonly bundleID: string;
  readonly deck: Deck;
  readonly locale: string;
  readonly videoLocale: VideoLocale;
  readonly take: Take;
  readonly out: string;
  /** Where the tank draws its day line, as the screenshot suite measured it; null to leave the marks unchecked. */
  readonly dayLine: Regions | null;
  readonly attempts: number;
};

/**
 * The regions file of a capture of the tank in `deck`, which says where its day line is: from the
 * take's own locale if it has one, any other locale's otherwise, since only the words differ. Null
 * when no capture on disk has measured it.
 */
export function dayLineRegions(captures: string, locale: string, deck: Deck): Regions | null {
  const locales = [locale, ...localesIn(captures).filter((other) => other !== locale)];
  for (const name of locales) {
    const folder = path.join(captures, name, deck.name);
    if (!existsSync(folder)) continue;
    for (const file of readdirSync(folder).filter((entry) => /^\d{2}_[^/]+\.json$/.test(entry)).sort()) {
      try {
        const regions = readRegions(path.join(folder, file));
        if (regions.regions.dayLine !== undefined) return regions;
      } catch (error) {
        if (!(error instanceof StudioError)) throw error;
      }
    }
  }
  return null;
}

/**
 * Where to look for a take's day line taking its new stage, in the take's pixels: the line as
 * measured, a few points round it, twice its width to the right, since a stage's name can be
 * longer than the one the capture shows, and a second line down, for a language that wraps it.
 * Its left half holds the "Day N" the stage-up leaves alone; the rest is water.
 */
export function dayLineBand(regions: Regions, size: PixelSize): Band {
  const line = regions.regions.dayLine;
  if (line === undefined) throw new StudioError(`${regions.file} has no day line`);
  const scale = pixelsPerPoint(regions, size);
  const left = Math.max(0, line.x - 4);
  const right = Math.min(regions.screen.width, line.x + 2 * line.width);
  const top = Math.max(0, line.y - 4);
  const bottom = Math.min(regions.screen.height, line.y + 2 * line.height + 4);
  return { x: left * scale, y: top * scale, width: (right - left) * scale, height: (bottom - top) * scale };
}

/**
 * How far, in frames, a take's marks land from what they mark: its stage-up mark against the frame
 * its day line takes the new stage in, positive when the mark comes after it. Null when the take
 * has no stage-up, and a string saying so when its day line can't be seen changing.
 */
export function markOffset(take: string, marks: readonly TakeMoment[], band: Band): number | string | null {
  const stageUp = marks.find((moment) => moment.mark === "stageUp");
  if (stageUp === undefined) return null;
  const seen = changeNear(take, stageUp.time, band);
  if (seen === null) return `nothing changes where the day line is around its stage-up mark, at ${stageUp.time.toFixed(2)} s`;
  return stageUp.time * TAKE_FPS - seen.frame;
}

/**
 * Records one take until it has no stall and its marks land on what they mark, or fails the run
 * once it has had its attempts.
 */
async function recordTake(job: TakeJob): Promise<string> {
  const { simulator, bundleID, deck, locale, videoLocale, take, out, dayLine, attempts } = job;
  const factor = deck.preview?.timeScale as number;
  const label = `${take.shared ? SHARED_TAKES : locale}/${deck.name}/${take.name}`;
  const folder = takeFolder(out, locale, deck.name, take);
  const rawFolder = path.join(out, ".raw");
  mkdirSync(folder, { recursive: true });
  mkdirSync(rawFolder, { recursive: true });
  const note = (line: string) => console.log(`    ${line}`);

  for (let attempt = 1; ; attempt++) {
    const started = Date.now();
    terminate(simulator, bundleID);
    // Found afresh each take: an install moves it.
    const marksFile = path.join(container(simulator, bundleID), takeMarksFile());
    rmSync(marksFile, { force: true });

    const raw = path.join(rawFolder, `${locale}-${deck.name}-${take.name}`);
    let recording: Recording;
    try {
      recording = await startRecording(simulator, raw, note);
    } catch (error) {
      // Whatever held the screen lets go of it when the simulator shuts down.
      note(`${label}: ${(error as Error).message}. Booting ${simulator.name} again`);
      reboot(simulator);
      await settle(note);
      recording = await startRecording(simulator, raw, note);
    }
    let document: MarksDocument;
    try {
      const pid = launch(simulator, bundleID, launchArguments(take, factor, videoLocale));
      document = await waitForTake(marksFile, take, factor, pid);
    } catch (error) {
      await recording.stop().catch(() => undefined);
      terminate(simulator, bundleID);
      rmSync(recording.file, { force: true });
      throw new StudioError(`${label}: ${(error as Error).message}`);
    }
    await recording.stop();
    terminate(simulator, bundleID);
    const recorded = seconds(started);

    // What the app ran with, as it says, against what the take asked for.
    const ranWrong = [
      document.timeScale !== factor && `ran ${document.timeScale}x slower, not ${factor}x`,
      document.language !== videoLocale.code && `ran in "${document.language}", not "${videoLocale.code}"`,
      document.locale !== videoLocale.region && `ran in the region ${document.locale}, not ${videoLocale.region}`,
    ].filter((line): line is string => typeof line === "string");
    if (ranWrong.length > 0) {
      rmSync(recording.file, { force: true });
      throw new StudioError(`${label}: the app ${ranWrong.join(", and ")}`);
    }

    const launchMark = document.marks.find((mark) => mark.mark === "launch") as MarksDocument["marks"][number];
    const until = document.marks.find((mark) => mark.mark === take.until.mark && mark.time >= launchMark.time);
    const duration = ((until?.time ?? launchMark.time) - launchMark.time) / factor + take.until.after;
    // A recording that doesn't show the clap whole failed as a recording, not as a take: on the
    // iPad the screen recorder has stalled for a second around the launch and caught up with the
    // clap still fading in, and once showed the Home Screen while the app ran its take. So it is
    // recorded again, as one with a gap is.
    let reveal: number;
    try {
      reveal = await revealTime(recording.file);
    } catch (error) {
      if (attempt < attempts) {
        note(`${label}: ${(error as Error).message}. Recording again`);
        rmSync(recording.file, { force: true });
        continue;
      }
      throw new StudioError(`${label}: ${(error as Error).message} (kept ${shown(recording.file)})`);
    }

    // The stall gate: no gap between frames a take frame can't hide.
    const times = frameTimes(recording.file);
    const end = reveal + duration * factor;
    const gaps = gapsIn(times, reveal, end, factor);
    const hidden = longestHidden(factor);
    const longest = gaps.reduce((most, gap) => (gap.length > most.length ? gap : most));
    const stalls = gaps.filter((gap) => gap.length > hidden);
    const lastFrame = times.at(-1) ?? reveal;
    if (stalls.length > 0) {
      // A recording whose frames run out before the take does wasn't the app stalling: the
      // recorder fell behind the screen, which simctl's does on the iPad's long takes.
      const what =
        lastFrame < end - hidden / 1000
          ? `the recording stops ${((lastFrame - reveal) / factor).toFixed(2)} s into the take, short of its ${duration.toFixed(2)} s`
          : `the app stalled: ${stalls.map((stall) => `${Math.round(stall.length)} ms at ${stall.at.toFixed(2)} s`).join(", ")}` +
            ` (${Math.round(hidden)} ms is the most ${factor}x hides)`;
      if (attempt < attempts) {
        note(`${label}: ${what}. Recording again`);
        rmSync(recording.file, { force: true });
        continue;
      }
      throw new StudioError(
        `${label}: every one of ${attempts} attempts failed; in the last, ${what}. Kept ${shown(recording.file)}.`,
      );
    }

    // Written beside its final name and moved into place, so a take on disk is always whole.
    const conforming = Date.now();
    const video = path.join(folder, `${take.name}.mp4`);
    const pending = path.join(folder, `.${take.name}.mp4`);
    const info = videoInfo(recording.file);
    conform({ raw: recording.file, out: pending, start: reveal, duration, factor, info });
    const length = Math.round((frameCount(pending) / TAKE_FPS) * 1000) / 1000;
    const moments: TakeMoment[] = document.marks
      .filter((mark) => mark.time >= launchMark.time)
      .map((mark) => ({
        mark: mark.mark,
        time: Math.round(((mark.time - launchMark.time) / factor) * 1000) / 1000,
        ...(mark.detail !== undefined ? { detail: mark.detail } : {}),
      }))
      .filter((moment) => moment.time <= length);

    // The marks against the picture: a take whose clap came down late on screen has every mark
    // the same few frames after its moment, which no gap shows.
    let offset: number | string | null = null;
    if (dayLine !== null && take.checksDayLine !== false) {
      offset = markOffset(pending, moments, dayLineBand(dayLine, [info.width, info.height]));
      if (offset !== null && (typeof offset === "string" || Math.abs(offset) > MARK_TOLERANCE)) {
        const what =
          typeof offset === "string"
            ? offset
            : `its marks land ${Math.abs(offset).toFixed(1)} frames ${offset > 0 ? "after" : "before"} what they mark on screen ` +
              `(more than ${MARK_TOLERANCE})`;
        rmSync(pending, { force: true });
        if (attempt < attempts) {
          note(`${label}: ${what}. Recording again`);
          rmSync(recording.file, { force: true });
          continue;
        }
        throw new StudioError(
          `${label}: every one of ${attempts} attempts failed; in the last, ${what}. Kept ${shown(recording.file)}.`,
        );
      }
    }

    const result: RecordedTake = {
      take: take.name,
      locale,
      deck: deck.name,
      size: [info.width, info.height],
      fps: TAKE_FPS,
      duration: length,
      timeScale: factor,
      marks: moments,
    };
    renameSync(pending, video);
    writeFileSync(path.join(folder, `${take.name}.json`), `${JSON.stringify(result, null, 2)}\n`);
    rmSync(recording.file, { force: true });
    // Signed to a tenth of a frame, and a plain 0.0 under half a tenth rather than "-0.0".
    const signed = (frames: number) => (Math.abs(frames) < 0.05 ? "0.0" : `${frames > 0 ? "+" : ""}${frames.toFixed(1)}`);
    const onTime = typeof offset === "number" ? `; marks ${signed(offset)} frames from the picture` : "";
    note(
      `${label}: ${length.toFixed(2)} s, ${moments.map((moment) => `${moment.mark} ${moment.time.toFixed(2)}`).join(", ")}; ` +
        `longest gap ${Math.round(longest.length)} ms at ${longest.at.toFixed(2)} s, of the ${Math.round(hidden)} ${factor}x hides${onTime}` +
        ` (recorded in ${recorded} s, conformed in ${seconds(conforming)} s${attempt > 1 ? `, attempt ${attempt}` : ""})`,
    );
    return video;
  }
}

/** A path as the run prints it: from the repository when it is inside it. */
const shown = (file: string) => (file.startsWith(`${REPO}${path.sep}`) ? path.relative(REPO, file) : file);

/** Whole seconds since `since`, a `Date.now()`. */
const seconds = (since: number) => Math.round((Date.now() - since) / 1000);

/** The marks file, or null while the app hasn't written one. Written atomically, so always whole. */
function readMarks(file: string): MarksDocument | null {
  if (!existsSync(file)) return null;
  try {
    return JSON.parse(readFileSync(file, "utf8")) as MarksDocument;
  } catch {
    return null;
  }
}

const sleep = (milliseconds: number) => new Promise((resolve) => setTimeout(resolve, milliseconds));

/**
 * Waits for the take to play out: the clap to come down, the take's `until` mark, then `after`
 * seconds of the take on top. Resolves with the marks the app wrote.
 */
async function waitForTake(file: string, take: Take, factor: number, pid: number): Promise<MarksDocument> {
  const launchedAt = Date.now();
  const find = (name: string, after = 0) => readMarks(file)?.marks.find((mark) => mark.mark === name && mark.time >= after);
  const stillRunning = (when: string) => {
    if (!isRunning(pid)) throw new StudioError(`the app quit ${when}`);
  };

  let launched = find("launch");
  while (!launched) {
    stillRunning("before the clap came down");
    if (Date.now() - launchedAt > 60_000) {
      throw new StudioError("the app wrote no marks within a minute of its launch: is it a Debug build with the take marks?");
    }
    await sleep(250);
    launched = find("launch");
  }

  const deadline = launched.time * 1000 + (takeLimit(take) * factor + 30) * 1000;
  let until = find(take.until.mark, launched.time);
  while (!until) {
    stillRunning(`${((Date.now() / 1000 - launched.time) / factor).toFixed(1)} s into the take`);
    if (Date.now() > deadline) {
      throw new StudioError(`no "${take.until.mark}" mark within ${takeLimit(take)} s of the take`);
    }
    await sleep(500);
    until = find(take.until.mark, launched.time);
  }

  // The rest of the take, at the app's pace, and a second over for the recorder.
  await sleep(Math.max(0, until.time * 1000 + (take.until.after * factor + 1) * 1000 - Date.now()));
  stillRunning("before the take's end");
  return readMarks(file) as MarksDocument;
}
