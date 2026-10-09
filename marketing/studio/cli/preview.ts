// The App Store preview: the timeline (src/timeline.ts) resolved against one device's takes in one
// locale, and a rendered preview checked against what App Store Connect takes.
//
// Every moment in the timeline is a mark the app wrote while a take was recorded, so the cut is
// resolved here, take by take, from fastlane/takes/<locale>/<deck>/<take>.json: which frame of
// each take each shot starts on, which frame of the preview each caption comes in and goes on, and
// which frame each moment the preview's sound is made to falls on (cli/cues.ts). A take that is
// missing, recorded at another frame rate, short of a mark, or too short for its shot is an error
// naming it: a preview is never cut from a guess.

import { existsSync, readFileSync, statSync } from "node:fs";
import path from "node:path";
import { PREVIEW_CAPTIONS } from "../src/designs.ts";
import { type RecordedTake, TAKES } from "../src/takes.ts";
import {
  type CueTime,
  type MarkTime,
  PREVIEW_CAPTION_CUES,
  PREVIEW_FPS,
  PREVIEW_MARK_SOUNDS,
  PREVIEW_POSTER_SECONDS,
  PREVIEW_SECONDS,
  PREVIEW_SHOTS,
  PREVIEW_TEMPO,
  PREVIEW_UNMARKED_MOMENTS,
  type PreviewShot,
} from "../src/timeline.ts";
import type { PixelSize, PreviewVideo, StagedCaption, StagedShot } from "../src/types.ts";
import { takeMarks } from "./app.ts";
import { decibels, levels, type TrackFacts } from "./audio.ts";
import type { LocaleCopy } from "./copy.ts";
import { ffprobe } from "./footage.ts";
import { APP_AUDIO } from "./paths.ts";
import { type Deck, StudioError } from "./repo.ts";

/** The preview's name to the selectors (`--frame preview`), and in its file name. */
export const PREVIEW_ASSET = "Preview";

/**
 * The preview's file: `<set>-01_Preview.mp4`. deliver files a preview under the App Store Connect
 * set its name starts with, and the number is its slot (a device size takes up to three).
 */
export const previewFileName = (deck: Deck) => `${requirePreview(deck).set}-01_${PREVIEW_ASSET}.mp4`;

/** A Remotion composition id: letters, digits and hyphens only. */
export const previewCompositionId = (locale: string, deck: string) =>
  `${locale}-${deck}-${PREVIEW_ASSET}`.replace(/[^A-Za-z0-9-]/g, "-");

const requirePreview = (deck: Deck) => {
  if (!deck.preview) throw new StudioError(`the ${deck.name} deck has no preview`);
  return deck.preview;
};

/** The preview's length in frames. */
export const PREVIEW_FRAMES = Math.round(PREVIEW_SECONDS * PREVIEW_FPS);

const frameOf = (seconds: number) => Math.round(seconds * PREVIEW_FPS);
const isWholeFrame = (seconds: number) => Math.abs(seconds * PREVIEW_FPS - Math.round(seconds * PREVIEW_FPS)) < 1e-6;

