// The store copy: marketing/studio/copy/<locale>.json, one file per App Store Connect locale.
//
//   {
//     "screenshots": { "01_Walk": "Every walk\n**grows your fish**", ... },
//     "creative": { "headline": "A little fish.\n**A reason to walk.**", "caption": "Your steps\n**help it grow.**" }
//   }
//
// A screenshot's headline is at most two lines (`\n` breaks them; the browser never does)
// with exactly one phrase highlighted between `**`. Keys starting with `_` are notes and are
// ignored. A locale with no file, or a file missing a headline, is an error: nothing ever falls
// back to English.
//
// This copy is the store's, not the app's, so it never goes into the app's String Catalogs.

import { existsSync, readFileSync } from "node:fs";
import path from "node:path";
import type { TextLine, TextRun, WalkProgressLabels } from "../src/types.ts";
import { COPY } from "./paths.ts";

type CopyFile = {
  screenshots?: Record<string, unknown>;
  creative?: Record<string, unknown>;
};

export type LocaleCopy = {
  readonly headlines: ReadonlyMap<string, TextLine[]>;
  readonly creative: { readonly headline: TextLine[]; readonly caption: TextLine[]; readonly showGrowth: boolean };
  readonly walkProgress: WalkProgressLabels | null;
};

export type CopyResult = { copy: LocaleCopy | null; problems: string[] };

const CJK = new Set(["ja", "zh-Hans", "zh-Hant"]);
/** The most words an English headline may carry: it has to read at search-result size. */
const ENGLISH_HEADLINE_WORDS = 6;

export const copyFile = (locale: string) => path.join(COPY, `${locale}.json`);

/**
 * One locale's copy, checked: a headline for every frame in `frames`, and every
 * string in the shape above. `problems` lists everything wrong at once, so one run
 * reports them all.
 */
export function loadCopy(locale: string, frames: readonly string[]): CopyResult {
  const file = copyFile(locale);
  const label = path.relative(path.dirname(COPY), file);
  const problems: string[] = [];
  const problem = (message: string) => problems.push(`${label}: ${message}`);

  if (!existsSync(file)) {
    return { copy: null, problems: [`${label}: missing - every locale needs its own copy, nothing falls back to English`] };
  }
  let parsed: CopyFile;
  try {
    parsed = JSON.parse(readFileSync(file, "utf8")) as CopyFile;
  } catch (error) {
    return { copy: null, problems: [`${label}: not valid JSON (${(error as Error).message})`] };
  }

  for (const key of Object.keys(parsed)) {
    if (!key.startsWith("_") && key !== "screenshots" && key !== "creative") problem(`unknown key "${key}"`);
  }

  const headlines = new Map<string, TextLine[]>();
  const screenshots = parsed.screenshots ?? {};
  const progressLabels = screenshots._walkProgress;
  let walkProgress: WalkProgressLabels | null = null;
  if (progressLabels !== undefined) {
    if (
      Array.isArray(progressLabels) &&
      progressLabels.length === 3 &&
      progressLabels.every((label) => typeof label === "string" && label.trim() !== "" && !label.includes("\n"))
    ) {
      const [before, steps, after] = progressLabels;
      walkProgress = { before, steps, after };
    } else {
      problem("screenshots._walkProgress: expected three single-line labels for the first day, steps today, and the current day");
    }
  }
  for (const [frame, value] of Object.entries(screenshots)) {
    if (frame.startsWith("_")) continue;
    if (!/^\d{2}_[A-Za-z0-9]+$/.test(frame)) {
      problem(`screenshots: "${frame}" isn't a frame name (NN_Name)`);
      continue;
    }
    if (typeof value !== "string") {
      problem(`screenshots.${frame}: a headline is a string`);
      continue;
    }
    const lines = displayText(value, `screenshots.${frame}`, locale, problem, { highlights: "one" });
    if (lines === null) continue;
    if (locale === "en-US") {
      const words = value.split(/\s+/).filter((word) => /[\p{L}\p{N}]/u.test(word)).length;
      if (words > ENGLISH_HEADLINE_WORDS) {
        problem(`screenshots.${frame}: ${words} words; an English headline takes at most ${ENGLISH_HEADLINE_WORDS}`);
      }
    }
    headlines.set(frame, withHangingMarks(lines, locale));
  }
  for (const frame of frames) {
    if (!headlines.has(frame) && !(frame in screenshots)) problem(`screenshots: no headline for ${frame}`);
  }

  const creative = parsed.creative ?? {};
  for (const key of Object.keys(creative)) {
    if (!key.startsWith("_") && key !== "headline" && key !== "caption" && key !== "showGrowth") {
      problem(`creative: unknown key "${key}"`);
    }
  }
  if (creative.showGrowth !== undefined && typeof creative.showGrowth !== "boolean") {
    problem("creative.showGrowth: expected true or false");
  }
  const readCreative = (key: "headline" | "caption") => {
    const value = creative[key];
    if (typeof value !== "string") {
      problem(`creative.${key}: every locale needs its own string`);
      return null;
    }
    return displayText(value, `creative.${key}`, locale, problem, { highlights: "one" });
  };
  const headline = readCreative("headline");
  const caption = readCreative("caption");
  return {
    copy: problems.length === 0 && headline !== null && caption !== null
      ? { headlines, creative: { headline, caption, showGrowth: creative.showGrowth === true }, walkProgress }
      : null,
    problems,
  };
}

