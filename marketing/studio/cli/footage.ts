// What the take recorder reads off a raw recording, and how it turns one into a take: where the
// clap came down, whether the app stalled, and the take itself, sped back up to 30 fps.
//
// A raw recording runs `factor` times slower than the take, and the recorders write a frame
// whenever the screen changes rather than at a steady rate, so its frame times say what the
// screen did. Its first frames can carry stray times - a frame left over from before the
// recording started, stamped seconds early - which is why the take is cut from the clap rather
// than from the start of the file.

import { execFileSync, spawn } from "node:child_process";
import { StudioError } from "./repo.ts";

/** The take's frame rate: the App Preview's. */
export const TAKE_FPS = 30;

/** ffprobe's output for `args`, quiet but for errors, which fail as a StudioError. */
export function ffprobe(args: readonly string[]): string {
  try {
    return execFileSync("ffprobe", ["-v", "error", ...args], { encoding: "utf8", maxBuffer: 256 * 1024 * 1024 });
  } catch (error) {
    throw new StudioError(`ffprobe ${args.join(" ")} failed: ${String((error as { stderr?: unknown }).stderr ?? error).trim()}`);
  }
}

export type VideoInfo = {
  readonly width: number;
  readonly height: number;
  /** The YUV matrix and range the recorder wrote, which the take keeps. */
  readonly matrix: string;
  readonly range: string;
};

export function videoInfo(file: string): VideoInfo {
  const [stream] = (
    JSON.parse(ffprobe(["-select_streams", "v:0", "-show_streams", "-of", "json", file])) as {
      streams: { width: number; height: number; color_space?: string; color_range?: string }[];
    }
  ).streams;
  if (!stream) throw new StudioError(`${file} has no video.`);
  return { width: stream.width, height: stream.height, matrix: stream.color_space ?? "bt709", range: stream.color_range ?? "tv" };
}

/**
 * Every frame's time in the recording, in order: the time the recorder wrote each one, read off
 * its packets without decoding a frame.
 */
export function frameTimes(file: string): number[] {
  return ffprobe(["-select_streams", "v:0", "-show_entries", "packet=pts_time", "-of", "csv=p=0", file])
    .split("\n")
    .map((line) => Number.parseFloat(line))
    .filter((time) => Number.isFinite(time))
    .sort((a, b) => a - b);
}

/**
 * Whether a frame is the clap, from its middle half's luma and chroma: solid magenta, nothing
 * else on it. The middle half only, since the status bar and the Dynamic Island stay drawn over
 * the clap at the top, and the home indicator at the bottom. In BT.709's video range the app's
 * magenta reads about 78, 215, 230; the threshold lets the launch's fade in count too, which
 * only moves where the clap starts, never where it ends.
 */
const isClap = (mean: readonly number[], deviation: readonly number[]) =>
  (mean[1] ?? 0) > 180 && (mean[2] ?? 0) > 190 && deviation.every((value) => value < 3);

/**
 * The time of the frame that replaced the clap: the first frame after a run of clap frames.
 * The app wrote its `launch` mark as it brought the clap down, so this frame and that mark are
 * one moment, and the take starts here.
 *
 * Decodes only as far as that frame, since the clap comes seconds into a recording that runs
 * for minutes.
 */
export function revealTime(file: string): Promise<number> {
  return new Promise((resolve, reject) => {
    const decoder = spawn(
      "ffmpeg",
      ["-hide_banner", "-nostats", "-i", file, "-an", "-vf", "crop=iw:ih/2:0:ih/4,showinfo", "-fps_mode", "passthrough", "-f", "null", "-"],
      { stdio: ["ignore", "ignore", "pipe"] },
    );
    let pending = "";
    let sawClap = false;
    let found: number | undefined;
    decoder.stderr.on("data", (chunk: Buffer) => {
      if (found !== undefined) return;
      pending += chunk.toString();
      const lines = pending.split("\n");
      pending = lines.pop() ?? "";
      for (const line of lines) {
        const frame = /pts_time:(-?[\d.]+).*mean:\[([\d ]+)\] stdev:\[([\d. ]+)\]/.exec(line);
        if (!frame) continue;
        const clap = isClap(
          (frame[2] as string).trim().split(/\s+/).map(Number),
          (frame[3] as string).trim().split(/\s+/).map(Number),
        );
        if (clap) {
          sawClap = true;
        } else if (sawClap) {
          found = Number.parseFloat(frame[1] as string);
          decoder.kill("SIGKILL");
          resolve(found);
          return;
        }
      }
    });
    decoder.on("error", reject);
    decoder.on("exit", () => {
      if (found !== undefined) return;
      reject(
        new StudioError(
          sawClap
            ? "the clap never came down in the recording"
            : "the recording has no clap: it started after the app had launched, or the app isn't a take build",
        ),
      );
    });
  });
}

