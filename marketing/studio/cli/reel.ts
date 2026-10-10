// The plan reel: src/reel.ts resolved for one combination of creature, name, tank journey and
// background water, in one locale, against its own takes - recorded first where they're missing -
// then staged, rendered and checked against what it has to be. `npm run reel` runs it; with
// `--studio` it stages the same reel for Remotion Studio instead of rendering it.
//
// Nothing here falls back: a flag the app's catalogs don't know, a journey from another biome, a
// language with no copy or a key missing from it, a take short of a mark, or no App Store badge
// for the language each stops the run by name.

import { spawn } from "node:child_process";
import { copyFileSync, existsSync, linkSync, mkdirSync, readdirSync, readFileSync, renameSync, rmSync, statSync, writeFileSync } from "node:fs";
import path from "node:path";
import { bundle } from "@remotion/bundler";
import { ensureBrowser, getCompositions, openBrowser, renderMedia } from "@remotion/renderer";
import { capturePlacement } from "../src/devices/geometry.ts";
import {
  REEL_ASSET,
  REEL_BEATS,
  REEL_PLAN_CAPTIONS,
  REEL_PLAN_STEPS,
  REEL_COPY_KEYS,
  REEL_DEFAULTS,
  REEL_FPS,
  REEL_FRAMES,
  REEL_LAYOUT,
  REEL_SECONDS,
  REEL_SHOT,
  REEL_SIZE,
  REEL_STAGE_UP_WINDOW,
  REEL_TANK_HEADLINES,
  REEL_WALKER,
  REEL_WATER,
  type ReelCaption,
  type ReelCombination,
  type ReelCopyKey,
  reelFileName,
  reelTankTake,
  reelWaterTake,
  slug,
} from "../src/reel.ts";
import type { RecordedTake, Take } from "../src/takes.ts";
import type { PixelRect, PixelSize, ReelProps, ReelText, ReelVideo, StageData, StagedClip, TextLine } from "../src/types.ts";
import { launchVocabulary, takeMarks, videoLocaleFor } from "./app.ts";
import { creatureSprite } from "./art.ts";
import { type Catalog, planFor, readCatalog } from "./catalog.ts";
import { displayText, withHangingMarks } from "./copy.ts";
import { cutClip, cutPortraitWater, ffprobe } from "./footage.ts";
import { BADGES, ENTRY, REEL_COPY, REPO, STAGE, STUDIO, takeFolder } from "./paths.ts";
import { record, takeProblems } from "./record.ts";
import { searchEncode } from "./render.ts";
import { loadDecks, StudioError } from "./repo.ts";
import { compositionId } from "./stage.ts";
import { stageAlias } from "./webpack.ts";

/** The deck every reel take is filmed on: the phone's, and the tallest screen there is for the water. */
const REEL_DECK = "iPhone";

const [WIDTH, HEIGHT] = REEL_SIZE;
const frameOf = (seconds: number) => Math.round(seconds * REEL_FPS);
const shown = (file: string) => (file.startsWith(`${REPO}${path.sep}`) ? path.relative(REPO, file) : file);

export type ReelFlags = {
  readonly creature?: string;
  readonly name?: string;
  readonly background?: string;
  readonly bezel?: string;
};

/** The combination the flags name, checked against the app's catalogs. */
export function resolveCombination(flags: ReelFlags, catalog: Catalog = readCatalog()): ReelCombination {
  const creature = flags.creature ?? REEL_DEFAULTS.creature;
  const species = catalog.species.get(creature);
  if (species === undefined) {
    throw new StudioError(`--creature: the app has no species "${creature}". It has ${[...catalog.species.keys()].join(", ")}.`);
  }
  const background = flags.background ?? REEL_DEFAULTS.background;
  if (!catalog.journeys.has(background) && !catalog.ambient.has(background)) {
    throw new StudioError(
      `--background: the app has no journey or scene "${background}". It has ${[...catalog.ambient, ...catalog.journeys.keys()].join(", ")}.`,
    );
  }
  const own = [...catalog.journeys.values()].filter((journey) => journey.theme === species.theme).map((journey) => journey.id);
  const bezel =
    flags.bezel ?? (creature === REEL_DEFAULTS.creature ? REEL_DEFAULTS.jellyfishBezel : (catalog.defaults.get(species.theme) as string));
  if (!own.includes(bezel)) {
    throw new StudioError(
      `--bezel: ${bezel} isn't one of the ${creature}'s own biome's journeys (${species.theme}): ${own.join(", ")}.`,
    );
  }
  const name = (flags.name ?? REEL_DEFAULTS.name).trim();
  if (name === "" || name.length > 32) throw new StudioError("--name: a creature's name is 1 to 32 characters, as the app takes it.");
  return { creature, name, background, bezel };
}

