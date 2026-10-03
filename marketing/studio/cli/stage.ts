// Staging: everything the bundle draws, gathered in one folder Remotion can serve.
//
// Remotion loads files over HTTP from its public folder, so a capture on disk can't be
// handed to it as a file:// path. A stage folder holds a `public/` with the captures each
// asset draws, hard-linked rather than copied from fastlane/screenshots, and `stage.json`:
// every asset with its props resolved here, in Node, from the captures, the copy and the
// app's colorsets. The bundle imports stage.json through the `@stage` alias, so Remotion
// Studio and a render read exactly the same data.
//
// Studio and renders stage into separate folders, so a render never rewrites what a
// running Studio is showing.

import { copyFileSync, existsSync, linkSync, mkdirSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";
import { APPEARANCE, SCREENSHOT_DESIGNS } from "../src/designs.ts";
import type { ScreenshotStill, StageData } from "../src/types.ts";
import { waterStops } from "./colors.ts";
import { loadCopy, type LocaleCopy } from "./copy.ts";
import { type Deck, framesIn, StudioError } from "./repo.ts";
import { checkFrameQueries, frameMatches } from "./select.ts";

export type StageMode = "studio" | "render";

export type StageOptions = {
  /** Studio stages everything it can draw and notes the rest; a render fails on any problem. */
  readonly mode: StageMode;
  readonly locales: readonly string[];
  readonly decks: readonly Deck[];
  readonly frameQueries: readonly string[] | null;
  /** The captures root: <locale>/<deck>/NN_Name.png. */
  readonly captures: string;
  readonly dir: string;
};

export type StagedScreenshot = {
  readonly still: ScreenshotStill;
  readonly locale: string;
  readonly deck: Deck;
  /** The capture it draws, which is a stand-in's while the frame's own isn't on disk. */
  readonly source: string;
};

export type Passthrough = { readonly locale: string; readonly deck: Deck; readonly frame: string; readonly source: string };

/** An output folder the run owns, with every frame it should hold when the run is done. */
export type OwnedDeck = { readonly locale: string; readonly deck: Deck; readonly keep: ReadonlySet<string> };

export type Stage = {
  readonly dir: string;
  readonly screenshots: readonly StagedScreenshot[];
  readonly passthrough: readonly Passthrough[];
  readonly owned: readonly OwnedDeck[];
  /** What stops a render. */
  readonly problems: readonly string[];
  /** What a run reports and carries on past. */
  readonly notes: readonly string[];
};

export function stage(options: StageOptions): Stage {
  const { mode, decks, frameQueries, captures, dir } = options;
  const problems: string[] = [];
  const notes: string[] = [];
  const screenshots: StagedScreenshot[] = [];
  const passthrough: Passthrough[] = [];
  const owned: OwnedDeck[] = [];
  // Tallies, reported once at the end rather than once per locale and deck.
  const undesigned = new Map<string, number>();
  const uncaptured = new Map<string, number>();
  const standIns = new Map<string, number>();
  const tally = (counts: Map<string, number>, key: string) => counts.set(key, (counts.get(key) ?? 0) + 1);
  const designedFrames = SCREENSHOT_DESIGNS.map((design) => design.frame);
  const wanted = (frame: string) => frameQueries === null || frameQueries.some((query) => frameMatches(query, frame));

  const water = new Map<string, readonly string[] | null>();
  const waterFor = (family: string) => {
    if (!water.has(family)) {
      try {
        water.set(family, waterStops(family, APPEARANCE));
      } catch (error) {
        problems.push((error as Error).message);
        water.set(family, null);
      }
    }
    return water.get(family) ?? null;
  };

  // Every frame a query could name, so a typo fails rather than quietly rendering nothing.
  const nameable = new Set<string>(designedFrames);
  for (const locale of options.locales) {
    for (const deck of decks) {
      if (deck.frame === null) for (const frame of framesIn(path.join(captures, locale, deck.name))) nameable.add(frame);
    }
  }
  checkFrameQueries(frameQueries ? [...frameQueries] : null, nameable);

  for (const locale of options.locales) {
    const localeDir = path.join(captures, locale);
    if (!existsSync(localeDir)) {
      (mode === "render" ? problems : notes).push(`${locale}: no captures at ${localeDir} - run \`fastlane screenshots\``);
      continue;
    }

    let copy: LocaleCopy | null | undefined;
    const copyOnce = () => {
      if (copy === undefined) {
        const result = loadCopy(locale, designedFrames);
        copy = result.copy;
        if (mode === "render") problems.push(...result.problems);
        else if (result.problems.length > 0) notes.push(`${locale}: skipped - ${result.problems.join("; ")}`);
      }
      return copy;
    };

    for (const deck of decks) {
      const deckDir = path.join(localeDir, deck.name);
      const onDisk = framesIn(deckDir);
      if (onDisk.length === 0) continue;

      if (deck.frame === null) {
        owned.push({ locale, deck, keep: new Set(onDisk) });
        for (const frame of onDisk) {
          if (wanted(frame)) passthrough.push({ locale, deck, frame, source: path.join(deckDir, `${frame}.png`) });
        }
        continue;
      }

      const keep = new Set<string>();
      const used = new Set<string>();
      for (const design of SCREENSHOT_DESIGNS) {
        const capture = [design.frame, design.standIn].find((name) => name !== undefined && onDisk.includes(name));
        if (capture === undefined) {
          if (wanted(design.frame)) tally(uncaptured, design.frame);
          continue;
        }
        used.add(capture);
        const lines = copyOnce()?.headlines.get(design.frame);
        const stops = waterFor(design.water);
        if (lines === undefined || stops === null) continue;
        keep.add(design.frame);
        if (!wanted(design.frame)) continue;
        if (capture !== design.frame) tally(standIns, `${design.frame} draws the stand-in capture ${capture}`);
        const [width, height] = deck.screenshot;
        screenshots.push({
          locale,
          deck,
          source: path.join(deckDir, `${capture}.png`),
          still: {
            id: compositionId(locale, deck.name, design.frame),
            width,
            height,
            props: {
              locale,
              deck: deck.name,
              frame: design.frame,
              capture: `captures/${locale}/${deck.name}/${capture}.png`,
              device: deck.frame,
              headline: lines,
              water: stops,
            },
          },
        });
      }
      for (const frame of onDisk) if (!used.has(frame)) tally(undesigned, frame);
      owned.push({ locale, deck, keep });
    }
  }

  const counted = (counts: Map<string, number>) => [...counts].map(([key, count]) => `${key} (${count}x)`).join(", ");
  if (standIns.size > 0) notes.push(`Stand-ins: ${counted(standIns)}`);
  if (undesigned.size > 0) notes.push(`Captured with no design, so skipped: ${counted(undesigned)}`);
  if (uncaptured.size > 0) notes.push(`Designed but not captured yet: ${counted(uncaptured)}`);

  write(dir, screenshots);
  return { dir, screenshots, passthrough, owned, problems, notes };
}

/** A Remotion composition id: letters, digits and hyphens only. */
export const compositionId = (locale: string, deck: string, frame: string) =>
  `${locale}-${deck}-${frame}`.replace(/[^A-Za-z0-9-]/g, "-");

function write(dir: string, screenshots: readonly StagedScreenshot[]) {
  rmSync(dir, { recursive: true, force: true });
  const publicDir = path.join(dir, "public");
  mkdirSync(publicDir, { recursive: true });
  for (const { still, source } of screenshots) {
    const target = path.join(publicDir, still.props.capture);
    if (existsSync(target)) continue;
    mkdirSync(path.dirname(target), { recursive: true });
    // Remotion's file server refuses symlinks, so the capture is hard-linked: a real file
    // to the server, no copy on disk. A copy only where a link can't be made.
    try {
      linkSync(source, target);
    } catch {
      copyFileSync(source, target);
    }
  }
  const data: StageData = { screenshots: screenshots.map(({ still }) => still) };
  writeFileSync(path.join(dir, "stage.json"), `${JSON.stringify(data, null, 2)}\n`);
}

export function requireNoProblems(staged: Stage) {
  if (staged.problems.length === 0) return;
  throw new StudioError(
    [`${staged.problems.length} problem(s) - nothing was rendered:`, ...staged.problems.map((p) => `  x ${p}`)].join("\n"),
  );
}
