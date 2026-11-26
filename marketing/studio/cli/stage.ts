// Staging: everything the bundle draws, gathered in one folder Remotion can serve.
//
// Remotion loads files over HTTP from its public folder, so a capture on disk can't be handed to
// it as a file:// path. A stage folder holds a `public/` with every image the assets draw,
// hard-linked rather than copied: the captures from fastlane/screenshots, with any second screens
// filed beside them, the walkers and the badge from art/, and the diver's and the creatures'
// sprites from the app's own catalogs. Beside it, `stage.json` holds every asset with its props
// resolved here, in Node - every layer placed in its scene's pixels - which the bundle imports
// through the `@stage` alias, so Remotion Studio and a render read exactly the same data.
//
// Studio and renders stage into separate folders, so a render never rewrites what a running
// Studio is showing.

import { copyFileSync, existsSync, linkSync, mkdirSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";
import { HEADLINES, type LayerDesign, SCENES, type SceneDesign, sceneCaptures, SHIPPED_FRAMES } from "../src/designs.ts";
import { HEADER_ASSET, HEADER_CAPTURES, HEADER_DECK, HEADER_HEADLINE, HEADER_LAYERS, HEADER_SIZE } from "../src/header.ts";
import { COLORS, deviceScreen, POSES } from "../src/look.ts";
import type {
  DeviceFrameKind,
  SceneStill,
  StageData,
  StagedFrame,
  StagedImage,
  StagedLayer,
  StagedPhone,
  StagedSlot,
  WebShotStill,
} from "../src/types.ts";
import { IPHONE_CAPTURE, WEB_FRAMES, webCanvas } from "../src/web.ts";
import { appImage, creatureSprite, diverSprites, healthBadge, walkerArt } from "./art.ts";
import { loadCopy, type LocaleCopy } from "./copy.ts";
import { bubbleLine } from "./diver.ts";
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
  /** The captures root: <locale>/<deck>/NN_Name.png. */
  readonly captures: string;
  /** Stage the landing pages' screenshots too, for Remotion Studio to show beside the rest. */
  readonly web?: boolean;
  readonly dir: string;
};

/** A file the bundle draws: where it sits in the staged public folder, and where it comes from. */
export type StagedFile = { readonly public: string; readonly source: string };

export type StagedScreenshot = {
  readonly still: SceneStill;
  readonly locale: string;
  readonly deck: Deck;
  readonly files: readonly StagedFile[];
};

export type Passthrough = { readonly locale: string; readonly deck: Deck; readonly frame: string; readonly source: string };

/** One locale's App Store product page header (src/header.ts). */
export type StagedHeader = { readonly still: SceneStill; readonly locale: string; readonly files: readonly StagedFile[] };

/** A landing-page screenshot: a frame's iPhone capture in the white phone alone (src/web.ts). */
export type StagedWebShot = { readonly still: WebShotStill; readonly locale: string; readonly files: readonly StagedFile[] };

/** An output folder the run owns, with every frame it should hold when the run is done. */
export type OwnedDeck = { readonly locale: string; readonly deck: Deck; readonly keep: ReadonlySet<string> };

