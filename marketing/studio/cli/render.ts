// Rendering: stage the selection, bundle once, open one browser, render every still through
// it several at a time and every preview through it frame by frame, check every output against
// what App Store Connect takes (a still's pixel size, a preview's encode and its sound), delete
// the frames no capture produces any more, copy the decks without a frame through untouched, and
// write the cue sheet the previews' sound is made to beside them.

import { execFileSync } from "node:child_process";
import { closeSync, copyFileSync, existsSync, mkdirSync, openSync, readdirSync, readSync, renameSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";
import { bundle } from "@remotion/bundler";
import {
  type EmittedArtifact,
  ensureBrowser,
  type FfmpegOverrideFn,
  getCompositions,
  openBrowser,
  renderMedia,
  renderStill,
} from "@remotion/renderer";
import { FIT_ARTIFACT, type FitReport } from "../src/fit.ts";
import { decibels, describeTrack } from "./audio.ts";
import { writeCueSheet } from "./cues.ts";
import { HEADER_FILE, HEADER_SIZE } from "../src/header.ts";
import { SEARCH_FILE, SEARCH_FPS, SEARCH_SECONDS } from "../src/search.ts";
import { PREVIEW_TEMPO } from "../src/timeline.ts";
import { AUDIO, ENTRY, REPO, SEARCH_AUDIO, STAGE } from "./paths.ts";
import { previewFileName, previewProblems } from "./preview.ts";
import { SEARCH_FRAMES, searchProblems } from "./search.ts";
import { FRAME_FILE, pngSize, StudioError, type Deck } from "./repo.ts";
import { requireNoProblems, stage, type OwnedDeck, type Stage } from "./stage.ts";
import { stageAlias } from "./webpack.ts";

export type RenderOptions = {
  readonly locales: readonly string[];
  readonly decks: readonly Deck[];
  readonly frameQueries: readonly string[] | null;
  /** Leave the previews out: no preview rendered, and no cue sheet written. */
  readonly skipPreview?: boolean;
  readonly captures: string;
  readonly takes: string;
  /** The screenshots' root: <locale>/<deck>/NN_Name.png. */
  readonly out: string;
  /** The previews' root: <locale>/<set>-01_Preview.mp4. */
  readonly previewsOut: string;
  /** The creative assets' root: <locale>/search-results.mp4 and <locale>/header.png. */
  readonly creativeOut: string;
  readonly jobs: number;
};

export async function render(options: RenderOptions) {
  const { out, previewsOut, creativeOut, jobs } = options;
  const shown = (file: string) => path.relative(REPO, file);
  const staged = stage({ ...options, mode: "render", dir: path.join(STAGE, "render") });
  for (const note of staged.notes) console.log(`  ! ${note}`);
  requireNoProblems(staged);
  if (
    staged.screenshots.length === 0 &&
    staged.previews.length === 0 &&
    staged.search.length === 0 &&
    staged.header.length === 0 &&
    staged.passthrough.length === 0
  ) {
    throw new StudioError("Nothing to render for that selection.");
  }

  if (staged.previews.length > 0) {
    console.log(
      staged.track === null
        ? `Sound: nothing delivered in ${shown(AUDIO)}/ yet, so the previews carry a silent track`
        : `Sound: the delivered track, ${describeTrack(staged.track)}`,
    );
  }

  if (staged.search.length > 0) {
    console.log(
      staged.searchTrack === null
        ? `Search asset's sound: nothing delivered in ${shown(SEARCH_AUDIO)}/, so it carries none`
        : `Search asset's sound: the delivered track, ${describeTrack(staged.searchTrack)}`,
    );
  }

  const retired = prune(staged.owned, out);
  if (retired.length > 0) {
    console.log(`Removed ${retired.length} retired frame(s) no capture produces any more: ${retired.map(shown).join(", ")}`);
  }

  const failures: string[] = [];
  const written: string[] = [];
  /** How far each asset's type had to shrink, as the bundle reports it. */
  const fits: Fit[] = [];

  if (staged.screenshots.length > 0 || staged.previews.length > 0 || staged.search.length > 0 || staged.header.length > 0) {
    console.log(`Bundling the studio...`);
    const started = Date.now();
    const serveUrl = await bundle({
      entryPoint: ENTRY,
      // Inside the stage, which the next render clears, rather than a temp folder per run.
      outDir: path.join(staged.dir, "bundle"),
      publicDir: path.join(staged.dir, "public"),
      // The bundle is as disposable as the stage, so its public folder can point at the stage.
      symlinkPublicDir: true,
      webpackOverride: stageAlias(staged.dir),
    });
    console.log(`  bundled in ${((Date.now() - started) / 1000).toFixed(1)}s`);

    await ensureBrowser();
    const browser = await openBrowser("chrome", { logLevel: "warn" });
    try {
      const compositions = await getCompositions(serveUrl, { puppeteerInstance: browser, inputProps: {} });
      const queue = [...staged.screenshots];
      const worker = async () => {
        for (let next = queue.shift(); next !== undefined; next = queue.shift()) {
          const { still, deck } = next;
          const label = `${still.props.locale}/${deck.name}/${still.props.frame}`;
          const output = path.join(out, still.props.locale, deck.name, `${still.props.frame}.png`);
          try {
            const composition = compositions.find((candidate) => candidate.id === still.id);
            if (!composition) throw new StudioError(`the bundle has no composition "${still.id}"`);
            mkdirSync(path.dirname(output), { recursive: true });
            await renderStill({
              composition,
              serveUrl,
              output,
              puppeteerInstance: browser,
              imageFormat: "png",
              overwrite: true,
              logLevel: "warn",
              onArtifact: (artifact) => {
                const report = fitReport(artifact);
                if (report) fits.push({ locale: still.props.locale, deck: deck.name, asset: still.props.frame, report });
              },
            });
            checkSize(output, deck);
            written.push(output);
            console.log(`  ${label}`);
          } catch (error) {
            rmSync(output, { force: true });
            failures.push(`${label}: ${(error as Error).message.split("\n")[0]}`);
          }
        }
      };
      if (queue.length > 0) {
        console.log(`Rendering ${queue.length} screenshot(s), ${Math.min(jobs, queue.length)} at a time`);
        await Promise.all(Array.from({ length: Math.max(1, Math.min(jobs, queue.length)) }, worker));
      }

      // The product page header, one a locale: a still, flattened to opaque RGB and checked
      // against what App Store Connect takes for it.
      for (const { still, locale } of staged.header) {
        const label = `${locale}/${HEADER_FILE}`;
        const output = path.join(creativeOut, locale, HEADER_FILE);
        const pending = path.join(creativeOut, locale, `.rendered-${HEADER_FILE}`);
        try {
          const composition = compositions.find((candidate) => candidate.id === still.id);
          if (!composition) throw new StudioError(`the bundle has no composition "${still.id}"`);
          mkdirSync(path.dirname(output), { recursive: true });
          await renderStill({
            composition,
            serveUrl,
            output: pending,
            puppeteerInstance: browser,
            imageFormat: "png",
            overwrite: true,
            logLevel: "warn",
            onArtifact: (artifact) => {
              const report = fitReport(artifact);
              if (report) fits.push({ locale, deck: "creative", asset: "header", report });
            },
          });
          flattenHeader(pending, output);
          written.push(output);
          console.log(`  ${label}`);
        } catch (error) {
          rmSync(output, { force: true });
          failures.push(`${label}: ${(error as Error).message.split("\n")[0]}`);
        } finally {
          rmSync(pending, { force: true });
        }
      }

      // The previews one after another, each rendered `jobs` frames at a time.
      if (staged.previews.length > 0) console.log(`Rendering ${staged.previews.length} preview(s), ${jobs} frames at a time`);
      for (const { video, locale, deck } of staged.previews) {
        const label = `${locale}/${deck.name}/${path.basename(previewFileName(deck), ".mp4")}`;
        const output = path.join(previewsOut, locale, previewFileName(deck));
        // Written beside its final name and moved into place once it passes, so a preview on
        // disk is always one that does; one that fails leaves none, rather than the one before it.
        const pending = path.join(previewsOut, locale, `.${previewFileName(deck)}`);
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
            concurrency: jobs,
            overwrite: true,
            logLevel: "warn",
            ...PREVIEW_ENCODE,
            onArtifact: (artifact) => {
              const report = fitReport(artifact);
              if (report) fits.push({ locale, deck: deck.name, asset: "preview", report });
            },
            onProgress: ({ progress }) => {
              const tenth = Math.floor(progress * 10);
              if (tenth > reported) {
                reported = tenth;
                process.stdout.write(tenth === 0 ? `  ${label}: ` : tenth < 10 ? `${tenth * 10}% ` : "100%\n");
              }
            },
          });
          const { problems, facts } = previewProblems(pending, deck, staged.track);
          if (problems.length > 0) throw new StudioError(problems.join("; "));
          renameSync(pending, output);
          written.push(output);
          const sound = staged.track === null ? "silent" : `the delivered track, peaking at ${decibels(facts.audioPeak)} dBFS`;
          console.log(
            `    ${facts.seconds.toFixed(1)} s, ${facts.videoMbps.toFixed(2)} Mbps video at level ${(facts.level / 10).toFixed(1)}, ` +
              `${Math.round(facts.audioKbps)} kbps audio (${sound}), ${facts.megabytes.toFixed(1)} MB, in ${Math.round((Date.now() - started) / 1000)} s`,
          );
        } catch (error) {
          rmSync(pending, { force: true });
          rmSync(output, { force: true });
          failures.push(`${label}: ${(error as Error).message.split("\n")[0]}`);
        }
      }

      // The search asset, one a locale, each rendered `jobs` frames at a time.
      if (staged.search.length > 0) console.log(`Rendering ${staged.search.length} search asset(s), ${jobs} frames at a time`);
      for (const { video, locale } of staged.search) {
        const label = `${locale}/${SEARCH_FILE}`;
        const output = path.join(creativeOut, locale, SEARCH_FILE);
        const pending = path.join(creativeOut, locale, `.${SEARCH_FILE}`);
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
            concurrency: jobs,
            overwrite: true,
            logLevel: "warn",
            ...SEARCH_ENCODE,
            // No sound at all until a track is delivered: search plays muted, and App Store
            // Connect asks the asset for none.
            muted: video.props.audio === null,
            enforceAudioTrack: false,
            onArtifact: (artifact) => {
              const report = fitReport(artifact);
              if (report) fits.push({ locale, deck: "search", asset: "search", report });
            },
            onProgress: ({ progress }) => {
              const tenth = Math.floor(progress * 10);
              if (tenth > reported) {
                reported = tenth;
                process.stdout.write(tenth === 0 ? `  ${label}: ` : tenth < 10 ? `${tenth * 10}% ` : "100%\n");
              }
            },
          });
          const { problems, facts } = searchProblems(pending, staged.searchTrack);
          if (problems.length > 0) throw new StudioError(problems.join("; "));
          renameSync(pending, output);
          written.push(output);
          const sheet = contactSheet(output);
          const sound = staged.searchTrack === null ? "no sound" : `the delivered track, peaking at ${decibels(facts.audioPeak)} dBFS`;
          console.log(
            `    ${facts.seconds.toFixed(2)} s, ${facts.videoMbps.toFixed(1)} Mbps, ${sound}, ${facts.megabytes.toFixed(1)} MB, ` +
              `in ${Math.round((Date.now() - started) / 1000)} s; contact sheet ${shown(sheet)}`,
          );
        } catch (error) {
          rmSync(pending, { force: true });
          rmSync(output, { force: true });
          failures.push(`${label}: ${(error as Error).message.split("\n")[0]}`);
        }
      }
    } finally {
      await browser.close({ silent: false });
    }
  }

  // The search asset's cue sheet, from the locales it rendered: one track loops under them all.
  let searchCues: string | undefined;
  if (staged.search.length > 0) {
    try {
      searchCues = writeSearchCueSheet(staged.search, creativeOut);
    } catch (error) {
      failures.push(`the search asset's cue sheet: ${(error as Error).message.split("\n")[0]}`);
    }
  }

  // The cue sheet, from every preview the takes on disk make: one track carries them all.
  let cues: string | undefined;
  if (staged.previews.length > 0) {
    try {
      const sheet = writeCueSheet({ takes: options.takes, out: previewsOut });
      cues = sheet.file;
      for (const skipped of sheet.skipped) console.log(`  ! the cue sheet leaves out ${skipped}`);
    } catch (error) {
      failures.push(`the cue sheet: ${(error as Error).message.split("\n")[0]}`);
    }
  }

  for (const { locale, deck, frame, source } of staged.passthrough) {
    const output = path.join(out, locale, deck.name, `${frame}.png`);
    try {
      checkSize(source, deck);
      mkdirSync(path.dirname(output), { recursive: true });
      copyFileSync(source, output);
      written.push(output);
    } catch (error) {
      failures.push(`${locale}/${deck.name}/${frame}: ${(error as Error).message}`);
    }
  }

  if (fits.length > 0) console.log(`\n${fitTable(fits)}`);

  if (failures.length > 0) {
    throw new StudioError([`${failures.length} failed:`, ...failures.map((failure) => `  x ${failure}`)].join("\n"));
  }
  const copied = staged.passthrough.length;
  const previews = staged.previews.length;
  const search = staged.search.length;
  const header = staged.header.length;
  console.log(
    `\nOK - ${written.length - copied - previews - search - header} rendered + ${copied} copied through -> ${shown(out)}/` +
      (previews > 0 ? `, ${previews} preview(s) -> ${shown(previewsOut)}/` : "") +
      (cues === undefined ? "" : `, their cue sheet -> ${shown(cues)}`) +
      (search > 0 ? `, ${search} search asset(s) -> ${shown(creativeOut)}/` : "") +
      (searchCues === undefined ? "" : `, its cue sheet -> ${shown(searchCues)}`) +
      (header > 0 ? `, ${header} header(s) -> ${shown(creativeOut)}/` : ""),
  );
}

