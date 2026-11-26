// The studio's command line. `fastlane screenshots` runs it to render everything; it runs by hand
// too.
//
//   npm run studio                     Stage every capture on disk, then open Remotion Studio on it.
//   npm run render -- [selectors]      Render the screenshots into
//                                      marketing/screenshots/<locale>/<deck>/NN_Name.png: the set
//                                      `fastlane metadata` uploads. Frames 1 to 3 are one scene, so
//                                      asking for any of them renders all three.
//                                      And the App Store product page header, a still, into
//                                      marketing/creative/<locale>/header.png, cut from the iPhone
//                                      captures with its localized line.
//   npm run web -- [selectors]         Render the landing pages' screenshots, the phone alone, into
//                                      the site's repo: <site>/public/apps/pixfin/img/<page>/nn_name.webp,
//                                      the set `fastlane web_screenshots` commits.
//   npm run check                      Check every locale's copy and bubble line, and what every
//                                      design asks for of the repo's art.
//   node cli/main.ts frames            Print the frames the decks ship, one a line.
//
// Selectors, as the fastlane lanes take them, each a comma-separated list:
//   --lang en-US,ja       a locale by its App Store Connect code or its language half
//   --device iPhone       a deck from devices.json
//   --frame 01,Walk       a frame by its number, its label or its name, or `header` for the header
// and for render: --creative-out DIR (the header, default marketing/creative),
// --jobs N (stills at a time, default 4), --src DIR (the captures, default fastlane/screenshots),
// --out DIR (the screenshots, default marketing/screenshots). For web: --site DIR (the site's
// repo, default PIXFIN_WEB_REPO or the RJLabs.Web.RJLabs checkout beside this one), --src and
// --jobs; it takes no --device, since the pages show the phone alone. Anything after `studio`
// that isn't a selector goes to Remotion Studio (--port 3001, --no-open).

import { spawn } from "node:child_process";
import path from "node:path";
import { SCENES, SHIPPED_FRAMES } from "../src/designs.ts";
import { HEADER_LAYERS } from "../src/header.ts";
import { loadCopy } from "./copy.ts";
import { bubbleLine } from "./diver.ts";
import { CAPTURES, CREATIVE_OUT, DEFAULT_SITE, OUT, REPO, STAGE, STUDIO } from "./paths.ts";
import { render } from "./render.ts";
import { loadDecks, snapfileLocales, StudioError } from "./repo.ts";
import { selectDecks, selectLocales, splitList } from "./select.ts";
import { designProblems, stage } from "./stage.ts";
import { renderWeb } from "./web.ts";

type Flags = Map<string, string>;

function parse(argv: string[]): { command: string | undefined; flags: Flags; rest: string[] } {
  const [command, ...args] = argv;
  const flags: Flags = new Map();
  const rest: string[] = [];
  const known = new Set(["lang", "device", "frame", "jobs", "src", "out", "creative-out", "site"]);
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

function jobsFrom(flags: Flags): number {
  const jobs = Number.parseInt(flags.get("jobs") ?? "4", 10);
  if (!Number.isInteger(jobs) || jobs < 1) throw new StudioError("--jobs takes a whole number from 1.");
  return jobs;
}

async function main() {
  const { command, flags, rest } = parse(process.argv.slice(2));
  const captures = path.resolve(flags.get("src") ?? CAPTURES);
  const locales = selectLocales(splitList(flags.get("lang")), snapfileLocales());
  const decks = selectDecks(splitList(flags.get("device")), loadDecks());
  const frameQueries = splitList(flags.get("frame"));

  switch (command) {
    case "render": {
      if (rest.length > 0) throw new StudioError(`Unknown option(s) for render: ${rest.join(" ")}`);
      await render({
        locales,
        decks,
        frameQueries,
        captures,
        out: path.resolve(flags.get("out") ?? OUT),
        creativeOut: path.resolve(flags.get("creative-out") ?? CREATIVE_OUT),
        jobs: jobsFrom(flags),
      });
      return;
    }

    case "studio": {
      const staged = stage({
        mode: "studio",
        locales,
        decks,
        frameQueries,
        captures,
        web: true,
        dir: path.join(STAGE, "studio"),
      });
      for (const note of [...staged.problems, ...staged.notes]) console.log(`  ! ${note}`);
      console.log(
        staged.screenshots.length + staged.header.length > 0
          ? `Staged ${staged.screenshots.length} screenshot(s), ${staged.header.length} header(s) and ${staged.web.length} landing-page screenshot(s) for Remotion Studio.`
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

    case "web": {
      if (rest.length > 0) throw new StudioError(`Unknown option(s) for web: ${rest.join(" ")}`);
      if (flags.has("device")) throw new StudioError("web renders the iPhone captures alone, so it takes no --device.");
      for (const flag of ["out", "creative-out"]) {
        if (flags.has(flag)) throw new StudioError(`web takes no --${flag}.`);
      }
      await renderWeb({
        locales,
        decks,
        frameQueries,
        captures,
        site: path.resolve(flags.get("site") ?? DEFAULT_SITE),
        jobs: jobsFrom(flags),
      });
      return;
    }

    case "check": {
      const problems: string[] = [];
      for (const locale of locales) {
        problems.push(...loadCopy(locale, SHIPPED_FRAMES).problems);
        // Frame 2's bubble reads Pixfin's line from the app's Diver catalog.
        try {
          bubbleLine(locale);
        } catch (error) {
          if (!(error instanceof StudioError)) throw error;
          problems.push(error.message);
        }
      }
      // The captures and their regions are checked as they're staged: they're regenerable and
      // may not be on disk yet. What a design asks of the repo is checked here.
      for (const scene of SCENES) {
        const name = scene.frames.map((frame) => frame.frame).join("+");
        for (const device of ["iphone", "ipad", "duo"] as const) {
          problems.push(...designProblems(scene.layers[device]).map((problem) => `${name} on ${device}: ${problem}`));
        }
      }
      problems.push(...designProblems(HEADER_LAYERS).map((problem) => `the header: ${problem}`));
      if (problems.length > 0) {
        throw new StudioError([`${problems.length} problem(s):`, ...problems.map((problem) => `  x ${problem}`)].join("\n"));
      }
      console.log(`OK - copy and bubble line for ${locales.length} locale(s), ${SHIPPED_FRAMES.length} frame(s) and the header.`);
      return;
    }

    case "frames": {
      for (const frame of SHIPPED_FRAMES) console.log(frame);
      return;
    }

    default:
      throw new StudioError("Usage: node cli/main.ts studio|render|web|check|frames [--lang ...] [--device ...] [--frame ...]");
  }
}

main().catch((error: unknown) => {
  console.error(error instanceof StudioError ? `\n${error.message}` : error);
  process.exit(1);
});