export type Stage = {
  readonly dir: string;
  readonly screenshots: readonly StagedScreenshot[];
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
  const header: StagedHeader[] = [];
  const passthrough: Passthrough[] = [];
  const owned: OwnedDeck[] = [];
  const uncaptured = new Map<string, number>();
  const tally = (counts: Map<string, number>, key: string) => counts.set(key, (counts.get(key) ?? 0) + 1);
  const fail = (...messages: string[]) => (mode === "render" ? problems : notes).push(...messages);

  // Every frame a query could name, so a typo fails rather than quietly rendering nothing. The
  // header is named like a frame (`--frame header`).
  const nameable = new Set<string>([...SHIPPED_FRAMES, HEADER_ASSET]);
  for (const locale of options.locales) {
    for (const deck of decks) {
      if (deck.frame === null) for (const frame of framesIn(path.join(captures, locale, deck.name))) nameable.add(frame);
    }
  }
  checkFrameQueries(frameQueries ? [...frameQueries] : null, nameable);
  const wanted = (frame: string) => frameQueries === null || frameQueries.some((query) => frameMatches(query, frame));
  const wantsHeader = frameQueries === null || frameQueries.some((query) => frameMatches(query, HEADER_ASSET));
  // A scene renders whole when any of its frames is asked for: each frame is a slice of one picture.
  const wantsScene = (scene: SceneDesign) => scene.frames.some((frame) => wanted(frame.frame));

  // A design's own mistakes stop every render of it: report them once.
  for (const device of ["iphone", "ipad", "duo"] as const) {
    for (const scene of SCENES) {
      if (!wantsScene(scene)) continue;
      fail(...designProblems(scene.layers[device]).map((problem) => `${scene.frames.map((f) => f.frame).join("+")} on ${device}: ${problem}`));
    }
  }
  if (wantsHeader) for (const problem of designProblems(HEADER_LAYERS)) fail(`the header: ${problem}`);

  for (const locale of options.locales) {
    const result = loadCopy(locale, SHIPPED_FRAMES);
    const copy = result.copy;
    if (result.problems.length > 0) fail(...(mode === "render" ? result.problems : [`${locale}: skipped - ${result.problems.join("; ")}`]));

    if (wantsHeader && copy !== null) {
      const deck = decks.find((candidate) => candidate.name === HEADER_DECK);
      const deckDir = path.join(captures, locale, HEADER_DECK);
      const missing = HEADER_CAPTURES.filter((capture) => !existsSync(path.join(deckDir, `${capture}.png`)));
      if (missing.length > 0) {
        fail(`${locale}: no header - it is cut from the ${HEADER_DECK} captures ${missing.join(", ")}, which aren't on disk`);
      } else {
        try {
          const resolved = resolveScene({
            locale,
            deckName: HEADER_DECK,
            device: deck?.frame ?? "iphone",
            deckDir,
            copy,
            layers: HEADER_LAYERS,
          });
          const frames: StagedFrame[] = [{ name: HEADER_ASSET, ground: COLORS.water, headline: copy.header, mark: null }];
          header.push({
            locale,
            files: resolved.files,
            still: {
              id: compositionId(locale, HEADER_ASSET),
              width: HEADER_SIZE[0],
              height: HEADER_SIZE[1],
              props: { locale, deck: "creative", frames, index: 0, headline: HEADER_HEADLINE, layers: resolved.layers },
            },
          });
          notes.push(...resolved.notes.map((note) => `${locale}/header: ${note}`));
        } catch (error) {
          if (!(error instanceof StudioError)) throw error;
          fail(`${locale}/header: ${error.message}`);
        }
      }
    }

    const localeDir = path.join(captures, locale);
    if (!existsSync(localeDir)) {
      if (SCENES.some(wantsScene)) fail(`${locale}: no captures at ${localeDir} - run \`fastlane screenshots\``);
      continue;
    }

    for (const deck of decks) {
      const deckDir = path.join(localeDir, deck.name);
      const onDisk = framesIn(deckDir);

      if (deck.frame === null) {
        if (onDisk.length === 0) continue;
        owned.push({ locale, deck, keep: new Set(onDisk) });
        for (const frame of onDisk) {
          if (wanted(frame)) passthrough.push({ locale, deck, frame, source: path.join(deckDir, `${frame}.png`) });
        }
        continue;
      }
      const device = deck.frame;

      const keep = new Set<string>();
      for (const scene of SCENES) {
        const needed = sceneCaptures(scene, device);
        const missing = needed.filter((capture) => !onDisk.includes(capture));
        if (missing.length > 0) {
          if (wantsScene(scene)) for (const frame of scene.frames) tally(uncaptured, `${frame.frame} (needs ${missing.join(", ")})`);
          continue;
        }
        if (copy === null) continue;
        for (const frame of scene.frames) keep.add(frame.frame);
        if (!wantsScene(scene)) continue;

        const label = `${locale}/${deck.name}/${scene.frames.map((frame) => frame.frame).join("+")}`;
        try {
          const resolved = resolveScene({ locale, deckName: deck.name, device, deckDir, copy, layers: scene.layers[device] });
          notes.push(...resolved.notes.map((note) => `${label}: ${note}`));
          const frames: StagedFrame[] = scene.frames.map((frame) => ({
            name: frame.frame,
            ground: COLORS[frame.ground],
            headline: copy.headlines.get(frame.frame) ?? [],
            mark: frame.mark,
          }));
          const [width, height] = deck.screenshot;
          scene.frames.forEach((frame, index) => {
            screenshots.push({
              locale,
              deck,
              files: resolved.files,
              still: {
                id: compositionId(locale, deck.name, frame.frame),
                width,
                height,
                props: { locale, deck: deck.name, frames, index, headline: HEADLINES[device], layers: resolved.layers },
              },
            });
          });
        } catch (error) {
          if (!(error instanceof StudioError)) throw error;
          fail(`${label}: ${error.message}`);
        }
      }
      if (onDisk.length > 0 || keep.size > 0) owned.push({ locale, deck, keep });
    }
  }

  if (uncaptured.size > 0) notes.push(`Not captured yet, so not drawn: ${counted(uncaptured)}`);

  let web: StagedWebShot[] = [];
  if (options.web) {
    const staged = webShots({ locales: options.locales, decks, frameQueries, captures });
    web = staged.shots;
    notes.push(...staged.notes);
  }

  write(dir, screenshots, web, header);
  return { dir, screenshots, header, passthrough, owned, web, problems, notes };
}

