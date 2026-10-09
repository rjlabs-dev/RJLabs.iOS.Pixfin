// The App Store search asset: src/search.ts resolved against one locale's takes, frame by frame,
// and a rendered asset checked against what App Store Connect takes for it.
//
// Every moment is a mark a take carries: where each tank's creature arrives in the app and where
// it leaves it carry the frame the app drew it in (`TakeCreatureFrame`), so the studio's own copy
// of the sprite lands on, and takes off from, the take's exact pixels. A take that is missing,
// short of a mark or too short for its shot is an error naming it: the asset is never cut from a
// guess.

import { existsSync, readFileSync, statSync } from "node:fs";
import path from "node:path";
import { capturePlacement, frameHeight, IPHONE } from "../src/devices/geometry.ts";
import {
  type SearchExit,
  type SearchSpot,
  SEARCH_ASSET,
  SEARCH_CAPTION,
  SEARCH_CARD,
  SEARCH_ENTRIES,
  SEARCH_EXITS,
  SEARCH_FPS,
  SEARCH_LAYOUT,
  SEARCH_MARK_SOUNDS,
  SEARCH_SECONDS,
  SEARCH_SHOTS,
  SEARCH_SIZE,
  SEARCH_WATER,
} from "../src/search.ts";
import { type RecordedTake, TAKES } from "../src/takes.ts";
import type { MarkTime } from "../src/timeline.ts";
import type { PixelRect, PixelSize, SearchLayer, SearchPose, SearchVideo, StagedClip, TextLine } from "../src/types.ts";
import { takeMarks } from "./app.ts";
import { creatureSprite } from "./art.ts";
import { decibels, levels, type TrackFacts } from "./audio.ts";
import type { LocaleCopy } from "./copy.ts";
import { ffprobe } from "./footage.ts";
import { APP_AUDIO, takeFolder } from "./paths.ts";
import type { PreviewFile } from "./preview.ts";
import { pixelRect, readRegions } from "./regions.ts";
import { StudioError } from "./repo.ts";

/** The deck whose takes play in the asset's phone, and the one its open water is filmed on. */
export const SEARCH_PHONE_DECK = "iPhone";
export const SEARCH_WATER_DECK = "iPad";

/** The asset's length in frames. */
export const SEARCH_FRAMES = Math.round(SEARCH_SECONDS * SEARCH_FPS);

export const searchCompositionId = (locale: string) => `${locale}-${SEARCH_ASSET}`.replace(/[^A-Za-z0-9-]/g, "-");

const [WIDTH, HEIGHT] = SEARCH_SIZE;
const frameOf = (seconds: number) => Math.round(seconds * SEARCH_FPS);
const isWholeFrame = (seconds: number) => Math.abs(seconds * SEARCH_FPS - Math.round(seconds * SEARCH_FPS)) < 1e-6;

