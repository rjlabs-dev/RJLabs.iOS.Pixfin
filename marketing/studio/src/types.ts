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

/** One shot of a preview, resolved against its take: which take, from which of its frames, for how long. */
export type StagedShot = {
  /** Its name in the timeline (`PREVIEW_SHOTS`). */
  readonly name: string;
  /** The take, as a path in the staged public folder. */
  readonly video: string;
  /** The take's size in pixels: the simulator's screen. */
  readonly videoSize: PixelSize;
  /** The preview's frame it starts on. */
  readonly from: number;
  readonly durationInFrames: number;
  /** The take's frame its first frame shows. */
  readonly trimBefore: number;
};

/** One caption of a preview, resolved: its words, its frames, and the screen it sits on. */
export type StagedCaption = {
  /** Its id in the copy (`PREVIEW_CAPTIONS`). */
  readonly caption: string;
  readonly lines: readonly TextLine[];
  /** The preview's frame it comes in on. */
  readonly from: number;
  readonly durationInFrames: number;
  /** The screen it sits on, which decides where: `CaptionPlace` in src/timeline.ts. */
  readonly place: "tank" | "finished";
  /** Whether it comes in with a short pop. Not on the preview's first frame, which has to be whole. */
  readonly pops: boolean;
  /** Whether it fades out. Not at a cut, which takes it, nor where another caption takes its place. */
  readonly fades: boolean;
};

export type PreviewProps = {
  readonly locale: string;
  readonly deck: string;
  readonly device: DeviceFrameKind;
  readonly shots: readonly StagedShot[];
  readonly captions: readonly StagedCaption[];
  /**
   * The delivered track every preview carries, as a path in the staged public folder, from the
   * preview's first frame; or null until one is delivered, when a render lays a silent one.
   */
  readonly audio: string | null;
};

