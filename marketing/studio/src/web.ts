// The landing pages' screenshots: rjlabs.app/apps/pixfin/, one page a language, shows the App
// Store screenshots' iPhone captures as the phone alone, in its bezel, on transparency, so the
// page's own section colour shows round it, and with no headline, which the page writes beside it
// in real, translatable text. `npm run web` renders them (cli/web.ts) as WebP into the site's repo.
//
// Imports nothing, so Node and webpack both read it.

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
 * The canvas a web shot is rendered at: the phone, at `deviceWidth` and the height its bezel's
 * own proportions give, with `pad` round it. `bezel` is the bezel artwork's size in pixels.
 */
export function webCanvas(bezel: readonly [number, number]): [number, number] {
  const deviceHeight = Math.round((WEB_SHOT.deviceWidth * bezel[1]) / bezel[0]);
  return [WEB_SHOT.deviceWidth + 2 * WEB_SHOT.pad, deviceHeight + 2 * WEB_SHOT.pad];
}

/** A web shot's file name: the frame's, lowercased, since it becomes a URL path segment. */
export const webShotFile = (frame: string) => `${frame.toLowerCase()}.webp`;