/**
 * Tags the preview's transfer as sRGB's, where Remotion's BT.709 tags BT.709's. The takes' values
 * are sRGB's, tagged sRGB in BT.709's primaries (the recorder relabels them), and Chrome composes
 * the preview's frames in sRGB, so the frames hold sRGB values: tagged BT.709, a colour-managed
 * player (the App Store's is AVFoundation's) would decode them on BT.709's curve and draw every
 * mid-tone lighter than the app does. The matrix, the range and the primaries stay BT.709's.
 *
 * The tag is the conversion's, not the encoder option's: ffmpeg 7 encodes a frame with the colour
 * its filters gave it, over `-color_trc`. So Remotion's conversion into BT.709 (zscale) is told
 * the transfer is sRGB's on both sides, which converts nothing (measured: the same YUV, byte for
 * byte, as from 709 to 709) and tags the frames sRGB.
 *
 * And pins the H.264 profile and level App Store Connect names, High at 4.0, where x264 would
 * otherwise pick its own, and makes the rate constant (`nal-hrd=cbr`): on the encode, whichever
 * step does it.
 */
const appStoreEncode: FfmpegOverrideFn = ({ args }) => {
  const result = args.map((arg) =>
    typeof arg === "string" && arg.startsWith("zscale=")
      ? arg.replace("transferin=709", "transferin=iec61966-2-1").replace(/(:|^)transfer=709/, "$1transfer=iec61966-2-1")
      : arg,
  );
  for (let index = 0; index < result.length - 1; index++) {
    if (result[index] === "-color_trc:v") result[index + 1] = "iec61966-2-1";
  }
  const codec = result.findIndex((arg, index) => arg === "-c:v" && result[index + 1] === "libx264");
  if (codec >= 0) {
    result.splice(codec + 2, 0, "-profile:v", "high", "-level:v", "4.0");
    const params = result.indexOf("-x264-params");
    if (params >= 0 && typeof result[params + 1] === "string") {
      result[params + 1] = `${result[params + 1]}:nal-hrd=cbr`;
    } else {
      result.splice(codec + 2, 0, "-x264-params", "nal-hrd=cbr");
    }
  }
  return result;
};