/** What's wrong with the timeline itself, read against the takes and the marks the app writes. */
export function timelineProblems(marks: ReadonlySet<string> = takeMarks()): string[] {
  const problems: string[] = [];
  if (!(PREVIEW_SECONDS >= 15 && PREVIEW_SECONDS <= 30)) {
    problems.push(`the preview runs ${PREVIEW_SECONDS} s; App Store Connect takes 15 to 30`);
  }
  if (!(PREVIEW_FPS > 0 && PREVIEW_FPS <= 30)) problems.push(`the preview runs at ${PREVIEW_FPS} fps; App Store Connect takes at most 30`);
  if (!(PREVIEW_POSTER_SECONDS >= 0 && PREVIEW_POSTER_SECONDS < PREVIEW_SECONDS) || !isWholeFrame(PREVIEW_POSTER_SECONDS)) {
    problems.push(`the poster frame, ${PREVIEW_POSTER_SECONDS} s, isn't a frame of the preview`);
  }

  const markProblem = (where: string, time: MarkTime) => {
    if (!marks.has(time.mark)) problems.push(`${where}: the app writes no "${time.mark}" mark (it writes ${[...marks].join(", ")})`);
    if (time.offset !== undefined && !Number.isFinite(time.offset)) problems.push(`${where}: an offset is seconds of the take`);
  };

  const names = new Set<string>();
  PREVIEW_SHOTS.forEach((shot, index) => {
    const where = `shot ${shot.name}`;
    if (names.has(shot.name)) problems.push(`${where}: two shots share the name`);
    names.add(shot.name);
    if (!TAKES.some((take) => take.name === shot.take)) problems.push(`${where}: there's no take "${shot.take}"`);
    if (index === 0 && shot.at !== 0) problems.push(`${where}: the first shot starts the preview, at 0`);
    const before = PREVIEW_SHOTS[index - 1];
    if (before && !(shot.at > before.at)) problems.push(`${where}: starts no later than ${before.name}, before it`);
    if (!(shot.at >= 0 && shot.at < PREVIEW_SECONDS)) problems.push(`${where}: starts outside the preview's ${PREVIEW_SECONDS} s`);
    if (!isWholeFrame(shot.at)) problems.push(`${where}: starts between two frames (${shot.at} s)`);
    markProblem(where, shot.from);
    if (shot.endsBefore) markProblem(`${where}'s end`, shot.endsBefore);
  });

  const cueTimeProblem = (where: string, time: CueTime) => {
    if ("at" in time) {
      if (!(time.at >= 0 && time.at <= PREVIEW_SECONDS)) problems.push(`${where}: ${time.at} s is outside the preview`);
      if (!isWholeFrame(time.at)) problems.push(`${where}: ${time.at} s falls between two frames`);
      return;
    }
    if (!names.has(time.shot)) problems.push(`${where}: there's no shot "${time.shot}"`);
    markProblem(where, time);
  };
  const shown = PREVIEW_CAPTION_CUES.map((cue) => cue.caption);
  for (const cue of PREVIEW_CAPTION_CUES) {
    const where = `caption ${cue.caption}`;
    if (!(PREVIEW_CAPTIONS as readonly string[]).includes(cue.caption)) problems.push(`${where}: no such caption`);
    if (shown.filter((caption) => caption === cue.caption).length > 1) problems.push(`${where}: shown twice`);
    cueTimeProblem(`${where}'s start`, cue.from);
    cueTimeProblem(`${where}'s end`, cue.to);
  }
  // Every caption the copy carries is shown, in the order the copy lists them.
  if (shown.join(",") !== PREVIEW_CAPTIONS.join(",")) {
    problems.push(`the captions show as ${shown.join(", ")}; the copy lists ${PREVIEW_CAPTIONS.join(", ")}`);
  }

  // What the cue sheet lists and names beside it.
  for (const moment of PREVIEW_UNMARKED_MOMENTS) cueTimeProblem(`the moment "${moment.what}"`, { shot: moment.shot, ...moment.at });
  for (const [mark, sound] of Object.entries(PREVIEW_MARK_SOUNDS)) {
    if (!marks.has(mark)) problems.push(`the "${mark}" moment's sound: the app writes no "${mark}" mark`);
    if (!existsSync(appSound(sound))) problems.push(`the "${mark}" moment's sound: the app has no ${path.relative(APP_AUDIO, appSound(sound))}`);
  }
  if (!(PREVIEW_TEMPO > 0 && Number.isFinite(PREVIEW_TEMPO))) problems.push(`the tempo, ${PREVIEW_TEMPO}, isn't beats a minute`);
  return problems;
}

/** A recorded take, read once per preview: its marks file and its video. */
type Recorded = {
  readonly take: RecordedTake;
  readonly file: string;
  readonly frames: number;
};

/**
 * A file a preview plays: where it sits in the staged public folder and where it comes from - a
 * take, linked whole, or a span of one cut into a clip (`cutClip`), `cut` frames from `from`.
 */
export type PreviewFile = {
  readonly public: string;
  readonly source: string;
  /**
   * `water` turns a water take back to landscape and fits it to the search asset (`cutWater`);
   * `frame` grabs one frame as a PNG (`grabFrame`).
   */
  readonly cut?: { readonly from: number; readonly frames: number; readonly kind?: "clip" | "water" | "frame" };
};

export type ResolvedPreview = {
  readonly video: PreviewVideo;
  readonly files: readonly PreviewFile[];
};

