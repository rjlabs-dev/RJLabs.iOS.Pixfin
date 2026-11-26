// Pixfin's line in frame 2's speech bubble, read from the app's own Diver String Catalog, so the
// bubble says what the app says on the tank in the phone, in every language: the first sentence of
// its hello's opening ("Day 4 with Goldie!") and the projection that follows it ("Keep it up and
// Goldie reaches the next stage tomorrow."). The store copy never carries it.

import { readFileSync } from "node:fs";
import { DIVER_CATALOG } from "./paths.ts";
import { StudioError } from "./repo.ts";

/** The capture's tank, as `AppLaunch` seeds it for 02_Grow: Goldie on Day 4, a stage due tomorrow. */
export const BUBBLE_TANK = { name: "Goldie", day: 4 } as const;

const OPENING = "Day %lld with %@! Stage: %@.";
const PROJECTION = "Keep it up and %@ reaches the next stage %@.";
const TOMORROW = "Diver.Projection.Tomorrow";

type Catalog = { strings: Record<string, { localizations?: Record<string, { stringUnit?: { value?: string } }> }> };

let catalog: Catalog | null = null;
const read = () => (catalog ??= JSON.parse(readFileSync(DIVER_CATALOG, "utf8")) as Catalog);

/**
 * The catalog's languages to try for an App Store Connect locale, most specific first: the code
 * itself (`en-GB`, `fr-CA`, `zh-Hans`), then its language (`de-DE` is the catalog's `de`, `pt-BR`
 * its `pt`), then the source language as iOS would fall back.
 */
const candidates = (locale: string) => [locale, locale.split("-")[0] as string, "en"];

function value(key: string, locale: string): string {
  const entry = read().strings[key];
  if (entry === undefined) throw new StudioError(`The Diver catalog has no "${key}" (${DIVER_CATALOG})`);
  for (const language of candidates(locale)) {
    const found = entry.localizations?.[language]?.stringUnit?.value;
    if (found) return found;
  }
  return key;
}

/** A format string filled with `args`, positional (`%2$@`) or in order (`%@`, `%lld`). */
function format(template: string, args: readonly string[]): string {
  let next = 0;
  return template.replace(/%(?:(\d+)\$)?(lld|@|d)/g, (_, position: string | undefined) => {
    const index = position === undefined ? next++ : Number(position) - 1;
    return args[index] ?? "";
  });
}

/** The bubble's line for `locale`. Fails by name when the opening has no first sentence to take. */
export function bubbleLine(locale: string): string {
  const opening = format(value(OPENING, locale), [String(BUBBLE_TANK.day), BUBBLE_TANK.name, ""]);
  const end = opening.search(/[!！]/);
  if (end < 0) throw new StudioError(`${locale}: the Diver catalog's "${OPENING}" has no "!" to end its first sentence at`);
  const projection = format(value(PROJECTION, locale), [BUBBLE_TANK.name, value(TOMORROW, locale)]);
  const spaced = !["ja", "zh-Hans", "zh-Hant"].includes(locale);
  return `${opening.slice(0, end + 1)}${spaced ? " " : ""}${projection}`;
}
