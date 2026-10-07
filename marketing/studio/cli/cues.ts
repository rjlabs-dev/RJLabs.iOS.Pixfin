// The cue sheet: every moment of the preview its sound is made to, written beside the previews as
// cue-sheet.txt, so the delivered track (cli/audio.ts) can be made to the frame. Each cut, every
// moment a take marks while its shot plays it - a stage-up, the tank completing, the cheer, the
// plan's line starting to climb - the moments the timeline names that no take marks, such as today's
// ring closing, and the end; each moment a take marks with the app's own sound the timeline gives
// its kind (`PREVIEW_MARK_SOUNDS`).
//
// One track carries every preview, the iPhone's and the iPad's in every locale, and each preview is
// cut from its own takes, so a moment can land on different frames in different previews. So the
// sheet is resolved from every preview the takes on disk make, whatever a render's selection, the
// way `resolveCut` resolves the cut a render plays, and gives each moment one time between its
// frames: three quarters of the way from the earliest to the latest, since a sound heard before
// its picture is noticed sooner than one heard after it (from about 45 ms early against 125 ms
// late, by ITU-R BT.1359), so a shared sound leans late.

import { existsSync, mkdirSync, writeFileSync } from "node:fs";
import path from "node:path";
import { PREVIEW_FPS, PREVIEW_MARK_SOUNDS, PREVIEW_SECONDS, PREVIEW_TEMPO } from "../src/timeline.ts";
import { ffprobe } from "./footage.ts";
import { APP_AUDIO, AUDIO, REPO } from "./paths.ts";
import { appSound, type PreviewMoment, previewMoments, resolveCut } from "./preview.ts";
import { loadDecks, snapfileLocales, StudioError } from "./repo.ts";

/** The cue sheet's name, at the root of the previews' folder, beside the locales' previews. */
export const CUE_SHEET = "cue-sheet.txt";

/** How far from the earliest of a moment's frames to the latest its shared time sits. */
const LEAN_LATE = 0.75;

/** One moment of the sheet: the same moment in every preview that shows it, with each one's frame. */
type Row = {
  readonly moment: PreviewMoment;
  readonly frames: { readonly preview: string; readonly frame: number }[];
};

export type CueSheet = {
  /** Where it was written. */
  readonly file: string;
  /** The previews it was resolved from, `<locale> <deck>`. */
  readonly previews: readonly string[];
  /** The previews whose takes are on disk but couldn't be resolved, with why. */
  readonly skipped: readonly string[];
};

/**
 * Writes the cue sheet into `out`, the previews' root, from every preview the takes under `takes`
 * make: each Snapfile locale on each deck with a preview, wherever its takes are on disk.
 */
