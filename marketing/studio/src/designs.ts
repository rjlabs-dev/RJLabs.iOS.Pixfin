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
   * can be, and larger is refused, but on the folded iPhone Duo up to 1.12. The phone draws the screen smaller than that, so even a piece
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
   *
   * Or where it sits against its spot: `above` it, its bottom edge on the spot's top, or `below`
   * it, its top edge on the spot's bottom - for a piece laid beside a spot it must leave whole,
   * however tall the piece comes out in a language.
   */
  readonly pin?: "top" | "bottom" | "above" | "below";
  /**
   * A region of the frame's own capture whose words a piece pinned by its bottom must leave
   * whole above it, and how far into that region the piece may reach, in points: its top stays
   * at or below the region's bottom edge, less `reach`. A piece that would reach further - its
   * words wrapped onto another line in a language - is drawn smaller instead, as large as the
   * room allows, so it never cuts into the words above.
   */
  readonly under?: CutoutCeiling;
  /**
   * What it is centred on across: its spot, or the screen, for a spot whose width says nothing
   * about where the piece belongs - a left-aligned line of text, which is as wide as its words
   * are in each language. Its spot still decides where it sits down the screen.
   */
  readonly across?: "spot" | "screen";
  /** How far it is moved off that spot, in the frame capture's points. */
  readonly offset?: readonly [number, number];
  /**
   * The app's own artwork whose alpha cuts the piece, in place of its rounded corners: for a
   * piece whose outline isn't a rounded rectangle - the watch, cut by its bezel.
   */
  readonly mask?: CutoutMask;
};

/** The region a piece stays under (`Cutout.under`), and how far into it, in points, it may reach. */
export type CutoutCeiling = {
  readonly region: string;
  readonly reach: number;
};

/**
 * Artwork the app drew a surface with, which a piece of that surface is cut by. Read from the
 * app's own asset catalog - never a copy - and laid over the region it names, at that region's
 * size: where and how big the app drew it on the capture, so its alpha is the surface's outline.
 */
export type CutoutMask = {
  /** The Swift package target whose asset catalog holds the artwork (`Sources/<target>`). */
  readonly target: string;
  /** The imageset's name in that catalog. */
  readonly image: string;
  /** The region of the piece's capture the app drew the artwork over, whole. */
  readonly region: string;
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
  /**
   * How far it is moved off the creature in the phone, in the capture's points: the way it faces,
   * so it swims out past one edge of a device wider than the sprite can overhang on both. Keep it
   * short enough that the sprite still covers the creature in the phone.
   */
  readonly offset?: readonly [number, number];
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
   * How it's drawn in the folded iPhone Duo's: its regions are the Duo's own, and its tab bar
   * stands down the right side. The iPhone's layout until it has its own.
   */
  readonly duo?: FrameLayout;
  /**
   * A capture drawn in this frame's place until the suite captures the frame itself.
   * The frame's own capture wins whenever it is on disk.
   */
  readonly standIn?: string;
};

/** The layout a design draws in a device frame. */
export const layoutFor = (design: ScreenshotDesign, device: "iphone" | "ipad" | "duo"): FrameLayout =>
  (device === "ipad" ? design.ipad : device === "duo" ? design.duo : undefined) ?? design.iphone;