/** A tally as a note's list: `name (2x), other (1x)`. */
const counted = (counts: Map<string, number>) => [...counts].map(([key, count]) => `${key} (${count}x)`).join(", ");

type ResolveInput = {
  readonly locale: string;
  readonly deckName: string;
  readonly device: DeviceFrameKind;
  /** The folder the scene's captures are filed in: <captures>/<locale>/<deck>. */
  readonly deckDir: string;
  readonly copy: LocaleCopy;
  readonly layers: readonly LayerDesign[];
};

/** A capture or a second screen of one, as the stage serves it, with its regions once read. */
type Source = StagedImage & { readonly file: string; regions: () => Regions };

/** Where a capture is drawn in the scene: a point in its pixels to scene pixels, and its scale. */
type Placement = { readonly map: (x: number, y: number) => readonly [number, number]; readonly scale: number; readonly phone?: StagedPhone };

/**
 * The most a piece may be drawn past its own pixels: pixel for pixel everywhere, and 1.12 on the
 * folded iPhone Duo, whose short screen draws pieces small; the store shows that deck far smaller
 * than its 1398 px, where 1.12 is no softer.
 */
const PIECE_CEILING: Record<DeviceFrameKind, number> = { iphone: 1, ipad: 1, duo: 1.12 };

/**
 * One scene's layers placed in its pixels, and the files they draw. Throws a StudioError naming
 * what's missing: a capture, a second screen, a region, a sprite, the art.
 */
