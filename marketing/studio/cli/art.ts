import { existsSync, readFileSync } from "node:fs";
import path from "node:path";
import type { PixelSize } from "../src/types.ts";
import { appAssets, ART, CREATURE_ART } from "./paths.ts";
import { pngSize, StudioError } from "./repo.ts";

export type Sprite = { readonly file: string; readonly size: PixelSize };

/**
 * The app's own sprite for a species at a growth stage: the `<species>-<stage>` imageset in
 * CreatureArt's catalog, its file named by the imageset's Contents.json as Xcode reads it.
 */
export function creatureSprite(species: string, stage: string): Sprite {
  const name = `${species}-${stage}`;
  const imageset = path.join(CREATURE_ART, species, `${name}.imageset`);
  if (!existsSync(path.join(imageset, "Contents.json"))) {
    throw new StudioError(`The creature art has no ${name} imageset (${imageset}).`);
  }
  return imagesetImage(imageset);
}

/**
 * Artwork from a Swift package target's own asset catalog: the `<name>` imageset in
 * `Sources/<target>/Resources/Assets.xcassets`, as Xcode reads it - the watch bezel the app
 * draws the watch with, say, which the studio cuts the captured watch by.
 */
export function appImage(target: string, name: string): Sprite {
  const imageset = path.join(appAssets(target), `${name}.imageset`);
  if (!existsSync(path.join(imageset, "Contents.json"))) {
    throw new StudioError(`${target}'s asset catalog has no ${name} imageset (${imageset}).`);
  }
  return imagesetImage(imageset);
}

/** An imageset's universal image, its file named by its Contents.json. */
function imagesetImage(imageset: string): Sprite {
  const contents = path.join(imageset, "Contents.json");
  const images = (JSON.parse(readFileSync(contents, "utf8")) as { images?: { filename?: string; idiom?: string }[] })
    .images;
  const filename = images?.find((image) => (image.idiom ?? "universal") === "universal" && image.filename)?.filename;
  if (filename === undefined) throw new StudioError(`${contents} names no universal image.`);
  const file = path.join(imageset, filename);
  if (!existsSync(file)) throw new StudioError(`${contents} names ${filename}, which isn't there.`);
  return { file, size: pngSize(file) };
}

/** The diver's sprites, from the Diver target's catalog: its body and its arm. */
export function diverSprites(): { body: Sprite; arm: Sprite } {
  return { body: appImage("Diver", "diver-body"), arm: appImage("Diver", "diver-arm") };
}

export type WalkerArt = {
  readonly file: string;
  readonly size: PixelSize;
  readonly window: { readonly x: number; readonly y: number; readonly width: number; readonly height: number; readonly radius: number };
};

/** A walker the screenshots draw (art/walker-<device>.png), with its window, from art/walkers.json. */
export function walkerArt(device: string): WalkerArt {
  const table = JSON.parse(readFileSync(path.join(ART, "walkers.json"), "utf8")) as Record<
    string,
    { image: string; size: [number, number]; window: WalkerArt["window"] }
  >;
  const entry = table[device];
  if (entry === undefined) throw new StudioError(`art/walkers.json has no ${device} walker - run art/prepare.py`);
  const file = path.join(ART, entry.image);
  if (!existsSync(file)) throw new StudioError(`no ${file} - run art/prepare.py`);
  return { file, size: entry.size, window: entry.window };
}

/**
 * The Works with Apple Health badge for a locale, as Apple supplies it: French for the French
 * listings, English everywhere else. Its size is its SVG's own viewBox.
 */
export function healthBadge(locale: string): Sprite {
  const file = path.join(ART, locale.startsWith("fr") ? "apple-health-fr.svg" : "apple-health-en.svg");
  if (!existsSync(file)) throw new StudioError(`no badge at ${file}`);
  const box = /viewBox="([\d.\s-]+)"/.exec(readFileSync(file, "utf8").slice(0, 2000))?.[1]?.trim().split(/\s+/).map(Number);
  if (box === undefined || box.length !== 4) throw new StudioError(`${file} has no viewBox to size it by`);
  return { file, size: [box[2] as number, box[3] as number] };
}