// MARK: Copy

export type ReelCopy = ReadonlyMap<ReelCopyKey, string>;

export const reelCopyFile = (locale: string) => path.join(REEL_COPY, `${locale}.json`);

/** One locale's reel copy, checked: every key, with exactly its placeholders. Every problem at once. */
export function loadReelCopy(locale: string): { copy: ReelCopy | null; problems: string[] } {
  const file = reelCopyFile(locale);
  const label = path.relative(STUDIO, file);
  if (!existsSync(file)) {
    const have = existsSync(REEL_COPY) ? readdirSync(REEL_COPY).filter((entry) => entry.endsWith(".json")).map((entry) => entry.slice(0, -5)) : [];
    return {
      copy: null,
      problems: [`${label}: missing - the reel has no ${locale} copy, and nothing falls back to English (it has ${have.join(", ") || "none"})`],
    };
  }
  let parsed: Record<string, unknown>;
  try {
    parsed = JSON.parse(readFileSync(file, "utf8")) as Record<string, unknown>;
  } catch (error) {
    return { copy: null, problems: [`${label}: not valid JSON (${(error as Error).message})`] };
  }
  const problems: string[] = [];
  const copy = new Map<ReelCopyKey, string>();
  for (const key of Object.keys(parsed)) {
    if (!key.startsWith("_") && !(key in REEL_COPY_KEYS)) problems.push(`${label}: unknown key "${key}"`);
  }
  for (const [key, wanted] of Object.entries(REEL_COPY_KEYS) as [ReelCopyKey, readonly string[]][]) {
    const value = parsed[key];
    if (typeof value !== "string" || value.trim() === "") {
      problems.push(`${label}: no "${key}"`);
      continue;
    }
    const found = [...value.matchAll(/\{(\w+)\}/g)].map((match) => match[1] as string);
    for (const placeholder of wanted) if (!found.includes(placeholder)) problems.push(`${label}: "${key}" has no {${placeholder}}`);
    for (const placeholder of found) if (!wanted.includes(placeholder)) problems.push(`${label}: "${key}" has an unknown {${placeholder}}`);
    copy.set(key, value);
  }
  return { copy: problems.length === 0 ? copy : null, problems };
}

/** Every reel copy file on disk, checked, and the copy the default combination asks for. */
export function reelCheckProblems(): string[] {
  const problems: string[] = [];
  const files = existsSync(REEL_COPY) ? readdirSync(REEL_COPY).filter((entry) => entry.endsWith(".json")) : [];
  if (files.length === 0) problems.push(`${path.relative(STUDIO, REEL_COPY)}: no copy at all`);
  for (const file of files) problems.push(...loadReelCopy(file.slice(0, -5)).problems);
  try {
    const catalog = readCatalog();
    const combination = resolveCombination({}, catalog);
    planFor(REEL_WALKER.weekAverage);
    problems.push(...takeProblems(launchVocabulary(), takeMarks(), [reelTankTake(combination), reelWaterTake(combination.background)]));
    for (const caption of [...REEL_PLAN_CAPTIONS, ...REEL_TANK_HEADLINES]) {
      if (typeof caption.at !== "number" && !takeMarks().has(caption.at.mark)) problems.push(`the reel: the app writes no "${caption.at.mark}" mark`);
    }
    if (!takeMarks().has("stepsPanel")) problems.push(`the reel: the app writes no "stepsPanel" mark`);
  } catch (error) {
    if (!(error instanceof StudioError)) throw error;
    problems.push(`the reel: ${error.message}`);
  }
  return problems.map((problem) => (problem.startsWith("the reel") ? problem : `the reel's copy, ${problem}`));
}

/** Fills `{placeholders}`. */
const fill = (value: string, values: Readonly<Record<string, string>>) => value.replace(/\{(\w+)\}/g, (_, key: string) => values[key] ?? `{${key}}`);

// MARK: Takes

/** A recorded take on disk: its marks file and its video, or null when it isn't there. */
type Recorded = { readonly take: RecordedTake; readonly file: string; readonly frames: number };

function readTake(takes: string, locale: string, take: Take): Recorded | null {
  const folder = takeFolder(takes, locale, REEL_DECK, take);
  const file = path.join(folder, `${take.name}.mp4`);
  const marksFile = path.join(folder, `${take.name}.json`);
  if (!existsSync(file) || !existsSync(marksFile)) return null;
  let recorded: RecordedTake;
  try {
    recorded = JSON.parse(readFileSync(marksFile, "utf8")) as RecordedTake;
  } catch (error) {
    throw new StudioError(`${shown(marksFile)} isn't valid JSON (${(error as Error).message})`);
  }
  if (recorded.fps !== REEL_FPS) throw new StudioError(`the ${take.name} take runs at ${recorded.fps} fps; the reel plays it at ${REEL_FPS}`);
  return { take: recorded, file, frames: Math.round(recorded.duration * recorded.fps) };
}

