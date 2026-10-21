// The studio's command line. `fastlane screenshots` runs it to record the takes and render
// everything; it runs by hand too.
//
//   npm run studio                     Stage every capture and take on disk, then open Remotion
//                                      Studio on it.
//   npm run render -- [selectors]      Render the screenshots into
//                                      marketing/screenshots/<locale>/<deck>/NN_Name.png, and the
//                                      previews into marketing/previews/<locale>/<set>-01_Preview.mp4,
//                                      over the track delivered into audio/ (silent until there is
//                                      one), with the cue sheet it is made to beside them,
//                                      marketing/previews/cue-sheet.txt: the set `fastlane metadata`
//                                      uploads.
//                                      And the App Store search asset into
//                                      marketing/creative/<locale>/search-results.mp4, with the
//                                      cue sheet its sound is made to at marketing/creative/cue-sheet.txt, over the track
//                                      delivered into audio/search/ (no sound until there is one).
//                                      And the App Store product page header, a still, into
//                                      marketing/creative/<locale>/header.png: three reef creatures and
//                                      screenshot 1's headline over backgrounds/header.png.
//   npm run record -- [selectors]      Record the preview's and the search asset's takes into
//                                      fastlane/takes/<locale>/<deck>/.
//   npm run web -- [selectors]         Render the landing pages' screenshots, the phone alone, into
//                                      the site's repo: <site>/public/apps/pixfin/img/<page>/nn_name.webp,
//                                      the set `fastlane web_screenshots` commits.
//   npm run reel -- [options]          Render the plan reel, a 12 s 9:16 Instagram Reel, into
//                                      marketing/social/reels/<locale>/<creature>-<bezel>-on-<background>.mp4,
//                                      recording its two takes first wherever they're missing:
//                                      --creature ID (jellyfish), --name NAME (Bubbles), --bezel JOURNEY
//                                      (the tank in the phone, one of the creature's own biome's;
//                                      bioluminescent-drift for the jellyfish, else the biome's
//                                      default), --background JOURNEY (the water behind it all,
//                                      freshwater-drift), --lang (en-US), --rerecord (record its takes
//                                      again), --badge-placeholder (a labelled stand-in where Apple's
//                                      badge isn't in badges/ yet), --studio (stage it for Remotion
//                                      Studio instead, recording nothing), and --app, --attempts,
//                                      --src, --takes, --out and --jobs as for record and render.
//   npm run ads -- [--lang en|ja] [--out DIR]
//                                      Render the X static ads, 1080 x 1080, into
//                                      marketing/ads/x/<lang>/<today>/: a plan chart, "walk 5,000 steps a
//                                      day and see what happens", and a day-by-day timeline, those
//                                      the language has words for (ja: the second).
//   npm run check                      Check every locale's copy, what every design asks for, the
//                                      takes, the preview's timeline, the reel's copy and the delivered track.
//
// Selectors, as the fastlane lanes take them, each a comma-separated list:
//   --lang en-US,ja       a locale by its App Store Connect code or its language half
//   --device iPhone       a deck from devices.json
//   --frame 01,Walk       a frame by its number, its label or its name, `preview` for the preview,
//                         `search` for the search asset, or `header` for the header
//   --take bubbles-complete  a take by its name (record)
// and for render: --skip-preview (everything but the videos, the previews and the search asset), --creative-out DIR
// (the search asset and the header, default marketing/creative), --jobs N (stills, or a preview's
// frames, at a time, default 4), --src DIR (the captures, default fastlane/screenshots, with the
// screenshots' water beside it in fastlane/water), --takes DIR (the takes, default fastlane/takes), --out DIR
// (the screenshots, default marketing/screenshots), --previews-out DIR (the previews, default
// marketing/previews). For record: --app PATH (the Debug simulator build, default
// build/takes/Build/Products/Debug-iphonesimulator/Pixfin.app), --attempts N (how often a take that
// stalls, or whose marks land off its picture, is recorded, default 5), --src DIR (the captures,
// whose regions say where the day line a take's marks are checked against is), --out DIR (default
// fastlane/takes). For web: --site DIR (the site's repo, default PIXFIN_WEB_REPO or the
// RJLabs.Web.RJLabs checkout beside this one), --src and --jobs; it takes no --device, since the
// pages show the phone alone. Anything after `studio` that isn't a selector goes to Remotion
// Studio (--port 3001, --no-open).

