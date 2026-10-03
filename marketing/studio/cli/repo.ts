import { closeSync, existsSync, openSync, readdirSync, readFileSync, readSync } from "node:fs";
import path from "node:path";
import type { DeviceFrameKind } from "../src/types.ts";
import { DEVICES, SNAPFILE } from "./paths.ts";

/** A capture or screenshot file name: `NN_Name.png`. */
export const FRAME_FILE = /^\d{2}_[^/]+\.png$/;

export class StudioError extends Error {}

/** A Snapfile list, `name([...])`: its quoted strings, its comments dropped. */
function snapfileList(name: string): string[] {
  const source = readFileSync(SNAPFILE, "utf8");
  const block = new RegExp(`^${name}\\(\\[([\\s\\S]*?)\\]\\)`, "m").exec(source)?.[1];
  if (block === undefined) throw new StudioError(`Couldn't read ${name}([...]) from ${SNAPFILE}.`);
  const items = block
    .split("\n")
    .map((line) => line.replace(/#.*$/, ""))
    .flatMap((line) => [...line.matchAll(/"([^"]+)"/g)].map((match) => match[1] as string));
  if (items.length === 0) throw new StudioError(`fastlane/Snapfile's ${name}([...]) is empty.`);
  return items;
}

/**
 * The Snapfile's `languages([...])`, parsed rather than restated: they are App Store
 * Connect's own locale codes, the folder names everything downstream is filed under.
 */
export const snapfileLocales = (): string[] => snapfileList("languages");

/** The Snapfile's `devices([...])`: the simulators, by name, that the screenshots and takes are made on. */
export const snapfileDevices = (): string[] => snapfileList("devices");

export type Deck = {
  readonly name: string;
  readonly screenshot: readonly [number, number];
  /** null for a deck copied through untouched. */
  readonly frame: DeviceFrameKind | null;
  readonly preview?: {
    readonly size: readonly [number, number];
    readonly set: string;
    /** How many times slower than real time the app runs while the preview's takes are recorded. */
    readonly timeScale: number;
  };
};

/** The studio's device table, in its own order. */
export function loadDecks(): Deck[] {
  const table = JSON.parse(readFileSync(DEVICES, "utf8")) as {
    decks: Record<string, Omit<Deck, "name">>;
  };
  return Object.entries(table.decks).map(([name, deck]) => {
    const [width, height] = deck.screenshot;
    if (!Number.isInteger(width) || !Number.isInteger(height)) {
      throw new StudioError(`devices.json: ${name} needs a [width, height] screenshot size.`);
    }
    if (deck.frame !== null && deck.frame !== "iphone" && deck.frame !== "ipad") {
      throw new StudioError(`devices.json: ${name} names an unknown frame "${String(deck.frame)}".`);
    }
    const timeScale = deck.preview?.timeScale;
    if (deck.preview && !(typeof timeScale === "number" && Number.isFinite(timeScale) && timeScale >= 1)) {
      throw new StudioError(`devices.json: ${name}'s preview needs a timeScale of at least 1.`);
    }
    return { name, ...deck };
  });
}

/** The frame-named PNGs in a folder, by name without the extension. Empty if it doesn't exist. */
export function framesIn(folder: string): string[] {
  if (!existsSync(folder)) return [];
  return readdirSync(folder)
    .filter((file) => FRAME_FILE.test(file))
    .map((file) => file.replace(/\.png$/, ""))
    .sort();
}

/** The locale folders under the captures root. */
export function localesIn(root: string): string[] {
  if (!existsSync(root)) return [];
  return readdirSync(root, { withFileTypes: true })
    .filter((entry) => entry.isDirectory())
    .map((entry) => entry.name)
    .sort();
}

/** A PNG's size from its header: width and height are big-endian at bytes 16 and 20. */
export function pngSize(file: string): [number, number] {
  const header = Buffer.alloc(24);
  const handle = openSync(file, "r");
  try {
    readSync(handle, header, 0, 24, 0);
  } finally {
    closeSync(handle);
  }
  if (header.toString("latin1", 12, 16) !== "IHDR") throw new StudioError(`${file} is not a PNG.`);
  return [header.readUInt32BE(16), header.readUInt32BE(20)];
}

export const relative = (file: string, from: string) => path.relative(from, file) || ".";