/** One shot of a cut: the timeline's shot, where it plays, and the take it plays from. */
type CutShot = { readonly shot: PreviewShot; readonly staged: StagedShot; readonly recording: Recorded };

/** One preview's cut: the timeline's shots resolved against one deck's takes in one locale. */
export type Cut = {
  readonly locale: string;
  readonly deck: Deck;
  readonly shots: readonly CutShot[];
  /** A moment of the preview as its frame, inside the shot it names. Throws a StudioError naming it. */
  readonly frameAt: (time: CueTime, where: string) => number;
};

/**
 * The timeline cut from `deck`'s takes in `locale`: which frame of its take each shot starts on.
 * Throws a StudioError naming the take or the shot that can't be resolved.
 */
export function resolveCut(options: { readonly locale: string; readonly deck: Deck; readonly takes: string }): Cut {
  const { locale, deck, takes } = options;
  requirePreview(deck);
  const folder = path.join(takes, locale, deck.name);

  const recorded = new Map<string, Recorded>();
  const takeOf = (name: string): Recorded => {
    const known = recorded.get(name);
    if (known) return known;
    const file = path.join(folder, `${name}.mp4`);
    const marksFile = path.join(folder, `${name}.json`);
    if (!existsSync(file) || !existsSync(marksFile)) {
      throw new StudioError(`no ${name} take at ${file} - \`npm run record -- --lang ${locale} --device ${deck.name}\` records it`);
    }
    let take: RecordedTake;
    try {
      take = JSON.parse(readFileSync(marksFile, "utf8")) as RecordedTake;
    } catch (error) {
      throw new StudioError(`${marksFile} isn't valid JSON (${(error as Error).message})`);
    }
    if (take.fps !== PREVIEW_FPS) {
      throw new StudioError(`the ${name} take runs at ${take.fps} fps; the preview cuts it at ${PREVIEW_FPS}`);
    }
    if (take.locale !== locale || take.deck !== deck.name) {
      throw new StudioError(`${marksFile} says it is ${take.locale}/${take.deck}'s, not ${locale}/${deck.name}'s`);
    }
    const found = { take, file, frames: Math.round(take.duration * take.fps) };
    recorded.set(name, found);
    return found;
  };

  /** A mark's time in a take, in seconds: it must be there, and only once. */
  const markIn = (recording: Recorded, time: MarkTime, where: string) => {
    const matches = recording.take.marks.filter((moment) => moment.mark === time.mark);
    if (matches.length !== 1) {
      throw new StudioError(
        `${where}: the ${recording.take.take} take has ${matches.length === 0 ? "no" : matches.length} "${time.mark}" mark${matches.length > 1 ? "s" : ""}, where the timeline names one`,
      );
    }
    return (matches[0]?.time as number) + (time.offset ?? 0);
  };

  const shots: CutShot[] = PREVIEW_SHOTS.map((shot, index) => {
    const where = `shot ${shot.name}`;
    const recording = takeOf(shot.take);
    const from = frameOf(shot.at);
    const next = PREVIEW_SHOTS[index + 1];
    const durationInFrames = (next ? frameOf(next.at) : PREVIEW_FRAMES) - from;
    let trimBefore = frameOf(markIn(recording, shot.from, where));
    if (shot.endsBefore) {
      // Never show what the shot ends before: start earlier rather than run into it.
      const limit = frameOf(markIn(recording, shot.endsBefore, `${where}'s end`));
      trimBefore = Math.min(trimBefore, limit - durationInFrames);
    }
    if (trimBefore < 0 || trimBefore + durationInFrames > recording.frames) {
      throw new StudioError(
        `${where} plays frames ${trimBefore} to ${trimBefore + durationInFrames - 1} of the ${shot.take} take, which has ${recording.frames}`,
      );
    }
    const staged: StagedShot = {
      name: shot.name,
      video: `takes/${locale}/${deck.name}/${shot.take}.mp4`,
      videoSize: [recording.take.size[0], recording.take.size[1]] as PixelSize,
      from,
      durationInFrames,
      trimBefore,
    };
    return { shot, staged, recording };
  });

  const frameAt = (time: CueTime, where: string) => {
    if ("at" in time) return frameOf(time.at);
    const resolved = shots.find((cutShot) => cutShot.shot.name === time.shot);
    if (!resolved) throw new StudioError(`${where}: there's no shot "${time.shot}"`);
    const { staged, recording } = resolved;
    const frame = staged.from + frameOf(markIn(recording, time, where)) - staged.trimBefore;
    if (frame < staged.from || frame > staged.from + staged.durationInFrames) {
      throw new StudioError(`${where} falls outside the ${time.shot} shot, at frame ${frame} of the preview`);
    }
    return frame;
  };

  return { locale, deck, shots, frameAt };
}