/** A mark of a take, which must be there exactly once. */
function momentOf(recording: Recorded, mark: string, where: string) {
  const matches = recording.take.marks.filter((moment) => moment.mark === mark);
  if (matches.length !== 1) {
    throw new StudioError(`${where}: the ${recording.take.take} take has ${matches.length} "${mark}" marks, where one is named`);
  }
  return matches[0] as (typeof matches)[number];
}

export type RecordSettings = {
  readonly captures: string;
  readonly app: string;
  readonly attempts: number;
  /** Record the combination's takes again even where they're on disk. */
  readonly rerecord: boolean;
};

/** The shared takes this run has already recorded again, so `--rerecord` records each once a run. */
const rerecordedShared = new Set<string>();

/** The combination's two takes, recorded where they're missing (or asked for again), then read. */
async function takesFor(locale: string, combination: ReelCombination, takesRoot: string, settings: RecordSettings | null) {
  const tank = reelTankTake(combination);
  const water = reelWaterTake(combination.background);
  const again = (take: Take) => settings?.rerecord === true && !(take.shared === true && rerecordedShared.has(take.name));
  // A take on disk too short for what the reel now asks of it (the water, when the reel grows) is
  // as good as missing.
  const usable = (take: Take) => {
    const recording = readTake(takesRoot, locale, take);
    return recording !== null && recording.take.duration + 0.05 >= take.until.after;
  };
  const missing = [tank, water].filter((take) => again(take) || !usable(take));
  if (missing.length > 0) {
    if (settings === null) {
      throw new StudioError(
        `no ${missing.map((take) => take.name).join(" or ")} take for ${locale}; \`npm run reel\` with the same flags records ${missing.length === 1 ? "it" : "them"}`,
      );
    }
    const deck = loadDecks().find((candidate) => candidate.name === REEL_DECK);
    if (deck === undefined) throw new StudioError(`devices.json has no ${REEL_DECK} deck.`);
    console.log(`Recording ${missing.map((take) => take.name).join(" and ")} for ${locale}`);
    await record({
      locales: [locale],
      decks: [deck],
      takeQueries: null,
      takeList: missing,
      app: settings.app,
      out: takesRoot,
      captures: settings.captures,
      attempts: settings.attempts,
    });
    for (const take of missing) if (take.shared === true) rerecordedShared.add(take.name);
  }
  const read = (take: Take) => {
    const recording = readTake(takesRoot, locale, take);
    if (recording === null) throw new StudioError(`no ${take.name} take for ${locale} at ${shown(takeFolder(takesRoot, locale, REEL_DECK, take))}`);
    return recording;
  };
  return { tank: read(tank), water: read(water) };
}

// MARK: Resolving

/** A file the reel plays: linked whole, or cut from a take. */
type ReelFile = {
  readonly public: string;
  readonly source: string;
  readonly cut?: { readonly from: number; readonly frames: number; readonly kind: "clip" | "portraitWater" };
};

export type ResolvedReel = {
  readonly video: ReelVideo;
  readonly files: readonly ReelFile[];
  readonly notes: readonly string[];
};

/** Where the take drew its steps panel, in its pixels: every frame it reported, together. */
function panelRect(recording: Recorded): { rect: PixelRect; pointScale: number } {
  const frames = recording.take.marks.filter((moment) => moment.mark === "stepsPanel");
  if (frames.length === 0) {
    throw new StudioError(`the ${recording.take.take} take carries no "stepsPanel" mark: record it again with a build that writes one (--rerecord)`);
  }
  let left = Number.POSITIVE_INFINITY;
  let top = Number.POSITIVE_INFINITY;
  let right = Number.NEGATIVE_INFINITY;
  let bottom = Number.NEGATIVE_INFINITY;
  let pointScale = 0;
  for (const moment of frames) {
    const numbers = (moment.detail ?? "").split(",").map(Number);
    if (numbers.length !== 6 || numbers.some((value) => !Number.isFinite(value)) || (numbers[4] as number) <= 0) {
      throw new StudioError(`the ${recording.take.take} take's "stepsPanel" mark carries no frame (${moment.detail ?? "none"})`);
    }
    const [x, y, width, height, screenWidth] = numbers as [number, number, number, number, number, number];
    pointScale = recording.take.size[0] / screenWidth;
    left = Math.min(left, x);
    top = Math.min(top, y);
    right = Math.max(right, x + width);
    bottom = Math.max(bottom, y + height);
  }
  const rect = {
    x: Math.floor(left * pointScale),
    y: Math.floor(top * pointScale),
    width: Math.ceil(right * pointScale) - Math.floor(left * pointScale),
    height: Math.ceil(bottom * pointScale) - Math.floor(top * pointScale),
  };
  return { rect, pointScale };
}