function resolveScene({ locale, deckName, device, deckDir, copy, layers }: ResolveInput) {
  const files: StagedFile[] = [];
  const notes: string[] = [];
  const add = (file: StagedFile) => {
    if (!files.some((known) => known.public === file.public)) files.push(file);
    return file.public;
  };
  const sources = new Map<string, Source>();
  const sourceOf = (capture: string, part?: string): Source => {
    const key = part === undefined ? capture : `${capture}/${part}`;
    const known = sources.get(key);
    if (known) return known;
    const file = path.join(deckDir, `${key}.png`);
    if (!existsSync(file)) {
      throw new StudioError(
        part === undefined ? `no capture at ${file}` : `no ${part} part at ${file} - the screenshot suite captures it in ${capture}'s test`,
      );
    }
    let regions: Regions | null = null;
    const source: Source = {
      file,
      image: add({ public: `captures/${locale}/${deckName}/${key}.png`, source: file }),
      size: pngSize(file),
      regions: () => (regions ??= readRegions(path.join(deckDir, `${key}.json`))),
    };
    sources.set(key, source);
    return source;
  };
  /** Where each capture shown in a device is drawn, by the capture's name. */
  const placements = new Map<string, Placement>();
  const staged: StagedLayer[] = [];

  for (const layer of layers) {
    switch (layer.kind) {
      case "phone": {
        const source = sourceOf(layer.capture);
        const { bezel, scale } = deviceScreen(device, layer.width, source.size);
        const phone: StagedPhone = {
          kind: "phone",
          device,
          capture: { image: source.image, size: source.size },
          x: layer.x,
          y: layer.y,
          width: layer.width,
          slots: [],
        };
        placements.set(layer.capture, {
          map: (x, y) => [layer.x + bezel + x * scale, layer.y + bezel + y * scale],
          scale,
          phone,
        });
        staged.push(phone);
        break;
      }
      case "walker": {
        const source = sourceOf(layer.capture);
        const art = walkerArt(layer.art);
        const scale = layer.width / art.size[0];
        const boxWidth = art.window.width * scale;
        const boxHeight = art.window.height * scale;
        const cover = Math.max(boxWidth / source.size[0], boxHeight / source.size[1]);
        const left = layer.x + art.window.x * scale + (boxWidth - source.size[0] * cover) / 2;
        const top = layer.y + art.window.y * scale;
        placements.set(layer.capture, { map: (x, y) => [left + x * cover, top + y * cover], scale: cover });
        staged.push({
          kind: "walker",
          art: { image: add({ public: `art/${path.basename(art.file)}`, source: art.file }), size: art.size },
          window: art.window,
          capture: { image: source.image, size: source.size },
          x: layer.x,
          y: layer.y,
          width: layer.width,
        });
        break;
      }
      case "piece": {
        const source = sourceOf(layer.capture, layer.part);
        const regions = source.regions();
        const perPoint = pixelsPerPoint(regions, source.size);
        const rect = pixelRect(regions, layer.regions, layer.grow ?? 0, source.size);
        const most = PIECE_CEILING[device];
        let scale = layer.width / rect.width;
        if (scale > most) {
          notes.push(`${layer.regions.join(" + ")} is ${rect.width} px wide, so it is drawn at ${Math.round(rect.width * most)}, not ${layer.width}`);
          scale = most;
        }
        let center: readonly [number, number];
        if ("center" in layer.place) {
          center = layer.place.center;
        } else {
          const placement = placements.get(layer.capture);
          if (placement?.phone === undefined) throw new StudioError(`${layer.regions.join(" + ")} is lifted off a phone showing ${layer.capture}, and none does`);
          const [x, y] = placement.map(rect.x + rect.width / 2, rect.y + rect.height / 2);
          center = [x + layer.place.lift[0], y + layer.place.lift[1]];
          if (layer.place.slot) {
            (placement.phone.slots as StagedSlot[]).push({ rect, cornerRadius: layer.cornerRadius * perPoint });
          }
        }
        let mask: { image: string; rect: { x: number; y: number; width: number; height: number } } | null = null;
        if (layer.mask) {
          const art = appImage(layer.mask.target, layer.mask.image);
          mask = {
            image: add({ public: `art/${layer.mask.target}/${path.basename(art.file)}`, source: art.file }),
            rect: exactPixelRect(regions, layer.mask.region, source.size),
          };
        }
        staged.push({
          kind: "piece",
          source: { image: source.image, size: source.size },
          rect,
          cornerRadius: layer.cornerRadius * perPoint,
          scale,
          rotate: layer.rotate ?? 0,
          centerX: center[0],
          centerY: center[1],
          mask,
        });
        break;
      }
      case "pixfin": {
        const { body, arm } = diverSprites();
        staged.push({
          kind: "pixfin",
          body: { image: add({ public: "art/Diver/diver-body.png", source: body.file }), size: body.size },
          arm: { image: add({ public: "art/Diver/diver-arm.png", source: arm.file }), size: arm.size },
          centerX: layer.centerX,
          top: layer.top,
          width: layer.width,
          ...POSES[layer.pose],
          face: layer.face,
        });
        break;
      }
      case "bubble": {
        const placement = placements.get(layer.over.capture);
        if (placement === undefined) throw new StudioError(`the bubble is over ${layer.over.capture}, which no phone or walker shows`);
        const source = sourceOf(layer.over.capture);
        const region = exactPixelRect(source.regions(), layer.over.region, source.size);
        const [, centerY] = placement.map(region.x + region.width / 2, region.y + region.height / 2);
        staged.push({
          kind: "bubble",
          text: bubbleLine(locale),
          x: layer.x,
          width: layer.width,
          centerY: centerY + (layer.below ?? 0),
          fontSize: layer.fontSize,
          rotate: layer.rotate,
          tail: layer.tail,
        });
        break;
      }
      case "badge": {
        const badge = healthBadge(locale);
        staged.push({
          kind: "badge",
          badge: { image: add({ public: `art/${path.basename(badge.file)}`, source: badge.file }), size: badge.size },
          centerX: layer.centerX,
          top: layer.top,
          height: layer.height,
          caption: copy.healthCaption,
          captionSize: layer.captionSize,
        });
        break;
      }
      case "sprite": {
        const sprite = creatureSprite(layer.species, layer.stage);
        const width = Math.min(layer.width, sprite.size[0]);
        staged.push({
          kind: "sprite",
          sprite: { image: add({ public: `art/${path.basename(sprite.file)}`, source: sprite.file }), size: sprite.size },
          centerX: layer.centerX,
          centerY: layer.centerY,
          width,
          rotate: layer.rotate ?? 0,
        });
        break;
      }
    }
  }
  return { layers: staged, files, notes };
}