/** What's wrong with the design itself, read against the takes and the marks the app writes. */
export function searchTimelineProblems(marks: ReadonlySet<string> = takeMarks()): string[] {
  const problems: string[] = [];
  if (!(SEARCH_SECONDS >= 5 && SEARCH_SECONDS <= 30)) problems.push(`it runs ${SEARCH_SECONDS} s; App Store Connect takes 5 to 30`);
  if (!isWholeFrame(SEARCH_SECONDS)) problems.push(`its ${SEARCH_SECONDS} s is no whole number of frames`);
  if (SEARCH_FPS !== 30 && SEARCH_FPS !== 60) problems.push(`it runs at ${SEARCH_FPS} fps; App Store Connect takes 30 or 60`);
  if (SEARCH_SIZE[0] * 2 !== SEARCH_SIZE[1] * 3) problems.push(`${SEARCH_SIZE.join(" x ")} isn't 3:2`);
  if (SEARCH_SIZE[0] < 1920 || SEARCH_SIZE[0] > 3840) problems.push(`${SEARCH_SIZE.join(" x ")} is outside 1920 x 1280 to 3840 x 2560`);
  const markProblem = (where: string, time: MarkTime) => {
    if (!marks.has(time.mark)) problems.push(`${where}: the app writes no "${time.mark}" mark`);
  };
  const takeProblem = (where: string, name: string) => {
    if (!TAKES.some((take) => take.name === name)) problems.push(`${where}: there's no take "${name}"`);
  };
  SEARCH_SHOTS.forEach((shot, index) => {
    const where = `shot ${shot.name}`;
    takeProblem(where, shot.take);
    markProblem(where, shot.from);
    if (index === 0 && (shot.at !== 0 || shot.dissolve !== 0)) problems.push(`${where}: the first shot opens the asset, at 0, whole`);
    const before = SEARCH_SHOTS[index - 1];
    if (before && !(shot.at > before.at)) problems.push(`${where}: starts no later than ${before.name}`);
    if (!isWholeFrame(shot.at) || !isWholeFrame(shot.dissolve)) problems.push(`${where}: starts or dissolves between frames`);
  });
  for (const water of SEARCH_WATER) {
    const where = `water ${water.name}`;
    takeProblem(where, water.take);
    if (!(water.to > water.at) || water.at < 0 || water.to > SEARCH_SECONDS) problems.push(`${where}: runs outside the asset`);
    if (![water.at, water.to, water.fade].every(isWholeFrame)) problems.push(`${where}: starts, ends or fades between frames`);
    if (water.continues !== undefined) {
      const run = SEARCH_WATER.find((other) => other.name === water.continues);
      if (!run || run.take !== water.take) problems.push(`${where}: continues no stretch of its own take`);
    }
  }
  const shots = new Set(SEARCH_SHOTS.map((shot) => shot.name));
  for (const motion of [...SEARCH_ENTRIES, ...SEARCH_EXITS]) {
    if (!shots.has(motion.shot)) problems.push(`the ${motion.species} swimming in ${motion.shot}: no such shot`);
  }
  for (const mark of ["creatureShown", "creatureHidden", "stageUp", "complete"]) markProblem(`the search asset`, { mark });
  if (!SEARCH_SHOTS.some((shot) => shot.name === SEARCH_CARD.shot)) problems.push(`the card: no shot ${SEARCH_CARD.shot}`);
  markProblem("the card", SEARCH_CARD.from);
  for (const [mark, sound] of Object.entries(SEARCH_MARK_SOUNDS)) {
    if (!existsSync(path.join(APP_AUDIO, `${sound}.m4a`))) problems.push(`the "${mark}" moment's sound: the app has no ${sound}.m4a`);
  }
  return problems;
}

/** A recorded take: its marks file and its video. */
type Recorded = { readonly take: RecordedTake; readonly file: string; readonly frames: number };

function readTake(takes: string, locale: string, deck: string, name: string): Recorded {
  // A take the same in every locale (`Take.shared`) is read from the one recording every locale shares.
  const folder = takeFolder(takes, locale, deck, TAKES.find((take) => take.name === name) ?? {});
  const file = path.join(folder, `${name}.mp4`);
  const marksFile = path.join(folder, `${name}.json`);
  if (!existsSync(file) || !existsSync(marksFile)) {
    throw new StudioError(`no ${name} take at ${file} - \`npm run record -- --lang ${locale} --take ${name}\` records it`);
  }
  let take: RecordedTake;
  try {
    take = JSON.parse(readFileSync(marksFile, "utf8")) as RecordedTake;
  } catch (error) {
    throw new StudioError(`${marksFile} isn't valid JSON (${(error as Error).message})`);
  }
  if (take.fps !== SEARCH_FPS) throw new StudioError(`the ${name} take runs at ${take.fps} fps; the search asset plays it at ${SEARCH_FPS}`);
  return { take, file, frames: Math.round(take.duration * take.fps) };
}

/** A mark of a take, which must be there exactly once. */
function momentOf(recording: Recorded, mark: string, where: string) {
  const matches = recording.take.marks.filter((moment) => moment.mark === mark);
  if (matches.length !== 1) {
    throw new StudioError(`${where}: the ${recording.take.take} take has ${matches.length} "${mark}" marks, where one is named`);
  }
  return matches[0] as (typeof matches)[number];
}