export async function resolveReel(options: {
  readonly locale: string;
  readonly combination: ReelCombination;
  /** Null to read the takes on disk and record nothing (Remotion Studio). */
  readonly record: RecordSettings | null;
  readonly takes: string;
  /** Draw a labelled placeholder where Apple's badge goes, when there's none for the language. */
  readonly badgePlaceholder: boolean;
}): Promise<ResolvedReel> {
  const { locale, combination, badgePlaceholder } = options;
  const notes: string[] = [];
  const loaded = loadReelCopy(locale);
  if (loaded.copy === null) throw new StudioError(loaded.problems.join("\n"));
  const copy = loaded.copy;
  const plan = planFor(REEL_WALKER.weekAverage);
  const lastStep = REEL_PLAN_STEPS[REEL_PLAN_STEPS.length - 1];
  if (lastStep?.week !== plan.goals.length) {
    throw new StudioError(`the plan reaches its target in week ${plan.goals.length}; REEL_PLAN_STEPS has to end on that week`);
  }
  REEL_PLAN_STEPS.forEach((step, index) => {
    if (step.week < 1 || (index > 0 && step.week <= (REEL_PLAN_STEPS[index - 1] as typeof step).week)) {
      throw new StudioError("REEL_PLAN_STEPS names weeks of the plan, rising");
    }
  });

  // Numbers as the language writes them.
  let format: Intl.NumberFormat;
  try {
    format = new Intl.NumberFormat(locale);
  } catch {
    throw new StudioError(`--lang: ${locale} isn't a locale Intl can format numbers for.`);
  }
  const number = (value: number) => format.format(value);
  const values = {
    start: number(REEL_WALKER.weekAverage),
    target: number(plan.target),
    weeks: number(plan.weeks),
    rise: number(plan.rise),
    week: number(plan.goals.length),
    name: combination.name,
  };
  const problems: string[] = [];
  const problem = (message: string) => problems.push(`${path.relative(STUDIO, reelCopyFile(locale))}: ${message}`);
  const linesOf = (key: ReelCopyKey, highlights: "one" | "at most one"): TextLine[] => {
    const parsed = displayText(fill(copy.get(key) as string, values), key, locale, problem, { highlights });
    return parsed === null ? [] : withHangingMarks(parsed, locale);
  };
  const plain = (key: ReelCopyKey, extra: Readonly<Record<string, string>> = {}) => {
    const value = fill(copy.get(key) as string, { ...values, ...extra });
    if (value.includes("\n") || value.includes("**")) problem(`"${key}" is one plain line, with no break and no highlight`);
    return value;
  };
  const words: ReelProps["words"] = {
    hook: linesOf("hook", "at most one"),
    answer: linesOf("answer", "at most one"),
    stepsADay: plain("stepsADay"),
    example: plain("example"),
    endHeadline: linesOf("endHeadline", "one"),
    endLine: plain("endLine"),
    tagline: plain("tagline"),
    pill: plain("pill"),
  };

  // The takes, and the phone's shot: from the cheer's offset, the length of the beat.
  const { tank, water } = await takesFor(locale, combination, options.takes, options.record);
  const files: ReelFile[] = [];
  const takeSize = tank.take.size as PixelSize;
  const shotFrom = frameOf(REEL_BEATS.tankIn);
  const shotFrames = frameOf(REEL_BEATS.endIn) - shotFrom;
  const anchor = momentOf(tank, REEL_SHOT.from.mark, "the phone's shot");
  const trimBefore = frameOf(anchor.time + (REEL_SHOT.from.offset ?? 0));
  if (trimBefore < 0 || trimBefore + shotFrames > tank.frames) {
    throw new StudioError(`the phone's shot plays frames ${trimBefore} to ${trimBefore + shotFrames - 1} of the ${tank.take.take} take, which has ${tank.frames}`);
  }
  const reelFrameOf = (takeSeconds: number) => shotFrom + frameOf(takeSeconds) - trimBefore;
  const stageUp = momentOf(tank, "stageUp", "the stage-up");
  const stageUpAt = reelFrameOf(stageUp.time) / REEL_FPS;
  if (stageUpAt < REEL_STAGE_UP_WINDOW[0] || stageUpAt > REEL_STAGE_UP_WINDOW[1]) {
    throw new StudioError(
      `the ${tank.take.take} take's stage-up lands at ${stageUpAt.toFixed(2)} s of the reel, outside ${REEL_STAGE_UP_WINDOW.join(" to ")} s`,
    );
  }
  const shotClip = `reel/${locale}/${tank.take.take}.mp4`;
  files.push({ public: shotClip, source: tank.file, cut: { from: trimBefore, frames: shotFrames, kind: "clip" } });
  const shot: StagedClip = { name: "tank", video: shotClip, videoSize: takeSize, from: shotFrom, durationInFrames: shotFrames, trimBefore: 0, fadeInFrames: 0 };

  // The phone and the close-up. The close-up is the panel at `panelZoom` of the phone's own
  // drawing of it, its bottom edge where the layout puts it, centred across on the panel. It has
  // to cover the panel, not be centred on it: the phone stands as high as its headlines leave
  // room for, as long as its panel stays inside the close-up.
  const phoneWidth = REEL_LAYOUT.phoneWidth;
  const placement = capturePlacement("iphone", phoneWidth, takeSize);
  const { rect: crop, pointScale } = panelRect(tank);
  const zoomScale = placement.scale * REEL_LAYOUT.panelZoom;
  if (zoomScale > 1) throw new StudioError(`the close-up would draw the panel at ${zoomScale.toFixed(2)} of its own pixels; at most 1`);
  const closeBottom = HEIGHT - REEL_LAYOUT.panelBottomOverWidth * WIDTH;
  const closeHeight = crop.height * zoomScale;
  const closeWidth = crop.width * zoomScale;
  const closeTop = closeBottom - closeHeight;
  const panelHeight = crop.height * placement.scale;
  const phoneLeft = (WIDTH - phoneWidth) / 2;
  // The phone's top that puts its panel at a given top on the canvas.
  const phoneTopFor = (panelTop: number) => panelTop - placement.top - crop.y * placement.scale;
  const highest = phoneTopFor(closeTop);
  const lowest = phoneTopFor(closeBottom - panelHeight);
  const phoneTop = Math.min(lowest, Math.max(highest, REEL_LAYOUT.tankHeadlineBottom + REEL_LAYOUT.phoneGap));
  if (phoneTop < REEL_LAYOUT.tankHeadlineBottom) {
    throw new StudioError(`the phone would stand at ${Math.round(phoneTop)} px, over the headline's band, which ends at ${REEL_LAYOUT.tankHeadlineBottom}`);
  }
  const panelCenterX = phoneLeft + placement.left + (crop.x + crop.width / 2) * placement.scale;
  const panelCenterY = phoneTop + placement.top + (crop.y + crop.height / 2) * placement.scale;
  const closeLeft = panelCenterX - closeWidth / 2;
  if (closeWidth <= phoneWidth) notes.push(`the close-up is ${Math.round(closeWidth)} px wide, no wider than the ${phoneWidth} px phone`);
  if (closeLeft < 0 || closeLeft + closeWidth > WIDTH) throw new StudioError(`the close-up is ${Math.round(closeWidth)} px wide, wider than the frame allows`);
  if (closeBottom > REEL_LAYOUT.bottomZoneTop) notes.push(`the close-up's bottom, ${Math.round(closeBottom)} px, dips into Instagram's caption zone`);

  // The captions: the plan's at its beat, the phone's headlines at the take's marks. Each
  // shows until the next in its group, the last until its group's beat ends.
  const resolveGroup = (group: readonly ReelCaption[], end: number, highlights: "one" | "at most one"): ReelText[] => {
    const starts = group.map((caption) => (typeof caption.at === "number" ? frameOf(caption.at) : reelFrameOf(momentOf(tank, caption.at.mark, caption.copy).time + (caption.at.offset ?? 0))));
    return group.map((caption, index) => {
      const from = starts[index] as number;
      const to = starts[index + 1] ?? end;
      if (!(to > from)) throw new StudioError(`the reel's "${caption.copy}" shows from frame ${from} to ${to}: it has to come in before the next`);
      return { id: caption.copy, lines: linesOf(caption.copy, highlights), from, to };
    });
  };
  const captions = resolveGroup(REEL_PLAN_CAPTIONS, frameOf(REEL_BEATS.tankIn), "at most one");
  const headlines = resolveGroup(REEL_TANK_HEADLINES, frameOf(REEL_BEATS.endIn), "at most one");
  if ((headlines[1]?.from ?? 0) < (headlines[0]?.from ?? 0) + frameOf(0.5)) {
    throw new StudioError("the phone's second headline comes in under half a second after its first: the stage-up lands too early in the take");
  }
  if (problems.length > 0) throw new StudioError(problems.join("\n"));

  // The water: the reel's length of it from its start, and its last second crossfaded into the second
  // before its first frame, so the last frame runs into the first.
  const waterStart = frameOf(momentOf(water, "water", "the water").time + REEL_WATER.startAfterMark);
  const fade = frameOf(REEL_WATER.loopFade);
  if (waterStart - fade < 0 || waterStart + REEL_FRAMES > water.frames) {
    throw new StudioError(`the water plays frames ${waterStart - fade} to ${waterStart + REEL_FRAMES - 1} of the ${water.take.take} take, which has ${water.frames}`);
  }
  const waterMain = `reel/shared/${water.take.take}-main.mp4`;
  const waterTail = `reel/shared/${water.take.take}-tail.mp4`;
  files.push({ public: waterMain, source: water.file, cut: { from: waterStart, frames: REEL_FRAMES, kind: "portraitWater" } });
  files.push({ public: waterTail, source: water.file, cut: { from: waterStart - fade, frames: fade, kind: "portraitWater" } });
  const waterClips = {
    main: { name: "water", video: waterMain, videoSize: [WIDTH, HEIGHT] as PixelSize, from: 0, durationInFrames: REEL_FRAMES, trimBefore: 0, fadeInFrames: 0 },
    tail: { name: "waterLoop", video: waterTail, videoSize: [WIDTH, HEIGHT] as PixelSize, from: REEL_FRAMES - fade, durationInFrames: fade, trimBefore: 0, fadeInFrames: fade },
  };

  // The end card's creature: the app's own sprite at the stage the take grew it into.
  if (stageUp.detail === undefined) throw new StudioError(`the ${tank.take.take} take's stage-up names no stage`);
  const sprite = creatureSprite(combination.creature, stageUp.detail);
  const spriteImage = `art/${path.basename(sprite.file)}`;
  files.push({ public: spriteImage, source: sprite.file });
  if (REEL_LAYOUT.endCreatureWidth > sprite.size[0]) {
    throw new StudioError(`the ${combination.creature}-${stageUp.detail} sprite is ${sprite.size[0]} px wide, drawn at ${REEL_LAYOUT.endCreatureWidth}: larger than its own pixels`);
  }

  // Apple's badge, unmodified, for the language.
  const badgeFile = ["svg", "png"].map((extension) => path.join(BADGES, `${locale}.${extension}`)).find((file) => existsSync(file));
  let badge: string | null = null;
  if (badgeFile !== undefined) {
    badge = `badge/${path.basename(badgeFile)}`;
    files.push({ public: badge, source: badgeFile });
  } else if (badgePlaceholder) {
    notes.push(`no App Store badge for ${locale} in ${shown(BADGES)}/: drawing a labelled placeholder`);
  } else {
    throw new StudioError(
      `no App Store badge for ${locale}: drop Apple's official, unmodified "Download on the App Store" badge for that ` +
        `language in as ${shown(path.join(BADGES, `${locale}.svg`))} (from https://developer.apple.com/app-store/marketing/guidelines/), ` +
        `or pass --badge-placeholder for a labelled stand-in`,
    );
  }

  const beats = Object.fromEntries(Object.entries(REEL_BEATS).map(([name, seconds]) => [name, frameOf(seconds)]));
  const video: ReelVideo = {
    id: compositionId(locale, REEL_ASSET, combination.creature, combination.bezel, "on", combination.background, slug(combination.name)),
    width: WIDTH,
    height: HEIGHT,
    fps: REEL_FPS,
    durationInFrames: REEL_FRAMES,
    props: {
      locale,
      words,
      start: values.start,
      planSteps: [
        { frame: frameOf(REEL_BEATS.planIn), week: 0, text: values.start, label: "" },
        ...REEL_PLAN_STEPS.map((step) => ({
          frame: frameOf(REEL_BEATS[step.beat]),
          week: step.week,
          text: number(plan.goals[step.week - 1] as number),
          label: plain(step === lastStep ? "goalLabel" : "weekLabel", { week: number(step.week) }),
        })),
      ],
      unknown: values.start.replace(/\p{Nd}/gu, "?"),
      weeks: plan.goals,
      target: plan.target,
      captions,
      headlines,
      beats,
      water: waterClips,
      phone: { left: phoneLeft, top: phoneTop, width: phoneWidth },
      shot,
      panel: {
        crop,
        cornerRadius: 20 * pointScale,
        left: closeLeft,
        top: closeTop,
        scale: zoomScale,
        originX: panelCenterX - closeLeft,
        originY: panelCenterY - closeTop,
      },
      creature: { sprite: spriteImage, spriteSize: sprite.size },
      badge,
    },
  };
  return { video, files, notes };
}

