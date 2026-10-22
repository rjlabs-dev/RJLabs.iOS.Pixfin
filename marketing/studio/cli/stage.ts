// Staging: everything the bundle draws, gathered in one folder Remotion can serve.
//
// Remotion loads files over HTTP from its public folder, so a capture on disk can't be
// handed to it as a file:// path. A stage folder holds a `public/` with every image the assets
// draw, hard-linked rather than copied: the captures from fastlane/screenshots, with any second
// screens filed beside them, the decks' backdrops and the creature art from the app's own
// catalog. Beside it, `stage.json` holds every asset with its props resolved here, in Node, from
// the captures and their regions files, the copy and the art. The bundle imports stage.json through the `@stage` alias, so Remotion Studio and a render
// read exactly the same data. The landing pages' screenshots (src/web.ts) are staged the same way,
// by `stageWeb` for their own render and beside everything else for Remotion Studio.
//
// Studio and renders stage into separate folders, so a render never rewrites what a
// running Studio is showing.

import { copyFileSync, existsSync, linkSync, mkdirSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";
import { type FrameLayout, layoutFor, type ScreenshotDesign, SCREENSHOT_DESIGNS } from "../src/designs.ts";
import { HEADER_ASSET, HEADER_BACKGROUND, HEADER_CREATURES, HEADER_HEADLINE_FRAME, HEADER_SIZE } from "../src/header.ts";
import { SEARCH_ASSET, SEARCH_PLATE, SEARCH_PLATE_SIZE, SEARCH_SCREEN, SEARCH_SCREEN_CORNERS, SEARCH_SIZE } from "../src/search.ts";
import type {
  HeaderStill,
  PixelSize,
  ScreenshotProps,
  SearchStill,
  ScreenshotStill,
  StageData,
  StagedCreature,
  StagedCutout,
  WebShotStill,
} from "../src/types.ts";
import { webCanvas } from "../src/web.ts";
import { appImage, creatureSprite, type Sprite } from "./art.ts";
import { loadCopy, type LocaleCopy } from "./copy.ts";
import { scaleImage } from "./images.ts";
import { BACKGROUNDS, IPHONE_BEZEL, REPO } from "./paths.ts";
import { exactPixelRect, pixelRect, pixelsPerPoint, readRegions, type Regions } from "./regions.ts";
import { type Deck, framesIn, pngSize, StudioError } from "./repo.ts";
import { checkFrameQueries, frameMatches } from "./select.ts";

export type StageMode = "studio" | "render";

export type StageOptions = {
  /** Studio stages everything it can draw and notes the rest; a render fails on any problem. */
  readonly mode: StageMode;
  readonly locales: readonly string[];
  readonly decks: readonly Deck[];
  readonly frameQueries: readonly string[] | null;
  /** The captures root: <locale>/<deck>/NN_Name.png. The water is beside it (see paths.ts). */
  readonly captures: string;
  /** Stage the landing pages' screenshots too, for Remotion Studio to show beside the rest. */
  readonly web?: boolean;
  readonly dir: string;
};

/**
 * A file the bundle draws: where it sits in the staged public folder, and where it comes from.
 * A file with a `resize` is scaled to that size as it is staged (`scaleImage`), rather than linked.
 */
export type StagedFile = {
  readonly public: string;
  readonly source: string;
  readonly resize?: readonly [number, number];
};

export type StagedScreenshot = {
  readonly still: ScreenshotStill;
  readonly locale: string;
  readonly deck: Deck;
  readonly files: readonly StagedFile[];
};

export type Passthrough = { readonly locale: string; readonly deck: Deck; readonly frame: string; readonly source: string };

/** One locale's App Store search asset (src/search.ts). */
export type StagedSearch = {
  readonly still: SearchStill;
  readonly locale: string;
  readonly files: readonly StagedFile[];
};

/** One locale's App Store product page header (src/header.ts). */
export type StagedHeader = {
  readonly still: HeaderStill;
  readonly locale: string;
  readonly files: readonly StagedFile[];
};

/** A landing-page screenshot: a frame's iPhone capture in the phone alone (src/web.ts). */
export type StagedWebShot = {
  readonly still: WebShotStill;
  readonly locale: string;
  readonly files: readonly StagedFile[];
};

/** An output folder the run owns, with every frame it should hold when the run is done. */
export type OwnedDeck = { readonly locale: string; readonly deck: Deck; readonly keep: ReadonlySet<string> };

export type Stage = {
  readonly dir: string;
  readonly screenshots: readonly StagedScreenshot[];
  /** The search asset, one a locale. */
  readonly search: readonly StagedSearch[];
  /** The product page header, one a locale. */
  readonly header: readonly StagedHeader[];
  readonly passthrough: readonly Passthrough[];
  readonly owned: readonly OwnedDeck[];
  /** The landing pages' screenshots, when the stage asked for them. */
  readonly web: readonly StagedWebShot[];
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
  const search: StagedSearch[] = [];
  const header: StagedHeader[] = [];
  const passthrough: Passthrough[] = [];
  const owned: OwnedDeck[] = [];
  // Tallies, reported once at the end rather than once per locale and deck.
  const undesigned = new Map<string, number>();
  const uncaptured = new Map<string, number>();
  const standIns = new Map<string, number>();
  const tally = (counts: Map<string, number>, key: string) => counts.set(key, (counts.get(key) ?? 0) + 1);
  const designedFrames = SCREENSHOT_DESIGNS.map((design) => design.frame);
  const wanted = (frame: string) => frameQueries === null || frameQueries.some((query) => frameMatches(query, frame));

  // Every frame a query could name, so a typo fails rather than quietly rendering nothing. The
  // creative assets are named like frames (`--frame search`, `--frame header`).
  const nameable = new Set<string>([...designedFrames, SEARCH_ASSET, HEADER_ASSET]);
  for (const locale of options.locales) {
    for (const deck of decks) {
      if (deck.frame === null) for (const frame of framesIn(path.join(captures, locale, deck.name))) nameable.add(frame);
    }
  }
  checkFrameQueries(frameQueries ? [...frameQueries] : null, nameable);
  const isCreative = (query: string) => frameMatches(query, HEADER_ASSET) || frameMatches(query, SEARCH_ASSET);
  const wantsHeader = frameQueries === null || frameQueries.some((query) => frameMatches(query, HEADER_ASSET));
  const wantsSearch = frameQueries === null || frameQueries.some((query) => frameMatches(query, SEARCH_ASSET));
  const wantsScreenshots = frameQueries === null || frameQueries.some((query) => !isCreative(query));

  // The search asset's plate, once for every locale: the same photograph serves them all.
  let searchPlate: string | null = null;
  if (wantsSearch) {
    try {
      searchPlate = searchPlateFile();
    } catch (error) {
      if (!(error instanceof StudioError)) throw error;
      (mode === "render" ? problems : notes).push(`the search asset: ${error.message}`);
    }
  }

  // The header's backdrop and creatures, once for every locale: the same art serves them all.
  let headerArt: { backdrop: string; sprites: Sprite[] } | null = null;
  if (wantsHeader) {
    try {
      headerArt = { backdrop: headerBackdrop(), sprites: headerSprites() };
    } catch (error) {
      if (!(error instanceof StudioError)) throw error;
      (mode === "render" ? problems : notes).push(`the header: ${error.message}`);
    }
  }

  // A design's own mistakes stop every render of it, wherever it's captured: report them once.
  const broken = new Set<string>();
  for (const design of SCREENSHOT_DESIGNS) {
    const found = designProblems(design);
    if (found.length === 0 || !wantsScreenshots || !wanted(design.frame)) continue;
    broken.add(design.frame);
    (mode === "render" ? problems : notes).push(...found.map((problem) => `${design.frame}: ${problem}`));
  }

  for (const locale of options.locales) {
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

    if (searchPlate !== null) {
      const screenFile = path.join(captures, locale, SEARCH_SCREEN.deck, SEARCH_SCREEN.frame, `${SEARCH_SCREEN.part}.png`);
      const label = `${locale}/${SEARCH_ASSET}`;
      if (!existsSync(screenFile)) {
        const problem = `no ${SEARCH_SCREEN.frame}/${SEARCH_SCREEN.part}.png at ${path.relative(REPO, screenFile)} - run \`fastlane screenshots test:01\``;
        if (mode === "render") problems.push(`${label}: ${problem}`);
        else notes.push(`${label}: skipped - ${problem}`);
      } else {
        const plate = `backgrounds/${SEARCH_PLATE}.png`;
        const screen = `search/${locale}-screen.png`;
        // The corners are measured on the plate; the plate is drawn at the canvas's size.
        const scaleX = SEARCH_SIZE[0] / SEARCH_PLATE_SIZE[0];
        const scaleY = SEARCH_SIZE[1] / SEARCH_PLATE_SIZE[1];
        const corners = SEARCH_SCREEN_CORNERS.map(([x, y]) => [x * scaleX, y * scaleY] as const);
        // The capture is scaled down to about the size it is drawn at as it is staged: Chrome
        // samples an image under a 3D transform without mipmaps, so drawing the full capture
        // three times smaller would alias the app's words.
        const [captureWidth, captureHeight] = pngSize(screenFile);
        const drawnHeight = (Math.hypot(corners[3]![0] - corners[0]![0], corners[3]![1] - corners[0]![1]) +
          Math.hypot(corners[2]![0] - corners[1]![0], corners[2]![1] - corners[1]![1])) / 2;
        const screenSize = [Math.round((drawnHeight * captureWidth) / captureHeight), Math.round(drawnHeight)] as const;
        search.push({
          locale,
          files: [
            { public: plate, source: searchPlate },
            { public: screen, source: screenFile, resize: screenSize },
          ],
          still: {
            id: compositionId(locale, SEARCH_ASSET),
            width: SEARCH_SIZE[0],
            height: SEARCH_SIZE[1],
            props: { locale, screen, screenSize, corners, plate },
          },
        });
      }
    }

    if (headerArt !== null) {
      const lines = copyOnce()?.headlines.get(HEADER_HEADLINE_FRAME);
      if (lines !== undefined) {
        const backdrop = `backgrounds/${HEADER_BACKGROUND}.png`;
        const art = headerArt;
        const creatures = HEADER_CREATURES.map((creature, index) => {
          const sprite = art.sprites[index]!;
          return {
            sprite: `art/${path.basename(sprite.file)}`,
            spriteSize: sprite.size,
            height: creature.height,
            mirrored: creature.mirrored,
          };
        });
        header.push({
          locale,
          files: [
            { public: backdrop, source: art.backdrop },
            ...art.sprites.map((sprite, index) => ({ public: creatures[index]!.sprite, source: sprite.file })),
          ],
          still: {
            id: compositionId(locale, HEADER_ASSET),
            width: HEADER_SIZE[0],
            height: HEADER_SIZE[1],
            props: { locale, backdrop, creatures, headline: lines },
          },
        });
      }
    }

    if (!wantsScreenshots) continue;
    const localeDir = path.join(captures, locale);
    if (!existsSync(localeDir)) {
      (mode === "render" ? problems : notes).push(`${locale}: no captures at ${localeDir} - run \`fastlane screenshots\``);
      continue;
    }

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
        if (lines === undefined) continue;
        keep.add(design.frame);
        if (!wanted(design.frame) || broken.has(design.frame)) continue;
        if (capture !== design.frame) tally(standIns, `${design.frame} draws the stand-in capture ${capture}`);

        const label = `${locale}/${deck.name}/${design.frame}`;
        try {
          const drawn = resolveScreenshot({ design, deck, deckDir, capture, locale });
          const [width, height] = deck.screenshot;
          screenshots.push({
            locale,
            deck,
            files: drawn.files,
            still: {
              id: compositionId(locale, deck.name, design.frame),
              width,
              height,
              props: { ...drawn.props, locale, deck: deck.name, frame: design.frame, headline: lines },
            },
          });
        } catch (error) {
          if (!(error instanceof StudioError)) throw error;
          if (mode === "render") problems.push(`${label}: ${error.message}`);
          else notes.push(`${label}: skipped - ${error.message}`);
        }
      }
      for (const frame of onDisk) if (!used.has(frame)) tally(undesigned, frame);
      owned.push({ locale, deck, keep });
    }
  }

  if (standIns.size > 0) notes.push(`Stand-ins: ${counted(standIns)}`);
  if (undesigned.size > 0) notes.push(`Captured with no design, so skipped: ${counted(undesigned)}`);
  if (uncaptured.size > 0) notes.push(`Designed but not captured yet: ${counted(uncaptured)}`);

  let web: StagedWebShot[] = [];
  if (options.web && wantsScreenshots) {
    const staged = webShots({ locales: options.locales, decks, frameQueries, captures });
    web = staged.shots;
    notes.push(...staged.notes);
  }

  write(dir, screenshots, web, search, header);
  return {
    dir,
    screenshots,
    search,
    header,
    passthrough,
    owned,
    web,
    problems,
    notes,
  };
}