/** Where a take's creature was drawn, from a creature mark's detail, in the take's pixels. */
type HandOff = { readonly x: number; readonly y: number; readonly width: number; readonly height: number; readonly rotation: number };

function handOff(recording: Recorded, mark: string, where: string): HandOff {
  const detail = momentOf(recording, mark, where).detail;
  const numbers = (detail ?? "").split(",").map(Number);
  if (numbers.length !== 7 || numbers.some((value) => !Number.isFinite(value))) {
    throw new StudioError(`${where}: the ${recording.take.take} take's "${mark}" mark carries no creature frame (${detail ?? "none"})`);
  }
  const [x, y, width, height, rotation, screenWidth] = numbers as [number, number, number, number, number, number, number];
  const scale = recording.take.size[0] / screenWidth;
  return { x: x * scale, y: y * scale, width: width * scale, height: height * scale, rotation };
}

/** Easings, from 0 to 1. */
const easeInOut = (t: number) => (t < 0.5 ? 4 * t * t * t : 1 - (-2 * t + 2) ** 3 / 2);
const easeOut = (t: number) => 1 - (1 - t) ** 3;
const easeIn = (t: number) => t * t * t;
const clamp01 = (t: number) => Math.min(1, Math.max(0, t));
const mix = (a: number, b: number, t: number) => a + (b - a) * t;

/** The app's flourish, beat by beat in seconds (`StageTransition.Beat`): the new stage's fade-in and its pop. */
const FLOURISH = { fadeIn: 0.5, popOut: 0.22, popBack: 0.34, trough: 0.15 } as const;

export type SearchMoment = { readonly frame: number; readonly what: string; readonly sound?: string };

export type ResolvedSearch = {
  readonly video: SearchVideo;
  readonly files: readonly PreviewFile[];
  readonly moments: readonly SearchMoment[];
};

/**
 * One locale's search asset: the design resolved against its takes, the caption from its copy,
 * and the card cut by its 04_GrowUp regions. Throws a StudioError naming what can't be resolved.
 */