// MARK: Staging

function stageReels(dir: string, reels: readonly ResolvedReel[]) {
  rmSync(dir, { recursive: true, force: true });
  const publicDir = path.join(dir, "public");
  mkdirSync(publicDir, { recursive: true });
  for (const { files } of reels) {
    for (const file of files) {
      const target = path.join(publicDir, file.public);
      if (existsSync(target)) continue;
      mkdirSync(path.dirname(target), { recursive: true });
      if (file.cut?.kind === "portraitWater") {
        cutPortraitWater({ take: file.source, out: target, from: file.cut.from, frames: file.cut.frames, size: REEL_SIZE });
        continue;
      }
      if (file.cut) {
        cutClip({ take: file.source, out: target, from: file.cut.from, frames: file.cut.frames });
        continue;
      }
      // Remotion's file server refuses symlinks, so each file is hard-linked; a copy only where
      // a link can't be made (another volume).
      try {
        linkSync(file.source, target);
      } catch {
        copyFileSync(file.source, target);
      }
    }
  }
  const data: StageData = { screenshots: [], previews: [], web: [], search: [], header: [], reels: reels.map(({ video }) => video) };
  writeFileSync(path.join(dir, "stage.json"), `${JSON.stringify(data, null, 2)}\n`);
}

// MARK: The command

