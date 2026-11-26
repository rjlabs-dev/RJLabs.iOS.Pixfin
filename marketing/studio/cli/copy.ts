// The store copy: marketing/studio/copy/<locale>.json, one file per App Store Connect locale.
//
//   {
//     "screenshots": {
//       "01_Walk": "Walk **more**\n*with* Pixfin",
//       ...
//       "_healthCaption": "Pixfin counts your steps\nfrom Apple Health"
//     },
//     "header": "A step counter with a pet fish."
//   }
//
// A screenshot's headline is at most two lines (`\n` breaks them; the browser never does) with
// exactly one phrase highlighted between `**`, which the deck marks with a hand-drawn ink circle
// or underline, and at most one small italic aside between single `*` (frame 1's "with").
// `_healthCaption` is frame 7's caption under the Apple Health badge, at most two lines, plain.
// `header` is the product page header's one line, plain. Other keys starting with `_` are notes
// and are ignored. A locale with no file, or a file missing anything, is an error: nothing ever
// falls back to English.
//
// This copy is the store's, not the app's, so it never goes into the app's String Catalogs.
// Pixfin's speech bubble is not in it: that line is the app's own (cli/diver.ts).

import { existsSync, readFileSync } from "node:fs";
import path from "node:path";
import type { TextLine, TextRun } from "../src/types.ts";
import { COPY } from "./paths.ts";

type CopyFile = {
  screenshots?: Record<string, unknown>;
  header?: unknown;
};

export type LocaleCopy = {
  readonly headlines: ReadonlyMap<string, TextLine[]>;
  /** Frame 7's caption under the badge, a line a string. */
  readonly healthCaption: readonly string[];
  /** The header's one line. */
  readonly header: TextLine[];
};

export type CopyResult = { copy: LocaleCopy | null; problems: string[] };

const CJK = new Set(["ja", "zh-Hans", "zh-Hant"]);
/**
 * The most words an English headline may carry: it has to read at search-result size. Seven, for
 * frame 6's "On your Home Screen. / On your wrist.", whose two halves only read as a pair whole.
 */
const ENGLISH_HEADLINE_WORDS = 7;

export const copyFile = (locale: string) => path.join(COPY, `${locale}.json`);

/**
 * One locale's copy, checked: a headline for every frame in `frames`, the caption and the header,
 * every string in the shape above. `problems` lists everything wrong at once.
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
    if (!key.startsWith("_") && key !== "screenshots" && key !== "header") problem(`unknown key "${key}"`);
  }

  const headlines = new Map<string, TextLine[]>();
  const screenshots = parsed.screenshots ?? {};
  for (const [frame, value] of Object.entries(screenshots)) {
    if (frame.startsWith("_")) {
      if (frame !== "_healthCaption" && frame !== "_comment") problem(`screenshots: unknown note "${frame}"`);
      continue;
    }
    if (!/^\d{2}_[A-Za-z0-9]+$/.test(frame)) {
      problem(`screenshots: "${frame}" isn't a frame name (NN_Name)`);
      continue;
    }
    if (!frames.includes(frame)) {
      problem(`screenshots: no design draws "${frame}"`);
      continue;
    }
    if (typeof value !== "string") {
      problem(`screenshots.${frame}: a headline is a string`);
      continue;
    }
    const lines = displayText(value, `screenshots.${frame}`, locale, problem, { highlights: 1, lines: 2 });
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

  let healthCaption: string[] | null = null;
  const caption = screenshots._healthCaption;
  if (typeof caption !== "string") {
    problem("screenshots._healthCaption: frame 7's caption, a string, is missing");
  } else {
    const lines = displayText(caption, "screenshots._healthCaption", locale, problem, { highlights: 0, lines: 2 });
    if (lines !== null) healthCaption = lines.map((line) => line.map((run) => run.text).join(""));
  }

  let header: TextLine[] | null = null;
  if (typeof parsed.header !== "string") {
    problem("header: the product page header's line, a string, is missing");
  } else {
    header = displayText(parsed.header, "header", locale, problem, { highlights: 0, lines: 1 });
    if (header !== null) header = withHangingMarks(header, locale);
  }

  return {
    copy: problems.length === 0 && healthCaption !== null && header !== null ? { headlines, healthCaption, header } : null,
    problems,
  };
}

/**
 * How far a line-final full-width mark is pulled in, in ems, by language: about the blank its
 * glyph leaves after its ink. A centred line ending on one sits left of centre by half that blank:
 * a 。or ，sits in the left half of its em box in Japanese and Simplified Chinese type, and in the
 * middle in Taiwan's.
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
  { highlights, lines: most }: { highlights: 0 | 1; lines: number },
): TextLine[] | null {
  const parsed = lines(value, where, problem, most);
  if (parsed === undefined) return null;

  const highlighted = parsed.flat().filter((run) => run.highlight).length;
  if (highlighted !== highlights) {
    problem(
      highlights === 1
        ? `${where}: highlight exactly one phrase with **...** (found ${highlighted})`
        : `${where}: takes no highlight (found ${highlighted})`,
    );
    return null;
  }
  const asides = parsed.flat().filter((run) => run.aside).length;
  if (asides > (highlights === 1 ? 1 : 0)) problem(`${where}: ${asides} italic asides (*...*); a headline takes at most one`);

  // Spaced hyphens, never em dashes (U+2014); the doubled CJK dash and the German spaced
  // dash (U+2013) are the two exceptions.
  const withoutCjkDashes = CJK.has(locale) ? value.replaceAll("——", "") : value;
  if (withoutCjkDashes.includes("—")) problem(`${where}: an em dash; use a spaced hyphen`);
  if (value.includes("–") && locale !== "de-DE") problem(`${where}: an en dash; use a spaced hyphen`);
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
    // Splitting on ** leaves the highlighted runs at the odd indices; a plain run's single *
    // pairs then mark its asides at their odd indices.
    const parts = line.split("**");
    if (parts.length % 2 === 0) {
      problem(`${where}: an unclosed ** in "${line}"`);
      return undefined;
    }
    const runs: TextRun[] = [];
    for (const [index, text] of parts.entries()) {
      if (index % 2 === 1) {
        if (text.trim() === "" || text.includes("*")) {
          problem(`${where}: an empty or nested highlight in "${line}"`);
          return undefined;
        }
        runs.push({ text, highlight: true });
        continue;
      }
      const pieces = text.split("*");
      if (pieces.length % 2 === 0) {
        problem(`${where}: an unclosed * in "${line}"`);
        return undefined;
      }
      for (const [pieceIndex, piece] of pieces.entries()) {
        if (pieceIndex % 2 === 1 && piece.trim() === "") {
          problem(`${where}: an empty aside in "${line}"`);
          return undefined;
        }
        runs.push(pieceIndex % 2 === 1 ? { text: piece, highlight: false, aside: true } : { text: piece, highlight: false });
      }
    }
    result.push(runs.filter((run) => run.text !== ""));
  }
  return result;
}