/** A tally as a note's list: `name (2x), other (1x)`. */
const counted = (counts: Map<string, number>) => [...counts].map(([key, count]) => `${key} (${count}x)`).join(", ");

type WebShotsInput = {
  readonly locales: readonly string[];
  readonly decks: readonly Deck[];
  readonly frameQueries: readonly string[] | null;
  readonly captures: string;
};

/**
 * The landing pages' screenshots for a selection: every designed frame's capture in the deck the
 * iPhone frame draws, for each locale, at the canvas `webCanvas` gives the bezel. A frame drawn from
 * its stand-in, or with no capture yet, is noted rather than refused, as a render notes it: the
 * page that names it is what stops (`fastlane web_screenshots` refuses to commit while a page
 * names a missing image).
 */
function webShots({ locales, decks, frameQueries, captures }: WebShotsInput): { shots: StagedWebShot[]; notes: string[] } {
  const deck = decks.find((candidate) => candidate.frame === "iphone");
  if (deck === undefined) return { shots: [], notes: [] };
  const [width, height] = webCanvas(pngSize(IPHONE_BEZEL));
  const wanted = (frame: string) => frameQueries === null || frameQueries.some((query) => frameMatches(query, frame));
  const shots: StagedWebShot[] = [];
  const uncaptured = new Map<string, number>();
  const standIns = new Map<string, number>();
  const tally = (counts: Map<string, number>, key: string) => counts.set(key, (counts.get(key) ?? 0) + 1);
  for (const locale of locales) {
    const deckDir = path.join(captures, locale, deck.name);
    const onDisk = framesIn(deckDir);
    for (const design of SCREENSHOT_DESIGNS) {
      if (!wanted(design.frame)) continue;
      const capture = [design.frame, design.standIn].find((name) => name !== undefined && onDisk.includes(name));
      if (capture === undefined) {
        tally(uncaptured, design.frame);
        continue;
      }
      // A page names the frame, so a stand-in goes up under the frame's own name: say so.
      if (capture !== design.frame) tally(standIns, `${design.frame} draws the stand-in capture ${capture}`);
      const source = path.join(deckDir, `${capture}.png`);
      const image = `captures/${locale}/${deck.name}/${capture}.png`;
      shots.push({
        locale,
        files: [{ public: image, source }],
        still: {
          id: compositionId("web", locale, design.frame),
          width,
          height,
          props: { locale, frame: design.frame, capture: image, captureSize: pngSize(source) },
        },
      });
    }
  }
  const notes: string[] = [];
  if (standIns.size > 0) notes.push(`Stand-ins on the landing pages: ${counted(standIns)}`);
  if (uncaptured.size > 0) notes.push(`No ${deck.name} capture for the landing pages yet: ${counted(uncaptured)}`);
  return { shots, notes };
}

