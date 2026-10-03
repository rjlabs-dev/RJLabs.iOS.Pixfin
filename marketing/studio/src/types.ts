// The data the command line stages for the bundle: every asset Remotion Studio lists and a
// render draws, resolved in Node from the captures, the copy and the app's colorsets. Types
// only, so Node and webpack both read this file without either one running it.

/** A run of a headline or caption line, highlighted or not. */
export type TextRun = {
  readonly text: string;
  readonly highlight: boolean;
};

/** One line of display copy. Lines never wrap: the copy decides where they break. */
export type TextLine = readonly TextRun[];

/** The device frame a deck draws its captures in. */
export type DeviceFrameKind = "iphone" | "ipad";

export type ScreenshotProps = {
  readonly locale: string;
  readonly deck: string;
  readonly frame: string;
  /** The capture in the device's screen, as a path in the staged public folder. */
  readonly capture: string;
  readonly device: DeviceFrameKind;
  readonly headline: readonly TextLine[];
  /** The water's colours, top to bottom, as CSS colours. */
  readonly water: readonly string[];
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
