// The device frames' geometry: the bezel artwork's size and the screen opening measured inside
// it, and where a capture lands in a frame. Plain data and arithmetic, so the command line places
// things on the phone exactly as the bundle draws it (the search asset's creatures hand over to
// the app on the take's own pixels).

import type { DeviceFrameKind, PixelSize } from "../types.ts";

/** The bezel artwork's size in pixels, and the screen opening measured inside it. */
export const IPHONE = { width: 1022, height: 2082 };
export const IPHONE_SCREEN = { left: 52, top: 46, width: 918, height: 1990, cornerRadius: 126 };

/** The iPad body's proportions, and its screen as a share of the body. */
export const IPAD = { width: 770, height: 1000 };
export const IPAD_SCREEN = { left: 0.04, top: 0.028, width: 0.92, height: 0.944 };

/** A frame's height for a given width. */
export const frameHeight = (kind: DeviceFrameKind, width: number) =>
  kind === "iphone" ? (width * IPHONE.height) / IPHONE.width : (width * IPAD.height) / IPAD.width;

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