import { spawn } from "node:child_process";
import { rmSync } from "node:fs";
import path from "node:path";
import { SCREENSHOT_DESIGNS } from "../src/designs.ts";
import { TAKES } from "../src/takes.ts";
import { decodeTrack, deliveredTrack, describeTrack, trackProblems } from "./audio.ts";
import { loadCopy } from "./copy.ts";
import { AUDIO, CAPTURES, CREATIVE_OUT, DEFAULT_SITE, OUT, PREVIEWS_OUT, REPO, SEARCH_AUDIO, STAGE, STUDIO, TAKES_ROOT } from "./paths.ts";
import { timelineProblems } from "./preview.ts";
import { DEFAULT_APP, DEFAULT_ATTEMPTS, record, takeProblems } from "./record.ts";
import { searchTimelineProblems } from "./search.ts";
import { SEARCH_FPS, SEARCH_SECONDS } from "../src/search.ts";
import { render } from "./render.ts";
import { loadDecks, localesIn, snapfileLocales, StudioError } from "./repo.ts";
import { selectDecks, selectLocales, splitList } from "./select.ts";
import { designProblems, headerProblems, stage } from "./stage.ts";
import { renderWeb } from "./web.ts";
import { reel, reelCheckProblems } from "./reel.ts";
import { REELS_OUT } from "./paths.ts";
import { ads, ADS_OUT } from "./ads.ts";
import { AD_LANGUAGES, type AdLanguage } from "../src/ads.ts";

type Flags = Map<string, string | true>;

