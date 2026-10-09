// The App Store product page header, as data: a still at the top of the product page on iOS and
// iPadOS 27 and later (App Store Connect's "Product page header" creative asset). Grown Bubbles
// alone in Still Water's teal, beside screenshot 1's headline. A still because the App Preview
// autoplays just below the header and the search asset is the video: a calm still leaves the
// motion to them, and can be drawn at full resolution.
//
// Read by the command line and bundled by webpack, so this file imports nothing at runtime.

/** The asset's name to the selectors (`--frame header`). */
export const HEADER_ASSET = "Header";

/** Its file in each locale's folder: marketing/creative/<locale>/header.png. */
export const HEADER_FILE = "header.png";

/** App Store Connect's 21:9 header, the only image size it takes for one besides a 16:9 universal. */
export const HEADER_SIZE = [3840, 1646] as const;

/**
 * Its water: the app's own, rendered offscreen at the header's size (`HeaderWaterExport`, written
 * by 01_Walk's test), filed beside the screenshots' water as fastlane/water/<deck>/header.png.
 * The newest of the decks' copies is drawn: it is the same render on either device.
 */
export const HEADER_WATER = "header";

/** The headline: screenshot 1's, read from the locale's copy rather than written twice. */
export const HEADER_HEADLINE_FRAME = "01_Walk";

/** The one creature: grown Bubbles, the app's betta at its last stage, facing right as drawn. */
export const HEADER_CREATURE = { species: "betta", stage: "mature" } as const;

/**
 * Where everything that matters sits, centred on the canvas. Measured off App Store Connect's
 * previews (2026-10-10): an iPhone shows the full height but only the middle ~2500 px across,
 * with its back and share buttons over the top corners down to y 684 (out to x 1076 and in from
 * x 2764); a landscape iPad shows the full width but only y 159-1309, with its tab bar and
 * buttons down to y ~380. Centred, at most 760 tall and 2000 across, the art clears both:
 * Bubbles' tail passes just under the iPhone's back button, and the line stays clear of the
 * iPad's tab bar.
 * Apple's own "Art Safe Area" (1646 x 661 at (1097, 493), from its Photoshop header template)
 * is nearly the same box; the extra width is what lets the line be read on an iPhone.
 *
 * Mirrored in `HeaderWaterExport.openWater`, which keeps the water's particles out of it: change
 * both together.
 */
export const HEADER_SAFE_AREA = { x: 920, y: 443, width: 2000, height: 760 } as const;

/**
 * How Bubbles and the line sit in it: side by side, Bubbles facing right into the line, the pair
 * centred across and down. Bubbles' height is a share of the area's; the line's type size too.
 */
export const HEADER_LAYOUT = {
  creatureHeight: 0.78,
  gap: 0.04,
  /** The line's type size before fitting, as a share of the area's height. */
  fontSize: 0.2,
} as const;
