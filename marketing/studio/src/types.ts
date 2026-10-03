// The data the command line stages for the bundle: every asset Remotion Studio lists and a
// render draws, resolved in Node from the captures, their regions and water, the copy and the
// app's creature art. Types only, so Node and webpack both read this file without either one
// running it.

/** A run of a headline or caption line, highlighted or not. */
export type TextRun = {
  readonly text: string;
  readonly highlight: boolean;
};

/** One line of display copy. Lines never wrap: the copy decides where they break. */
export type TextLine = readonly TextRun[];

/** The device frame a deck draws its captures in. */
export type DeviceFrameKind = "iphone" | "ipad";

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
 * A piece of the capture drawn again over the phone, larger and in front of it: a zoom-out.
 * Placed by the spot it was cut from, so it reads as that piece of the screen lifted toward
 * the viewer.
 */
export type StagedCutout = {
  /** What is cut, in the capture's own pixels: whole pixels, so a piece drawn 1:1 stays sharp. */
  readonly rect: PixelRect;
  /** The mask's corner radius, in the capture's pixels: the element's own corners. */
  readonly cornerRadius: number;
  /** Its size as a share of the capture's own pixels: 1 draws it pixel for pixel, never more. */
  readonly scale: number;
  /** Degrees it is turned by, clockwise. */
  readonly rotate: number;
  /** How far it is moved off the spot it was cut from, in the capture's pixels. */
  readonly offset: readonly [number, number];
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
  /** The app's own water behind the frame, captured full screen at the canvas size. */
  readonly water: string;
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

export type StageData = {
  readonly screenshots: readonly ScreenshotStill[];
};
