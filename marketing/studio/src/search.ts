// The App Store search asset, as data: a 3:2 still that stands in for the screenshots in App Store
// search on iOS and iPadOS 27 and later (App Store Connect's "Search results" creative asset). A
// photograph of a hand holding an iPhone on a park path at golden hour, with Lucky the betta's tank
// on its screen: 01_Walk's tank, a sub-adult on Day 4 in Still Water, captured with its betta named
// Lucky as a second screen of that frame (`01_Walk/search.png`). No words but the app's own.
//
// The photograph was generated with a flat magenta screen and keyed to a plate with a hole where
// the screen is (marketing/studio/backgrounds/search.png); the studio draws the capture under the
// plate, mapped onto the screen's four corners, so the photograph's bezel and Dynamic Island sit
// over it.
//
// Read by the command line and bundled by webpack, so this file imports nothing at runtime.

/** The asset's name to the selectors (`--frame search`). */
export const SEARCH_ASSET = "Search";

/** Its file in each locale's folder: marketing/creative/<locale>/search-results.png. */
export const SEARCH_FILE = "search-results.png";

/**
 * 1920 x 1280, App Store Connect's smallest 3:2 for it (it takes up to 3840 x 2560). The
 * photograph is 1536 x 1024, so a larger asset would only upscale it further.
 */
export const SEARCH_SIZE = [1920, 1280] as const;

/** The plate: marketing/studio/backgrounds/search.png, the photograph with its screen keyed out. */
export const SEARCH_PLATE = "search";

/** The plate's size, which its screen's corners are measured in. */
export const SEARCH_PLATE_SIZE = [1536, 1024] as const;

/** The capture drawn on the screen: a second screen of 01_Walk, on the iPhone. */
export const SEARCH_SCREEN = { frame: "01_Walk", part: "search", deck: "iPhone" } as const;

/**
 * The screen's corners in the plate's pixels - top left, top right, bottom right, bottom left -
 * where its straight edges meet: fitted to the hole's sides and pushed half a pixel out, so the
 * capture fills the hole's rounded corners and the bezel covers what lies past them. Measured
 * again whenever the plate changes.
 */
export const SEARCH_SCREEN_CORNERS = [
  [598.0, 119.4],
  [900.2, 111.5],
  [913.1, 752.2],
  [612.9, 759.6],
] as const;
