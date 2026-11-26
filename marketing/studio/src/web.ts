// The landing pages' screenshots: rjlabs.app/apps/pixfin/, one page a language, shows the App
// Store screenshots' iPhone captures as the phone alone, in the deck's plain white body, on
// transparency, so the page's own section colour shows round it, and with no headline, which the
// page writes beside it in real, translatable text. `npm run web` renders them (cli/web.ts) as WebP
// into the site's repo.
//
// Imports only types, so Node and webpack both read it.

import { deviceScreen } from "./look.ts";
import type { PixelSize } from "./types.ts";

export const WEB_SHOT = {
  /** The phone's width in pixels: the widest the page draws it (about 360 CSS px) at 2x. */
  deviceWidth: 720,
  /**
   * Transparent room on every side for the shadow, which is baked in: a CSS shadow on the page
   * would trace the image's rectangle, where a drop shadow drawn here follows the phone.
   */
  pad: 64,
  shadow: "0 24px 48px rgba(12, 74, 110, 0.30)",
  /** cwebp's quality for the colour; the alpha is lossless, so the phone's edge stays clean. */
  quality: 78,
} as const;

/**
 * The frames the pages show: the ones whose capture is a phone screen. 05 and 06 are showcases
 * of share cards and of the widget and the watch, which no phone shows, and 01 and 07 draw none.
 */
export const WEB_FRAMES = ["02_Grow", "03_Plan", "04_Collect"] as const;

/** The canvas a web shot is rendered at: the white phone, `deviceWidth` wide, with `pad` round it. */
export function webCanvas(capture: PixelSize): [number, number] {
  const { bezel, screenHeight } = deviceScreen("iphone", WEB_SHOT.deviceWidth, capture);
  return [WEB_SHOT.deviceWidth + 2 * WEB_SHOT.pad, Math.round(screenHeight + 2 * bezel) + 2 * WEB_SHOT.pad];
}

/** The iPhone capture's size: the deck's store size, which every iPhone capture is. */
export const IPHONE_CAPTURE: PixelSize = [1320, 2868];

/** A web shot's file name: the frame's, lowercased, since it becomes a URL path segment. */
export const webShotFile = (frame: string) => `${frame.toLowerCase()}.webp`;