function parse(argv: string[]): { command: string | undefined; flags: Flags; rest: string[] } {
  const [command, ...args] = argv;
  const flags: Flags = new Map();
  const rest: string[] = [];
  const known = new Set([
    "lang", "device", "frame", "take", "jobs", "src", "takes", "out", "previews-out", "creative-out", "app", "attempts", "site",
    "creature", "name", "background", "bezel",
  ]);
  // Flags that take no value.
  const switches = new Set(["skip-preview", "studio", "rerecord", "badge-placeholder"]);
  for (let index = 0; index < args.length; index++) {
    const arg = args[index] as string;
    const match = /^--([a-z-]+)(?:=(.*))?$/.exec(arg);
    if (match && switches.has(match[1] as string) && match[2] === undefined) {
      flags.set(match[1] as string, true);
      continue;
    }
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
  const takes = path.resolve(text(flags, "takes") ?? TAKES_ROOT);
  const locales =
    command === "ads"
      ? []
      : command === "reel" && text(flags, "lang") === undefined
        ? ["en-US"]
        : selectLocales(splitList(text(flags, "lang")), snapfileLocales());
  for (const flag of ["creature", "name", "background", "bezel", "studio", "rerecord", "badge-placeholder"]) {
    if (flags.has(flag) && command !== "reel") throw new StudioError(`--${flag} is for reel, not ${command ?? "nothing"}.`);
  }
  const decks = selectDecks(splitList(text(flags, "device")), loadDecks());
  const frameQueries = splitList(text(flags, "frame"));
  const skipPreview = flags.get("skip-preview") === true;
  if (skipPreview && command !== "render" && command !== "studio") {
    throw new StudioError(`--skip-preview is for render and studio, not ${command ?? "nothing"}.`);
  }

  switch (command) {
    case "render": {
      if (rest.length > 0) throw new StudioError(`Unknown option(s) for render: ${rest.join(" ")}`);
      const jobs = Number.parseInt(text(flags, "jobs") ?? "4", 10);
      if (!Number.isInteger(jobs) || jobs < 1) throw new StudioError("--jobs takes a whole number from 1.");
      await render({
        locales,
        decks,
        frameQueries,
        skipPreview,
        captures,
        takes,
        out: path.resolve(text(flags, "out") ?? OUT),
        previewsOut: path.resolve(text(flags, "previews-out") ?? PREVIEWS_OUT),
        creativeOut: path.resolve(text(flags, "creative-out") ?? CREATIVE_OUT),
        jobs,
      });
      return;
    }

    case "studio": {
      const onDisk = new Set([...localesIn(captures), ...localesIn(takes)]);
      const staged = stage({
        mode: "studio",
        locales: locales.filter((locale) => onDisk.has(locale)),
        decks,
        frameQueries,
        skipPreview,
        captures,
        takes,
        web: true,
        dir: path.join(STAGE, "studio"),
      });
      for (const note of [...staged.problems, ...staged.notes]) console.log(`  ! ${note}`);
      if (staged.previews.length > 0) {
        console.log(
          staged.track === null
            ? `Sound: nothing delivered in ${path.relative(REPO, AUDIO)}/ yet, so the previews play silent`
            : `Sound: the delivered track, ${describeTrack(staged.track)}`,
        );
      }
      console.log(
        staged.screenshots.length + staged.previews.length + staged.header.length > 0
          ? `Staged ${staged.screenshots.length} screenshot(s), ${staged.previews.length} preview(s), ${staged.header.length} header(s) and ${staged.web.length} landing-page screenshot(s) for Remotion Studio.`
          : `Nothing to show: no capture under ${path.relative(REPO, captures)} has a design and copy, and no takes under ${path.relative(REPO, takes)} make a preview. Run \`fastlane screenshots\` and \`npm run record\`.`,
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
      if (text(flags, "device") !== undefined) throw new StudioError("web renders the iPhone captures alone, so it takes no --device.");
      for (const flag of ["take", "takes", "out", "previews-out", "creative-out", "app", "attempts"]) {
        if (flags.has(flag)) throw new StudioError(`web takes no --${flag}.`);
      }
      const jobs = Number.parseInt(text(flags, "jobs") ?? "4", 10);
      if (!Number.isInteger(jobs) || jobs < 1) throw new StudioError("--jobs takes a whole number from 1.");
      await renderWeb({
        locales,
        decks,
        frameQueries,
        captures,
        site: path.resolve(text(flags, "site") ?? DEFAULT_SITE),
        jobs,
      });
      return;
    }

    case "reel": {
      for (const flag of ["device", "frame", "take", "previews-out", "creative-out", "site"]) {
        if (flags.has(flag)) throw new StudioError(`reel takes no --${flag}.`);
      }
      const studio = flags.get("studio") === true;
      if (rest.length > 0 && !studio) throw new StudioError(`Unknown option(s) for reel: ${rest.join(" ")}`);
      const jobs = Number.parseInt(text(flags, "jobs") ?? "4", 10);
      if (!Number.isInteger(jobs) || jobs < 1) throw new StudioError("--jobs takes a whole number from 1.");
      const attempts = Number.parseInt(text(flags, "attempts") ?? String(DEFAULT_ATTEMPTS), 10);
      if (!Number.isInteger(attempts) || attempts < 1) throw new StudioError("--attempts takes a whole number from 1.");
      await reel({
        locales,
        flags: {
          creature: text(flags, "creature"),
          name: text(flags, "name"),
          background: text(flags, "background"),
          bezel: text(flags, "bezel"),
        },
        takes,
        record: { captures, app: text(flags, "app") ?? DEFAULT_APP, attempts, rerecord: flags.get("rerecord") === true },
        out: path.resolve(text(flags, "out") ?? REELS_OUT),
        badgePlaceholder: flags.get("badge-placeholder") === true,
        jobs,
        studio,
        studioArgs: rest,
      });
      return;
    }

    case "ads": {
      for (const flag of ["device", "frame", "take", "previews-out", "creative-out", "site", "jobs"]) {
        if (flags.has(flag)) throw new StudioError(`ads takes no --${flag}.`);
      }
      if (rest.length > 0) throw new StudioError(`Unknown option(s) for ads: ${rest.join(" ")}`);
      const lang = text(flags, "lang") ?? "en";
      if (!(AD_LANGUAGES as readonly string[]).includes(lang)) {
        throw new StudioError(`--lang: the ads are written in ${AD_LANGUAGES.join(" and ")}, not ${lang}.`);
      }
      await ads({ out: path.resolve(text(flags, "out") ?? ADS_OUT), lang: lang as AdLanguage });
      return;
    }

    case "check": {
      const problems: string[] = [];
      const frames = SCREENSHOT_DESIGNS.map((design) => design.frame);
      for (const locale of locales) problems.push(...loadCopy(locale, frames).problems);
      // The captures, their regions and the decks' backdrops are checked as they're staged: they're
      // regenerable and may not be on disk yet. What a design asks of the repo is checked here.
      for (const design of SCREENSHOT_DESIGNS) {
        problems.push(...designProblems(design).map((problem) => `${design.frame}: ${problem}`));
      }
      // The takes, against the launch keys, the shots and the marks the app's sources declare.
      problems.push(...takeProblems());
      // The preview's timeline, against the takes and the marks. Its moments are resolved against
      // each recorded take as a preview is staged.
      problems.push(...timelineProblems().map((problem) => `the preview's timeline: ${problem}`));
      // The search asset's design, against the takes and the marks. Its moments are resolved
      // against each recorded take as it is staged.
      problems.push(...searchTimelineProblems().map((problem) => `the search asset: ${problem}`));
      // The header's creature. Its water is checked as it's staged, like the screenshots'.
      problems.push(...headerProblems().map((problem) => `the header: ${problem}`));
      // The plan reel's copy, its takes against the app, and the plan arithmetic it reads.
      problems.push(...reelCheckProblems());
      // The delivered track, if there is one yet: decoded as a render decodes it, and checked.
      let sound = `no track delivered in ${path.relative(REPO, AUDIO)}/ yet, so the previews carry a silent one`;
      try {
        const source = deliveredTrack();
        if (source !== null) {
          const decoded = path.join(STAGE, ".check-track.wav");
          try {
            const track = decodeTrack(source, decoded);
            problems.push(...trackProblems(track).map((problem) => `the delivered track, ${path.relative(REPO, source)}: ${problem}`));
            sound = `the delivered track, ${describeTrack(track)}`;
          } finally {
            rmSync(decoded, { force: true });
          }
        }
      } catch (error) {
        if (!(error instanceof StudioError)) throw error;
        problems.push(`the previews' sound: ${error.message}`);
        sound = "no track read, for the reason below";
      }
      console.log(`Sound: ${sound}`);
      // The search asset's own slot, the same way.
      let searchSound = `no track delivered in ${path.relative(REPO, SEARCH_AUDIO)}/ yet, so the search asset carries none`;
      try {
        const source = deliveredTrack(SEARCH_AUDIO);
        if (source !== null) {
          const decoded = path.join(STAGE, ".check-search-track.wav");
          try {
            const track = decodeTrack(source, decoded);
            const length = { seconds: SEARCH_SECONDS, fps: SEARCH_FPS, what: "the search asset" };
            problems.push(...trackProblems(track, length).map((problem) => `the search asset's track, ${path.relative(REPO, source)}: ${problem}`));
            searchSound = `the delivered track, ${describeTrack(track)}`;
          } finally {
            rmSync(decoded, { force: true });
          }
        }
      } catch (error) {
        if (!(error instanceof StudioError)) throw error;
        problems.push(`the search asset's sound: ${error.message}`);
        searchSound = "no track read, for the reason below";
      }
      console.log(`Search asset's sound: ${searchSound}`);
      if (problems.length > 0) {
        throw new StudioError([`${problems.length} problem(s):`, ...problems.map((problem) => `  x ${problem}`)].join("\n"));
      }
      console.log(
        `OK - copy for ${locales.length} locale(s), ${SCREENSHOT_DESIGNS.length} design(s), ${TAKES.length} take(s), the preview's timeline, the search asset, the header and their sound.`,
      );
      return;
    }

    case "record": {
      if (rest.length > 0) throw new StudioError(`Unknown option(s) for record: ${rest.join(" ")}`);
      if (frameQueries !== null) throw new StudioError("record takes --take, not --frame.");
      const attempts = Number.parseInt(text(flags, "attempts") ?? String(DEFAULT_ATTEMPTS), 10);
      if (!Number.isInteger(attempts) || attempts < 1) throw new StudioError("--attempts takes a whole number from 1.");
      // Every deck with a preview unless --device names some; naming one with none is an error.
      const unfilmed = text(flags, "device") === undefined ? [] : decks.filter((deck) => deck.preview === undefined);
      if (unfilmed.length > 0) {
        throw new StudioError(`${unfilmed.map((deck) => deck.name).join(" and ")} has no preview, so no takes.`);
      }
      await record({
        locales,
        decks: decks.filter((deck) => deck.preview !== undefined),
        takeQueries: splitList(text(flags, "take")),
        app: text(flags, "app") ?? DEFAULT_APP,
        out: path.resolve(text(flags, "out") ?? TAKES_ROOT),
        captures,
        attempts,
      });
      return;
    }

    default:
      throw new StudioError("Usage: node cli/main.ts studio|render|record|web|reel|check [--lang ...] [--device ...] [--frame ...] [--take ...]");
  }
}

main().catch((error: unknown) => {
  console.error(error instanceof StudioError ? `\n${error.message}` : error);
  process.exit(1);
});
