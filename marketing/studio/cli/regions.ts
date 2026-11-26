// A capture's regions file: where the elements a piece is cut from or placed by sit, read by the
// screenshot suite from the accessibility tree after the capture and filed beside it
// (fastlane/screenshots/<locale>/<deck>/NN_Name.json). Points from the screen's top left,
// with the screen's own size in points, so the studio scales by the PNG's own width:
//
//   { "regions": { "stepsBar": { "element": "tank.bar.steps", "x": 37.7, "y": 744,
//                                "width": 366.3, "height": 36 } },
//     "screen": { "width": 440, "height": 956 } }

import { existsSync, readFileSync } from "node:fs";
import type { PixelRect, PixelSize } from "../src/types.ts";
import { StudioError } from "./repo.ts";

type PointRect = { readonly x: number; readonly y: number; readonly width: number; readonly height: number };

export type Regions = {
  readonly file: string;
  readonly screen: { readonly width: number; readonly height: number };
  readonly regions: Readonly<Record<string, PointRect>>;
};

const isRect = (value: unknown): value is PointRect =>
  typeof value === "object" &&
  value !== null &&
  ["x", "y", "width", "height"].every((key) => Number.isFinite((value as Record<string, unknown>)[key]));

export function readRegions(file: string): Regions {
  if (!existsSync(file)) {
    throw new StudioError(`no regions file at ${file} - the screenshot suite records it beside the capture`);
  }
  let parsed: { screen?: unknown; regions?: Record<string, unknown> };
  try {
    parsed = JSON.parse(readFileSync(file, "utf8")) as typeof parsed;
  } catch (error) {
    throw new StudioError(`${file} isn't valid JSON (${(error as Error).message})`);
  }
  const screen = parsed.screen as { width?: unknown; height?: unknown } | undefined;
  if (!screen || !Number.isFinite(screen.width) || !Number.isFinite(screen.height)) {
    throw new StudioError(`${file} has no screen size`);
  }
  const regions: Record<string, PointRect> = {};
  for (const [name, rect] of Object.entries(parsed.regions ?? {})) {
    if (!isRect(rect)) throw new StudioError(`${file}: the region "${name}" isn't a rectangle`);
    regions[name] = rect;
  }
  return { file, screen: { width: Number(screen.width), height: Number(screen.height) }, regions };
}

/** Pixels per point: the capture's own width over the screen's in points, the same both ways. */
export function pixelsPerPoint(regions: Regions, capture: PixelSize): number {
  const across = capture[0] / regions.screen.width;
  const down = capture[1] / regions.screen.height;
  if (Math.abs(across - down) > 0.02) {
    throw new StudioError(
      `${regions.file} is for a ${regions.screen.width} x ${regions.screen.height} pt screen, which a ${capture[0]} x ${capture[1]} capture isn't`,
    );
  }
  return across;
}

/**
 * The union of the named regions, grown by `grow` points on every side - or across and down
 * apiece, as `[across, down]` - and kept on the screen, in the capture's pixels: whole pixels,
 * rounded outward, so a piece drawn pixel for pixel lands on the capture's own grid.
 */
export function pixelRect(
  regions: Regions,
  names: readonly string[],
  grow: number | readonly [number, number],
  capture: PixelSize,
): PixelRect {
  const missing = names.filter((name) => regions.regions[name] === undefined);
  if (missing.length > 0) {
    const known = Object.keys(regions.regions).join(", ") || "none";
    throw new StudioError(`${regions.file} has no region ${missing.join(", ")} (it has ${known})`);
  }
  const rects = names.map((name) => regions.regions[name] as PointRect);
  const scale = pixelsPerPoint(regions, capture);
  const [across, down] = typeof grow === "number" ? [grow, grow] : grow;
  const left = Math.max(0, Math.min(...rects.map((rect) => rect.x)) - across);
  const top = Math.max(0, Math.min(...rects.map((rect) => rect.y)) - down);
  const right = Math.min(regions.screen.width, Math.max(...rects.map((rect) => rect.x + rect.width)) + across);
  const bottom = Math.min(regions.screen.height, Math.max(...rects.map((rect) => rect.y + rect.height)) + down);
  const x = Math.max(0, Math.floor(left * scale));
  const y = Math.max(0, Math.floor(top * scale));
  return {
    x,
    y,
    width: Math.min(capture[0], Math.ceil(right * scale)) - x,
    height: Math.min(capture[1], Math.ceil(bottom * scale)) - y,
  };
}

/**
 * One region exactly as the capture records it, in the capture's pixels: not grown, not kept on
 * the screen and not rounded, so artwork laid over it lies where the app drew it.
 */
export function exactPixelRect(regions: Regions, name: string, capture: PixelSize): PixelRect {
  const rect = regions.regions[name];
  if (rect === undefined) {
    const known = Object.keys(regions.regions).join(", ") || "none";
    throw new StudioError(`${regions.file} has no region ${name} (it has ${known})`);
  }
  const scale = pixelsPerPoint(regions, capture);
  return { x: rect.x * scale, y: rect.y * scale, width: rect.width * scale, height: rect.height * scale };
}