export type PreviewVideo = {
  /** The Remotion composition id, which the command line renders by. */
  readonly id: string;
  readonly width: number;
  readonly height: number;
  readonly fps: number;
  readonly durationInFrames: number;
  readonly props: PreviewProps;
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

/** A video the search asset plays, its frames resolved: the phone's takes and the open water's. */
export type StagedClip = {
  readonly name: string;
  /** The video, as a path in the staged public folder. */
  readonly video: string;
  readonly videoSize: PixelSize;
  /** The asset's frame it starts on, and how many it plays. */
  readonly from: number;
  readonly durationInFrames: number;
  /** The video's frame its first frame shows. */
  readonly trimBefore: number;
  /** Frames it fades in over, from its first, over what is under it. */
  readonly fadeInFrames: number;
};

/** Where an image is drawn on one frame of the asset, in canvas pixels: its centre, width, turn and opacity. */
export type SearchPose = {
  readonly frame: number;
  readonly x: number;
  readonly y: number;
  readonly width: number;
  /** Radians, clockwise. */
  readonly rotation: number;
  readonly opacity: number;
  /** A bell's pulse: its height over its width's share, 1 for none. */
  readonly squash: number;
};

/**
 * An image the search asset draws over the water and the phone, frame by frame: a creature
 * swimming in or out, or a piece of the payoff card. `crop` is the part of the image drawn,
 * in its own pixels; `cornerRadius` rounds it, in those pixels.
 */
export type SearchLayer = {
  readonly name: string;
  readonly image: string;
  readonly imageSize: PixelSize;
  readonly crop: PixelRect;
  readonly cornerRadius: number;
  /** Whether it carries a soft shadow: a piece of the card, lifted off the water. */
  readonly lifted: boolean;
  readonly poses: readonly SearchPose[];
};

export type SearchProps = {
  readonly locale: string;
  /** The phone: where it stands, in canvas pixels, and the takes on its screen. */
  readonly phone: { readonly left: number; readonly top: number; readonly width: number };
  readonly shots: readonly StagedClip[];
  readonly water: readonly StagedClip[];
  /** Drawn over the phone, in this order. */
  readonly layers: readonly SearchLayer[];
  /** The caption, and its opacity on each frame it shows. */
  readonly caption: {
    readonly lines: readonly TextLine[];
    readonly centerX: number;
    readonly top: number;
    readonly bottom: number;
    readonly maxWidth: number;
    readonly fontSize: number;
    readonly opacity: readonly number[];
  };
  /** The delivered track, as a path in the staged public folder, or null: no sound at all. */
  readonly audio: string | null;
};

export type SearchVideo = {
  /** The Remotion composition id, which the command line renders by. */
  readonly id: string;
  readonly width: number;
  readonly height: number;
  readonly fps: number;
  readonly durationInFrames: number;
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

/** A caption or headline of the plan reel, resolved: its lines and the frames it shows. */
export type ReelText = {
  readonly id: string;
  readonly lines: readonly TextLine[];
  readonly from: number;
  readonly to: number;
};

/** The plan reel (src/reel.ts), every number and moment resolved by the command line. */
export type ReelProps = {
  readonly locale: string;
  /** The delivered track, staged as a public file, or null while none is delivered. */
  readonly audio: string | null;
  /** Every word, formatted for the locale, numbers included. */
  readonly words: {
    readonly hook: readonly TextLine[];
    readonly answer: readonly TextLine[];
    readonly example: string;
    readonly tagline: string;
    readonly pill: string;
  };
  /** The example walker's steps a day, formatted, and the same with every digit a "?". */
  readonly start: string;
  readonly unknown: string;
  /**
   * The plan's steps, from the example to the target: the frame each comes in on, the number as
   * the locale writes it, the plan's week it is (0 for the example), and the label under it.
   */
  readonly planSteps: readonly { readonly frame: number; readonly week: number; readonly text: string; readonly label: string }[];
  /** The plan's goal for each week, from week 1, and its target. */
  readonly weeks: readonly number[];
  readonly target: number;
  /** The plan's headline and the phone's headlines. */
  readonly captions: readonly ReelText[];
  readonly headlines: readonly ReelText[];
  /** Every beat (`REEL_BEATS`) as a frame of the reel. */
  readonly beats: Readonly<Record<string, number>>;
  /** The water: its run, and its last second's crossfade into the second before its first frame. */
  readonly water: { readonly main: StagedClip; readonly tail: StagedClip };
  /** The phone, in canvas pixels, its push-in toward the creature, and its shot. */
  readonly phone: {
    readonly left: number;
    readonly top: number;
    readonly width: number;
    readonly zoom: {
      readonly scale: number;
      /** Each push-in: the frame it starts, its frames in, and the frame it eases back out from (none: it holds). */
      readonly pushes: readonly { readonly from: number; readonly inFrames: number; readonly outFrom: number | null; readonly outFrames: number }[];
      readonly originX: number;
      readonly originY: number;
    };
  };
  readonly shot: StagedClip;
  /** The end card's creature: the app's own sprite at the stage the take grew it into. */
  readonly creature: { readonly sprite: string; readonly spriteSize: PixelSize };
  /** Apple's badge, as a path in the staged public folder, or null for the labelled placeholder. */
  readonly badge: string | null;
};

export type ReelVideo = {
  /** The Remotion composition id, which the command line renders by. */
  readonly id: string;
  readonly width: number;
  readonly height: number;
  readonly fps: number;
  readonly durationInFrames: number;
  readonly props: ReelProps;
};

export type StageData = {
  readonly screenshots: readonly ScreenshotStill[];
  readonly previews: readonly PreviewVideo[];
  readonly web: readonly WebShotStill[];
  readonly search: readonly SearchVideo[];
  readonly header: readonly HeaderStill[];
  /** Staged only by `npm run reel`; absent from every other stage. */
  readonly reels?: readonly ReelVideo[];
  /** Staged only by `npm run ads`; absent from every other stage. */
  readonly ads?: readonly AdStill[];
};

/** A sprite in the staged public folder, with its own pixel size. */
export type StagedSprite = { readonly file: string; readonly size: PixelSize };

/** One row of the X chart ad: a week's average and the plan's daily goal in each week from week 1. */
export type AdChartRow = { readonly average: number; readonly goals: readonly number[] };

export type AdProps = {
  readonly kind: "chart" | "growth" | "timeline";
  /** The language the ad is written in: a key of `AD_COPY`. */
  readonly lang: "en" | "ja";
  /** The app's own water, a screenshot's, as a path in the staged public folder. */
  readonly water: string;
  /** Bubbles at each stage of its ladder, by stage id. */
  readonly sprites: Readonly<Record<string, StagedSprite>>;
  /** The app icon's three layers, back to front. */
  readonly icon: readonly string[];
  /** The chart ad's rows, and the target they climb to; empty for the others. */
  readonly chart: readonly AdChartRow[];
  readonly target: number;
};

export type AdStill = {
  readonly id: string;
  readonly width: number;
  readonly height: number;
  readonly props: AdProps;
};