/**
 * What a scene's layers ask for that no capture can make right: art the repo doesn't have, a piece
 * that names no region, a lift off a phone the scene doesn't draw. `npm run check` reports these.
 */
export function designProblems(layers: readonly LayerDesign[]): string[] {
  const problems: string[] = [];
  const shown = new Set(layers.filter((layer) => layer.kind === "phone" || layer.kind === "walker").map((layer) => ("capture" in layer ? layer.capture : "")));
  const phones = new Set(layers.filter((layer) => layer.kind === "phone").map((layer) => ("capture" in layer ? layer.capture : "")));
  const check = (what: () => unknown) => {
    try {
      what();
    } catch (error) {
      if (!(error instanceof StudioError)) throw error;
      problems.push(error.message);
    }
  };
  layers.forEach((layer, index) => {
    const which = `layer ${index + 1} (${layer.kind})`;
    switch (layer.kind) {
      case "walker":
        check(() => walkerArt(layer.art));
        break;
      case "piece":
        if (layer.regions.length === 0) problems.push(`${which} names no region`);
        if (!(layer.width > 0)) problems.push(`${which} has no width`);
        if (!(layer.cornerRadius >= 0)) problems.push(`${which} has a negative corner radius`);
        if (layer.part !== undefined && !/^[A-Za-z0-9-]+$/.test(layer.part)) problems.push(`${which} names a part that isn't a part's name`);
        if ("lift" in layer.place && !phones.has(layer.capture)) problems.push(`${which} is lifted off ${layer.capture}, which no phone in the scene shows`);
        if (layer.mask) check(() => appImage(layer.mask!.target, layer.mask!.image));
        break;
      case "pixfin":
        check(() => diverSprites());
        break;
      case "bubble":
        if (!shown.has(layer.over.capture)) problems.push(`${which} is over ${layer.over.capture}, which no phone or walker shows`);
        break;
      case "badge":
        check(() => healthBadge("en-US"));
        check(() => healthBadge("fr-FR"));
        break;
      case "sprite":
        check(() => creatureSprite(layer.species, layer.stage));
        break;
      case "phone":
        break;
    }
  });
  return problems;
}