export type ReelOptions = {
  readonly locales: readonly string[];
  readonly flags: ReelFlags;
  /** The takes' root: fastlane/takes. */
  readonly takes: string;
  readonly record: RecordSettings;
  readonly out: string;
  readonly badgePlaceholder: boolean;
  readonly jobs: number;
  /** Stage for Remotion Studio and open it, rather than rendering. */
  readonly studio: boolean;
  readonly studioArgs: readonly string[];
};

export async function reel(options: ReelOptions) {
  const combination = resolveCombination(options.flags);
  // Fail on a locale with no copy, or none the recorder can launch in, before recording anything.
  const vocabulary = launchVocabulary();
  for (const locale of options.locales) {
    const loaded = loadReelCopy(locale);
    if (loaded.copy === null) throw new StudioError(loaded.problems.join("\n"));
    videoLocaleFor(locale, vocabulary);
  }
  console.log(
    `The plan reel: ${combination.creature} "${combination.name}" in ${combination.bezel}, on ${combination.background}, ` +
      `in ${options.locales.join(", ")}`,
  );

  const resolved: ResolvedReel[] = [];
  for (const locale of options.locales) {
    const reelFor = await resolveReel({
      locale,
      combination,
      record: options.studio ? null : options.record,
      takes: options.takes,
      badgePlaceholder: options.badgePlaceholder || options.studio,
    });
    for (const note of reelFor.notes) console.log(`  ! ${locale}: ${note}`);
    resolved.push(reelFor);
  }

  if (options.studio) {
    stageReels(path.join(STAGE, "studio"), resolved);
    console.log(`Staged ${resolved.length} reel(s) for Remotion Studio, under Reels.`);
    const studio = spawn(path.join(STUDIO, "node_modules", ".bin", "remotion"), ["studio", ...options.studioArgs], { cwd: STUDIO, stdio: "inherit" });
    await new Promise<void>((resolve, reject) => {
      studio.on("exit", (code) => (code === 0 || code === null ? resolve() : reject(new StudioError(`Remotion Studio exited ${code}`))));
      studio.on("error", reject);
    });
    return;
  }

  const dir = path.join(STAGE, "reel");
  stageReels(dir, resolved);
  console.log("Bundling the studio...");
  const serveUrl = await bundle({
    entryPoint: ENTRY,
    outDir: path.join(dir, "bundle"),
    publicDir: path.join(dir, "public"),
    symlinkPublicDir: true,
    webpackOverride: stageAlias(dir),
  });
  await ensureBrowser();
  const browser = await openBrowser("chrome", { logLevel: "warn" });
  const written: string[] = [];
  const failures: string[] = [];
  try {
    const compositions = await getCompositions(serveUrl, { puppeteerInstance: browser, inputProps: {} });
    for (const { video } of resolved) {
      const locale = video.props.locale;
      const output = path.join(options.out, locale, reelFileName(combination));
      const pending = path.join(options.out, locale, `.${reelFileName(combination)}`);
      const label = shown(output);
      const started = Date.now();
      try {
        const composition = compositions.find((candidate) => candidate.id === video.id);
        if (!composition) throw new StudioError(`the bundle has no composition "${video.id}"`);
        mkdirSync(path.dirname(output), { recursive: true });
        let reported = -1;
        await renderMedia({
          composition,
          serveUrl,
          outputLocation: pending,
          puppeteerInstance: browser,
          concurrency: options.jobs,
          overwrite: true,
          logLevel: "warn",
          ...REEL_ENCODE,
          // No sound until a track is delivered.
          muted: true,
          enforceAudioTrack: false,
          onProgress: ({ progress }) => {
            const tenth = Math.floor(progress * 10);
            if (tenth > reported) {
              reported = tenth;
              process.stdout.write(tenth === 0 ? `  ${locale}: ` : tenth < 10 ? `${tenth * 10}% ` : "100%\n");
            }
          },
        });
        const { problems, facts } = reelProblems(pending);
        if (problems.length > 0) throw new StudioError(problems.join("; "));
        renameSync(pending, output);
        written.push(output);
        console.log(`    ${facts.seconds.toFixed(3)} s, ${facts.videoMbps.toFixed(1)} Mbps, ${facts.megabytes.toFixed(1)} MB, in ${Math.round((Date.now() - started) / 1000)} s`);
      } catch (error) {
        rmSync(pending, { force: true });
        rmSync(output, { force: true });
        failures.push(`${label}: ${(error as Error).message.split("\n")[0]}`);
      }
    }
  } finally {
    await browser.close({ silent: false });
  }
  if (failures.length > 0) throw new StudioError([`${failures.length} failed:`, ...failures.map((failure) => `  x ${failure}`)].join("\n"));
  console.log(`\nOK - ${written.map(shown).join(", ")}`);
}

