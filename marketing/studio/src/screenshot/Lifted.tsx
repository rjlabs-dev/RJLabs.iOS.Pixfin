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
  /** The middle of the screen across, on the canvas. */
  readonly centerX: number;
};

/** A soft shadow under a piece lifted off the screen: wide and low, as from light above. */
const LIFT_SHADOW = "0 26px 64px rgba(0, 0, 0, 0.42), 0 6px 18px rgba(0, 0, 0, 0.28)";

/**
 * The same lift under a piece cut by artwork's alpha, as a filter so it follows the outline
 * rather than the piece's box. Its blurs were matched to the box shadow's by eye.
 */
const LIFT_DROP_SHADOW = "drop-shadow(0 26px 32px rgba(0, 0, 0, 0.42)) drop-shadow(0 6px 9px rgba(0, 0, 0, 0.28))";

/**
 * A zoom-out: a region of a capture - the frame's own, or a second screen's - cut on the
 * element's own corners, or by the artwork the app drew it with, and drawn at its own pixel size
 * or under it (so it stays sharp) over its spot on the phone's screen, with a soft shadow. It is
 * larger than its spot, so it grows past it: from its centre both ways, or from the edge it is
 * pinned by. A piece pinned by its bottom under a ceiling grows up at most to it, drawn smaller
 * where its words make it taller than the room.
 */
export const Cutout: React.FC<{ cutout: StagedCutout; map: CaptureToCanvas }> = ({ cutout, map }) => {
  const { image, imageSize, rect, cornerRadius, rotate, spot, pin, across, offset, mask, ceiling } = cutout;
  // The spot as the phone draws it, on the canvas.
  const spotLeft = map.left + (spot.x + offset[0]) * map.scale;
  const spotTop = map.top + (spot.y + offset[1]) * map.scale;
  const spotWidth = spot.width * map.scale;
  const spotHeight = spot.height * map.scale;
  const scale =
    ceiling === null || pin !== "bottom"
      ? cutout.scale
      : Math.min(cutout.scale, (spotTop + spotHeight - (map.top + ceiling * map.scale)) / rect.height);
  const width = rect.width * scale;
  const height = rect.height * scale;
  // The offset moves it off the screen's middle as it does off its spot's.
  const centerX = across === "screen" ? map.centerX + offset[0] * map.scale : spotLeft + spotWidth / 2;
  const top = {
    center: spotTop + spotHeight / 2 - height / 2,
    top: spotTop,
    bottom: spotTop + spotHeight - height,
    above: spotTop - height,
    below: spotTop + spotHeight,
  }[pin];
  // A whole-pixel corner, so a piece drawn pixel for pixel lands on the canvas's own grid.
  const left = Math.round(centerX - width / 2);
  const roundedTop = Math.round(top);
  const capture = (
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
  );
  const box: React.CSSProperties = {
    position: "absolute",
    left,
    top: roundedTop,
    width,
    height,
    transform: rotate === 0 ? undefined : `rotate(${rotate}deg)`,
  };

  if (mask === null) {
    return (
      <div style={{ ...box, borderRadius: cornerRadius * scale, overflow: "hidden", boxShadow: LIFT_SHADOW }}>
        {capture}
      </div>
    );
  }

  // The artwork where the app drew it, in the piece's own coordinates: its alpha is the outline.
  const artwork = staticFile(mask.image);
  const maskStyle = {
    image: `url("${artwork}")`,
    size: `${mask.rect.width * scale}px ${mask.rect.height * scale}px`,
    position: `${(mask.rect.x - rect.x) * scale}px ${(mask.rect.y - rect.y) * scale}px`,
  };
  return (
    <>
      {/* The shadow on a wrapper: a filter on the masked element itself would be masked away. */}
      <div style={{ ...box, filter: LIFT_DROP_SHADOW }}>
        <div
          style={{
            position: "absolute",
            inset: 0,
            overflow: "hidden",
            maskImage: maskStyle.image,
            maskSize: maskStyle.size,
            maskPosition: maskStyle.position,
            maskRepeat: "no-repeat",
            WebkitMaskImage: maskStyle.image,
            WebkitMaskSize: maskStyle.size,
            WebkitMaskPosition: maskStyle.position,
            WebkitMaskRepeat: "no-repeat",
          }}
        >
          {capture}
        </div>
      </div>
      {/* A CSS mask isn't something Remotion waits for. Loading the artwork through <Img> as
          well holds the still until it has loaded, so the mask is there when it is taken. */}
      <Img src={artwork} style={{ position: "absolute", left: 0, top: 0, width: 1, height: 1, opacity: 0 }} />
    </>
  );
};

/**
 * The creature from the app's own sprite, centred where the phone draws it, or moved off that
 * the way it faces, and larger, so it covers the creature in the phone and swims out past the
 * phone's edges.
 */
export const Breakout: React.FC<{ creature: StagedCreature; canvasWidth: number; map: CaptureToCanvas }> = ({
  creature,
  canvasWidth,
  map,
}) => {
  const { anchor, sprite, spriteSize, offset } = creature;
  const width = creature.width * canvasWidth;
  const height = (width * spriteSize[1]) / spriteSize[0];
  const centerX = map.left + (anchor.x + anchor.width / 2 + offset[0]) * map.scale;
  const centerY = map.top + (anchor.y + anchor.height / 2 + offset[1]) * map.scale;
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
