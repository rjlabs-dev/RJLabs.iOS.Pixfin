// What the studio knows how to make: every screenshot's layout, per deck. Read by the command line
// (to stage the captures each design draws, check the copy and tell the lanes which frames ship)
// and by the bundle, so this file imports only types: Node runs it with its types stripped.
//
// A scene is one frame or several side by side, drawn as one picture and rendered a frame at a
// time, each frame its slice of it: frames 1 to 3 are one scene, so the walker's arm and Pixfin's
// line up across the seams to the pixel. Every number is in the deck's own pixels, x measured
// across the whole scene. The numbers come from the approved mocks (`Pixfin mockup/` beside the
// reference deck), whose iPhone canvas is this deck's; the iPad's and the folded iPhone Duo's are
// laid out by the same rules for their own canvases, and each says why where it departs.

import type { DeviceFrameKind, InkMarkKind, PixfinFace } from "./types.ts";

/** A frame of a scene: its name (the file it becomes), its ground and its headline's mark. */
export type FrameDesign = {
  readonly frame: string;
  readonly ground: "water" | "paper";
  /** The mark round the headline's highlight; null for a headline with none. */
  readonly mark: InkMarkKind | null;
};

/** A capture in the plain white device, its top left and width. */
export type PhoneDesign = {
  readonly kind: "phone";
  /** The frame whose capture it shows (`NN_Name`). */
  readonly capture: string;
  readonly x: number;
  readonly y: number;
  readonly width: number;
};

/** The ink walker (`art/walker-<art>.png`) holding a capture in its device's window. */
export type WalkerDesign = {
  readonly kind: "walker";
  readonly art: DeviceFrameKind;
  readonly capture: string;
  readonly x: number;
  readonly y: number;
  readonly width: number;
};

/**
 * A piece of a capture lifted toward the viewer: the union of named regions (from the capture's
 * regions file, or a second screen's, `part`), grown by points, on the element's own corners or
 * cut by app artwork's alpha (`mask`), tilted, with the deck's soft shadow.
 */
export type PieceDesign = {
  readonly kind: "piece";
  readonly capture: string;
  readonly part?: string;
  readonly regions: readonly string[];
  /** Points the union grows by on every side, or across and down apiece. */
  readonly grow?: number | readonly [number, number];
  /** Its corner radius in points: the element's own. */
  readonly cornerRadius: number;
  /**
   * The widest it is drawn, in scene pixels. Never past its own pixels (the folded Duo's to 1.12
   * of them), so a design asking for more gets its own size and the render says so.
   */
  readonly width: number;
  readonly rotate?: number;
  /** Where it goes: centred on a point, or lifted off its own spot on the phone showing its capture. */
  readonly place:
    | { readonly center: readonly [number, number] }
    | { readonly lift: readonly [number, number]; readonly slot?: boolean };
  readonly mask?: { readonly target: string; readonly image: string; readonly region: string };
};

/** Pixfin, posed (`POSES` in look.ts), its body `width` wide, centred at `centerX`, its top at `top`. */
export type PixfinDesign = {
  readonly kind: "pixfin";
  readonly pose: "raised" | "waveAndReach";
  readonly face: PixfinFace;
  readonly centerX: number;
  readonly top: number;
  readonly width: number;
};

/**
 * Pixfin's line in a speech bubble, read from the app's Diver catalog (cli/diver.ts), over the
 * region of a capture where the app draws the same line, so the bubble covers it.
 */
export type BubbleDesign = {
  readonly kind: "bubble";
  readonly over: { readonly capture: string; readonly region: string };
  readonly x: number;
  readonly width: number;
  readonly fontSize: number;
  readonly rotate: number;
  readonly tail: "left" | "right";
  /** How far below the app's own line it is set, in scene pixels: lower in the water, nearer Pixfin. */
  readonly below?: number;
};

/** The Works with Apple Health badge, `height` tall, and the caption a quarter of its height under it. */
export type BadgeDesign = {
  readonly kind: "badge";
  readonly centerX: number;
  readonly top: number;
  readonly height: number;
  readonly captionSize: number;
};

/** A creature from the app's own art (`<species>-<stage>`), at or under its own pixels. */
export type SpriteDesign = {
  readonly kind: "sprite";
  readonly species: string;
  readonly stage: string;
  readonly centerX: number;
  readonly centerY: number;
  readonly width: number;
  readonly rotate?: number;
};

export type LayerDesign = PhoneDesign | WalkerDesign | PieceDesign | PixfinDesign | BubbleDesign | BadgeDesign | SpriteDesign;

/** How a deck sets its headlines, as shares of its canvas. */
export type HeadlineDesign = { readonly fontSize: number; readonly top: number; readonly maxWidth: number };

