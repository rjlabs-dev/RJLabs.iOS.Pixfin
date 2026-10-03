import { existsSync, readFileSync } from "node:fs";
import path from "node:path";
import type { PixelSize } from "../src/types.ts";
import { appAssets, CREATURE_ART } from "./paths.ts";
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