/**
 * The encode App Store Connect takes: H.264 High at level 4.0, 4:2:0 in BT.709, 10 to 12 Mbps, a
 * constant 30 fps, and a stereo AAC track at 256 kbps and 48 kHz - silent until the delivered
 * audio is laid under it, since App Store Connect refuses a preview with no audio track. Frames
 * are handed to the encoder as PNG, losslessly.
 *
 * **The rate is constant, 11 Mbps**, in the middle of Apple's 10 to 12: x264 in its constant-rate
 * mode (`nal-hrd=cbr`, with the rate, its ceiling and a two-second buffer all at 11) pads calm
 * stretches with filler rather than spending less. A one-pass target was used until 2026-10-07,
 * and x264 spends less than it is given on calm footage: asked for 11.8 and held to 12, it landed
 * near 10.5 - and at 9.5 once the plan page's still shot replaced the Gallery's scroll, twice in a
 * row. `previewProblems` fails a preview outside 10 to 12.
 */
const PREVIEW_ENCODE = {
  codec: "h264",
  imageFormat: "png",
  pixelFormat: "yuv420p",
  colorSpace: "bt709",
  x264Preset: "slow",
  videoBitrate: "11M",
  encodingMaxRate: "11M",
  encodingBufferSize: "22M",
  audioCodec: "aac",
  audioBitrate: "256k",
  enforceAudioTrack: true,
  ffmpegOverride: appStoreEncode,
} as const;

