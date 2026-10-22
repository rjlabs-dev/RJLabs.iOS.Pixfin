// The device frames' geometry: the bezel artwork's size and the screen opening measured inside
// it, and where a capture lands in a frame. Plain data and arithmetic, so the command line places
// things on the phone exactly as the bundle draws it.

import type { DeviceFrameKind, PixelSize } from "../types.ts";

/** The bezel artwork's size in pixels, and the screen opening measured inside it. */
export const IPHONE = { width: 1022, height: 2082 };
export const IPHONE_SCREEN = { left: 52, top: 46, width: 918, height: 1990, cornerRadius: 126 };

/** The iPad body's proportions, and its screen as a share of the body. */
export const IPAD = { width: 770, height: 1000 };
export const IPAD_SCREEN = { left: 0.04, top: 0.028, width: 0.92, height: 0.944 };

/**
 * The folded iPhone Duo's body, drawn in code: its outer screen, 466 x 678 pt, inside an even bezel,
 * in body units. The screen's corners are tight on the hinge side, the left, and round on the
 * other, 8 and 59 pt as the simulator draws them; the front camera sits at the top of the right
 * side's column, over the clock the status cluster stands under it.
 */
export const DUO = { width: 1000, height: 1423 };
export const DUO_POINT = 930 / 466;
export const DUO_SCREEN = {
  left: 35,
  top: 35,
  width: 930,
  height: 1353,
  hingeRadius: 8 * DUO_POINT,
  outerRadius: 59 * DUO_POINT,
  camera: { x: 411 * DUO_POINT, y: 38 * DUO_POINT, diameter: 22 * DUO_POINT },
};

const BODIES = { iphone: IPHONE, ipad: IPAD, duo: DUO } as const;

/** A frame's height for a given width. */
export const frameHeight = (kind: DeviceFrameKind, width: number) => (width * BODIES[kind].height) / BODIES[kind].width;

/** The screen opening inside a frame of the given width, from the frame's top left. */
export function screenOpening(kind: DeviceFrameKind, width: number) {
  const height = frameHeight(kind, width);
  if (kind === "iphone") {
    return {
      left: (IPHONE_SCREEN.left / IPHONE.width) * width,
      top: (IPHONE_SCREEN.top / IPHONE.height) * height,
      width: (IPHONE_SCREEN.width / IPHONE.width) * width,
      height: (IPHONE_SCREEN.height / IPHONE.height) * height,
    };
  }
  if (kind === "duo") {
    return {
      left: (DUO_SCREEN.left / DUO.width) * width,
      top: (DUO_SCREEN.top / DUO.height) * height,
      width: (DUO_SCREEN.width / DUO.width) * width,
      height: (DUO_SCREEN.height / DUO.height) * height,
    };
  }
  return {
    left: IPAD_SCREEN.left * width,
    top: IPAD_SCREEN.top * height,
    width: IPAD_SCREEN.width * width,
    height: IPAD_SCREEN.height * height,
  };
}

/**
 * Where the capture lands in a frame of the given width: its top left, from the frame's,
 * and the canvas pixels each of its own pixels takes. The capture covers the screen from
 * the top, so one a hair taller than the opening loses its bottom rows (the home
 * indicator's) rather than the status bar. Everything drawn over the phone from the capture,
 * a zoom-out or the creature, is placed by this, so it lands on the pixels it came from.
 */
export function capturePlacement(kind: DeviceFrameKind, width: number, capture: PixelSize) {
  const screen = screenOpening(kind, width);
  const scale = Math.max(screen.width / capture[0], screen.height / capture[1]);
  return {
    left: screen.left + (screen.width - capture[0] * scale) / 2,
    top: screen.top,
    scale,
  };
}