/** Headlines: 0.112 of the iPhone's width, 5.2% of the iPad's height, 0.075 of the Duo's width. */
export const HEADLINES: Record<DeviceFrameKind, HeadlineDesign> = {
  iphone: { fontSize: 148, top: 210, maxWidth: 1188 },
  ipad: { fontSize: 143, top: 190, maxWidth: 1775 },
  duo: { fontSize: 105, top: 120, maxWidth: 1258 },
};

export type SceneDesign = {
  readonly frames: readonly FrameDesign[];
  /** The layers per deck, drawn in this order over the grounds. */
  readonly layers: Record<DeviceFrameKind, readonly LayerDesign[]>;
};

// The iPhone's white phone in frames 3 and 4: 0.765 of the canvas wide, its top at 0.28 of the
// height, so it runs off the foot. The iPad's is 0.775 of its canvas, the Duo's 0.787.
const PHONE = { iphone: { x: 230, y: 800, width: 1010 }, ipad: { x: 232, y: 720, width: 1600 }, duo: { x: 149, y: 520, width: 1100 } };

export const SCENES: readonly SceneDesign[] = [
  {
    // Frames 1 to 3: the walker strides across frame 1, their arm crossing into frame 2 with the
    // tank in their hand; Pixfin stands at frame 2's foot, its arm reaching across into frame 3.
    frames: [
      { frame: "01_Walk", ground: "paper", mark: "circle" },
      { frame: "02_Grow", ground: "water", mark: "underline" },
      { frame: "03_Plan", ground: "water", mark: "underline" },
    ],
    layers: {
      // Pixfin last, over frame 3's phone, so the hand it reaches across the seam with is in
      // front of it. The walker at 1.367x the drawing, its window 848 px wide in frame 2; Pixfin at 820, its
      // body cut by the foot below the belt (0.88 of it shows), so its flat waist never does.
      iphone: [
        { kind: "walker", art: "iphone", capture: "02_Grow", x: -65, y: 255, width: 2819 },
        { kind: "bubble", over: { capture: "02_Grow", region: "diverLine" }, x: 1540, width: 640, fontSize: 52, rotate: -4, tail: "right", below: 170 },
        { kind: "phone", capture: "03_Plan", x: 2640 + PHONE.iphone.x, y: PHONE.iphone.y, width: PHONE.iphone.width },
        {
          kind: "piece", capture: "03_Plan", regions: ["goalsMetCard"], cornerRadius: 20, width: 1158, rotate: -3,
          place: { lift: [-62, 0], slot: true },
        },
        { kind: "pixfin", pose: "waveAndReach", face: "happy", centerX: 2296, top: 2134, width: 820 },
      ],
      // The iPad's walker is the phone drawing widened to the iPad's 3:4 screen, at 1.386x: its
      // window 1400 px wide, centred in frame 2, its top at 600 under the headline. The walker
      // then stands on the right of frame 1, their front foot stepping across the seam as on the
      // phone, and the shoes stay on the canvas.
      ipad: [
        { kind: "walker", art: "ipad", capture: "02_Grow", x: 760, y: 107, width: 3399 },
        { kind: "bubble", over: { capture: "02_Grow", region: "diverLine" }, x: 2064 + 330, width: 860, fontSize: 50, rotate: -4, tail: "right", below: 170 },
        { kind: "phone", capture: "03_Plan", x: 4128 + PHONE.ipad.x, y: PHONE.ipad.y, width: PHONE.ipad.width },
        {
          kind: "piece", capture: "03_Plan", regions: ["goalsMetCard"], cornerRadius: 20, width: 1600, rotate: -3,
          place: { lift: [-60, 0], slot: true },
        },
        { kind: "pixfin", pose: "waveAndReach", face: "happy", centerX: 2064 + 1700, top: 1982, width: 860 },
      ],
      // The folded Duo's walker is the iPhone drawing widened to its 466:678 screen, its window
      // 900 px wide in frame 2.
      duo: [
        { kind: "walker", art: "duo", capture: "02_Grow", x: 500, y: 84, width: 2302 },
        { kind: "bubble", over: { capture: "02_Grow", region: "diverLine" }, x: 1398 + 150, width: 560, fontSize: 40, rotate: -4, tail: "right", below: 110 },
        { kind: "phone", capture: "03_Plan", x: 2796 + PHONE.duo.x, y: PHONE.duo.y, width: PHONE.duo.width },
        {
          kind: "piece", capture: "03_Plan", regions: ["goalsMetCard"], cornerRadius: 20, width: 1200, rotate: -3,
          // Lowered off the short screen's large title, which it would half cover where it sits.
          place: { lift: [-40, 70], slot: true },
        },
        { kind: "pixfin", pose: "waveAndReach", face: "happy", centerX: 1398 + 1050, top: 1470, width: 630 },
      ],
    },
  },
  {
    // Collected tiles lifted out of the grid as cards, as the reef deck drew them: each its
    // cell, the square and the caption under it, with 4 pt of the grid round it and corners
    // concentric with the tile's own 14 pt, drawn over the spot it came from. The phone lifts
    // the guppy, the river stingray and the river dolphin, a fish, a ray and a mammal, the
    // dolphin on top: each covers its own tile and caption whole and no other text. The iPad's
    // first screen holds every biome, so it lifts four more, one from each row the three leave
    // still. The offsets and tilts are the reef deck's, in points there, here in the deck's
    // pixels through the phone's scale (2.17 px a point on the iPhone, 1.46 on the iPad, 2.22 on
    // the Duo); each card is 0.98 of its own pixels on a phone and 0.9 on the iPad, whose cards
    // are boxed in between headers. Fitted to the en-US grid.
    frames: [{ frame: "04_Collect", ground: "water", mark: "circle" }],
    layers: {
      iphone: [
        { kind: "phone", capture: "04_Collect", ...PHONE.iphone },
        { kind: "piece", capture: "04_Collect", regions: ["guppy"], grow: 4, cornerRadius: 18, width: 392, rotate: 4, place: { lift: [48, -22] } },
        { kind: "piece", capture: "04_Collect", regions: ["river-stingray"], grow: 4, cornerRadius: 18, width: 392, rotate: -2, place: { lift: [9, 35] } },
        { kind: "piece", capture: "04_Collect", regions: ["river-dolphin"], grow: 4, cornerRadius: 18, width: 392, rotate: 5, place: { lift: [82, 13] } },
      ],
      ipad: [
        { kind: "phone", capture: "04_Collect", ...PHONE.ipad },
        { kind: "piece", capture: "04_Collect", regions: ["genji-firefly"], grow: 4, cornerRadius: 18, width: 219, rotate: -4, place: { lift: [0, -6] } },
        { kind: "piece", capture: "04_Collect", regions: ["octopus"], grow: 4, cornerRadius: 18, width: 219, rotate: 3, place: { lift: [-4, 9] } },
        { kind: "piece", capture: "04_Collect", regions: ["clownfish"], grow: 4, cornerRadius: 18, width: 219, rotate: -2, place: { lift: [3, 17] } },
        { kind: "piece", capture: "04_Collect", regions: ["poison-frog"], grow: 4, cornerRadius: 18, width: 219, rotate: 3, place: { lift: [-15, 3] } },
        { kind: "piece", capture: "04_Collect", regions: ["guppy"], grow: 4, cornerRadius: 18, width: 219, rotate: 4, place: { lift: [12, -6] } },
        { kind: "piece", capture: "04_Collect", regions: ["river-stingray"], grow: 4, cornerRadius: 18, width: 219, rotate: -2, place: { lift: [0, 19] } },
        { kind: "piece", capture: "04_Collect", regions: ["river-dolphin"], grow: 4, cornerRadius: 18, width: 219, rotate: 5, place: { lift: [-9, 0] } },
      ],
      duo: [
        { kind: "phone", capture: "04_Collect", ...PHONE.duo },
        { kind: "piece", capture: "04_Collect", regions: ["guppy"], grow: 4, cornerRadius: 18, width: 335, rotate: 4, place: { lift: [49, -22] } },
        { kind: "piece", capture: "04_Collect", regions: ["river-stingray"], grow: 4, cornerRadius: 18, width: 335, rotate: -2, place: { lift: [9, 36] } },
        { kind: "piece", capture: "04_Collect", regions: ["river-dolphin"], grow: 4, cornerRadius: 18, width: 335, rotate: 5, place: { lift: [84, 13] } },
      ],
    },
  },
  {
    // Three memory share cards fanned, the park card in front: card 1 is the frame's own capture,
    // cards 2 and 3 its second screens.
    frames: [{ frame: "05_Memories", ground: "water", mark: "underline" }],
    layers: {
      iphone: [
        { kind: "piece", capture: "05_Memories", part: "card2", regions: ["card"], cornerRadius: 24, width: 648, rotate: -12, place: { center: [430, 1155] } },
        { kind: "piece", capture: "05_Memories", part: "card3", regions: ["card"], cornerRadius: 24, width: 648, rotate: 11, place: { center: [890, 1225] } },
        { kind: "piece", capture: "05_Memories", regions: ["card"], cornerRadius: 24, width: 882, rotate: -2, place: { center: [660, 1845] } },
      ],
      ipad: [
        { kind: "piece", capture: "05_Memories", part: "card2", regions: ["card"], cornerRadius: 24, width: 760, rotate: -12, place: { center: [690, 1150] } },
        { kind: "piece", capture: "05_Memories", part: "card3", regions: ["card"], cornerRadius: 24, width: 760, rotate: 11, place: { center: [1380, 1220] } },
        { kind: "piece", capture: "05_Memories", regions: ["card"], cornerRadius: 24, width: 1040, rotate: -2, place: { center: [1032, 1850] } },
      ],
      // The Duo's canvas is wider for its height: the fan sits a little tighter.
      duo: [
        { kind: "piece", capture: "05_Memories", part: "card2", regions: ["card"], cornerRadius: 24, width: 520, rotate: -12, place: { center: [470, 820] } },
        { kind: "piece", capture: "05_Memories", part: "card3", regions: ["card"], cornerRadius: 24, width: 520, rotate: 11, place: { center: [930, 870] } },
        { kind: "piece", capture: "05_Memories", regions: ["card"], cornerRadius: 24, width: 700, rotate: -2, place: { center: [700, 1340] } },
      ],
    },
  },
  {
    // The widget over the watch, both tilted a little the opposite ways. The watch is cut by its
    // bezel artwork's alpha, from the same capture.
    frames: [{ frame: "06_Glance", ground: "water", mark: "underline" }],
    layers: {
      iphone: [
        { kind: "piece", capture: "06_Glance", regions: ["watch"], cornerRadius: 0, width: 900, rotate: 4, place: { center: [680, 2000] }, mask: WATCH_MASK() },
        { kind: "piece", capture: "06_Glance", regions: ["widget"], cornerRadius: 24, width: 1160, rotate: -3, place: { center: [660, 955] } },
      ],
      // The iPad's showcase draws the extra-large widget, the family the iPad offers and the size
      // it really has there; a medium tile would misstate it.
      ipad: [
        { kind: "piece", capture: "06_Glance", regions: ["watch"], cornerRadius: 0, width: 1000, rotate: 4, place: { center: [1032, 1950] }, mask: WATCH_MASK() },
        { kind: "piece", capture: "06_Glance", regions: ["widget"], cornerRadius: 24, width: 1560, rotate: -3, place: { center: [1032, 900] } },
      ],
      duo: [
        { kind: "piece", capture: "06_Glance", regions: ["watch"], cornerRadius: 0, width: 720, rotate: 4, place: { center: [699, 1430] }, mask: WATCH_MASK() },
        { kind: "piece", capture: "06_Glance", regions: ["widget"], cornerRadius: 24, width: 1180, rotate: -3, place: { center: [699, 640] } },
      ],
    },
  },
  {
    // No capture: the badge and its caption between the headline and Pixfin, which cheers with
    // both arms up from below the foot, its arms clear of the canvas's sides.
    frames: [{ frame: "07_Health", ground: "water", mark: "circle" }],
    layers: {
      iphone: [
        { kind: "badge", centerX: 660, top: 1150, height: 200, captionSize: 64 },
        { kind: "pixfin", pose: "raised", face: "happy", centerX: 660, top: 1973, width: 1000 },
      ],
      ipad: [
        { kind: "badge", centerX: 1032, top: 1000, height: 260, captionSize: 76 },
        { kind: "pixfin", pose: "raised", face: "happy", centerX: 1032, top: 1812, width: 1050 },
      ],
      duo: [
        { kind: "badge", centerX: 699, top: 600, height: 180, captionSize: 56 },
        { kind: "pixfin", pose: "raised", face: "happy", centerX: 699, top: 1360, width: 760 },
      ],
    },
  },
];

/** The watch's bezel artwork, which the app draws the watch with and the studio cuts it by. */
function WATCH_MASK() {
  return { target: "GlanceShowcase", image: "watch-bezel", region: "watch" } as const;
}

/** Every frame the decks ship, in order. The lanes read this list (`frame: "NN_Name"`) from here. */
export const SHIPPED_FRAMES: readonly string[] = SCENES.flatMap((scene) => scene.frames.map((frame) => frame.frame));

/** Every capture a scene draws from on a deck: the frames whose captures and parts it needs. */
export function sceneCaptures(scene: SceneDesign, device: DeviceFrameKind): string[] {
  const captures = new Set<string>();
  for (const layer of scene.layers[device]) {
    if ("capture" in layer) captures.add(layer.capture);
    if (layer.kind === "bubble") captures.add(layer.over.capture);
  }
  return [...captures];
}