/**
 * The search asset's encode: H.264 High in 4:2:0 at a constant 30 fps, tagged in the takes' sRGB
 * as the previews are (`appStoreEncode` has why). App Store Connect names no bit rate or level for
 * it, so its quality is set by a constant rate factor rather than a target, and its level is
 * x264's own: 1920 x 1280 is past what level 4.0 holds.
 */
const searchEncode: FfmpegOverrideFn = (input) => {
  const args = appStoreEncode(input);
  const level = args.indexOf("-level:v");
  if (level >= 0) args.splice(level, 2);
  const params = args.indexOf("-x264-params");
  if (params >= 0 && typeof args[params + 1] === "string") {
    const rest = (args[params + 1] as string).split(":").filter((param) => param !== "nal-hrd=cbr");
    if (rest.length > 0) args[params + 1] = rest.join(":");
    else args.splice(params, 2);
  }
  return args;
};

const SEARCH_ENCODE = {
  codec: "h264",
  imageFormat: "png",
  pixelFormat: "yuv420p",
  colorSpace: "bt709",
  x264Preset: "slow",
  crf: 16,
  audioCodec: "aac",
  audioBitrate: "256k",
  ffmpegOverride: searchEncode,
} as const;

/** A contact sheet of a rendered search asset beside it: a frame a second, six across. */
function contactSheet(video: string): string {
  const sheet = video.replace(/\.mp4$/, "-contact-sheet.jpg");
  const tiles = Math.ceil(SEARCH_SECONDS);
  execFileSync(
    "ffmpeg",
    ["-y", "-v", "error", "-i", video, "-vf", `fps=1,scale=480:-1,tile=6x${Math.ceil(tiles / 6)}:padding=6:color=black`, "-frames:v", "1", "-q:v", "3", sheet],
    { stdio: ["ignore", "ignore", "pipe"] },
  );
  return sheet;
}