/** A stretch between two frames of a recording. */
export type Gap = {
  /** When it began, in seconds of the take. */
  readonly at: number;
  /** How long it lasted, in milliseconds of the recording. */
  readonly length: number;
};

/**
 * The gaps between frames from `start` to `end` (times in the recording), and from the last
 * frame to `end`: what the recorder's own timestamps say the screen did, with no frame decoded.
 */
export function gapsIn(times: readonly number[], start: number, end: number, factor: number): Gap[] {
  const inTake = times.filter((time) => time >= start - 1e-6 && time <= end);
  const gaps: Gap[] = [];
  for (let index = 1; index < inTake.length; index++) {
    const before = inTake[index - 1] as number;
    gaps.push({ at: (before - start) / factor, length: ((inTake[index] as number) - before) * 1000 });
  }
  const last = inTake.at(-1) ?? start;
  gaps.push({ at: (last - start) / factor, length: (end - last) * 1000 });
  return gaps;
}

/**
 * The longest gap a take hides, in milliseconds of the recording: a frame of the take, sped
 * up, `factor` times 33.3 ms. Any longer and the conform has no new frame to give, and repeats
 * the last. The water always moves, so in a take a gap that long is the simulator stalling,
 * never the screen holding still.
 */
export const longestHidden = (factor: number) => (factor * 1000) / TAKE_FPS;

/**
 * Speeds a stretch of a recording back up into a take: from `start` (the frame that replaced the
 * clap) for `duration` seconds of the take, `factor` times faster, at 30 fps, at the recording's
 * own size.
 *
 * **The recording's colour is relabelled, not converted.** Both recorders tag the video as Display
 * P3, but its values are sRGB's: the steps bar's mint reads 172, 253, 214 decoded plainly, where an
 * sRGB screenshot of the same screen has 173, 255, 216, and the clap's magenta comes out at sRGB
 * magenta's exact values. Honouring the tag would oversaturate every take, so the take says what
 * the values are: sRGB, in BT.709's primaries, as the screenshots are.
 */
export function conform(options: {
  readonly raw: string;
  readonly out: string;
  readonly start: number;
  readonly duration: number;
  readonly factor: number;
  readonly info: VideoInfo;
}) {
  const { raw, out, start, duration, factor, info } = options;
  // Half a millisecond either side: the recorders stamp frames in 600ths of a second, so this
  // takes in the frame at `start` and none before it.
  const from = start - 0.0005;
  const to = start + duration * factor + 0.0005;
  const filters = [
    `trim=start=${from.toFixed(4)}:end=${to.toFixed(4)}`,
    `setpts=(PTS-STARTPTS)/${factor}`,
    `fps=${TAKE_FPS}`,
    "setparams=color_primaries=bt709:color_trc=iec61966-2-1",
  ].join(",");
  try {
    execFileSync(
      "ffmpeg",
      [
        "-y", "-v", "error", "-i", raw, "-an", "-vf", filters,
        "-c:v", "libx264", "-preset", "medium", "-crf", "14", "-pix_fmt", "yuv420p",
        "-color_primaries", "bt709", "-color_trc", "iec61966-2-1", "-colorspace", info.matrix, "-color_range", info.range,
        "-movflags", "+faststart", out,
      ],
      { stdio: ["ignore", "ignore", "pipe"] },
    );
  } catch (error) {
    throw new StudioError(`ffmpeg couldn't conform ${raw}: ${String((error as { stderr?: unknown }).stderr ?? error).trim()}`);
  }
}

/** A rectangle of a take, in its pixels. */
export type Band = { readonly x: number; readonly y: number; readonly width: number; readonly height: number };

/** How many frames either side of a mark `changeNear` looks: a mark can come several frames late, never this many. */
const CHANGE_WINDOW = { before: 30, after: 8 } as const;

/**
 * How far a change must stand out from the frame-to-frame motion around it to count as seen: at
 * least this many levels of 255, averaged over the band, and this many times the window's median.
 * Measured over the 67 tank takes on disk in October 2026, in the band the recorder looks at: a
 * stage-up's day line swaps its text in one frame, by 2.5 to 7.8 levels, at least 17 times the
 * window's median; the water moving behind it changes the band by 0.23 at the median and 0.79 in
 * any other frame.
 */
const SEEN = { levels: 1, overMedian: 8 } as const;

/**
 * Where in a take the picture changes near a moment: the frame, from a second before `time` (in
 * seconds of the take) to a little after it, that differs most from the frame before it inside
 * `band`, and how much it differs. Null when nothing in the band stands out from the water moving
 * behind it, so the moment can't be seen there.
 *
 * Made for a band whose content swaps in a single frame at the moment: the tank's day line, which
 * takes its new stage as a stage-up starts.
 */