export function resolveSearch(options: {
  readonly locale: string;
  readonly takes: string;
  readonly captures: string;
  readonly copy: LocaleCopy;
  readonly audio: string | null;
}): ResolvedSearch {
  const { locale, takes, captures, copy, audio } = options;
  const files: PreviewFile[] = [];
  const moments: SearchMoment[] = [];
  const recordings = new Map<string, Recorded>();
  const phoneTake = (name: string) => {
    const key = `phone:${name}`;
    if (!recordings.has(key)) recordings.set(key, readTake(takes, locale, SEARCH_PHONE_DECK, name));
    return recordings.get(key) as Recorded;
  };
  const waterTake = (name: string) => {
    const key = `water:${name}`;
    if (!recordings.has(key)) recordings.set(key, readTake(takes, locale, SEARCH_WATER_DECK, name));
    return recordings.get(key) as Recorded;
  };

  // The phone, and how a pixel of its takes lands on the canvas.
  const phoneHeight = HEIGHT * SEARCH_LAYOUT.phoneHeight;
  const phoneWidth = (phoneHeight * IPHONE.width) / IPHONE.height;
  const phone = { left: WIDTH * SEARCH_LAYOUT.phoneCenterX - phoneWidth / 2, top: HEIGHT * SEARCH_LAYOUT.phoneCenterY - phoneHeight / 2, width: phoneWidth };
  if (Math.abs(frameHeight("iphone", phoneWidth) - phoneHeight) > 0.5) throw new StudioError("the phone's height doesn't follow its width");
  const firstShot = phoneTake((SEARCH_SHOTS[0] as (typeof SEARCH_SHOTS)[number]).take);
  const takeSize = firstShot.take.size as PixelSize;
  const placement = capturePlacement("iphone", phoneWidth, takeSize);
  const onCanvas = (x: number, y: number) => ({ x: phone.left + placement.left + x * placement.scale, y: phone.top + placement.top + y * placement.scale });

  // The phone's shots, each until the next one's dissolve has finished.
  const shotStarts = new Map<string, { from: number; trimBefore: number; recording: Recorded; end: number }>();
  const shots: StagedClip[] = SEARCH_SHOTS.map((shot, index) => {
    const recording = phoneTake(shot.take);
    if (recording.take.size[0] !== takeSize[0] || recording.take.size[1] !== takeSize[1]) {
      throw new StudioError(`the ${shot.take} take is ${recording.take.size.join(" x ")}, where the phone's other takes are ${takeSize.join(" x ")}`);
    }
    const from = frameOf(shot.at);
    const next = SEARCH_SHOTS[index + 1];
    const end = next ? frameOf(next.at + next.dissolve) : SEARCH_FRAMES;
    const trimBefore = frameOf(momentOf(recording, shot.from.mark, `shot ${shot.name}`).time + (shot.from.offset ?? 0));
    const durationInFrames = end - from;
    if (trimBefore < 0 || trimBefore + durationInFrames > recording.frames) {
      throw new StudioError(`shot ${shot.name} plays frames ${trimBefore} to ${trimBefore + durationInFrames - 1} of the ${shot.take} take, which has ${recording.frames}`);
    }
    shotStarts.set(shot.name, { from, trimBefore, recording, end });
    const clip = `search/${locale}/phone-${shot.name}.mp4`;
    files.push({ public: clip, source: recording.file, cut: { from: trimBefore, frames: durationInFrames } });
    moments.push({ frame: from, what: index === 0 ? `the loop starts: ${shot.take}` : `${shot.take} dissolves in over ${shot.dissolve} s` });
    return { name: shot.name, video: clip, videoSize: takeSize, from, durationInFrames, trimBefore: 0, fadeInFrames: frameOf(shot.dissolve) };
  });

  /** A take's moment as the asset's frame, inside the shot that plays it. */
  const frameIn = (shotName: string, seconds: number) => {
    const shot = shotStarts.get(shotName) as { from: number; trimBefore: number };
    return shot.from + frameOf(seconds) - shot.trimBefore;
  };

  // The marks each shot shows, for the cue sheet.
  for (const shot of SEARCH_SHOTS) {
    const { recording, from, end } = shotStarts.get(shot.name) as { recording: Recorded; from: number; end: number };
    for (const moment of recording.take.marks) {
      const frame = frameIn(shot.name, moment.time);
      if (frame < from || frame >= end || moment.mark === "launch" || moment.mark === "clap") continue;
      const what = {
        stageUp: `${shot.name}: stage-up into ${moment.detail ?? "the next stage"}`,
        complete: `${shot.name}: "Tank complete!"`,
        creatureShown: `${shot.name}: the creature lands in the phone, handed to the app`,
        creatureHidden: `${shot.name}: the creature breaks out of the phone`,
      }[moment.mark];
      if (what) moments.push({ frame, what, ...(SEARCH_MARK_SOUNDS[moment.mark] ? { sound: SEARCH_MARK_SOUNDS[moment.mark] } : {}) });
    }
  }

  // The open water.
  const waterEnds = new Map<string, number>();
  const water: StagedClip[] = [];
  const ordered = [...SEARCH_WATER].sort((a, b) => Number(a.continues !== undefined) - Number(b.continues !== undefined));
  for (const stretch of ordered) {
    const recording = waterTake(stretch.take);
    const from = frameOf(stretch.at);
    const frames = frameOf(stretch.to) - from;
    // From a second after the water came up, by when its particles are whole.
    const start = stretch.continues !== undefined ? (waterEnds.get(stretch.continues) as number) : frameOf(momentOf(recording, "water", `water ${stretch.name}`).time + 1);
    if (start + frames > recording.frames) {
      throw new StudioError(`water ${stretch.name} plays frames ${start} to ${start + frames - 1} of the ${stretch.take} take, which has ${recording.frames}`);
    }
    waterEnds.set(stretch.name, start + frames);
    const clip = `search/${locale}/water-${stretch.name}.mp4`;
    files.push({ public: clip, source: recording.file, cut: { from: start, frames, kind: "water" } });
    water.push({ name: stretch.name, video: clip, videoSize: [WIDTH, HEIGHT], from, durationInFrames: frames, trimBefore: 0, fadeInFrames: frameOf(stretch.fade) });
  }
  water.sort((a, b) => SEARCH_WATER.findIndex((w) => w.name === a.name) - SEARCH_WATER.findIndex((w) => w.name === b.name));

  const layers: SearchLayer[] = [];
  const spriteLayer = (name: string, species: string, stage: string, poses: SearchPose[]): SearchLayer => {
    const sprite = creatureSprite(species, stage);
    const widest = Math.max(...poses.map((pose) => pose.width * pose.squash));
    if (widest > sprite.size[0] + 0.5) {
      throw new StudioError(`${name}: the ${species}-${stage} sprite is ${sprite.size[0]} px wide, drawn at up to ${Math.round(widest)}: larger than its own pixels`);
    }
    const image = `art/${path.basename(sprite.file)}`;
    if (!files.some((file) => file.public === image)) files.push({ public: image, source: sprite.file });
    return { name, image, imageSize: sprite.size, crop: { x: 0, y: 0, width: sprite.size[0], height: sprite.size[1] }, cornerRadius: 0, lifted: false, poses };
  };
  const spot = (where: SearchSpot) => ({ x: where.x * WIDTH, y: where.y * HEIGHT, width: where.width * WIDTH });
  const sway = (exit: { sway: SearchExit["sway"] }, frame: number, amount: number) => {
    const phase = (2 * Math.PI * frame) / (exit.sway.period * SEARCH_FPS);
    return {
      y: amount * exit.sway.bob * HEIGHT * Math.sin(phase),
      rotation: amount * exit.sway.tilt * Math.sin(phase + 0.9),
      squash: 1 + amount * exit.sway.pulse * Math.sin(phase * 2),
    };
  };

  // Creatures swimming in: from off the left edge to the frame the app shows them in.
  for (const entry of SEARCH_ENTRIES) {
    const where = `the ${entry.species} swimming into ${entry.shot}`;
    const { recording } = shotStarts.get(entry.shot) as { recording: Recorded };
    const arrives = frameIn(entry.shot, momentOf(recording, "creatureShown", where).time);
    const land = handOff(recording, "creatureShown", where);
    const at = onCanvas(land.x, land.y);
    const width = land.width * placement.scale;
    const start = arrives - frameOf(entry.seconds);
    const from = spot(entry.from);
    const poses: SearchPose[] = [];
    for (let frame = start; frame < arrives; frame++) {
      const t = clamp01((frame - start) / Math.max(1, arrives - 1 - start));
      const e = easeOut(t);
      const life = sway({ sway: { bob: 0.012, tilt: 0.04, pulse: 0, period: 1.4 } }, frame, 1 - e);
      poses.push({ frame, x: mix(from.x, at.x, e), y: mix(from.y, at.y, e) + life.y, width: mix(from.width, width, e), rotation: mix(0, land.rotation, e) + life.rotation, opacity: 1, squash: life.squash });
    }
    layers.push(spriteLayer(`${entry.species} in`, entry.species, entry.stage, poses));
    moments.push({ frame: start, what: `the ${entry.species} enters from the left edge` });
  }

  // Creatures swimming out: from where the app hid them, out large, and off the right edge.
  for (const exit of SEARCH_EXITS) {
    const where = `the ${exit.species} swimming out of ${exit.shot}`;
    const { recording } = shotStarts.get(exit.shot) as { recording: Recorded };
    const grewInto = momentOf(recording, "stageUp", where).detail;
    if (grewInto !== exit.stage) throw new StudioError(`${where}: the take grows it into ${grewInto ?? "nothing"}, not ${exit.stage}`);
    const leaves = frameIn(exit.shot, momentOf(recording, "creatureHidden", where).time);
    const left = handOff(recording, "creatureHidden", where);
    const start = onCanvas(left.x, left.y);
    const startWidth = left.width * placement.scale;
    const large = spot(exit.large);
    const off = spot(exit.offTo);
    const grown = leaves + frameOf(exit.grow);
    const setsOff = Math.max(grown, exit.holdUntil === undefined ? grown : frameOf(exit.holdUntil));
    const gone = setsOff + frameOf(exit.leave);
    const poses: SearchPose[] = [];
    for (let frame = leaves; frame <= gone; frame++) {
      const seconds = (frame - leaves) / SEARCH_FPS;
      // The app's own flourish, picked up where the app left it: the new stage fading up from the
      // trough, with its pop.
      const opacity = mix(FLOURISH.trough, 1, easeOut(clamp01(seconds / FLOURISH.fadeIn)));
      const pop =
        seconds < FLOURISH.popOut
          ? mix(1, 1.1, easeOut(seconds / FLOURISH.popOut))
          : mix(1.1, 1, easeInOut(clamp01((seconds - FLOURISH.popOut) / FLOURISH.popBack)));
      let x: number;
      let y: number;
      let width: number;
      let amount: number;
      if (frame <= grown) {
        const t = easeInOut(clamp01((frame - leaves) / Math.max(1, grown - leaves)));
        x = mix(start.x, large.x, t);
        y = mix(start.y, large.y, t) - (exit.hop ?? 0) * HEIGHT * Math.sin(Math.PI * t);
        width = mix(startWidth, large.width, t);
        amount = t;
      } else if (frame <= setsOff) {
        x = large.x;
        y = large.y;
        width = large.width;
        amount = 1;
      } else {
        const t = clamp01((frame - setsOff) / Math.max(1, gone - setsOff));
        const e = easeIn(t);
        x = mix(large.x, off.x, e);
        y = mix(large.y, off.y, e) - (exit.hop ?? 0) * HEIGHT * Math.sin(Math.PI * t);
        width = mix(large.width, off.width, e);
        amount = 1;
      }
      const life = sway(exit, frame, amount);
      const rotation = mix(left.rotation, 0, clamp01((frame - leaves) / Math.max(1, grown - leaves))) + life.rotation;
      poses.push({ frame, x, y: y + life.y, width: width * pop, rotation, opacity, squash: life.squash });
    }
    // Drawn until it has left the frame, whatever its path says after.
    while (poses.length > 0 && (poses.at(-1) as SearchPose).x - (poses.at(-1) as SearchPose).width / 2 > WIDTH) poses.pop();
    const lastSeen = (poses.at(-1) as SearchPose).frame;
    const nextShot = SEARCH_SHOTS[SEARCH_SHOTS.findIndex((shot) => shot.name === exit.shot) + 1];
    if (nextShot && lastSeen >= frameOf(nextShot.at)) {
      throw new StudioError(`${where}: it is still on screen at ${(lastSeen / SEARCH_FPS).toFixed(2)} s, after the cut to ${nextShot.name} starts at ${nextShot.at} s`);
    }
    layers.push(spriteLayer(`${exit.species} out`, exit.species, exit.stage, poses));
    moments.push({ frame: grown, what: `the ${exit.species} reaches its full size outside` });
    if (setsOff > grown) moments.push({ frame: setsOff, what: `the ${exit.species} sets off for the right edge` });
    moments.push({ frame: lastSeen + 1, what: `the ${exit.species} has left the frame` });
  }

  // The payoff card: the finished tank's header over its stats, cut from a settled frame of the
  // take, rising out of the phone.
  {
    const where = "the payoff card";
    const recording = phoneTake(SEARCH_CARD.take);
    const frame = frameOf(momentOf(recording, SEARCH_CARD.from.mark, where).time + (SEARCH_CARD.from.offset ?? 0));
    if (frame >= recording.frames) throw new StudioError(`${where}: the ${SEARCH_CARD.take} take has no frame ${frame}`);
    const image = `search/${locale}/card.png`;
    files.push({ public: image, source: recording.file, cut: { from: frame, frames: 1, kind: "frame" } });
    const regions = readRegions(path.join(captures, locale, SEARCH_PHONE_DECK, `${SEARCH_CARD.regions}.json`));
    const header = pixelRect(regions, SEARCH_CARD.header, SEARCH_CARD.headerGrow, takeSize);
    const stats = pixelRect(regions, SEARCH_CARD.stats, SEARCH_CARD.statsGrow, takeSize);
    const scale = Math.min(1, (SEARCH_LAYOUT.cardWidth * WIDTH) / Math.max(header.width, stats.width));
    const gap = 0.025 * HEIGHT;
    const top = SEARCH_LAYOUT.cardTop * HEIGHT;
    const centerX = SEARCH_LAYOUT.textCenterX * WIDTH;
    const pieces: [string, PixelRect, { x: number; y: number }][] = [
      ["card header", header, { x: centerX, y: top + (header.height * scale) / 2 }],
      ["card stats", stats, { x: centerX, y: top + header.height * scale + gap + (stats.height * scale) / 2 }],
    ];
    const [riseFrom, riseTo] = SEARCH_CARD.rise.map(frameOf) as [number, number];
    const [fadeFrom, fadeTo] = SEARCH_CARD.fade.map(frameOf) as [number, number];
    for (const [name, crop, end] of pieces) {
      const startAt = onCanvas(crop.x + crop.width / 2, crop.y + crop.height / 2);
      const poses: SearchPose[] = [];
      for (let f = riseFrom; f <= fadeTo; f++) {
        const t = easeOut(clamp01((f - riseFrom) / (riseTo - riseFrom)));
        const fade = 1 - clamp01((f - fadeFrom) / (fadeTo - fadeFrom));
        poses.push({
          frame: f,
          x: mix(startAt.x, end.x, t),
          y: mix(startAt.y, end.y, t) - 0.02 * HEIGHT * (1 - fade),
          width: mix(crop.width * placement.scale, crop.width * scale, t),
          rotation: 0,
          opacity: clamp01(t * 2.5) * fade,
          squash: 1,
        });
      }
      layers.push({ name, image, imageSize: takeSize, crop, cornerRadius: 22 * (takeSize[0] / regions.screen.width), lifted: true, poses });
    }
    moments.push({ frame: riseFrom, what: "the payoff card rises out of the phone" });
    moments.push({ frame: fadeFrom, what: "the payoff card fades" });
  }

  // The caption, the app's own words with the last line highlighted, fixed through the loop.
  const quoted = copy.captions.get(SEARCH_CAPTION.caption);
  if (quoted === undefined) throw new StudioError(`the ${locale} copy has no "${SEARCH_CAPTION.caption}" caption`);
  const lines: TextLine[] = quoted.map((line, index) =>
    index === quoted.length - 1 ? line.map((run) => ({ ...run, highlight: true })) : line,
  );
  const [outFrom, outTo] = SEARCH_CAPTION.out.map(frameOf) as [number, number];
  const [backFrom, backTo] = SEARCH_CAPTION.back.map(frameOf) as [number, number];
  const opacity = Array.from({ length: SEARCH_FRAMES }, (_, f) => {
    if (f < outFrom || f >= backTo) return 1;
    if (f < outTo) return 1 - (f - outFrom) / (outTo - outFrom);
    if (f < backFrom) return 0;
    return (f - backFrom) / (backTo - backFrom);
  });
  moments.push({ frame: outFrom, what: "the caption gives way to the card" });
  moments.push({ frame: backFrom, what: "the caption comes back" });
  moments.push({ frame: SEARCH_FRAMES, what: "the loop point: the asset runs on into its first frame" });

  return {
    video: {
      id: searchCompositionId(locale),
      width: WIDTH,
      height: HEIGHT,
      fps: SEARCH_FPS,
      durationInFrames: SEARCH_FRAMES,
      props: {
        locale,
        phone,
        shots,
        water,
        layers,
        caption: {
          lines,
          centerX: SEARCH_LAYOUT.textCenterX * WIDTH,
          top: SEARCH_LAYOUT.captionTop * HEIGHT,
          bottom: SEARCH_LAYOUT.captionBottom * HEIGHT,
          maxWidth: SEARCH_LAYOUT.textWidth * WIDTH,
          fontSize: SEARCH_LAYOUT.captionSize * WIDTH,
          opacity,
        },
        audio,
      },
    },
    files,
    moments: moments.sort((a, b) => a.frame - b.frame),
  };
}