type WebShotsInput = {
  readonly locales: readonly string[];
  readonly decks: readonly Deck[];
  readonly frameQueries: readonly string[] | null;
  readonly captures: string;
};

/**
 * The landing pages' screenshots for a selection: each web frame's iPhone capture, for each locale,
 * in the white phone at the one canvas the pages draw. A frame with no capture yet is noted rather
 * than refused: the page that names it is what stops (`fastlane web_screenshots` refuses to commit
 * while a page names a missing image).
 */
function webShots({ locales, decks, frameQueries, captures }: WebShotsInput): { shots: StagedWebShot[]; notes: string[] } {
  const deck = decks.find((candidate) => candidate.frame === "iphone");
  if (deck === undefined) return { shots: [], notes: [] };
  const [width, height] = webCanvas(IPHONE_CAPTURE);
  const wanted = (frame: string) => frameQueries === null || frameQueries.some((query) => frameMatches(query, frame));
  const shots: StagedWebShot[] = [];
  const uncaptured = new Map<string, number>();
  const notes: string[] = [];
  for (const locale of locales) {
    const deckDir = path.join(captures, locale, deck.name);
    for (const frame of WEB_FRAMES) {
      if (!wanted(frame)) continue;
      const source = path.join(deckDir, `${frame}.png`);
      if (!existsSync(source)) {
        uncaptured.set(frame, (uncaptured.get(frame) ?? 0) + 1);
        continue;
      }
      const size = pngSize(source);
      if (size[0] !== IPHONE_CAPTURE[0] || size[1] !== IPHONE_CAPTURE[1]) {
        notes.push(`${locale}/${frame}: ${size[0]} x ${size[1]}, not the iPhone's ${IPHONE_CAPTURE[0]} x ${IPHONE_CAPTURE[1]}, so the pages get none`);
        continue;
      }
      const image = `captures/${locale}/${deck.name}/${frame}.png`;
      shots.push({
        locale,
        files: [{ public: image, source }],
        still: { id: compositionId("web", locale, frame), width, height, props: { locale, frame, capture: image, captureSize: size } },
      });
    }
  }
  if (uncaptured.size > 0) notes.push(`No ${deck.name} capture for the landing pages yet: ${counted(uncaptured)}`);
  return { shots, notes };
}

export type WebStage = { readonly dir: string; readonly web: readonly StagedWebShot[]; readonly notes: readonly string[] };

/** Stages the landing pages' screenshots alone, for their own render (cli/web.ts). */
export function stageWeb(options: WebShotsInput & { readonly dir: string }): WebStage {
  checkFrameQueries(options.frameQueries ? [...options.frameQueries] : null, WEB_FRAMES);
  const { shots, notes } = webShots(options);
  write(options.dir, [], shots, []);
  return { dir: options.dir, web: shots, notes };
}

/** A Remotion composition id: letters, digits and hyphens only. */
export const compositionId = (...parts: string[]) => parts.join("-").replace(/[^A-Za-z0-9-]/g, "-");

function write(dir: string, screenshots: readonly StagedScreenshot[], web: readonly StagedWebShot[], header: readonly StagedHeader[]) {
  rmSync(dir, { recursive: true, force: true });
  const publicDir = path.join(dir, "public");
  mkdirSync(publicDir, { recursive: true });
  for (const { files } of [...screenshots, ...web, ...header]) {
    for (const file of files) {
      const target = path.join(publicDir, file.public);
      if (existsSync(target)) continue;
      mkdirSync(path.dirname(target), { recursive: true });
      // Remotion's file server refuses symlinks, so each file is hard-linked: a real file to the
      // server, no copy on disk. A copy only where a link can't be made (another volume).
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
    header: header.map(({ still }) => still),
  };
  writeFileSync(path.join(dir, "stage.json"), `${JSON.stringify(data, null, 2)}\n`);
}

export function requireNoProblems(staged: Stage) {
  if (staged.problems.length === 0) return;
  throw new StudioError([`${staged.problems.length} problem(s) - nothing was rendered:`, ...staged.problems.map((p) => `  x ${p}`)].join("\n"));
}