export const SCREENSHOT_DESIGNS: readonly ScreenshotDesign[] = [
  {
    frame: "01_Walk",
    iphone: {
      cutouts: [
        // The steps panel: the bar and today's walk, inside the glass panel's 16 pt padding
        // and its 20 pt corners. Drawn pixel for pixel, which on the phone is about 1.4x.
        { regions: ["stepsBar", "dailyWalk"], grow: 16, cornerRadius: 20, scale: 1 },
      ],
      // Moved up into the open water under the day line, still covering the goldfish in the tank:
      // centred on it, the sprite sat low, with the empty water above it.
      creature: { species: "goldfish", stage: "sub-adult", region: "creature", width: 0.92, offset: [0, -50] },
    },
    // On the iPad the panel runs the screen's whole width: at 0.95 of its pixels it spans 91% of
    // the canvas, as the phone's does. Goldie is the sprite at its own pixels, 0.66 of the iPad
    // canvas, centred on the goldfish in the tank, which sits in the middle of the screen. It is
    // narrower than the device, so it stays inside it rather than overhanging both sides as on
    // the phone; moved toward its head to swim out past one edge, it read as off centre.
    ipad: {
      cutouts: [{ regions: ["stepsBar", "dailyWalk"], grow: 16, cornerRadius: 20, scale: 0.95 }],
      creature: { species: "goldfish", stage: "sub-adult", region: "creature", width: 0.66 },
    },
    // On the folded iPhone Duo the content stops short of the tab bar down the right side, so the
    // panel is centred on the screen rather than over itself, a little larger and lower; the goldfish
    // goes up into the room the short top row leaves.
    duo: {
      cutouts: [{ regions: ["stepsBar", "dailyWalk"], grow: 16, cornerRadius: 20, scale: 1.12, across: "screen", offset: [0, 40] }],
      creature: { species: "goldfish", stage: "sub-adult", region: "creature", width: 0.92, offset: [0, -60] },
    },
  },
  {
    frame: "02_Plan",
    iphone: {
      // Goals met, at the top of the Progress tab: the count and this week's rings, lifted over
      // the spot it came from, pixel for pixel. Pinned by its top, so it grows down over Your
      // plan's header rather than up into the tab's large title, which half covered reads as a
      // fault. Its 20 pt corners are the card's own.
      cutouts: [{ regions: ["goalsMetCard"], cornerRadius: 20, scale: 1, pin: "top" }],
    },
    // On the iPad, pinned by its top it ends just short of the foot of Your plan's header, leaving
    // the label's descenders and the bottom of its Goal met pill showing under it. Centred and
    // moved 10 pt down, it grows between the tab's large title and that header and covers neither.
    ipad: {
      cutouts: [{ regions: ["goalsMetCard"], cornerRadius: 20, scale: 1, offset: [0, 10] }],
    },
    duo: {
      cutouts: [{ regions: ["goalsMetCard"], cornerRadius: 20, scale: 1.12, pin: "top", across: "screen", offset: [0, -24] }],
    },
  },
  {
    frame: "03_Collect",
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
    // The same three cards over the iPad's grid, which shows the whole collection at once. A
    // card can't be more than 1.4x the device's tile, and the stingray's is boxed in: pixel for
    // pixel, its card is taller than the room between "Amazon River" above it and "Tropical
    // Reef" below, so all three are drawn at 0.9 of their pixels (1.25x the tile), and the
    // stingray's moved down to sit between the two headers. The dolphin's moved left off the
    // piranha's caption and the guppy's right, into the empty end of its row. The iPad's first
    // screen holds every biome, so four more are lifted there, one from each row the three leave
    // still: the poison frog at the Amazon row's end, the clownfish and the octopus from the
    // reef, the firefly from Satoyama. Three cards over a grid that size read as a few stray
    // tiles; seven read as the collection coming off the screen. The two at the screen's edges
    // are moved in so they overhang the device by no more than the others overhang their tiles.
    // Fitted to the en-US grid, as the phone's are.
    ipad: {
      cutouts: [
        { regions: ["tile7"], grow: 4, cornerRadius: 18, scale: 0.9, offset: [0, -4], rotate: -4 },
        { regions: ["tile6"], grow: 4, cornerRadius: 18, scale: 0.9, offset: [-3, 6], rotate: 3 },
        { regions: ["tile5"], grow: 4, cornerRadius: 18, scale: 0.9, offset: [2, 12], rotate: -2 },
        { regions: ["tile4"], grow: 4, cornerRadius: 18, scale: 0.9, offset: [-10, 2], rotate: 3 },
        { regions: ["tile3"], grow: 4, cornerRadius: 18, scale: 0.9, offset: [8, -4], rotate: 4 },
        { regions: ["tile2"], grow: 4, cornerRadius: 18, scale: 0.9, offset: [0, 12.75], rotate: -2 },
        { regions: ["tile1"], grow: 4, cornerRadius: 18, scale: 0.9, offset: [-6.5, 0], rotate: 5 },
      ],
    },
  },
  {
    frame: "04_GrowUp",
    iphone: {
      // Your companion from the Progress tab, the second screen: the ladder Goldie climbed, a
      // stage a day, pixel for pixel over the bottom of the finished tank - the stats, the button
      // and the tab bar, whose labels would otherwise peek out from under it. Pinned by its bottom
      // to the button's and moved down to the screen's bottom edge, so it grows up only as far as
      // the water under the grown goldfish: the title and the goldfish stay whole above it. Its 20 pt
      // corners are the card's own.
      cutouts: [
        { part: "card", regions: ["card"], cornerRadius: 20, scale: 1, over: ["startNewTank"], pin: "bottom", offset: [0, 109] },
      ],
    },
    // The iPad's card is narrower than its screen, so pixel for pixel it floats inside the
    // device: pinned by its bottom, it is moved down to sit as far above the screen's bottom edge
    // as it sits in from its sides, over the stats and the button.
    ipad: {
      cutouts: [
        { part: "card", regions: ["card"], cornerRadius: 20, scale: 1, over: ["startNewTank"], pin: "bottom", offset: [0, 41] },
      ],
    },
    duo: {
      cutouts: [
        { part: "card", regions: ["card"], cornerRadius: 20, scale: 1, over: ["startNewTank"], pin: "bottom", across: "screen", offset: [0, 109] },
      ],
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
      //
      // It grows up into the card above's 16 pt bottom padding, at most 11 pt in: pixel for pixel
      // the English piece reaches 10, a little under its "Easy to forget". Where the streak line
      // wraps onto a second line, as it does in every other language, the piece is taller, and
      // pixel for pixel it would cut through the card above's last line, so it is drawn a little
      // smaller instead (about 0.94 of its pixels, 1.3 times the phone's size).
      cutouts: [
        {
          regions: ["pixfinTitle", "pixfinStreak"],
          grow: [16, 9],
          cornerRadius: 16,
          scale: 1,
          pin: "bottom",
          under: { region: "mostAppsCard", reach: 11 },
        },
      ],
    },
    // The iPad's card runs the screen's whole width, so the piece is a long band across the
    // device: at 0.95 of its pixels it spans 91% of the canvas, as the phone's does, and overhangs
    // the device on both sides. Its line never wraps on the iPad, so the ceiling doesn't bind.
    ipad: {
      cutouts: [
        {
          regions: ["pixfinTitle", "pixfinStreak"],
          grow: [16, 9],
          cornerRadius: 16,
          scale: 0.95,
          pin: "bottom",
          under: { region: "mostAppsCard", reach: 11 },
        },
      ],
    },
  },
  {
    frame: "06_Glance",
    iphone: {
      cutouts: [
        // The home-screen widget, from the second screen: Sunny's tank as the widget draws it,
        // on its own 24 pt corners, lifted over the top of the tank in the phone.
        { part: "glances", regions: ["widget"], cornerRadius: 24, scale: 1, over: ["name"], across: "screen", pin: "top" },
        // The Apple Watch, cut by its bezel artwork's alpha, overlapping the bottom of the phone.
        {
          part: "glances",
          regions: ["watch"],
          cornerRadius: 0,
          scale: 0.62,
          over: ["dailyWalk"],
          across: "screen",
          pin: "bottom",
          offset: [132, 179],
          mask: { target: "GlanceShowcase", image: "watch-bezel", region: "watch" },
        },
      ],
    },
    // The folded iPhone Duo's screen is shorter, so its watch sits 66 pt higher than the
    // phone's, its foot about 50 px clear of the canvas's.
    duo: {
      cutouts: [
        { part: "glances", regions: ["widget"], cornerRadius: 24, scale: 1, over: ["name"], across: "screen", pin: "top" },
        {
          part: "glances",
          regions: ["watch"],
          cornerRadius: 0,
          scale: 0.62,
          over: ["dailyWalk"],
          across: "screen",
          pin: "bottom",
          offset: [132, 113],
          mask: { target: "GlanceShowcase", image: "watch-bezel", region: "watch" },
        },
      ],
    },
    // The extra-large widget, pixel for pixel, a little wider than the iPad's screen: its top
    // moved up to 28 pt, under the status bar, so it covers the tab bar and the top row whole and
    // ends clear of the clownfish. The watch at 0.66 of its pixels over the device's lower right,
    // past its right edge, clear of the clownfish and 80 px clear of the canvas's right and bottom
    // edges.
    ipad: {
      cutouts: [
        { part: "glances", regions: ["widget"], cornerRadius: 24, scale: 1, over: ["name"], across: "screen", pin: "top", offset: [0, -67] },
        {
          part: "glances",
          regions: ["watch"],
          cornerRadius: 0,
          scale: 0.66,
          over: ["dailyWalk"],
          across: "screen",
          pin: "bottom",
          offset: [442, 132],
          mask: { target: "GlanceShowcase", image: "watch-bezel", region: "watch" },
        },
      ],
    },
  },
  {
    frame: "07_Facts",
    iphone: {
      // The fact, from the entry scrolled down to it, lifted out over the bottom of the
      // photograph, just above the species' name: a caption for the real animal.
      cutouts: [
        {
          part: "fact",
          regions: ["fact"],
          grow: [10, 9],
          cornerRadius: 16,
          scale: 1,
          over: ["name"],
          across: "screen",
          pin: "above",
          offset: [0, -8],
        },
      ],
    },
    // The iPad's entry has its facts on screen under the photograph, so the fact is cut from the
    // frame's own capture and laid over the photograph as a caption, a pull quote of the line in
    // the list. Inside the device a card on the page's black shows no edge, so this one sits on
    // the picture itself: at 0.9 of its pixels it fits inside the photograph's width, and moved
    // up off the name it lies in the open water under the jelly, as far above the photograph's
    // bottom edge as it sits in from its sides.
    ipad: {
      cutouts: [
        {
          regions: ["fact"],
          grow: [10, 9],
          cornerRadius: 16,
          scale: 0.9,
          over: ["name"],
          across: "screen",
          pin: "above",
          offset: [0, -47.5],
        },
      ],
    },
  },
];