/**
 * The search asset's cue sheet, beside the locales' assets as cue-sheet.txt: its length, which a
 * track must loop at seamlessly, and every moment, with the app's own sound where it has one. The
 * moments come from each rendered locale's own takes, and a moment's time is the latest any locale
 * puts it at, which is a frame or two at most.
 */
function writeSearchCueSheet(search: Stage["search"], out: string): string {
  const rows = new Map<string, { frames: number[]; sound?: string }>();
  for (const { moments } of search) {
    for (const moment of moments) {
      const row = rows.get(moment.what) ?? { frames: [], ...(moment.sound ? { sound: moment.sound } : {}) };
      row.frames.push(moment.frame);
      rows.set(moment.what, row);
    }
  }
  const beat = 60 / PREVIEW_TEMPO;
  const sorted = [...rows].map(([what, row]) => ({ what, frame: Math.max(...row.frames), spread: Math.max(...row.frames) - Math.min(...row.frames), sound: row.sound })).sort((a, b) => a.frame - b.frame);
  const lines = [
    "Pixfin - the App Store search asset's cue sheet",
    "",
    `Locales: ${search.map((entry) => entry.locale).join(", ")}`,
    `Length: ${SEARCH_SECONDS.toFixed(3)} s, ${SEARCH_FRAMES} frames at ${SEARCH_FPS} fps (${(SEARCH_SECONDS / beat).toFixed(2)} beats at ${PREVIEW_TEMPO} BPM).`,
    "The asset LOOPS: the track must loop seamlessly at exactly that length, its last sample running into its first.",
    "Search plays it muted today, so nothing may depend on the sound.",
    `Deliver a stereo WAV at 48 kHz, ${SEARCH_SECONDS.toFixed(3)} s (${Math.round(SEARCH_SECONDS * 48000)} samples), about -16 LUFS integrated, true peak at or under -1 dBTP, alone in marketing/studio/audio/search/.`,
    "",
    `${"time s".padStart(8)}  ${"frame".padStart(5)}  ${"bar.beat".padStart(8)}  moment`,
  ];
  for (const row of sorted) {
    const seconds = row.frame / SEARCH_FPS;
    const beats = seconds / beat;
    const barBeat = `${Math.floor(beats / 4) + 1}.${((beats % 4) + 1).toFixed(2)}`;
    const extra = [row.sound ? `the app's ${row.sound}.m4a` : "", row.spread > 0 ? `spread ${row.spread} frame(s) across locales` : ""].filter(Boolean).join("; ");
    lines.push(`${seconds.toFixed(3).padStart(8)}  ${String(row.frame).padStart(5)}  ${barBeat.padStart(8)}  ${row.what}${extra ? ` (${extra})` : ""}`);
  }
  mkdirSync(out, { recursive: true });
  const file = path.join(out, "cue-sheet.txt");
  writeFileSync(file, `${lines.join("\n")}\n`);
  return file;
}

