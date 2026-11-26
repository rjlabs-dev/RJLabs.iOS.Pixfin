// The product page header: one centred line in ink over pale water blue, and under it a row of
// the app caught working - the clownfish over the real Goals met card, Pixfin cheering behind the
// real widget showing Bubbles the moon jellyfish, the blue tang over a real Gallery row. Read by
// Node and bundled by webpack, so this file imports only types.

import type { HeadlineDesign, LayerDesign } from "./designs.ts";

export const HEADER_ASSET = "Header";
export const HEADER_FILE = "header.png";
export const HEADER_SIZE = [3840, 1646] as const;

/**
 * Everything important stays inside this box. Measured from App Store Connect's previews:
 * iPhone crops to the middle ~2500 px, with controls down to y 684 at the outer corners;
 * landscape iPad crops to y 159-1309, with controls down to ~380. This box clears both.
 */
export const HEADER_SAFE_AREA = { x: 920, y: 443, width: 2000, height: 760 } as const;

/** The iPhone captures the header is cut from. The lanes read this list to know when to make it. */
export const HEADER_CAPTURES = ["03_Plan", "04_Collect", "06_Glance"];

/** The deck whose captures it is cut from: the iPhone's, drawn at the scale they were taken. */
export const HEADER_DECK = "iPhone";

/** One line, no highlight: 150 px, no wider than the safe area. */
export const HEADER_HEADLINE: HeadlineDesign = { fontSize: 150, top: 450, maxWidth: HEADER_SAFE_AREA.width };

/**
 * The row under the line, from the approved mock (`Pixfin mockup/header.png`): three groups across
 * the safe area, each a creature over a piece of the app, tilted a little apart. Pixfin's waist is
 * behind the widget, which sits over the bottom of its body.
 */
export const HEADER_LAYERS: readonly LayerDesign[] = [
  { kind: "piece", capture: "03_Plan", regions: ["goalsMetCard"], cornerRadius: 20, width: 640, rotate: -4, place: { center: [1320, 1000] } },
  { kind: "sprite", species: "clownfish", stage: "mature", centerX: 1260, centerY: 770, width: 400 },
  { kind: "pixfin", pose: "raised", face: "happy", centerX: 1920, top: 690, width: 520 },
  { kind: "piece", capture: "06_Glance", part: "jelly", regions: ["widget"], cornerRadius: 24, width: 560, rotate: 2, place: { center: [1920, 1090] } },
  {
    kind: "piece", capture: "04_Collect", regions: ["goldfish", "betta", "guppy"], grow: 4, cornerRadius: 18, width: 640, rotate: 4,
    place: { center: [2570, 1000] },
  },
  { kind: "sprite", species: "blue-tang", stage: "mature", centerX: 2610, centerY: 760, width: 380 },
];
