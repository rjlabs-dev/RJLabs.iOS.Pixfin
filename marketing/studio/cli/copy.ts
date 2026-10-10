// The store copy: marketing/studio/copy/<locale>.json, one file per App Store Connect locale.
//
//   {
//     "screenshots": { "01_Walk": "Every walk\n**grows your fish**", ... },
//     "preview": {
//       "walked": "You walked.",
//       "companion": { "app": "Onboarding", "key": "Onboarding.Concept.Tank.Headline" },
//       ...
//     }
//   }
//
// A screenshot's headline is at most two lines (`\n` breaks them; the browser never does)
// with exactly one phrase highlighted between `**`. A preview caption is the same shape with
// at most one highlight, or a quote of the app's own string by its catalog and key, so a
// caption that repeats the app stays word for word what the app says. Keys starting with
// `_` are notes and are ignored. A locale with no file, or a file missing a headline or a
// caption, is an error: nothing ever falls back to English.
//
// This copy is the store's, not the app's, so it never goes into the app's String Catalogs.

import { existsSync, readFileSync } from "node:fs";
import path from "node:path";
import { PREVIEW_CAPTIONS, type PreviewCaption } from "../src/designs.ts";
import type { TextLine, TextRun } from "../src/types.ts";
import { appCatalog, COPY } from "./paths.ts";

type Caption = string | { app: string; key: string };

type CopyFile = {
  screenshots?: Record<string, unknown>;
  preview?: Record<string, unknown>;
};

export type LocaleCopy = {
  readonly headlines: ReadonlyMap<string, TextLine[]>;
  readonly captions: ReadonlyMap<PreviewCaption, TextLine[]>;
};

export type CopyResult = { copy: LocaleCopy | null; problems: string[] };

const CJK = new Set(["ja", "zh-Hans", "zh-Hant"]);
/** The most words an English headline may carry: it has to read at search-result size. */
const ENGLISH_HEADLINE_WORDS = 6;

export const copyFile = (locale: string) => path.join(COPY, `${locale}.json`);

/**
 * One locale's copy, checked: a headline for every frame in `frames`, every preview caption,
 * and every string in the shape above. `problems` lists everything wrong at once, so one run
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
    if (!key.startsWith("_") && key !== "screenshots" && key !== "preview") problem(`unknown key "${key}"`);
  }

  const headlines = new Map<string, TextLine[]>();
  const screenshots = parsed.screenshots ?? {};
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

  const captions = new Map<PreviewCaption, TextLine[]>();
  const preview = parsed.preview ?? {};
  const known = new Set<string>(PREVIEW_CAPTIONS);
  for (const [id, value] of Object.entries(preview)) {
    if (id.startsWith("_")) continue;
    if (!known.has(id)) {
      problem(`preview: unknown caption "${id}" (the timeline's captions are ${PREVIEW_CAPTIONS.join(", ")})`);
      continue;
    }
    const lines = caption(value as Caption, `preview.${id}`, locale, problem);
    if (lines !== null) captions.set(id as PreviewCaption, withHangingMarks(lines, locale));
  }
  for (const id of PREVIEW_CAPTIONS) {
    if (!(id in preview)) problem(`preview: no caption "${id}"`);
  }

  return { copy: problems.length === 0 ? { headlines, captions } : null, problems };
}

function caption(value: Caption, where: string, locale: string, problem: (message: string) => void) {
  if (typeof value === "string") {
    return displayText(value, where, locale, problem, { highlights: "at most one" });
  }
  if (value === null || typeof value !== "object" || typeof value.app !== "string" || typeof value.key !== "string") {
    problem(`${where}: a caption is a string, or { "app": "<target>", "key": "<catalog key>" }`);
    return null;
  }
  const quoted = appString(value.app, value.key, locale);
  if (typeof quoted !== "string") {
    problem(`${where}: ${quoted.problem}`);
    return null;
  }
  // The app's words, verbatim: no highlight, and no store-copy rules applied to them.
  return lines(quoted, where, problem, 2) ?? null;
}

/**
 * How far a line-final full-width mark is pulled in, in ems, by language: about the blank its
 * glyph leaves after its ink. The copy keeps marks off its own line ends, but a caption quoting
 * the app quotes its marks too ("もっと歩こう。", "多走一点，"), and a centred line ending on one
 * sits left of centre by half that blank: a 。or ，sits in the left half of its em box in
 * Japanese and Simplified Chinese type, and in the middle in Taiwan's. Measured in the studio's
 * own headless Chrome at the captions' size, the quoted lines sat 25 to 31 px left of the
 * iPhone preview's centre in ja and zh-Hans and 16 px in zh-Hant; pulled in by these, within 4.
 */
const MARK_TRIM: Readonly<Record<string, number>> = { ja: 0.5, "zh-Hans": 0.55, "zh-Hant": 0.33 };
const FULL_WIDTH_MARKS = "。，、．！？：；";

/** The lines with a line-final full-width mark split into a run of its own, pulled in (`MARK_TRIM`). */
export function withHangingMarks(lines: TextLine[], locale: string): TextLine[] {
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
export function displayText(
  value: string,
  where: string,
  locale: string,
  problem: (message: string) => void,
  { highlights }: { highlights: "one" | "at most one" },
): TextLine[] | null {
  const parsed = lines(value, where, problem, 2);
  if (parsed === undefined) return null;

  const highlighted = parsed.flat().filter((run) => run.highlight).length;
  if (highlights === "one" && highlighted !== 1) {
    problem(`${where}: highlight exactly one phrase with **...** (found ${highlighted})`);
    return null;
  }
  if (highlights === "at most one" && highlighted > 1) {
    problem(`${where}: highlight at most one phrase (found ${highlighted})`);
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

type Catalog = {
  strings?: Record<
    string,
    { localizations?: Record<string, { stringUnit?: { state?: string; value?: string }; variations?: unknown }> }
  >;
};

const catalogs = new Map<string, Catalog | null>();

/**
 * The app's own string for `key` in `target`'s String Catalog, in the language iOS shows
 * `locale` in: the locale itself, else its language (de-DE reads `de`, pt-BR reads `pt`).
 * The two Chinese scripts only ever match themselves, as iOS never falls back between them.
 */
export function appString(target: string, key: string, locale: string): string | { problem: string } {
  const file = appCatalog(target);
  if (!catalogs.has(file)) {
    catalogs.set(file, existsSync(file) ? (JSON.parse(readFileSync(file, "utf8")) as Catalog) : null);
  }
  const catalog = catalogs.get(file);
  if (!catalog) return { problem: `no String Catalog for the app target "${target}" (${file})` };
  const entry = catalog.strings?.[key];
  if (!entry) return { problem: `"${key}" isn't in ${target}'s String Catalog` };

  const language = locale.split("-")[0] as string;
  const candidates = locale.startsWith("zh") ? [locale] : [locale, language];
  const found = candidates.map((code) => entry.localizations?.[code]).find((value) => value !== undefined);
  if (!found) return { problem: `"${key}" has no ${candidates.join(" or ")} string in ${target}'s catalog` };
  if (found.variations) return { problem: `"${key}" varies by plural or device; quote a plain string` };
  const unit = found.stringUnit;
  if (!unit?.value || unit.state !== "translated") {
    return { problem: `"${key}" isn't translated for ${locale} in ${target}'s catalog` };
  }
  if (/%(\d+\$)?[@dilfsux]|%ll[du]/.test(unit.value)) {
    return { problem: `"${key}" is a format string; quote a plain one` };
  }
  return unit.value;
}