/**
 * One preview: the timeline cut from `deck`'s takes in `locale`, with that locale's captions and
 * the delivered track under it (`audio`, its path in the staged public folder, or null for a
 * silent one). Throws a StudioError naming the take, the shot or the caption that can't be
 * resolved.
 *
 * Remotion Studio plays each shot from its take as it is, which the browser decodes exactly. A
 * render plays each from a clip of just its frames, cut in 4:4:4, which the compositor decodes
 * exactly where it doesn't the take (`cutClip`). Both draw the same frames.
 */
export function resolvePreview(options: {
  readonly locale: string;
  readonly deck: Deck;
  readonly takes: string;
  readonly copy: LocaleCopy;
  readonly audio: string | null;
  readonly mode: "studio" | "render";
}): ResolvedPreview {
  const { locale, deck, takes, copy, audio, mode } = options;
  const preview = requirePreview(deck);
  if (deck.frame === null) throw new StudioError(`the ${deck.name} deck has no device to lay captions out for`);
  const cut = resolveCut({ locale, deck, takes });
  const shots = cut.shots.map((cutShot) => cutShot.staged);

  // What the shots play: the takes whole for Studio, or each shot's own frames cut for a render.
  const files: PreviewFile[] = [];
  const played: StagedShot[] = cut.shots.map(({ staged: shot, recording: take }) => {
    if (mode === "studio") {
      if (!files.some((file) => file.public === shot.video)) files.push({ public: shot.video, source: take.file });
      return shot;
    }
    const clip = `clips/${locale}/${deck.name}/${shot.name}.mp4`;
    files.push({ public: clip, source: take.file, cut: { from: shot.trimBefore, frames: shot.durationInFrames } });
    return { ...shot, video: clip, trimBefore: 0 };
  });

  const cuts = new Set([...shots.map((shot) => shot.from), PREVIEW_FRAMES]);
  const timed = PREVIEW_CAPTION_CUES.map((cue) => ({
    cue,
    from: cut.frameAt(cue.from, `caption ${cue.caption}'s start`),
    to: cut.frameAt(cue.to, `caption ${cue.caption}'s end`),
  }));
  const captions: StagedCaption[] = timed.map(({ cue, from, to }) => {
    if (!(to > from)) throw new StudioError(`caption ${cue.caption} ends (frame ${to}) before it starts (frame ${from})`);
    const lines = copy.captions.get(cue.caption);
    if (lines === undefined) throw new StudioError(`the ${locale} copy has no "${cue.caption}" caption`);
    return {
      caption: cue.caption,
      lines,
      from,
      durationInFrames: to - from,
      place: cue.place,
      pops: from > 0,
      fades: !cuts.has(to) && !timed.some((other) => other.from === to),
    };
  });

  const [width, height] = preview.size;
  return {
    video: {
      id: previewCompositionId(locale, deck.name),
      width,
      height,
      fps: PREVIEW_FPS,
      durationInFrames: PREVIEW_FRAMES,
      props: { locale, deck: deck.name, device: deck.frame, shots: played, captions, audio },
    },
    files,
  };
}

/** The marks a take carries that aren't moments of its content: the recording's own. */
const RECORDING_MARKS = new Set(["clap", "launch"]);

/** A moment of a preview the sound is made to, on one preview: its frame and what happens there. */
export type PreviewMoment = {
  /** What it is across previews: the same moment has the same key in every preview. */
  readonly key: string;
  readonly frame: number;
  /** A cut to a shot, the end of the preview, a moment a take marks, or one the timeline names. */
  readonly kind: "cut" | "end" | "mark" | "unmarked";
  /** The shot it falls in, or that a cut cuts to. */
  readonly shot?: string;
  /** That shot's take. */
  readonly take?: string;
  /** The mark, for a moment a take marks, with what it carries (the stage a stage-up grows into). */
  readonly mark?: string;
  readonly detail?: string;
  /** What happens, for a moment the timeline names. */
  readonly what?: string;
};