/**
 * How far a line-final full-width mark is pulled in, in ems, by language: about the blank its
 * glyph leaves after its ink. The copy keeps marks off its own line ends, but a centred line ending
 * on one sits left of centre by half that blank: a 。or ，sits in the left half of its em box in
 * Japanese and Simplified Chinese type, and in the middle in Taiwan's.
 */
const MARK_TRIM: Readonly<Record<string, number>> = { ja: 0.5, "zh-Hans": 0.55, "zh-Hant": 0.33 };
const FULL_WIDTH_MARKS = "。，、．！？：；";

/** The lines with a line-final full-width mark split into a run of its own, pulled in (`MARK_TRIM`). */
function withHangingMarks(lines: TextLine[], locale: string): TextLine[] {
  const trim = MARK_TRIM[locale];
  if (trim === undefined) return lines;
  return lines.map((line) => {
    const last = line.at(-1);
    const mark = last?.text.slice(-1) ?? "";
    if (last === undefined || mark === "" || !FULL_WIDTH_MARKS.includes(mark)) return line;
    const head = last.text.slice(0, -1);
    const pulled: TextRun = { text: mark, highlight: last.highlight, trim };
    return [...line.slice(0, -1), ...(head === "" ? [] : [{ ...last, text: head }]), pulled];
  });
}

/** Parse display copy into lines of runs, checking the shape every locale shares. */
function displayText(
  value: string,
  where: string,
  locale: string,
  problem: (message: string) => void,
  { highlights }: { highlights: "one" },
): TextLine[] | null {
  const parsed = lines(value, where, problem, 2);
  if (parsed === undefined) return null;

  const highlighted = parsed.flat().filter((run) => run.highlight).length;
  if (highlights === "one" && highlighted !== 1) {
    problem(`${where}: highlight exactly one phrase with **...** (found ${highlighted})`);
    return null;
  }

  // Spaced hyphens, never em dashes (U+2014); the doubled CJK dash and the German spaced
  // dash (U+2013) are the two exceptions.
  const withoutCjkDashes = CJK.has(locale) ? value.replaceAll("\u2014\u2014", "") : value;
  if (withoutCjkDashes.includes("\u2014")) problem(`${where}: an em dash; use a spaced hyphen`);
  if (value.includes("\u2013") && locale !== "de-DE") problem(`${where}: an en dash; use a spaced hyphen`);
  return parsed;
}

/** Split into lines and runs. `undefined` when the shape is wrong (already reported). */
function lines(value: string, where: string, problem: (message: string) => void, most: number) {
  const raw = value.split("\n");
  if (raw.length > most) {
    problem(`${where}: ${raw.length} lines; at most ${most}`);
    return undefined;
  }
  const result: TextLine[] = [];
  for (const line of raw) {
    if (line.trim() === "") {
      problem(`${where}: an empty line`);
      return undefined;
    }
    if (line !== line.trim()) {
      problem(`${where}: "${line}" starts or ends with a space`);
      return undefined;
    }
    // Splitting on ** leaves the highlighted runs at the odd indices.
    const parts = line.split("**");
    if (parts.length % 2 === 0) {
      problem(`${where}: an unclosed ** in "${line}"`);
      return undefined;
    }
    const runs: TextRun[] = parts.map((text, index) => ({ text, highlight: index % 2 === 1 }));
    if (runs.some((run) => run.highlight && run.text.trim() === "")) {
      problem(`${where}: an empty highlight in "${line}"`);
      return undefined;
    }
    result.push(runs.filter((run) => run.text !== ""));
  }
  return result;
}
