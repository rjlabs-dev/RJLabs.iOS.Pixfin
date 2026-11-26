// The data the command line stages for the bundle: every asset Remotion Studio lists and a
// render draws, resolved in Node from the captures, their regions, the copy and the art. Types
// only, so Node and webpack both read this file without either one running it.
//
// Every position is in the scene's own pixels: a scene is one canvas or several side by side
// (frames 1 to 3 are one picture), x measured across all of them from the first frame's left edge.

/** A run of a headline line: plain, the highlight its ink mark wraps, or a small italic aside. */
export type TextRun = {
  readonly text: string;
  readonly highlight: boolean;
  /** A small italic teal word set beside the line's own type: frame 1's "with". */
  readonly aside?: boolean;
  /**
   * Ems its end is pulled in by: a line-final full-width mark's blank after its ink, so a centred
   * line is centred on its ink. Absent for any other run.
   */
  readonly trim?: number;
};

/** One line of display copy. Lines never wrap: the copy decides where they break. */
export type TextLine = readonly TextRun[];

/** The device kinds a deck is drawn for. */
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

/** How the highlighted phrase is marked: a loose ink circle round it, or two strokes under it. */
export type InkMarkKind = "circle" | "underline";

/** An image in the staged public folder, with its own pixel size. */
export type StagedImage = { readonly image: string; readonly size: PixelSize };

/** A dashed teal slot on a phone's screen: the spot a lifted piece left, in the capture's pixels. */
export type StagedSlot = { readonly rect: PixelRect; readonly cornerRadius: number };

/** A capture in the plain white device body, cropped by the frame's foot. */
export type StagedPhone = {
  readonly kind: "phone";
  readonly device: DeviceFrameKind;
  readonly capture: StagedImage;
  /** The body's top left and width, in scene pixels. */
  readonly x: number;
  readonly y: number;
  readonly width: number;
  readonly slots: readonly StagedSlot[];
};

/** The ink walker holding a device, with a capture in its window, drawn multiplied over the ground. */
export type StagedWalker = {
  readonly kind: "walker";
  readonly art: StagedImage;
  /** The device's window in the art's pixels: where the capture is laid, and its corner radius. */
  readonly window: PixelRect & { readonly radius: number };
  readonly capture: StagedImage;
  readonly x: number;
  readonly y: number;
  readonly width: number;
};

/** Artwork that cuts a piece by its alpha, as the app drew it on the piece's capture. */
export type StagedMask = {
  readonly image: string;
  /** Where the app drew it, in the capture's pixels, unrounded: the artwork lies exactly here. */
  readonly rect: PixelRect;
};

/** A piece cut from a capture and lifted toward the viewer: tilted, with a soft shadow. */
export type StagedPiece = {
  readonly kind: "piece";
  readonly source: StagedImage;
  /** What is cut, in the capture's own pixels: whole pixels, so a piece drawn 1:1 stays sharp. */
  readonly rect: PixelRect;
  /** Its corner radius, in the capture's pixels: the element's own corners. */
  readonly cornerRadius: number;
  /** Its size as a share of the capture's own pixels. */
  readonly scale: number;
  /** Degrees it is turned by, clockwise. */
  readonly rotate: number;
  /** Its centre, in scene pixels. */
  readonly centerX: number;
  readonly centerY: number;
  readonly mask: StagedMask | null;
};

/** The diver's face, as `DiverFace` draws it. */
export type PixfinFace = "happy" | "cheering";

/** Pixfin in its yellow suit: the app's sprites, posed and painted as the app paints them. */
export type StagedPixfin = {
  readonly kind: "pixfin";
  readonly body: StagedImage;
  readonly arm: StagedImage;
  /** The body's centre across and its top, and its width, in scene pixels. */
  readonly centerX: number;
  readonly top: number;
  readonly width: number;
  /** Each arm's turn about its plug, in degrees clockwise, as `DiverPose` gives them. */
  readonly leftAngle: number;
  readonly rightAngle: number;
  readonly face: PixfinFace;
};

/** Pixfin's line in a white speech bubble with an ink outline, its tail toward Pixfin. */
export type StagedBubble = {
  readonly kind: "bubble";
  readonly text: string;
  /** The bubble's box: its left, its width, and the middle it is centred on down the scene. */
  readonly x: number;
  readonly width: number;
  readonly centerY: number;
  readonly fontSize: number;
  readonly rotate: number;
  /** Which bottom corner its tail leaves from. */
  readonly tail: "left" | "right";
};

/** The official Works with Apple Health badge, as Apple supplies it, and the caption under it. */
export type StagedBadge = {
  readonly kind: "badge";
  readonly badge: StagedImage;
  readonly centerX: number;
  readonly top: number;
  readonly height: number;
  readonly caption: readonly string[];
  readonly captionSize: number;
};

/** The app's own creature art, drawn at or under its own pixels. */
export type StagedSprite = {
  readonly kind: "sprite";
  readonly sprite: StagedImage;
  readonly centerX: number;
  readonly centerY: number;
  readonly width: number;
  readonly rotate: number;
};

export type StagedLayer = StagedPhone | StagedWalker | StagedPiece | StagedPixfin | StagedBubble | StagedBadge | StagedSprite;

/** One frame of a scene: its ground, its headline and the mark the headline's highlight gets. */
export type StagedFrame = {
  readonly name: string;
  readonly ground: string;
  readonly headline: readonly TextLine[];
  readonly mark: InkMarkKind | null;
};

/** How a scene sets its headlines: the type size, the first line's top, the widest a line runs. */
export type HeadlineLayout = {
  readonly fontSize: number;
  readonly top: number;
  readonly maxWidth: number;
};

export type SceneProps = {
  readonly locale: string;
  readonly deck: string;
  /** Every frame of the scene, left to right, each one canvas wide. */
  readonly frames: readonly StagedFrame[];
  /** Which frame this still is. */
  readonly index: number;
  readonly headline: HeadlineLayout;
  /** Drawn in this order over the grounds. */
  readonly layers: readonly StagedLayer[];
};

export type SceneStill = {
  /** The Remotion composition id, which the command line renders by. */
  readonly id: string;
  readonly width: number;
  readonly height: number;
  readonly props: SceneProps;
};

/** A landing-page screenshot: a frame's iPhone capture in the white phone alone (src/web.ts). */
export type WebShotProps = {
  readonly locale: string;
  readonly frame: string;
  /** The capture in the phone's screen, as a path in the staged public folder. */
  readonly capture: string;
  readonly captureSize: PixelSize;
};

export type WebShotStill = {
  readonly id: string;
  readonly width: number;
  readonly height: number;
  readonly props: WebShotProps;
};

export type StageData = {
  readonly screenshots: readonly SceneStill[];
  readonly web: readonly WebShotStill[];
  readonly header: readonly SceneStill[];
};
