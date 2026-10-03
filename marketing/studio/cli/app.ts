// What the take recorder reads out of the app's own sources rather than restating: the launch
// keys the app understands, the video shots it seeds, each language's launch arguments, and the
// marks it writes while a take is recorded.

import { readFileSync } from "node:fs";
import path from "node:path";
import { LAUNCH_VOCABULARY, TAKE_MARKS_SOURCE } from "./paths.ts";
import { StudioError } from "./repo.ts";

/** A language's launch arguments, as `VideoLocale` gives them. */
export type VideoLocale = {
  /** Its raw value: the localization the app resolves (`en`, `zh-Hans`). */
  readonly code: string;
  /** `-AppleLanguages`: the localization, written as the plist array the argument takes. */
  readonly language: string;
  /** `-AppleLocale`: the region numbers, dates and weekdays follow. */
  readonly region: string;
};

export type LaunchVocabulary = {
  /** Every `UITestLaunchArgument` and `UITestLaunchValue` raw value. */
  readonly keys: ReadonlySet<string>;
  /** Every `VideoShot` raw value. */
  readonly shots: ReadonlySet<string>;
  /** `VideoLocale`, by its raw value: a language code (`en`, `zh-Hans`). */
  readonly locales: ReadonlyMap<string, VideoLocale>;
};

/** The body of a Swift `enum`, between its braces, with whole-line comments dropped. */
function enumBody(source: string, name: string, file: string): string {
  const start = new RegExp(`\\benum ${name}\\b[^{]*\\{`).exec(source);
  if (!start) throw new StudioError(`${file} has no enum ${name}.`);
  // Whole-line comments only: they're where braces turn up in prose (a JSON sample in a doc
  // comment), and no case line carries a trailing one.
  const rest = source
    .slice(start.index + start[0].length)
    .split("\n")
    .filter((line) => !/^\s*\/\//.test(line))
    .join("\n");
  let depth = 1;
  for (let index = 0; index < rest.length; index++) {
    if (rest[index] === "{") depth++;
    else if (rest[index] === "}" && --depth === 0) return rest.slice(0, index);
  }
  throw new StudioError(`${file}: enum ${name} never closes.`);
}

/** A `String` enum's raw values: `case name = "value"`, or the name itself where none is given. */
function rawValues(body: string): string[] {
  return [...body.matchAll(/^\s*case (\w+)(?:\s*=\s*"([^"]+)")?\s*$/gm)].map((match) => match[2] ?? (match[1] as string));
}

export function launchVocabulary(): LaunchVocabulary {
  const source = readFileSync(LAUNCH_VOCABULARY, "utf8");
  const body = (name: string) => enumBody(source, name, LAUNCH_VOCABULARY);
  const keys = new Set([...rawValues(body("UITestLaunchArgument")), ...rawValues(body("UITestLaunchValue"))]);
  const shots = new Set(rawValues(body("VideoShot")));

  const localeBody = body("VideoLocale");
  const codes = new Map([...localeBody.matchAll(/^\s*case (\w+) = "([^"]+)"\s*$/gm)].map((match) => [match[1] as string, match[2] as string]));
  const locales = new Map<string, VideoLocale>();
  for (const [, caseName, region] of localeBody.matchAll(/case \.(\w+):\s*return "([^"]+)"/g)) {
    const code = codes.get(caseName as string);
    if (code !== undefined) locales.set(code, { code, language: `(${code})`, region: region as string });
  }
  if (keys.size === 0 || shots.size === 0 || locales.size === 0 || locales.size !== codes.size) {
    throw new StudioError(`Couldn't read the launch vocabulary out of ${LAUNCH_VOCABULARY}.`);
  }
  return { keys, shots, locales };
}

/** The marks the app writes while a take is recorded: `TakeMark`'s cases. */
export function takeMarks(): ReadonlySet<string> {
  const marks = new Set(rawValues(enumBody(readFileSync(TAKE_MARKS_SOURCE, "utf8"), "TakeMark", TAKE_MARKS_SOURCE)));
  if (marks.size === 0) throw new StudioError(`Couldn't read TakeMark's cases out of ${TAKE_MARKS_SOURCE}.`);
  return marks;
}

/**
 * Where in its data container the app writes a take's marks: `TakeMarks.file`, a file in its
 * caches directory, which is the container's Library/Caches.
 */
export function takeMarksFile(): string {
  const name = /URL\.cachesDirectory\.appending\(path: "([^"]+)"\)/.exec(readFileSync(TAKE_MARKS_SOURCE, "utf8"))?.[1];
  if (name === undefined) throw new StudioError(`Couldn't read where TakeMarks writes out of ${TAKE_MARKS_SOURCE}.`);
  return path.join("Library", "Caches", name);
}

/**
 * The launch arguments for a Snapfile locale (an App Store Connect code): the `VideoLocale`
 * whose code is the locale itself (`zh-Hans`, `it`) or its language half (`en-US` is `en`).
 */
export function videoLocaleFor(locale: string, vocabulary: LaunchVocabulary): VideoLocale {
  const match = vocabulary.locales.get(locale) ?? vocabulary.locales.get(locale.split("-")[0] as string);
  if (!match) {
    throw new StudioError(
      `VideoLocale has no language for ${locale}. It has ${[...vocabulary.locales.keys()].join(", ")}.`,
    );
  }
  return match;
}