export type WebStage = { readonly dir: string; readonly web: readonly StagedWebShot[]; readonly notes: readonly string[] };

/** Stages the landing pages' screenshots alone, for their own render (cli/web.ts). */
export function stageWeb(options: WebShotsInput & { readonly dir: string }): WebStage {
  checkFrameQueries(options.frameQueries ? [...options.frameQueries] : null, SCREENSHOT_DESIGNS.map((design) => design.frame));
  const { shots, notes } = webShots(options);
  write(options.dir, [], shots, [], []);
  return { dir: options.dir, web: shots, notes };
}

/**
 * What a design asks for that no capture can make right: a piece drawn larger than its own
 * pixels, or creature art the app doesn't have. `npm run check` reports these too.
 */
/**
 * The most a folded iPhone Duo's piece may be enlarged past its own pixels. Its screen is short,
 * so a piece drawn pixel for pixel reads small beside the frame; the store shows the screenshot
 * far smaller than its 1398 px, where 1.12 is no softer than 1.
 */
const DUO_PIECE_CEILING = 1.12;

export function designProblems(design: ScreenshotDesign): string[] {
  const problems: string[] = [];
  const layouts: [string, FrameLayout | undefined][] = [
    ["iphone", design.iphone],
    ["ipad", design.ipad],
    ["duo", design.duo],
  ];
  for (const [device, layout] of layouts) {
    if (layout === undefined) continue;
    layout.cutouts.forEach((cutout, index) => {
      const source = cutout.part === undefined ? "" : ` of the ${cutout.part} part`;
      const which = `${device} cutout ${index + 1} (${cutout.regions.join(" + ")}${source})`;
      if (cutout.regions.length === 0) problems.push(`${which} names no region`);
      const ceiling = device === "duo" ? DUO_PIECE_CEILING : 1;
      if (!(cutout.scale > 0 && cutout.scale <= ceiling)) {
        problems.push(`${which} is drawn at ${cutout.scale} of its own pixels; a zoom-out is at most ${ceiling === 1 ? "pixel for pixel" : `${ceiling} of them`}`);
      }
      if (!(cutout.cornerRadius >= 0)) problems.push(`${which} has a negative corner radius`);
      const grow = cutout.grow === undefined ? [] : typeof cutout.grow === "number" ? [cutout.grow] : cutout.grow;
      if (grow.some((points) => !Number.isFinite(points))) problems.push(`${which} grows by something other than points`);
      if (cutout.part !== undefined && !/^[A-Za-z0-9-]+$/.test(cutout.part)) {
        problems.push(`${which} names a part that isn't a part's name (letters, digits and hyphens)`);
      }
      // A piece of another screen has no spot on this one to be drawn over: it has to name one.
      if (cutout.part !== undefined && (cutout.over === undefined || cutout.over.length === 0)) {
        problems.push(`${which} is cut from another screen, so it names the regions of this one it is drawn over`);
      }
      // A ceiling holds a piece that grows up: one pinned by its bottom.
      if (cutout.under !== undefined) {
        if (cutout.pin !== "bottom") problems.push(`${which} stays under a region, which only a piece pinned by its bottom can`);
        if (!(cutout.under.reach >= 0)) problems.push(`${which} reaches into the region it stays under by a negative distance`);
      }
      if (cutout.mask) {
        try {
          appImage(cutout.mask.target, cutout.mask.image);
        } catch (error) {
          if (!(error instanceof StudioError)) throw error;
          problems.push(`${which}'s mask: ${error.message}`);
        }
      }
    });
    if (layout.creature) {
      const { species, stage, width } = layout.creature;
      if (!(width > 0 && width <= 1)) problems.push(`the ${device} creature's width is ${width}; a share of the canvas, 0 to 1`);
      try {
        creatureSprite(species, stage);
      } catch (error) {
        if (!(error instanceof StudioError)) throw error;
        problems.push(error.message);
      }
    }
  }
  return problems;
}