/**
 * Every moment of a cut the sound is made to, in the preview's order: each cut, every moment a
 * shot's take marks while the shot plays it (a stage-up, the tank completing, the cheer, the
 * plan's line climbing), each moment the timeline names that no take marks, and the end.
 */
export function previewMoments(cut: Cut): PreviewMoment[] {
  const moments: PreviewMoment[] = [];
  for (const { shot, staged, recording } of cut.shots) {
    moments.push({ key: `cut:${shot.name}`, frame: staged.from, kind: "cut", shot: shot.name, take: shot.take });
    const seen = new Map<string, number>();
    for (const moment of recording.take.marks) {
      // Numbered by kind within the take, so the same moment has the same key in every preview.
      const index = seen.get(moment.mark) ?? 0;
      seen.set(moment.mark, index + 1);
      if (RECORDING_MARKS.has(moment.mark)) continue;
      const frame = staged.from + frameOf(moment.time) - staged.trimBefore;
      if (frame < staged.from || frame >= staged.from + staged.durationInFrames) continue;
      moments.push({
        key: `mark:${shot.name}:${moment.mark}:${index}`,
        frame,
        kind: "mark",
        shot: shot.name,
        take: shot.take,
        mark: moment.mark,
        ...(moment.detail !== undefined ? { detail: moment.detail } : {}),
      });
    }
  }
  PREVIEW_UNMARKED_MOMENTS.forEach((moment, index) => {
    const take = PREVIEW_SHOTS.find((shot) => shot.name === moment.shot)?.take;
    moments.push({
      key: `unmarked:${moment.shot}:${index}`,
      frame: cut.frameAt({ shot: moment.shot, ...moment.at }, `the ${moment.shot} shot's "${moment.what}"`),
      kind: "unmarked",
      shot: moment.shot,
      ...(take !== undefined ? { take } : {}),
      what: moment.what,
    });
  });
  moments.push({ key: "end", frame: PREVIEW_FRAMES, kind: "end" });
  return moments.sort((a, b) => a.frame - b.frame);
}

/** One of the app's sounds: `<name>.m4a` in its audio catalog. */
export const appSound = (name: string) => path.join(APP_AUDIO, `${name}.m4a`);

/** A stream as ffprobe describes it: what a rendered preview is checked by. */
type ProbedStream = {
  codec_type?: string;
  codec_name?: string;
  profile?: string;
  level?: number;
  pix_fmt?: string;
  width?: number;
  height?: number;
  r_frame_rate?: string;
  avg_frame_rate?: string;
  nb_frames?: string;
  bit_rate?: string;
  channels?: number;
  sample_rate?: string;
  color_space?: string;
  color_primaries?: string;
  color_transfer?: string;
};

export type PreviewFacts = {
  readonly seconds: number;
  readonly megabytes: number;
  readonly videoMbps: number;
  readonly audioKbps: number;
  /** Its audio's loudest sample, in dB of full scale: -Infinity for the silent track. */
  readonly audioPeak: number;
  readonly level: number;
};

/**
 * How far a preview's loudest sample may sit from its track's, in dB. The encode is AAC, which
 * moves peaks a little - a stand-in of hard-edged tone bursts came out 1.1 dB over - and a track
 * that went missing is silence, a hundred dB or more off.
 */
const PEAK_TOLERANCE = 3;

/**
 * Everything about a rendered preview App Store Connect would refuse, which deliver would only
 * warn about and skip: its length (15 to 30 s), its size (the deck's), its frame rate (at most 30,
 * constant), its video (H.264 High, at most level 4.0, 4:2:0, 10 to 12 Mbps), its audio (a stereo
 * AAC track at 44.1 or 48 kHz) and its file (under 500 MB). And its colour, the takes' own, which
 * App Store Connect doesn't ask about and the studio does; and its sound, `track` - the delivered
 * track, its loudest sample within a dB or two of the track's, or silence where none is delivered.
 */
