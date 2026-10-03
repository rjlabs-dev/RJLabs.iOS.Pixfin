// What the studio knows how to make. Read by the command line (to stage the captures each
// design draws and to check the copy) and by the bundle (to lay the designs out), so this
// file imports nothing: Node runs it with its types stripped, and webpack bundles it.

/**
 * A piece of a capture drawn out of the phone, larger: a zoom-out. Cut from the elements a
 * regions file names, by their accessibility ids: the frame's own capture's, drawn over the spot
 * it was cut from so it reads as that piece of the screen lifted toward the viewer, or a second
 * screen's the suite captured in the same test (a part), drawn over a spot it names on the
 * frame's screen.
 */
export type Cutout = {
  /**
   * The second screen it is cut from, by the name the suite gave it (`NN_Name/<part>.png`), or
   * absent for the frame's own capture.
   */
  readonly part?: string;
  /** The regions, by name in its capture's regions file, whose union is cut out. */
  readonly regions: readonly string[];
  /**
   * Points the union grows by on every side - the padding of the panel around them, say - or
   * across and down apiece, for a row whose neighbours sit closer above and below than beside it.
   */
  readonly grow?: number | readonly [number, number];
  /** The mask's corner radius in points: the element's own, so the cut follows its edge. */
  readonly cornerRadius: number;
  /**
   * Its size as a share of its capture's own pixels: 1 draws it pixel for pixel, the sharpest it
   * can be, and larger is refused. The phone draws the screen smaller than that, so even a piece
   * drawn at 1 is enlarged against the phone.
   */
  readonly scale: number;
  /** Degrees it is turned by, clockwise. */
  readonly rotate?: number;
  /**
   * The regions of the frame's own capture it is centred over. A piece cut from the frame's
   * capture is centred over the spot it came from when this is absent; a piece cut from a part
   * has no spot on this screen, so it names one.
   */
  readonly over?: readonly string[];
  /**
   * Which edge of the piece stays on the same edge of its spot as it is enlarged: its top, so it
   * grows down over what sits under the spot, or its bottom, so it grows up over what sits above.
   * Absent, it grows from its centre both ways - and covers what sits on either side.
   */
  readonly pin?: "top" | "bottom";
  /** How far it is moved off that spot, in the frame capture's points. */
  readonly offset?: readonly [number, number];
};

/**
 * The creature drawn again over the phone from the app's own sprite, larger than the phone
 * draws it and centred on it, so it covers the creature in the phone and swims out past the
 * phone's edges.
 */
export type CreatureBreakout = {
  /** The species and growth stage the phone shows: the sprite is `<species>-<stage>`. */
  readonly species: string;
  readonly stage: string;
  /** The region the phone draws the creature in, which the sprite is centred on. */
  readonly region: string;
  /** The sprite's width as a share of the canvas width. Never more than its own pixels. */
  readonly width: number;
};

/** What a screenshot draws over its device: its zoom-outs and its creature. */
export type FrameLayout = {
  /** The zoom-outs, drawn in this order over the device and the creature. */
  readonly cutouts: readonly Cutout[];
  readonly creature?: CreatureBreakout;
};

/**
 * One screenshot design, keyed by the frame name the screenshot suite gives its capture.
 * The suite owns which frames are captured; this owns how each one is drawn. A capture
 * with no design here is reported and skipped, never shipped bare.
 *
 * Behind every design is the water the suite captured for its frame, the app's own,
 * full screen at the canvas size: fastlane/water/<deck>/<frame>.png.
 */
export type ScreenshotDesign = {
  /** The capture's name on disk (`NN_Name`), and the name of the screenshot it becomes. */
  readonly frame: string;
  /** How it's drawn in the iPhone's frame. */
  readonly iphone: FrameLayout;
  /**
   * How it's drawn in the iPad's: its regions are the iPad's own, in its own points, and
   * its grids and margins differ. The iPhone's layout until it has its own.
   */
  readonly ipad?: FrameLayout;
  /**
   * A capture drawn in this frame's place until the suite captures the frame itself.
   * The frame's own capture wins whenever it is on disk.
   */
  readonly standIn?: string;
};

/** The layout a design draws in a device frame. */
export const layoutFor = (design: ScreenshotDesign, device: "iphone" | "ipad"): FrameLayout =>
  (device === "ipad" ? design.ipad : undefined) ?? design.iphone;