type ResolveInput = {
  readonly design: ScreenshotDesign;
  readonly deck: Deck;
  readonly deckDir: string;
  /** The capture drawn: the frame's own, or its stand-in's. */
  readonly capture: string;
  readonly locale: string;
};

/** An image a cutout is cut from: where it sits in the staged public folder, its size, its regions. */
type Source = { readonly image: string; readonly size: PixelSize; readonly regions: Regions };

type Resolved = {
  readonly props: Omit<ScreenshotProps, "locale" | "deck" | "frame" | "headline">;
  readonly files: StagedFile[];
};

/**
 * One screenshot's images and geometry: its capture, the deck's backdrop behind it, its zoom-outs
 * cut by its regions file, and its creature art. Throws a StudioError naming what's missing.
 */
function resolveScreenshot({ design, deck, deckDir, capture, locale }: ResolveInput): Resolved {
  const device = deck.frame;
  if (device === null) throw new StudioError(`the ${deck.name} deck has no device frame to draw in`);
  const captureFile = path.join(deckDir, `${capture}.png`);
  const captureSize = pngSize(captureFile);

  const files: StagedFile[] = [
    { public: `captures/${locale}/${deck.name}/${capture}.png`, source: captureFile },
    { public: `backgrounds/${deck.name}.png`, source: backdropFile(deck) },
  ];

  const layout = layoutFor(design, device);
  const needsRegions = layout.cutouts.length > 0 || layout.creature !== undefined;
  const regions = needsRegions ? readRegions(path.join(deckDir, `${capture}.json`)) : null;
  const perPoint = regions ? pixelsPerPoint(regions, captureSize) : 1;

  // Each image a cutout is cut from: the frame's own capture, or a second screen of it, which the
  // suite files in a folder named after the frame. A part is read once, however many pieces it gives.
  const own: Source = { image: files[0]!.public, size: captureSize, regions: regions! };
  const parts = new Map<string, Source>();
  const sourceOf = (part: string | undefined): Source => {
    if (part === undefined) return own;
    const known = parts.get(part);
    if (known) return known;
    const file = path.join(deckDir, capture, `${part}.png`);
    if (!existsSync(file)) {
      throw new StudioError(`no ${part} part at ${file} - the screenshot suite captures it in the frame's test`);
    }
    const source: Source = {
      image: `captures/${locale}/${deck.name}/${capture}/${part}.png`,
      size: pngSize(file),
      regions: readRegions(path.join(deckDir, capture, `${part}.json`)),
    };
    files.push({ public: source.image, source: file });
    parts.set(part, source);
    return source;
  };

  const cutouts: StagedCutout[] = layout.cutouts.map((cutout) => {
    const source = sourceOf(cutout.part);
    const sourcePerPoint = pixelsPerPoint(source.regions, source.size);
    const rect = pixelRect(source.regions, cutout.regions, cutout.grow ?? 0, source.size);
    // Over the spot it came from, unless it names another - which a piece of a part always does.
    const spot = cutout.over ? pixelRect(regions!, cutout.over, 0, captureSize) : rect;
    const [offsetX, offsetY] = cutout.offset ?? [0, 0];
    // The artwork the app drew this surface with, laid where it drew it, to cut the piece by.
    let mask: StagedCutout["mask"] = null;
    if (cutout.mask) {
      const art = appImage(cutout.mask.target, cutout.mask.image);
      const publicPath = `art/${cutout.mask.target}/${path.basename(art.file)}`;
      if (!files.some((file) => file.public === publicPath)) files.push({ public: publicPath, source: art.file });
      mask = { image: publicPath, rect: exactPixelRect(source.regions, cutout.mask.region, source.size) };
    }
    // The region above it, on the frame's own screen, whose words it leaves whole.
    let ceiling: number | null = null;
    if (cutout.under) {
      const above = exactPixelRect(regions!, cutout.under.region, captureSize);
      ceiling = above.y + above.height - cutout.under.reach * perPoint;
    }
    return {
      image: source.image,
      imageSize: source.size,
      rect,
      cornerRadius: cutout.cornerRadius * sourcePerPoint,
      scale: cutout.scale,
      rotate: cutout.rotate ?? 0,
      spot,
      pin: cutout.pin ?? "center",
      across: cutout.across ?? "spot",
      offset: [offsetX * perPoint, offsetY * perPoint],
      mask,
      ceiling,
    };
  });

  let creature: StagedCreature | null = null;
  if (layout.creature) {
    const { species, stage, region, width, offset = [0, 0] } = layout.creature;
    const sprite = creatureSprite(species, stage);
    const drawn = width * deck.screenshot[0];
    if (drawn > sprite.size[0] + 0.5) {
      throw new StudioError(
        `the ${species}-${stage} sprite is ${sprite.size[0]} px wide, and ${width} of the canvas would draw it at ${Math.round(drawn)}: larger than its own pixels`,
      );
    }
    const publicPath = `art/${path.basename(sprite.file)}`;
    files.push({ public: publicPath, source: sprite.file });
    creature = {
      sprite: publicPath,
      spriteSize: sprite.size,
      anchor: pixelRect(regions!, [region], 0, captureSize),
      width,
      offset: [offset[0] * perPoint, offset[1] * perPoint],
    };
  }

  return {
    files,
    props: {
      capture: files[0]!.public,
      captureSize,
      device,
      backdrop: files[1]!.public,
      cutouts,
      creature,
    },
  };
}