export function changeNear(take: string, time: number, band: Band): { readonly frame: number; readonly levels: number } | null {
  const around = Math.round(time * TAKE_FPS);
  const first = Math.max(1, around - CHANGE_WINDOW.before);
  const last = around + CHANGE_WINDOW.after;
  const [x, y, width, height] = [band.x, band.y, band.width, band.height].map((value) => Math.max(0, Math.round(value))) as [
    number,
    number,
    number,
    number,
  ];
  if (width === 0 || height === 0) throw new StudioError(`an empty band (${width} x ${height}) to look for a change in`);
  let pixels: Buffer;
  try {
    // The frame before the window too, so its first frame has one to differ from. Grey, then
    // cropped: grey has no subsampled chroma for an odd crop to round.
    pixels = execFileSync(
      "ffmpeg",
      [
        "-v", "error", "-i", take, "-an",
        "-vf", `select='between(n\\,${first - 1}\\,${last})',format=gray,crop=${width}:${height}:${x}:${y}`,
        "-fps_mode", "passthrough", "-f", "rawvideo", "-",
      ],
      { maxBuffer: 512 * 1024 * 1024, stdio: ["ignore", "pipe", "pipe"] },
    );
  } catch (error) {
    throw new StudioError(`ffmpeg couldn't read ${take}: ${String((error as { stderr?: unknown }).stderr ?? error).trim()}`);
  }
  const size = width * height;
  const frames = Math.floor(pixels.length / size);
  const changes: { frame: number; levels: number }[] = [];
  for (let index = 1; index < frames; index++) {
    let total = 0;
    for (let offset = 0; offset < size; offset++) {
      total += Math.abs((pixels[index * size + offset] as number) - (pixels[(index - 1) * size + offset] as number));
    }
    changes.push({ frame: first - 1 + index, levels: total / size });
  }
  if (changes.length < 3) return null;
  const peak = changes.reduce((most, change) => (change.levels > most.levels ? change : most));
  const sorted = changes.map((change) => change.levels).sort((a, b) => a - b);
  const median = sorted[Math.floor(sorted.length / 2)] as number;
  return peak.levels >= SEEN.levels && peak.levels >= SEEN.overMedian * median ? peak : null;
}

/** A take's length in frames, as written. */
export function frameCount(file: string): number {
  const count = Number.parseInt(
    ffprobe(["-select_streams", "v:0", "-count_packets", "-show_entries", "stream=nb_read_packets", "-of", "csv=p=0", file]).trim(),
    10,
  );
  if (!Number.isInteger(count) || count <= 0) throw new StudioError(`${file} has no frames.`);
  return count;
}

/**
 * Cuts `frames` frames of a take, from frame `from`, into a clip for a render to play: the same
 * pixels, in 4:4:4.
 *
 * **Why 4:4:4:** a render's frames come from Remotion's compositor, whose decode of 4:2:0 H.264
 * runs dark - by about 2.5 levels of 255 over the water (56, 57, 85 decoded as 54, 54, 82; 6 to
 * 10% darker in light), as ffmpeg's own fast path does - where an exact BT.709 decode, the
 * browser's, and the screenshots agree. It decodes 4:4:4 exactly. So the chroma is brought up to
 * 4:4:4 here, precisely, and the clip is coded near-losslessly; Remotion Studio, which plays the
 * takes in the browser, plays them as they are.
 */
export function cutClip(options: { readonly take: string; readonly out: string; readonly from: number; readonly frames: number }) {
  const { take, out, from, frames } = options;
  const filters = [
    `trim=start_frame=${from}:end_frame=${from + frames}`,
    "setpts=PTS-STARTPTS",
    "scale=flags=accurate_rnd+full_chroma_int+lanczos",
    "format=yuv444p",
  ].join(",");
  try {
    execFileSync(
      "ffmpeg",
      [
        "-y", "-v", "error", "-i", take, "-an", "-vf", filters,
        "-c:v", "libx264", "-preset", "veryfast", "-crf", "4",
        "-color_primaries", "bt709", "-color_trc", "iec61966-2-1", "-colorspace", "bt709", "-color_range", "tv",
        out,
      ],
      { stdio: ["ignore", "ignore", "pipe"] },
    );
  } catch (error) {
    throw new StudioError(`ffmpeg couldn't cut ${take}: ${String((error as { stderr?: unknown }).stderr ?? error).trim()}`);
  }
  const cut = frameCount(out);
  if (cut !== frames) throw new StudioError(`cutting ${frames} frames of ${take} from ${from} gave ${cut}`);
}