/**
 * The reel's encode: H.264 High in 4:2:0 at a constant 30 fps, tagged in the takes' sRGB as the
 * previews and the search asset are, its quality set by a constant rate factor, as the search
 * asset's is, since Instagram re-encodes whatever it is given.
 */
const REEL_ENCODE = {
  codec: "h264",
  imageFormat: "png",
  pixelFormat: "yuv420p",
  colorSpace: "bt709",
  x264Preset: "slow",
  crf: 16,
  ffmpegOverride: searchEncode,
} as const;

/**
 * Everything about a rendered reel that isn't what it has to be: 1080 x 1920, H.264 High in
 * 4:2:0, tagged in the takes' sRGB, a constant 30 fps, exactly `REEL_FRAMES` frames and `REEL_SECONDS` seconds, and no
 * sound until a track is delivered.
 */
export function reelProblems(file: string): { problems: string[]; facts: { seconds: number; megabytes: number; videoMbps: number } } {
  const probed = JSON.parse(ffprobe(["-show_streams", "-show_format", "-count_frames", "-of", "json", file])) as {
    streams: {
      codec_type?: string;
      codec_name?: string;
      profile?: string;
      pix_fmt?: string;
      width?: number;
      height?: number;
      r_frame_rate?: string;
      avg_frame_rate?: string;
      nb_read_frames?: string;
      bit_rate?: string;
      color_space?: string;
      color_primaries?: string;
      color_transfer?: string;
    }[];
    format: { duration?: string };
  };
  const problems: string[] = [];
  const videos = probed.streams.filter((stream) => stream.codec_type === "video");
  const audios = probed.streams.filter((stream) => stream.codec_type === "audio");
  const seconds = Number.parseFloat(probed.format.duration ?? "0");
  const [video] = videos;
  if (Math.abs(seconds - REEL_SECONDS) > 0.5 / REEL_FPS) problems.push(`it runs ${seconds.toFixed(3)} s, not ${REEL_SECONDS}`);
  if (audios.length > 0) problems.push(`it has ${audios.length} audio track(s), where no sound is delivered and it should carry none`);
  if (videos.length !== 1 || !video) {
    problems.push(`it has ${videos.length} video tracks, not one`);
  } else {
    if (video.width !== WIDTH || video.height !== HEIGHT) problems.push(`it is ${video.width}x${video.height}, not ${WIDTH}x${HEIGHT}`);
    if (video.codec_name !== "h264" || video.profile !== "High") problems.push(`its video is ${video.codec_name} ${video.profile}, not H.264 High`);
    if (video.pix_fmt !== "yuv420p") problems.push(`its pixels are ${video.pix_fmt}, not yuv420p`);
    const colour = [video.color_space, video.color_primaries, video.color_transfer].join(", ");
    if (colour !== "bt709, bt709, iec61966-2-1") problems.push(`it is tagged ${colour}, not bt709, bt709, iec61966-2-1`);
    if (video.r_frame_rate !== `${REEL_FPS}/1` || video.avg_frame_rate !== `${REEL_FPS}/1`) {
      problems.push(`it runs at ${video.avg_frame_rate} fps (${video.r_frame_rate}), not a constant ${REEL_FPS}`);
    }
    const frames = Number.parseInt(video.nb_read_frames ?? "0", 10);
    if (frames !== REEL_FRAMES) problems.push(`it has ${frames} frames, not ${REEL_FRAMES}`);
  }
  return {
    problems,
    facts: { seconds, megabytes: statSync(file).size / 1e6, videoMbps: Number.parseInt(video?.bit_rate ?? "0", 10) / 1e6 },
  };
}