type Fit = { readonly locale: string; readonly deck: string; readonly asset: string; readonly report: FitReport };

/** The fit an asset reports, or null for any other artifact. */
function fitReport(artifact: EmittedArtifact): FitReport | null {
  if (artifact.filename !== FIT_ARTIFACT || typeof artifact.content !== "string") return null;
  return JSON.parse(artifact.content) as FitReport;
}

/**
 * A table of how far the display type shrank: for each locale's deck, every headline's size as a
 * share of its full size (100% is a headline whose every line fits), and the size the preview's
 * captions share, in pixels and as a share of their base. The numbers are what say a language's
 * copy still reads at search-result size; the pictures say the rest.
 */
function fitTable(fits: readonly Fit[]): string {
  const frames = [...new Set(fits.filter((fit) => fit.report.kind === "headline").map((fit) => fit.asset))].sort();
  const rows = [...new Set(fits.map((fit) => `${fit.locale}/${fit.deck}`))];
  const cell = (locale: string, deck: string, asset: string) => {
    const report = fits.find((fit) => fit.locale === locale && fit.deck === deck && fit.asset === asset)?.report;
    if (report === undefined) return "";
    const share = `${Math.round(report.scale * 100)}%`;
    return report.kind === "captions" ? `${Math.round(report.fontSize)} px, ${share}` : share;
  };
  const header = ["", "", ...frames.map((frame) => (/^\d/.test(frame) ? frame.slice(0, 2) : frame)), "captions"];
  const body = rows.map((row) => {
    const [locale, deck] = row.split("/") as [string, string];
    return [locale, deck, ...frames.map((frame) => cell(locale, deck, frame)), cell(locale, deck, "preview")];
  });
  const widths = header.map((_, column) => Math.max(...[header, ...body].map((line) => (line[column] ?? "").length)));
  const format = (line: readonly string[]) =>
    `  ${line.map((value, column) => (column < 2 ? value.padEnd(widths[column] ?? 0) : value.padStart(widths[column] ?? 0))).join("  ")}`.trimEnd();
  return [
    "Fit: each headline's size as a share of its full size (the header's too), and the size the preview's captions share:",
    format(header),
    ...body.map(format),
  ].join("\n");
}

