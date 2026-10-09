// The App Store product page header, as data: a still at the top of the product page on iOS and
// iPadOS 27 and later (App Store Connect's "Product page header" creative asset). Grown Bubbles
// alone in Bubbles' own water, beside screenshot 1's headline. A still because the App Preview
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
 * Apple's "Art Safe Area", read from its product page header template
 * (creative_assets-product_page_header_template-static.psd, the Photoshop "Header" template
 * App Store asset best practices links): the part every device and orientation shows. Everything
 * that matters stays inside it; the water runs to the edges.
 */
export const HEADER_SAFE_AREA = { x: 1097, y: 493, width: 1646, height: 661 } as const;

/**
 * Where Bubbles and the line sit inside the safe area, as shares of it. Bubbles on the left,
 * facing right into the line, its height a share of the safe area's and centred down it; the line
 * in the rest, centred in its column. `inset` keeps both clear of the safe area's edges.
 */
export const HEADER_LAYOUT = {
  inset: 0.02,
  creatureHeight: 0.84,
  gap: 0.035,
  /** The line's type size before fitting, as a share of the safe area's height. */
  fontSize: 0.165,
} as const;