export function previewProblems(file: string, deck: Deck, track: TrackFacts | null): { problems: string[]; facts: PreviewFacts } {
  const preview = requirePreview(deck);
  const probed = JSON.parse(ffprobe(["-show_streams", "-show_format", "-count_frames", "-of", "json", file])) as {
    streams: (ProbedStream & { nb_read_frames?: string })[];
    format: { duration?: string; size?: string };
  };
  const problems: string[] = [];
  const videos = probed.streams.filter((stream) => stream.codec_type === "video");
  const audios = probed.streams.filter((stream) => stream.codec_type === "audio");
  const seconds = Number.parseFloat(probed.format.duration ?? "0");
  const bytes = statSync(file).size;
  const [video] = videos;
  const [audio] = audios;

  if (!(seconds >= 15 && seconds <= 30)) problems.push(`it runs ${seconds.toFixed(2)} s; App Store Connect takes 15 to 30`);
  if (bytes >= 500 * 1000 * 1000) problems.push(`it is ${(bytes / 1e6).toFixed(0)} MB; App Store Connect takes under 500`);

  const videoMbps = Number.parseInt(video?.bit_rate ?? "0", 10) / 1e6;
  if (videos.length !== 1 || !video) {
    problems.push(`it has ${videos.length} video tracks, not one`);
  } else {
    const [width, height] = preview.size;
    if (video.width !== width || video.height !== height) {
      problems.push(`it is ${video.width}x${video.height}; the ${deck.name} preview is ${width}x${height}`);
    }
    if (video.codec_name !== "h264") problems.push(`its video is ${video.codec_name}, not H.264`);
    if (video.profile !== "High") problems.push(`its H.264 profile is ${video.profile}, not High`);
    if (!(typeof video.level === "number" && video.level <= 40)) problems.push(`its H.264 level is ${video.level}; App Store Connect takes up to 4.0`);
    if (video.pix_fmt !== "yuv420p") problems.push(`its pixels are ${video.pix_fmt}, not yuv420p`);
    // The takes' colour, which the encode keeps: sRGB's values in BT.709's primaries and matrix.
    const colour = [video.color_space, video.color_primaries, video.color_transfer].join(", ");
    if (colour !== "bt709, bt709, iec61966-2-1") {
      problems.push(`it is tagged ${colour}, not the takes' bt709, bt709, iec61966-2-1 (matrix, primaries, transfer)`);
    }
    if (video.r_frame_rate !== `${PREVIEW_FPS}/1` || video.avg_frame_rate !== `${PREVIEW_FPS}/1`) {
      problems.push(`it runs at ${video.avg_frame_rate} fps (${video.r_frame_rate}), not a constant ${PREVIEW_FPS}`);
    }
    const frames = Number.parseInt(video.nb_read_frames ?? video.nb_frames ?? "0", 10);
    if (frames !== PREVIEW_FRAMES) problems.push(`it has ${frames} frames, not ${PREVIEW_FRAMES}`);
    if (!(videoMbps >= 10 && videoMbps <= 12)) problems.push(`its video runs at ${videoMbps.toFixed(2)} Mbps; App Store Connect asks for 10 to 12`);
  }

  const audioKbps = Number.parseInt(audio?.bit_rate ?? "0", 10) / 1000;
  let audioPeak = Number.NEGATIVE_INFINITY;
  if (audios.length !== 1 || !audio) {
    problems.push(`it has ${audios.length} audio tracks; App Store Connect wants one stereo track`);
  } else {
    if (audio.codec_name !== "aac") problems.push(`its audio is ${audio.codec_name}, not AAC`);
    if (audio.channels !== 2) problems.push(`its audio has ${audio.channels} channel(s), not 2`);
    if (audio.sample_rate !== "48000" && audio.sample_rate !== "44100") {
      problems.push(`its audio runs at ${audio.sample_rate} Hz, not 44.1 or 48 kHz`);
    }
    audioPeak = levels(file).samplePeak;
    if (track === null) {
      if (Number.isFinite(audioPeak)) problems.push(`its audio peaks at ${decibels(audioPeak)} dBFS, where no track is delivered and it should be silent`);
    } else if (Number.isFinite(track.samplePeak) && !(Math.abs(audioPeak - track.samplePeak) <= PEAK_TOLERANCE)) {
      problems.push(
        `its audio peaks at ${decibels(audioPeak)} dBFS, and the delivered track at ${decibels(track.samplePeak)}: it doesn't carry the track`,
      );
    }
  }

  return {
    problems,
    facts: { seconds, megabytes: bytes / 1e6, videoMbps, audioKbps, audioPeak, level: video?.level ?? 0 },
  };
}