/**
 * The header as App Store Connect takes it: the render flattened to opaque 8-bit RGB (a header may
 * carry no alpha channel), then checked: exactly the header's size, and RGB with no alpha.
 */
function flattenHeader(rendered: string, output: string) {
  execFileSync("ffmpeg", ["-y", "-v", "error", "-i", rendered, "-pix_fmt", "rgb24", "-frames:v", "1", output], {
    stdio: ["ignore", "ignore", "pipe"],
  });
  const [width, height] = pngSize(output);
  if (width !== HEADER_SIZE[0] || height !== HEADER_SIZE[1]) {
    throw new StudioError(`${width}x${height}, but the header is ${HEADER_SIZE[0]}x${HEADER_SIZE[1]}`);
  }
  const colorType = pngColorType(output);
  if (colorType !== 2) throw new StudioError(`PNG colour type ${colorType}, but the header takes RGB with no alpha (2)`);
}

/** A PNG's colour type, from its IHDR: 2 is RGB, 6 RGBA, 3 a palette (which may carry alpha). */
function pngColorType(file: string): number {
  const header = Buffer.alloc(26);
  const handle = openSync(file, "r");
  try {
    readSync(handle, header, 0, 26, 0);
  } finally {
    closeSync(handle);
  }
  return header.readUInt8(25);
}

/** Every output must be exactly the size App Store Connect takes for its deck. */
function checkSize(file: string, deck: Deck) {
  const [width, height] = pngSize(file);
  const [expectedWidth, expectedHeight] = deck.screenshot;
  if (width !== expectedWidth || height !== expectedHeight) {
    throw new StudioError(`${width}x${height}, but the ${deck.name} deck takes ${expectedWidth}x${expectedHeight}`);
  }
}

/**
 * Deletes every frame-named file, in each output deck the run owns, that no capture produces
 * any more, whatever the frame selection narrows the render to: a renamed or retired frame
 * loses its old output here instead of being uploaded beside its replacement.
 */
function prune(owned: readonly OwnedDeck[], out: string): string[] {
  const retired: string[] = [];
  for (const { locale, deck, keep } of owned) {
    const folder = path.join(out, locale, deck.name);
    if (!existsSync(folder)) continue;
    for (const file of readdirSync(folder)) {
      if (!FRAME_FILE.test(file) || keep.has(file.replace(/\.png$/, ""))) continue;
      rmSync(path.join(folder, file), { force: true });
      retired.push(path.join(folder, file));
    }
  }
  return retired.sort();
}
