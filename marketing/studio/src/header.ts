// The App Store product page header, as data: a still at the top of the product page on iOS and
// iPadOS 27 and later (App Store Connect's "Product page header" creative asset). Three grown
// Tropical Reef creatures under screenshot 1's headline, on the sunlit reef the screenshots stand
// on. A still because the App Preview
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
 * Its backdrop: marketing/studio/backgrounds/header.png, a reef painted in ChatGPT to match the
 * screenshot decks' (coral and seaweed framing the edges, open water in the middle), exactly the
 * header's size. The same for every locale.
 */
export const HEADER_BACKGROUND = "header";

/** The headline: screenshot 1's, read from the locale's copy rather than written twice. */
export const HEADER_HEADLINE_FRAME = "01_Walk";

/**
 * The three creatures, left to right, each at its last stage: the two reef fish everyone knows on
 * either side of the seahorse, three colours (orange, yellow, royal blue) clear of the water and of
 * each other, and two horizontal shapes around an upright one. Both fish face the seahorse: the
 * sprites face right as drawn, so the blue tang is mirrored. `height` is a share of the row's.
 */
export const HEADER_CREATURES = [
  { species: "clownfish", stage: "mature", height: 0.8, mirrored: false },
  { species: "seahorse", stage: "mature", height: 1, mirrored: false },
  { species: "blue-tang", stage: "mature", height: 0.8, mirrored: true },
] as const;

/**
 * Where everything that matters sits, centred on the canvas. Measured off App Store Connect's
 * previews (2026-10-10): an iPhone shows the full height but only the middle ~2500 px across,
 * with its back and share buttons over the top corners down to y 684 (out to x 1076 and in from
 * x 2764); a landscape iPad shows the full width but only y 159-1309, with its tab bar and
 * buttons down to y ~380. Centred, at most 760 tall and 2000 across, the art clears both.
 * Apple's own "Art Safe Area" (1646 x 661 at (1097, 493), from its Photoshop header template)
 * is nearly the same box; the extra width is what lets the line be read on an iPhone.

 */
export const HEADER_SAFE_AREA = { x: 920, y: 443, width: 2000, height: 760 } as const;

/**
 * How the line and the creatures sit in it: the line across the top, the creatures in a row under
 * it, the whole centred down. Every size is a share of the area's height, the gaps between the
 * creatures a share of its width.
 */
export const HEADER_LAYOUT = {
  /** The line's type size before fitting. */
  fontSize: 0.17,
  /** Between the line and the row. */
  gap: 0.03,
  /** The row's height: the tallest creature's. */
  rowHeight: 0.64,
  /** Between two creatures. */
  creatureGap: 0.05,
} as const;
