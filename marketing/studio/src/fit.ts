// How far the display type had to shrink to fit, reported by a render. A headline's lines never
// wrap: a line too wide for the canvas scales the whole headline down instead, and one size fits
// every caption of a preview, so a long line in one caption shrinks them all. The scale is what
// says whether a language's copy still reads at search-result size, so the bundle reports it as a
// Remotion artifact and the command line prints it for every asset it renders.
//
// Imports nothing, so Node and webpack both read it.

/** The artifact's file name, which the bundle emits once per asset and a render reads back. */
export const FIT_ARTIFACT = "fit.json";

export type FitReport =
  /** A screenshot's headline: its size as a share of its full size, 1 when every line fits. */
  | { readonly kind: "headline"; readonly scale: number }
  /** A preview's captions: the one size they share, in pixels, and as a share of the base size. */
  | { readonly kind: "captions"; readonly fontSize: number; readonly scale: number };