export type SearchFacts = { readonly seconds: number; readonly megabytes: number; readonly videoMbps: number; readonly audioPeak: number };

/**
 * Everything about a rendered search asset App Store Connect would refuse - its aspect and size
 * (3:2, 1920 x 1280 to 3840 x 2560), its frame rate (30 or 60, constant), its length (5 to 30 s),
 * its container (.mp4) - and what the studio holds it to: H.264 High in 4:2:0, the takes' sRGB
 * colour, and its sound: none at all until a track is delivered, then that track.
 */
export function searchProblems(file: string, track: TrackFacts | null): { problems: string[]; facts: SearchFacts } {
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
      channels?: number;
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
  if (path.extname(file) !== ".mp4") problems.push(`it is ${path.extname(file)}; App Store Connect takes .mov, .m4v or .mp4`);
  if (!(seconds >= 5 && seconds <= 30)) problems.push(`it runs ${seconds.toFixed(2)} s; App Store Connect takes 5 to 30`);
  if (videos.length !== 1 || !video) {
    problems.push(`it has ${videos.length} video tracks, not one`);
  } else {
    const width = video.width ?? 0;
    const height = video.height ?? 0;
    if (width * 2 !== height * 3) problems.push(`it is ${width}x${height}, not 3:2`);
    if (width < 1920 || width > 3840) problems.push(`it is ${width}x${height}; App Store Connect takes 1920 x 1280 to 3840 x 2560`);
    if (width !== SEARCH_SIZE[0] || height !== SEARCH_SIZE[1]) problems.push(`it is ${width}x${height}, not the ${SEARCH_SIZE.join("x")} it was made at`);
    if (video.codec_name !== "h264" || video.profile !== "High") problems.push(`its video is ${video.codec_name} ${video.profile}, not H.264 High`);
    if (video.pix_fmt !== "yuv420p") problems.push(`its pixels are ${video.pix_fmt}, not yuv420p`);
    const colour = [video.color_space, video.color_primaries, video.color_transfer].join(", ");
    if (colour !== "bt709, bt709, iec61966-2-1") problems.push(`it is tagged ${colour}, not bt709, bt709, iec61966-2-1`);
    if (video.r_frame_rate !== `${SEARCH_FPS}/1` || video.avg_frame_rate !== `${SEARCH_FPS}/1`) {
      problems.push(`it runs at ${video.avg_frame_rate} fps (${video.r_frame_rate}), not a constant ${SEARCH_FPS}`);
    }
    const frames = Number.parseInt(video.nb_read_frames ?? "0", 10);
    if (frames !== SEARCH_FRAMES) problems.push(`it has ${frames} frames, not ${SEARCH_FRAMES}`);
  }
  let audioPeak = Number.NEGATIVE_INFINITY;
  if (track === null) {
    if (audios.length > 0) problems.push(`it has ${audios.length} audio track(s), where no sound is delivered and it should carry none`);
  } else if (audios.length !== 1 || audios[0]?.channels !== 2 || audios[0]?.codec_name !== "aac") {
    problems.push("it doesn't carry the delivered track as one stereo AAC track");
  } else {
    audioPeak = levels(file).samplePeak;
    if (Number.isFinite(track.samplePeak) && !(Math.abs(audioPeak - track.samplePeak) <= 3)) {
      problems.push(`its audio peaks at ${decibels(audioPeak)} dBFS, and the delivered track at ${decibels(track.samplePeak)}`);
    }
  }
  return {
    problems,
    facts: {
      seconds,
      megabytes: statSync(file).size / 1e6,
      videoMbps: Number.parseInt(video?.bit_rate ?? "0", 10) / 1e6,
      audioPeak,
    },
  };
}
