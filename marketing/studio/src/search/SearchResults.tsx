// The App Store search asset (src/search.ts): Lucky's tank drawn onto the photographed iPhone's
// screen, under the photograph keyed to a plate. The capture is mapped onto the screen's four
// corners by a projective transform, which takes the photograph's slight perspective.

import type React from "react";
import { AbsoluteFill, Img, staticFile } from "remotion";
import type { SearchProps } from "../types";

/**
 * The CSS `matrix3d` that maps a `width` x `height` box, from its top-left corner, onto the four
 * points `to` (top left, top right, bottom right, bottom left): the homography through the four
 * corner pairs, solved as the unit square onto the quad and scaled by the box.
 */
export function quadTransform(width: number, height: number, to: readonly (readonly [number, number])[]): string {
  const [[x0, y0], [x1, y1], [x2, y2], [x3, y3]] = to as [[number, number], [number, number], [number, number], [number, number]];
  const dx1 = x1 - x2;
  const dx2 = x3 - x2;
  const dy1 = y1 - y2;
  const dy2 = y3 - y2;
  const sx = x0 - x1 + x2 - x3;
  const sy = y0 - y1 + y2 - y3;
  const det = dx1 * dy2 - dx2 * dy1;
  const g = (sx * dy2 - dx2 * sy) / det;
  const h = (dx1 * sy - sx * dy1) / det;
  const a = x1 - x0 + g * x1;
  const b = x3 - x0 + h * x3;
  const d = y1 - y0 + g * y1;
  const e = y3 - y0 + h * y3;
  // The unit square's homography, then the box scaled down into it: columns divided by its size.
  const m = [a / width, d / width, 0, g / width, b / height, e / height, 0, h / height, 0, 0, 1, 0, x0, y0, 0, 1];
  return `matrix3d(${m.join(",")})`;
}

export const SearchResults: React.FC<SearchProps> = ({ screen, screenSize, corners, plate }) => (
  <AbsoluteFill style={{ background: "#000" }}>
    <Img
      src={staticFile(screen)}
      style={{
        position: "absolute",
        left: 0,
        top: 0,
        width: screenSize[0],
        height: screenSize[1],
        transformOrigin: "0 0",
        transform: quadTransform(screenSize[0], screenSize[1], corners),
      }}
    />
    <Img src={staticFile(plate)} style={{ position: "absolute", inset: 0, width: "100%", height: "100%" }} />
  </AbsoluteFill>
);
