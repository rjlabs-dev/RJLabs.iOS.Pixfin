// What a screenshot draws over the phone, lifted toward the viewer: zoom-outs cut from the
// capture, and the creature from the app's own sprite. Both are placed by where the phone
// draws them, so each reads as that piece of the screen coming out of it.

import type React from "react";
import { Img, staticFile } from "remotion";
import type { StagedCreature, StagedCutout } from "../types";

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
 * A zoom-out: a region of a capture - the frame's own, or a second screen's - cut on the
 * element's own corners and drawn at its own pixel size or under it (so it stays sharp) over its
 * spot on the phone's screen, with a soft shadow. It is larger than its spot, so it grows past it:
 * from its centre both ways, or from the edge it is pinned by.
 */
export const Cutout: React.FC<{ cutout: StagedCutout; map: CaptureToCanvas }> = ({ cutout, map }) => {
  const { image, imageSize, rect, scale, cornerRadius, rotate, spot, pin, offset } = cutout;
  const width = rect.width * scale;
  const height = rect.height * scale;
  // The spot as the phone draws it, on the canvas.
  const spotLeft = map.left + (spot.x + offset[0]) * map.scale;
  const spotTop = map.top + (spot.y + offset[1]) * map.scale;
  const spotWidth = spot.width * map.scale;
  const spotHeight = spot.height * map.scale;
  const centerX = spotLeft + spotWidth / 2;
  const top = {
    center: spotTop + spotHeight / 2 - height / 2,
    top: spotTop,
    bottom: spotTop + spotHeight - height,
  }[pin];
  // A whole-pixel corner, so a piece drawn pixel for pixel lands on the canvas's own grid.
  const left = Math.round(centerX - width / 2);
  const roundedTop = Math.round(top);
  return (
    <div
      style={{
        position: "absolute",
        left,
        top: roundedTop,
        width,
        height,
        borderRadius: cornerRadius * scale,
        overflow: "hidden",
        transform: rotate === 0 ? undefined : `rotate(${rotate}deg)`,
        boxShadow: LIFT_SHADOW,
      }}
    >
      <Img
        src={staticFile(image)}
        style={{
          position: "absolute",
          display: "block",
          left: -rect.x * scale,
          top: -rect.y * scale,
          width: imageSize[0] * scale,
          height: imageSize[1] * scale,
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
