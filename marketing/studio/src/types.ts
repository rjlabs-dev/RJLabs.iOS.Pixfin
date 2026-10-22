// The data the command line stages for the bundle: every asset Remotion Studio lists and a
// render draws, resolved in Node from the captures, their regions and water, the copy and the
// app's creature art. Types only, so Node and webpack both read this file without either one
// running it.

/** A run of a headline or caption line, highlighted or not. */
export type TextRun = {
  readonly text: string;
  readonly highlight: boolean;
  /**
   * Ems its end is pulled in by: a line-final full-width mark's blank after its ink, so a centred
   * line is centred on its ink. Absent for any other run.
   */
  readonly trim?: number;
};

/** One line of display copy. Lines never wrap: the copy decides where they break. */
export type TextLine = readonly TextRun[];

/** The device frame a deck draws its captures in. */
export type DeviceFrameKind = "iphone" | "ipad" | "duo";

/** A width and a height in pixels. */
export type PixelSize = readonly [number, number];

/** A rectangle in an image's own pixels, from its top left. */
export type PixelRect = {
  readonly x: number;
  readonly y: number;
  readonly width: number;
  readonly height: number;
};

/**
 * A piece of a capture drawn again over the phone, larger and in front of it: a zoom-out. Cut
 * from the frame's own capture or from a second screen of it, and centred over a spot on the
 * phone's screen - the one it came from, for a piece of the frame's own capture - so it reads as
 * that piece of the app lifted toward the viewer.
 */
export type StagedCutout = {
  /** The capture it is cut from, as a path in the staged public folder: the frame's, or a part's. */
  readonly image: string;
  readonly imageSize: PixelSize;
  /** What is cut, in that capture's own pixels: whole pixels, so a piece drawn 1:1 stays sharp. */
  readonly rect: PixelRect;
  /** The mask's corner radius, in that capture's pixels: the element's own corners. */
  readonly cornerRadius: number;
  /** Its size as a share of that capture's own pixels: 1 draws it pixel for pixel, never more. */
  readonly scale: number;
  /** Degrees it is turned by, clockwise. */
  readonly rotate: number;
  /** The spot on the phone's screen it is drawn over, in the frame's capture's pixels. */
  readonly spot: PixelRect;
  /**
   * Which edge of the piece stays on its spot's as it is enlarged, or its centre on the spot's;
   * or which side of the spot it sits on, against it.
   */
  readonly pin: "center" | "top" | "bottom" | "above" | "below";
  /** What it is centred on across: its spot, or the screen. */
  readonly across: "spot" | "screen";
  /** How far it is moved off its spot, in the frame's capture's pixels. */
  readonly offset: readonly [number, number];
  /**
   * The highest its top may be drawn, in the frame's capture's pixels, for a piece pinned by its
   * bottom: one that would grow past it at `scale` is drawn smaller instead. Null for none.
   */
  readonly ceiling: number | null;
  /** The app's artwork whose alpha cuts the piece, or null for its rounded corners. */
  readonly mask: StagedMask | null;
};

/** Artwork that cuts a piece by its alpha, as the app drew it on the piece's capture. */
export type StagedMask = {
  /** The artwork, as a path in the staged public folder. */
  readonly image: string;
  /** Where the app drew it, in that capture's pixels, unrounded: the artwork lies exactly here. */
  readonly rect: PixelRect;
};

/** The creature drawn again over the phone, larger, so it swims out past the phone's edges. */
export type StagedCreature = {
  /** The app's own sprite for the creature at its stage, as a path in the staged public folder. */
  readonly sprite: string;
  readonly spriteSize: PixelSize;
  /** Where the phone draws the creature, in the capture's pixels: the sprite is centred on it. */
  readonly anchor: PixelRect;
  /** The sprite's width as a share of the canvas width. */
  readonly width: number;
  /** How far the sprite is moved off the anchor's centre, in the capture's pixels. */
  readonly offset: readonly [number, number];
};

export type ScreenshotProps = {
  readonly locale: string;
  readonly deck: string;
  readonly frame: string;
  /** The capture in the device's screen, as a path in the staged public folder. */
  readonly capture: string;
  readonly captureSize: PixelSize;
  readonly device: DeviceFrameKind;
  readonly headline: readonly TextLine[];
  /** The deck's backdrop behind the frame (marketing/studio/backgrounds), at the canvas size. */
  readonly backdrop: string;
  /** Drawn over the creature, in this order. */
  readonly cutouts: readonly StagedCutout[];
  readonly creature: StagedCreature | null;
};

export type ScreenshotStill = {
  /** The Remotion composition id, which the command line renders by. */
  readonly id: string;
  readonly width: number;
  readonly height: number;
  readonly props: ScreenshotProps;
};

/** A landing-page screenshot: a frame's iPhone capture in the phone alone (src/web.ts). */
export type WebShotProps = {
  readonly locale: string;
  readonly frame: string;
  /** The capture in the phone's screen, as a path in the staged public folder. */
  readonly capture: string;
  readonly captureSize: PixelSize;
};

export type WebShotStill = {
  /** The Remotion composition id, which the command line renders by. */
  readonly id: string;
  readonly width: number;
  readonly height: number;
  readonly props: WebShotProps;
};

/** The App Store search asset (src/search.ts): a capture drawn onto a photographed phone's screen. */
export type SearchProps = {
  readonly locale: string;
  /** The capture on the screen, as a path in the staged public folder, and its size. */
  readonly screen: string;
  readonly screenSize: PixelSize;
  /** The screen's corners in canvas pixels: top left, top right, bottom right, bottom left. */
  readonly corners: readonly (readonly [number, number])[];
  /** The photograph keyed to a plate, drawn over the capture at the canvas's size. */
  readonly plate: string;
};

export type SearchStill = {
  /** The Remotion composition id, which the command line renders by. */
  readonly id: string;
  readonly width: number;
  readonly height: number;
  readonly props: SearchProps;
};

/** The App Store product page header (src/header.ts): Bubbles and screenshot 1's line over the water. */
export type HeaderProps = {
  readonly locale: string;
  /** The reef backdrop at the header's size, as a path in the staged public folder. */
  readonly backdrop: string;
  /** The creatures, left to right: the app's own sprites, as paths in the staged public folder. */
  readonly creatures: readonly HeaderCreature[];
  readonly headline: readonly TextLine[];
};

export type HeaderCreature = {
  readonly sprite: string;
  readonly spriteSize: PixelSize;
  /** Its height as a share of the row's (HEADER_CREATURES). */
  readonly height: number;
  readonly mirrored: boolean;
};

export type HeaderStill = {
  /** The Remotion composition id, which the command line renders by. */
  readonly id: string;
  readonly width: number;
  readonly height: number;
  readonly props: HeaderProps;
};

export type StageData = {
  readonly screenshots: readonly ScreenshotStill[];
  readonly web: readonly WebShotStill[];
  readonly search: readonly SearchStill[];
  readonly header: readonly HeaderStill[];
};