export function writeCueSheet(options: { readonly takes: string; readonly out: string }): CueSheet {
  const { takes, out } = options;
  const resolved: { label: string; moments: PreviewMoment[] }[] = [];
  const skipped: string[] = [];
  const decks = loadDecks().filter((deck) => deck.preview !== undefined);
  for (const locale of snapfileLocales()) {
    for (const deck of decks) {
      if (!existsSync(path.join(takes, locale, deck.name))) continue;
      try {
        resolved.push({ label: `${locale} ${deck.name}`, moments: previewMoments(resolveCut({ locale, deck, takes })) });
      } catch (error) {
        if (!(error instanceof StudioError)) throw error;
        skipped.push(`${locale} ${deck.name}: ${error.message}`);
      }
    }
  }
  if (resolved.length === 0) throw new StudioError(`no takes under ${shown(takes)} make a preview, so there's no cut to write cues for`);

  const rows = new Map<string, Row>();
  for (const { label, moments } of resolved) {
    for (const moment of moments) {
      const row = rows.get(moment.key) ?? { moment, frames: [] };
      row.frames.push({ preview: label, frame: moment.frame });
      rows.set(moment.key, row);
    }
  }
  const timed = [...rows.values()]
    .map((row) => ({ row, frame: sharedFrame(row.frames.map((entry) => entry.frame)) }))
    .sort((a, b) => a.frame - b.frame);

  const lengths = new Map<string, number>();
  const soundOf = (moment: PreviewMoment) => {
    const name = moment.mark === undefined ? undefined : PREVIEW_MARK_SOUNDS[moment.mark];
    if (name === undefined) return "";
    if (!lengths.has(name)) lengths.set(name, Number.parseFloat(ffprobe(["-show_entries", "format=duration", "-of", "csv=p=0", appSound(name)])));
    return `${name}.m4a, ${(lengths.get(name) as number).toFixed(2)} s`;
  };

  const table = columns(
    ["Time", "Bar:beat", "Frame", "Moment", "Take", "The app's sound"],
    timed.map(({ row, frame }) => {
      const frames = row.frames.map((entry) => entry.frame);
      const [low, high] = [Math.min(...frames), Math.max(...frames)];
      return [
        (frame / PREVIEW_FPS).toFixed(3),
        barBeat(frame),
        low === high ? String(low) : `${low}-${high}`,
        describe(row.moment),
        row.moment.take ?? "",
        soundOf(row.moment),
      ];
    }),
    [true, false, true, false, false, false],
  );

  const previews = resolved.map((preview) => preview.label);
  const differing = timed.filter(({ row }) => new Set(row.frames.map((entry) => entry.frame)).size > 1);
  const missing = timed.filter(({ row }) => row.frames.length < previews.length);
  const samples = PREVIEW_SECONDS * 48_000;

  const lines = [
    "Pixfin App Preview: cue sheet",
    "",
    "The preview's sound is one stereo track that every preview carries, the iPhone's and the iPad's,",
    "in every locale. Make it once, to the moments below, and deliver it as a WAV:",
    "",
    `  - stereo, 48 kHz, ${PREVIEW_SECONDS.toFixed(3)} s long (${samples.toLocaleString("en-US")} samples), starting on the preview's first frame;`,
    "  - mastered to about -16 LUFS integrated, its true peak at or under -1 dBTP: the targets Apple",
    "    sets for sound on its platforms, which leave the preview's AAC encode room;",
    `  - into ${shown(AUDIO)}/, alone there. Every render lays it under every preview, and until`,
    "    it's there they carry a silent track.",
    "",
    `Times are seconds of the preview, which runs at ${PREVIEW_FPS} fps (frame n starts at n/${PREVIEW_FPS} s), and bars and`,
    `beats at ${PREVIEW_TEMPO} BPM, the app's own ${PREVIEW_TEMPO} steps a minute, four beats to a bar. The app's sounds are`,
    `in ${shown(APP_AUDIO)}.`,
    "",
    "Each preview is cut from its own takes, so a moment can land on different frames in different",
    "previews. Its time here then sits three quarters of the way from the earliest to the latest: a",
    "sound heard before its picture is noticed sooner than one heard after it.",
    "",
    `Resolved from the takes for ${listed(previews)}, in ${shown(takes)}.`,
    "",
    ...table.map((line) => `  ${line}`),
  ];
  if (differing.length > 0) {
    lines.push("", "Where the previews show a moment on different frames:", "");
    for (const { row } of differing) {
      const byFrame = new Map<number, string[]>();
      for (const entry of row.frames) byFrame.set(entry.frame, [...(byFrame.get(entry.frame) ?? []), entry.preview]);
      const where = [...byFrame].sort(([a], [b]) => a - b).map(([frame, labels]) => `${frame} in ${listed(labels)}`);
      lines.push(`  ${describe(row.moment)}: ${where.join("; ")}`);
    }
  }
  if (missing.length > 0) {
    lines.push("", "Moments some previews don't show:", "");
    for (const { row } of missing) {
      lines.push(`  ${describe(row.moment)}: only in ${listed(row.frames.map((entry) => entry.preview))}`);
    }
  }
  if (skipped.length > 0) {
    lines.push("", "Takes on disk that make no preview, so left out:", "", ...skipped.map((line) => `  ${line}`));
  }

  mkdirSync(out, { recursive: true });
  const file = path.join(out, CUE_SHEET);
  writeFileSync(file, `${lines.join("\n")}\n`);
  return { file, previews, skipped };
}

/** A moment's one time across previews, as a frame: leaning from the earliest toward the latest. */
function sharedFrame(frames: readonly number[]): number {
  const [low, high] = [Math.min(...frames), Math.max(...frames)];
  return low + LEAN_LATE * (high - low);
}

/** Bars and beats at the tempo, from 1:1: a frame's beat counted exactly, from frames. */
function barBeat(frame: number): string {
  const beats = Math.round(((frame * PREVIEW_TEMPO) / (60 * PREVIEW_FPS)) * 1e6) / 1e6;
  const bar = Math.floor(beats / 4);
  return `${bar + 1}:${(beats - bar * 4 + 1).toFixed(2)}`;
}

/** What happens at a moment, in the sheet's words. */
function describe(moment: PreviewMoment): string {
  switch (moment.kind) {
    case "cut":
      return `cut to ${moment.shot}`;
    case "end":
      return "the end";
    case "unmarked":
      return moment.what ?? "";
    case "mark":
      switch (moment.mark) {
        case "stageUp":
          return moment.detail === undefined ? "a stage-up starts" : `a stage-up to ${moment.detail} starts`;
        case "complete":
          return "the tank completes, its finished screen comes in";
        case "cheer":
          return "the cheer, a loop-the-loop";
        case "scroll":
          return "the Gallery starts scrolling";
        case "planLine":
          return "the plan's line starts to climb to 8,000";
        default:
          return moment.mark ?? "";
      }
  }
}

/** Rows of text in padded columns, the numeric ones right-aligned, under a header and a rule. */
function columns(header: readonly string[], rows: readonly string[][], right: readonly boolean[]): string[] {
  const widths = header.map((title, index) => Math.max(title.length, ...rows.map((row) => (row[index] ?? "").length)));
  const line = (cells: readonly string[]) =>
    cells
      .map((cell, index) => (right[index] ? cell.padStart(widths[index] as number) : cell.padEnd(widths[index] as number)))
      .join("  ")
      .trimEnd();
  return [line(header), line(widths.map((width) => "-".repeat(width))), ...rows.map(line)];
}

/** "a, b and c". */
function listed(items: readonly string[]): string {
  return items.length <= 1 ? (items[0] ?? "") : `${items.slice(0, -1).join(", ")} and ${items.at(-1)}`;
}

/** A path as the sheet prints it: from the repository when it is inside it. */
const shown = (file: string) => (file.startsWith(`${REPO}${path.sep}`) ? path.relative(REPO, file) : file);
