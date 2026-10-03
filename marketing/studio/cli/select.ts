// The selectors the fastlane lanes already take, matched as loosely as they match there:
// a locale by its App Store Connect code or its language half, a deck by its folder name,
// a frame by its number, its label or its full name (`01`, `1`, `Walk`, `01_Walk`).

import { type Deck, StudioError } from "./repo.ts";

const normalize = (value: string) => value.toLowerCase().replace(/[^a-z0-9]/g, "");

export const splitList = (value: string | undefined) =>
  value === undefined ? null : value.split(",").map((item) => item.trim()).filter(Boolean);

export function selectLocales(queries: string[] | null, available: string[]): string[] {
  if (queries === null) return available;
  const chosen = queries.flatMap((query) => {
    const key = normalize(query);
    const matches = available.filter(
      (locale) => normalize(locale) === key || normalize(locale.split("-")[0] as string) === key,
    );
    if (matches.length === 0) throw new StudioError(`Unknown locale "${query}". Available: ${available.join(", ")}`);
    // `zh` matches both scripts, which iOS never falls back between: make the caller pick.
    if (matches.length > 1) {
      throw new StudioError(`Locale "${query}" is ambiguous - it matches ${matches.join(" and ")}. Pass the full code.`);
    }
    return matches;
  });
  return available.filter((locale) => chosen.includes(locale));
}

export function selectDecks(queries: string[] | null, decks: Deck[]): Deck[] {
  if (queries === null) return decks;
  const chosen = queries.map((query) => {
    const match = decks.find((deck) => normalize(deck.name) === normalize(query));
    if (!match) throw new StudioError(`Unknown device "${query}". Available: ${decks.map((deck) => deck.name).join(", ")}`);
    return match;
  });
  return decks.filter((deck) => chosen.includes(deck));
}

/** Whether `query` names `frame` (`01_Walk`): its number, the number unpadded, its label or itself. */
export function frameMatches(query: string, frame: string): boolean {
  const [number = "", label = ""] = frame.split("_", 2);
  const key = normalize(query);
  return [frame, number, String(Number(number)), label].some((candidate) => normalize(candidate) === key);
}

/** Fails on a frame query that names nothing the run could make. */
export function checkFrameQueries(queries: string[] | null, frames: Iterable<string>) {
  if (queries === null) return;
  const known = [...new Set(frames)].sort();
  for (const query of queries) {
    if (!known.some((frame) => frameMatches(query, frame))) {
      throw new StudioError(`Unknown frame "${query}". Available: ${known.join(", ") || "none"}`);
    }
  }
}