/**
 * A deck's backdrop: marketing/studio/backgrounds/<deck>.png, exactly the deck's store size, so it
 * is drawn whole: never cropped, never stretched. The same for every frame and locale of the deck.
 */
function backdropFile(deck: Deck): string {
  const file = path.join(BACKGROUNDS, `${deck.name}.png`);
  if (!existsSync(file)) throw new StudioError(`no backdrop at ${file} for the ${deck.name} deck`);
  const [width, height] = pngSize(file);
  const [deckWidth, deckHeight] = deck.screenshot;
  if (width !== deckWidth || height !== deckHeight) {
    throw new StudioError(
      `the backdrop at ${file} is ${width}x${height}, not the ${deck.name} deck's ${deckWidth}x${deckHeight}`,
    );
  }
  return file;
}

/**
 * The header's backdrop: marketing/studio/backgrounds/header.png, exactly the header's size, so it
 * is drawn whole. The same for every locale.
 */
function headerBackdrop(): string {
  const file = path.join(BACKGROUNDS, `${HEADER_BACKGROUND}.png`);
  if (!existsSync(file)) throw new StudioError(`no backdrop at ${file}`);
  const [width, height] = pngSize(file);
  if (width !== HEADER_SIZE[0] || height !== HEADER_SIZE[1]) {
    throw new StudioError(`the backdrop at ${file} is ${width}x${height}, not the header's ${HEADER_SIZE[0]}x${HEADER_SIZE[1]}`);
  }
  return file;
}

