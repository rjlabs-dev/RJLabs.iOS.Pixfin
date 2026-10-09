// The previews' sound: one stereo track, made outside the studio to the cue sheet (cli/cues.ts),
// delivered into marketing/studio/audio/ and laid under every preview - the timeline is the same
// on both devices and in every locale, so one track serves them all. Nothing here makes or fetches
// audio. Until a track is delivered the previews carry a silent stereo one, since App Store
// Connect refuses a preview with no audio track (cli/render.ts).
//
// Whatever form the track comes in - a WAV, an AIFF, a FLAC, an AAC or an MP3 file - it is decoded
// once as it's staged, into the WAV the bundle plays: Remotion Studio's browser plays a WAV where
// it wouldn't play an AIFF, and a render mixes exactly what was checked. Decoding also drops an
// encoder's priming samples, so an MP3's or an AAC's sound starts on the preview's first frame,
// as a WAV's does. A WAV is still the one to deliver: it reaches App Store Connect compressed once,
// by the preview's own encode, rather than twice.

import { execFileSync, spawnSync } from "node:child_process";
import { existsSync, mkdirSync, readdirSync, statSync } from "node:fs";
import path from "node:path";
import { PREVIEW_FPS, PREVIEW_SECONDS } from "../src/timeline.ts";
import { ffprobe } from "./footage.ts";
import { AUDIO, REPO } from "./paths.ts";
import { StudioError } from "./repo.ts";

/** Where the decoded track sits in a stage's public folder, and the search asset's beside it. */
export const STAGED_TRACK = "audio/track.wav";
export const STAGED_SEARCH_TRACK = "audio/search.wav";

/** The lowest sample rate a delivered track may have: below it, the top of its sound is gone. */
const LOWEST_SAMPLE_RATE = 44_100;

/**
 * The delivered track: the one file in the slot, or null while it holds none. Dotfiles (a
 * Finder's .DS_Store) and folders don't count. Two files are an error, rather than a guess at
 * which is the newer.
 */
export function deliveredTrack(folder: string = AUDIO): string | null {
  if (!existsSync(folder)) return null;
  const files = readdirSync(folder)
    .filter((name) => !name.startsWith("."))
    .map((name) => path.join(folder, name))
    .filter((file) => statSync(file).isFile())
    .sort();
  if (files.length > 1) {
    throw new StudioError(
      `${shown(folder)} holds ${files.length} files (${files.map((file) => path.basename(file)).join(", ")}): ` +
        "every preview carries one track, so keep the delivered one there and nothing else",
    );
  }
  return files[0] ?? null;
}

/** What a decoded track holds, as it plays under the previews. */
export type TrackFacts = {
  /** The delivered file. */
  readonly source: string;
  /** Its format as delivered: the codec it came in. */
  readonly codec: string;
  readonly channels: number;
  readonly sampleRate: number;
  /** Its length in seconds, from its decoded samples. */
  readonly seconds: number;
  /** Its integrated loudness, in LUFS. */
  readonly loudness: number;
  /** Its loudest sample and its true peak, in dB of full scale: -Infinity for silence. */
  readonly samplePeak: number;
  readonly truePeak: number;
};

/**
 * Decodes the delivered `source` into `wav`, the WAV the bundle plays, at its own sample rate
 * and in 24 bits, and reads what it holds. Throws a StudioError when it has no sound to decode.
 */
export function decodeTrack(source: string, wav: string): TrackFacts {
  const [stream] = (
    JSON.parse(ffprobe(["-select_streams", "a:0", "-show_entries", "stream=codec_name", "-of", "json", source])) as {
      streams: { codec_name?: string }[];
    }
  ).streams;
  if (!stream) throw new StudioError(`${shown(source)} has no sound in it`);
  mkdirSync(path.dirname(wav), { recursive: true });
  try {
    execFileSync("ffmpeg", ["-y", "-v", "error", "-i", source, "-map", "0:a:0", "-vn", "-c:a", "pcm_s24le", wav], {
      stdio: ["ignore", "ignore", "pipe"],
    });
  } catch (error) {
    throw new StudioError(`ffmpeg couldn't decode ${shown(source)}: ${String((error as { stderr?: unknown }).stderr ?? error).trim()}`);
  }
  const [decoded] = (
    JSON.parse(ffprobe(["-select_streams", "a:0", "-show_entries", "stream=channels,sample_rate,duration_ts", "-of", "json", wav])) as {
      streams: { channels?: number; sample_rate?: string; duration_ts?: number }[];
    }
  ).streams;
  const sampleRate = Number.parseInt(decoded?.sample_rate ?? "0", 10);
  return {
    source,
    codec: stream.codec_name ?? "unknown",
    channels: decoded?.channels ?? 0,
    sampleRate,
    seconds: sampleRate > 0 ? (decoded?.duration_ts ?? 0) / sampleRate : 0,
    ...levels(wav),
  };
}