export const SCREENSHOT_DESIGNS: readonly ScreenshotDesign[] = [
  {
    frame: "01_Walk",
    iphone: {
      cutouts: [
        // The steps panel: the bar and today's walk, inside the glass panel's 16 pt padding
        // and its 20 pt corners. Drawn pixel for pixel, which on the phone is about 1.4x.
        { regions: ["stepsBar", "dailyWalk"], grow: 16, cornerRadius: 20, scale: 1 },
      ],
      creature: { species: "betta", stage: "sub-adult", region: "creature", width: 0.92 },
    },
    // A first pass, which the iPad deck's own design replaces: the sprite is narrower than the
    // iPad canvas, so here the betta only covers the one in the device.
    ipad: {
      cutouts: [{ regions: ["stepsBar", "dailyWalk"], grow: 16, cornerRadius: 20, scale: 0.85 }],
      creature: { species: "betta", stage: "sub-adult", region: "creature", width: 0.62 },
    },
  },
  {
    frame: "02_Collect",
    iphone: {
      // Three collected tiles lifted out of the grid as cards, the dolphin on top: each its
      // cell, the square and the caption under it, with 4 pt of the water around it and
      // corners concentric with the tile's own 14 pt. Each card covers its own tile and
      // caption whole and no other text: the guppy's and the dolphin's run off the phone's
      // right edge, the stingray's sits between the Amazon header and the tab bar. Fitted to
      // the en-US grid, so a language whose headers or captions run longer needs checking.
      cutouts: [
        { regions: ["tile3"], grow: 4, cornerRadius: 18, scale: 0.98, offset: [22, -10], rotate: 4 },
        { regions: ["tile2"], grow: 4, cornerRadius: 18, scale: 0.98, offset: [4, 16], rotate: -2 },
        { regions: ["tile1"], grow: 4, cornerRadius: 18, scale: 0.98, offset: [38, 6], rotate: 5 },
      ],
    },
    // A first pass, which the iPad deck's own design replaces: each tile in its own place.
    ipad: {
      cutouts: [
        { regions: ["tile3"], grow: 4, cornerRadius: 18, scale: 0.8, rotate: 3 },
        { regions: ["tile2"], grow: 4, cornerRadius: 18, scale: 0.8, rotate: -2 },
        { regions: ["tile1"], grow: 4, cornerRadius: 18, scale: 0.8, rotate: 3 },
      ],
    },
  },
  {
    frame: "03_GrowUp",
    iphone: {
      // Your companion from the Progress tab, the second screen: the ladder Bubbles climbed, a
      // stage a day, pixel for pixel over the bottom of the finished tank - the stats, the button
      // and the tab bar, whose labels would otherwise peek out from under it. Pinned by its bottom
      // to the button's and moved down to the screen's bottom edge, so it grows up only as far as
      // the water under the grown betta: the title and the betta stay whole above it. Its 20 pt
      // corners are the card's own.
      cutouts: [
        { part: "card", regions: ["card"], cornerRadius: 20, scale: 1, over: ["startNewTank"], pin: "bottom", offset: [0, 109] },
      ],
    },
    // A first pass, which the iPad deck's own design replaces: the iPhone's, on the iPad's screen.
    ipad: {
      cutouts: [
        { part: "card", regions: ["card"], cornerRadius: 20, scale: 1, over: ["startNewTank"], pin: "bottom", offset: [0, 40] },
      ],
    },
  },
  {
    frame: "04_Plan",
    iphone: {
      // Goals met, at the top of the Progress tab: the count and this week's rings, lifted over
      // the spot it came from, pixel for pixel. Pinned by its top, so it grows down over Your
      // plan's header rather than up into the tab's large title, which half covered reads as a
      // fault. Its 20 pt corners are the card's own.
      cutouts: [{ regions: ["goalsMetCard"], cornerRadius: 20, scale: 1, pin: "top" }],
    },
    // A first pass, which the iPad deck's own design replaces.
    ipad: {
      cutouts: [{ regions: ["goalsMetCard"], cornerRadius: 20, scale: 0.85, pin: "top" }],
    },
  },
  {
    frame: "05_NoStreaks",
    iphone: {
      // Pixfin's card down to its streak line: the title and the line under it, lifted out over
      // the spot they came from. The card's whole width - the line runs it, and 16 pt is its
      // padding beside the line - and only part of the 10 pt gap under the line, so nothing of
      // the next line is cut. Pinned by its bottom, so it grows up over the gap between the cards
      // and leaves the next line whole under it. On the card's own 16 pt corners.
      cutouts: [{ regions: ["pixfinTitle", "pixfinStreak"], grow: [16, 9], cornerRadius: 16, scale: 1, pin: "bottom" }],
    },
    // A first pass, which the iPad deck's own design replaces: the iPad's card runs the screen's
    // whole width, so this piece is a long strip there.
    ipad: {
      cutouts: [{ regions: ["pixfinTitle", "pixfinStreak"], grow: [16, 9], cornerRadius: 16, scale: 0.85, pin: "bottom" }],
    },
  },
];

/**
 * The App Preview's captions, in the order the timeline shows them. Every locale's copy
 * file carries each one.
 */
export const PREVIEW_CAPTIONS = [
  "walked",
  "grewUp",
  "newStage",
  "goalMet",
  "creatures",
  "companion",
] as const;

export type PreviewCaption = (typeof PREVIEW_CAPTIONS)[number];