/** The search asset's plate: the park photograph with its screen keyed out, at the size its corners are measured in. */
function searchPlateFile(): string {
  const file = path.join(BACKGROUNDS, `${SEARCH_PLATE}.png`);
  if (!existsSync(file)) throw new StudioError(`no plate at ${file}`);
  const [width, height] = pngSize(file);
  if (width !== SEARCH_PLATE_SIZE[0] || height !== SEARCH_PLATE_SIZE[1]) {
    throw new StudioError(
      `the plate at ${file} is ${width}x${height}, not the ${SEARCH_PLATE_SIZE[0]}x${SEARCH_PLATE_SIZE[1]} its screen's corners are measured in`,
    );
  }
  return file;
}

/** The header's creatures, the app's own sprites, left to right. */
function headerSprites(): Sprite[] {
  return HEADER_CREATURES.map((creature) => creatureSprite(creature.species, creature.stage));
}

/** What the header asks of the repo that no capture can make right. `npm run check` reports these. */
export function headerProblems(): string[] {
  try {
    headerSprites();
    headerBackdrop();
    return [];
  } catch (error) {
    if (!(error instanceof StudioError)) throw error;
    return [error.message];
  }
}

/** What the search asset asks of the repo that no capture can make right: its plate. `npm run check` reports these. */
export function searchProblems(): string[] {
  try {
    searchPlateFile();
    return [];
  } catch (error) {
    if (!(error instanceof StudioError)) throw error;
    return [error.message];
  }
}