/**
 * What's wrong with a decoded track as the previews' sound: one stereo track as long as the
 * preview, give or take a frame. The cue sheet times every moment from its first sample, so a
 * track made to another cut, or to none, comes out the wrong length.
 */
export function trackProblems(
  facts: TrackFacts,
  length: { readonly seconds: number; readonly fps: number; readonly what: string } = {
    seconds: PREVIEW_SECONDS,
    fps: PREVIEW_FPS,
    what: "the preview",
  },
): string[] {
  const problems: string[] = [];
  if (facts.channels !== 2) problems.push(`it has ${facts.channels} channel(s); the previews carry one stereo track`);
  if (facts.sampleRate < LOWEST_SAMPLE_RATE) {
    problems.push(`it runs at ${facts.sampleRate} Hz; deliver it at 44.1 or 48 kHz`);
  }
  if (Math.abs(facts.seconds - length.seconds) > 1 / length.fps) {
    problems.push(
      `it runs ${facts.seconds.toFixed(3)} s; ${length.what} runs ${length.seconds.toFixed(3)} s, and its track is made to it, to within a frame`,
    );
  }
  return problems;
}

/** A track's facts as one line of a run's output. */
export const describeTrack = (facts: TrackFacts) =>
  `${shown(facts.source)} (${facts.codec}, ${facts.seconds.toFixed(3)} s, ${facts.channels === 2 ? "stereo" : `${facts.channels} channel(s)`} ` +
  `at ${(facts.sampleRate / 1000).toFixed(1)} kHz, ${decibels(facts.loudness)} LUFS, true peak ${decibels(facts.truePeak)} dBTP)`;

/** A level in dB, as a run prints it: one decimal, or "-inf" for silence. */
export const decibels = (value: number) => (Number.isFinite(value) ? value.toFixed(1) : "-inf");

/**
 * A file's audio levels, by ffmpeg's EBU R 128 meter: its integrated loudness and its sample and
 * true peaks. Digital silence reads -70 LUFS (the meter's gate) and peaks of -Infinity.
 */
export function levels(file: string): Pick<TrackFacts, "loudness" | "samplePeak" | "truePeak"> {
  // The meter writes its summary to stderr, with nothing on stdout.
  const run = spawnSync(
    "ffmpeg",
    ["-hide_banner", "-nostats", "-i", file, "-map", "0:a:0", "-af", "ebur128=peak=sample+true", "-f", "null", "-"],
    { encoding: "utf8", maxBuffer: 64 * 1024 * 1024 },
  );
  if (run.status !== 0 || !/Integrated loudness:/.test(run.stderr)) {
    throw new StudioError(`ffmpeg couldn't measure ${shown(file)}: ${(run.stderr || String(run.error ?? "")).trim()}`);
  }
  return parseLevels(run.stderr);
}

function parseLevels(report: string): Pick<TrackFacts, "loudness" | "samplePeak" | "truePeak"> {
  const summary = report.slice(report.lastIndexOf("Summary:"));
  const number = (pattern: RegExp) => {
    const value = pattern.exec(summary)?.[1];
    if (value === undefined) throw new StudioError(`ffmpeg's loudness meter said nothing readable: ${summary.trim()}`);
    return value === "-inf" ? Number.NEGATIVE_INFINITY : Number.parseFloat(value);
  };
  return {
    loudness: number(/I:\s+(-?[\d.]+|-inf) LUFS/),
    samplePeak: number(/Sample peak:\s+Peak:\s+(-?[\d.]+|-inf) dBFS/),
    truePeak: number(/True peak:\s+Peak:\s+(-?[\d.]+|-inf) dBFS/),
  };
}

/** A path as a run prints it: from the repository when it is inside it. */
const shown = (file: string) => (file.startsWith(`${REPO}${path.sep}`) ? path.relative(REPO, file) : file);
