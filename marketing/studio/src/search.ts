// The search asset: one goldfish, an emotional headline and the steps-to-growth explanation.
// Read by Node and bundled by webpack, so this file imports nothing at runtime.

export const SEARCH_ASSET = "Search";
export const SEARCH_FILE = "search-results.png";

/** App Store Connect's minimum 3:2 size; the goldfish is drawn below its native pixel size. */
export const SEARCH_SIZE = [1920, 1280] as const;