/** A Remotion composition id: letters, digits and hyphens only. */
export const compositionId = (...parts: string[]) => parts.join("-").replace(/[^A-Za-z0-9-]/g, "-");

function write(
  dir: string,
  screenshots: readonly StagedScreenshot[],
  web: readonly StagedWebShot[],
  search: readonly StagedSearch[],
  header: readonly StagedHeader[],
) {
  rmSync(dir, { recursive: true, force: true });
  const publicDir = path.join(dir, "public");
  mkdirSync(publicDir, { recursive: true });
  for (const { files } of [...screenshots, ...web, ...search, ...header]) {
    for (const file of files) {
      const target = path.join(publicDir, file.public);
      if (existsSync(target)) continue;
      mkdirSync(path.dirname(target), { recursive: true });
      if (file.resize) {
        scaleImage({ image: file.source, out: target, size: file.resize });
        continue;
      }
      // Remotion's file server refuses symlinks, so each file is hard-linked: a real file
      // to the server, no copy on disk. A copy only where a link can't be made (another volume).
      try {
        linkSync(file.source, target);
      } catch {
        copyFileSync(file.source, target);
      }
    }
  }
  const data: StageData = {
    screenshots: screenshots.map(({ still }) => still),
    web: web.map(({ still }) => still),
    search: search.map(({ still }) => still),
    header: header.map(({ still }) => still),
  };
  writeFileSync(path.join(dir, "stage.json"), `${JSON.stringify(data, null, 2)}\n`);
}

export function requireNoProblems(staged: Stage) {
  if (staged.problems.length === 0) return;
  throw new StudioError(
    [`${staged.problems.length} problem(s) - nothing was rendered:`, ...staged.problems.map((p) => `  x ${p}`)].join("\n"),
  );
}