/**
 * Cuts `frames` frames of a water take, from frame `from`, into a clip the search asset plays
 * full frame: turned back from the portrait screen it was filmed on (`WaterTakeView` lays the
 * water out landscape and turns it a quarter clockwise), cut to 3:2 about its middle, and scaled
 * to `size` - down, from the iPad's 2752 across - in 4:4:4, as `cutClip` cuts a shot.
 */
export function cutWater(options: {
  readonly take: string;
  readonly out: string;
  readonly from: number;
  readonly frames: number;
  readonly size: readonly [number, number];
}) {
  const { take, out, from, frames, size } = options;
  const [width, height] = size;
  const filters = [
    `trim=start_frame=${from}:end_frame=${from + frames}`,
    "setpts=PTS-STARTPTS",
    "transpose=2",
    `crop='min(iw,ih*${width}/${height})':'min(ih,iw*${height}/${width})'`,
    `scale=${width}:${height}:flags=accurate_rnd+full_chroma_int+lanczos`,
    "format=yuv444p",
  ].join(",");
  try {
    execFileSync(
      "ffmpeg",
      [
        "-y", "-v", "error", "-i", take, "-an", "-vf", filters,
        "-c:v", "libx264", "-preset", "veryfast", "-crf", "4",
        "-color_primaries", "bt709", "-color_trc", "iec61966-2-1", "-colorspace", "bt709", "-color_range", "tv",
        out,
      ],
      { stdio: ["ignore", "ignore", "pipe"] },
    );
  } catch (error) {
    throw new StudioError(`ffmpeg couldn't cut ${take}: ${String((error as { stderr?: unknown }).stderr ?? error).trim()}`);
  }
  const cut = frameCount(out);
  if (cut !== frames) throw new StudioError(`cutting ${frames} frames of ${take} from ${from} gave ${cut}`);
}

/**
 * Cuts `frames` frames of an upright water take, from frame `from`, into a clip the plan reel
 * plays full frame: cut to `size`'s aspect about the middle of the screen, which on the iPhone
 * leaves the Dynamic Island the recording always shows well above it, and scaled to `size` -
 * down, never up: a take too small for it is an error - in 4:4:4, as `cutClip` cuts a shot.
 */
export function cutPortraitWater(options: {
  readonly take: string;
  readonly out: string;
  readonly from: number;
  readonly frames: number;
  readonly size: readonly [number, number];
}) {
  const { take, out, from, frames, size } = options;
  const [width, height] = size;
  const info = videoInfo(take);
  const cropWidth = Math.min(info.width, Math.floor((info.height * width) / height));
  const cropHeight = Math.min(info.height, Math.floor((info.width * height) / width));
  if (cropWidth < width || cropHeight < height) {
    throw new StudioError(`${take} is ${info.width} x ${info.height}: too small to cut ${width} x ${height} from without scaling it up`);
  }
  const filters = [
    `trim=start_frame=${from}:end_frame=${from + frames}`,
    "setpts=PTS-STARTPTS",
    `crop=${cropWidth}:${cropHeight}`,
    `scale=${width}:${height}:flags=accurate_rnd+full_chroma_int+lanczos`,
    "format=yuv444p",
  ].join(",");
  try {
    execFileSync(
      "ffmpeg",
      [
        "-y", "-v", "error", "-i", take, "-an", "-vf", filters,
        "-c:v", "libx264", "-preset", "veryfast", "-crf", "4",
        "-color_primaries", "bt709", "-color_trc", "iec61966-2-1", "-colorspace", "bt709", "-color_range", "tv",
        out,
      ],
      { stdio: ["ignore", "ignore", "pipe"] },
    );
  } catch (error) {
    throw new StudioError(`ffmpeg couldn't cut ${take}: ${String((error as { stderr?: unknown }).stderr ?? error).trim()}`);
  }
  const cut = frameCount(out);
  if (cut !== frames) throw new StudioError(`cutting ${frames} frames of ${take} from ${from} gave ${cut}`);
}

/** Frame `frame` of a take as a PNG, decoded exactly (`cutClip` has why), at the take's own size. */
export function grabFrame(options: { readonly take: string; readonly out: string; readonly frame: number }) {
  const { take, out, frame } = options;
  try {
    execFileSync(
      "ffmpeg",
      [
        "-y", "-v", "error", "-i", take, "-an",
        "-vf", `select='eq(n\\,${frame})',scale=flags=accurate_rnd+full_chroma_int+lanczos:in_color_matrix=bt709:in_range=tv:out_range=pc,format=rgb24`,
        "-frames:v", "1", "-fps_mode", "passthrough", out,
      ],
      { stdio: ["ignore", "ignore", "pipe"] },
    );
  } catch (error) {
    throw new StudioError(`ffmpeg couldn't grab frame ${frame} of ${take}: ${String((error as { stderr?: unknown }).stderr ?? error).trim()}`);
  }
}
