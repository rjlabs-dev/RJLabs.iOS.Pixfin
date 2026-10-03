// What a screenshot draws over the phone, lifted toward the viewer: zoom-outs cut from the
// capture, and the creature from the app's own sprite. Both are placed by where the phone
// draws them, so each reads as that piece of the screen coming out of it.

import type React from "react";
import { Img, staticFile } from "remotion";
import type { PixelSize, StagedCreature, StagedCutout } from "../types";

/** Maps a point in the capture's pixels to the canvas: where the phone draws it. */
export type CaptureToCanvas = {
  readonly left: number;
  readonly top: number;
  /** Canvas pixels per capture pixel, as the phone draws the screen. */
  readonly scale: number;
};

/** A soft shadow under a piece lifted off the screen: wide and low, as from light above. */
const LIFT_SHADOW = "0 26px 64px rgba(0, 0, 0, 0.42), 0 6px 18px rgba(0, 0, 0, 0.28)";

/**
 * A zoom-out: a region of the capture, cut on the element's own corners, drawn at its own
 * pixel size or under it (so it stays sharp) over the spot it came from, with a soft shadow.
 */
export const Cutout: React.FC<{
  cutout: StagedCutout;
  capture: string;
  captureSize: PixelSize;
  map: CaptureToCanvas;
}> = ({ cutout, capture, captureSize, map }) => {
  const { rect, scale, cornerRadius, rotate, offset } = cutout;
  const width = rect.width * scale;
  const height = rect.height * scale;
  const centerX = map.left + (rect.x + rect.width / 2 + offset[0]) * map.scale;
  const centerY = map.top + (rect.y + rect.height / 2 + offset[1]) * map.scale;
  // A whole-pixel corner, so a piece drawn pixel for pixel lands on the canvas's own grid.
  const left = Math.round(centerX - width / 2);
  const top = Math.round(centerY - height / 2);
  return (
    <div
      style={{
        position: "absolute",
        left,
        top,
        width,
        height,
        borderRadius: cornerRadius * scale,
        overflow: "hidden",
        transform: rotate === 0 ? undefined : `rotate(${rotate}deg)`,
        boxShadow: LIFT_SHADOW,
      }}
    >
      <Img
        src={staticFile(capture)}
        style={{
          position: "absolute",
          display: "block",
          left: -rect.x * scale,
          top: -rect.y * scale,
          width: captureSize[0] * scale,
          height: captureSize[1] * scale,
        }}
      />
    </div>
  );
};

/**
 * The creature from the app's own sprite, centred where the phone draws it and larger, so
 * it covers the creature in the phone and swims out past the phone's edges.
 */
export const Breakout: React.FC<{ creature: StagedCreature; canvasWidth: number; map: CaptureToCanvas }> = ({
  creature,
  canvasWidth,
  map,
}) => {
  const { anchor, sprite, spriteSize } = creature;
  const width = creature.width * canvasWidth;
  const height = (width * spriteSize[1]) / spriteSize[0];
  const centerX = map.left + (anchor.x + anchor.width / 2) * map.scale;
  const centerY = map.top + (anchor.y + anchor.height / 2) * map.scale;
  return (
    <Img
      src={staticFile(sprite)}
      style={{
        position: "absolute",
        display: "block",
        left: centerX - width / 2,
        top: centerY - height / 2,
        width,
        height,
        // Follows the sprite's own outline, so the shadow is the fish's and not a box.
        filter: "drop-shadow(0 30px 34px rgba(0, 0, 0, 0.38))",
      }}
    />
  );
};
