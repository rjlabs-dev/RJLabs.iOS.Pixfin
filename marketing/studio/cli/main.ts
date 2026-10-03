// The studio's command line.
//
//   npm run studio                     Stage every capture on disk, then open Remotion Studio on it.
//   npm run render -- [selectors]      Render screenshots into out/<locale>/<deck>/NN_Name.png.
//   npm run check                      Check every locale's copy and every design's water.
//
// Selectors, as the fastlane lanes take them, each a comma-separated list:
//   --lang en-US,ja       a locale by its App Store Connect code or its language half
//   --device iPhone       a deck from devices.json
//   --frame 01,Walk       a frame by its number, its label or its name
// and for render: --jobs N (stills at a time, default 4), --src DIR (the captures, default
// fastlane/screenshots), --out DIR (default marketing/studio/out). Anything after `studio`
// that isn't a selector goes to Remotion Studio (--port 3001, --no-open).

import { spawn } from "node:child_process";
import path from "node:path";
import { SCREENSHOT_DESIGNS, APPEARANCE } from "../src/designs.ts";
import { waterStops } from "./colors.ts";
import { loadCopy } from "./copy.ts";
import { CAPTURES, OUT, REPO, STAGE, STUDIO } from "./paths.ts";
import { render } from "./render.ts";
import { loadDecks, localesIn, snapfileLocales, StudioError } from "./repo.ts";
import { selectDecks, selectLocales, splitList } from "./select.ts";
import { stage } from "./stage.ts";

type Flags = Map<string, string | true>;

function parse(argv: string[]): { command: string | undefined; flags: Flags; rest: string[] } {
  const [command, ...args] = argv;
  const flags: Flags = new Map();
  const rest: string[] = [];
  const known = new Set(["lang", "device", "frame", "jobs", "src", "out"]);
  for (let index = 0; index < args.length; index++) {
    const arg = args[index] as string;
    const match = /^--([a-z-]+)(?:=(.*))?$/.exec(arg);
    if (!match || !known.has(match[1] as string)) {
      rest.push(arg);
      continue;
    }
    const value = match[2] ?? args[index + 1];
    if (value === undefined || (match[2] === undefined && value.startsWith("--"))) {
      throw new StudioError(`--${match[1]} needs a value.`);
    }
    if (match[2] === undefined) index++;
    flags.set(match[1] as string, value);
  }
  return { command, flags, rest };
}

const text = (flags: Flags, key: string) => {
  const value = flags.get(key);
  return typeof value === "string" ? value : undefined;
};

async function main() {
  const { command, flags, rest } = parse(process.argv.slice(2));
  const captures = path.resolve(text(flags, "src") ?? CAPTURES);
  const locales = selectLocales(splitList(text(flags, "lang")), snapfileLocales());
  const decks = selectDecks(splitList(text(flags, "device")), loadDecks());
  const frameQueries = splitList(text(flags, "frame"));

  switch (command) {
    case "render": {
      if (rest.length > 0) throw new StudioError(`Unknown option(s) for render: ${rest.join(" ")}`);
      const jobs = Number.parseInt(text(flags, "jobs") ?? "4", 10);
      if (!Number.isInteger(jobs) || jobs < 1) throw new StudioError("--jobs takes a whole number from 1.");
      await render({ locales, decks, frameQueries, captures, out: path.resolve(text(flags, "out") ?? OUT), jobs });
      return;
    }

    case "studio": {
      const onDisk = new Set(localesIn(captures));
      const staged = stage({
        mode: "studio",
        locales: locales.filter((locale) => onDisk.has(locale)),
        decks,
        frameQueries,
        captures,
        dir: path.join(STAGE, "studio"),
      });
      for (const note of [...staged.problems, ...staged.notes]) console.log(`  ! ${note}`);
      console.log(
        staged.screenshots.length > 0
          ? `Staged ${staged.screenshots.length} screenshot(s) for Remotion Studio.`
          : `Nothing to show: no capture under ${path.relative(REPO, captures)} has a design and copy. Run \`fastlane screenshots\`.`,
      );
      const studio = spawn(path.join(STUDIO, "node_modules", ".bin", "remotion"), ["studio", ...rest], {
        cwd: STUDIO,
        stdio: "inherit",
      });
      await new Promise<void>((resolve, reject) => {
        studio.on("exit", (code) => (code === 0 || code === null ? resolve() : reject(new StudioError(`Remotion Studio exited ${code}`))));
        studio.on("error", reject);
      });
      return;
    }

    case "check": {
      const problems: string[] = [];
      const frames = SCREENSHOT_DESIGNS.map((design) => design.frame);
      for (const locale of locales) problems.push(...loadCopy(locale, frames).problems);
      for (const water of new Set(SCREENSHOT_DESIGNS.map((design) => design.water))) {
        try {
          waterStops(water, APPEARANCE);
        } catch (error) {
          problems.push((error as Error).message);
        }
      }
      if (problems.length > 0) {
        throw new StudioError([`${problems.length} problem(s):`, ...problems.map((problem) => `  x ${problem}`)].join("\n"));
      }
      console.log(`OK - copy for ${locales.length} locale(s) and water for ${SCREENSHOT_DESIGNS.length} design(s).`);
      return;
    }

    default:
      throw new StudioError("Usage: node cli/main.ts studio|render|check [--lang ...] [--device ...] [--frame ...]");
  }
}

main().catch((error: unknown) => {
  console.error(error instanceof StudioError ? `\n${error.message}` : error);
  process.exit(1);
});
