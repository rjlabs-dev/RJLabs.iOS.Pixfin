// The deck's look, in one place: its colours, its type, the white device's proportions and
// Pixfin's paint. Plain data and arithmetic with no imports, so the command line places things
// exactly as the bundle draws them.

import type { DeviceFrameKind, PixelSize } from "./types.ts";

export const COLORS = {
  /** Every frame's ground: pale water blue. */
  water: "#DCEFF6",
  /** Frame 1's ground, where the walker comes from: warm paper. */
  paper: "#FBF8F2",
  /** The headlines, the bubble's words and outline, the caption. */
  ink: "#10243A",
  /** The hand-drawn mark round a highlight, and the slot a lifted piece leaves. */
  mark: "#1FA3A8",
  /** Frame 1's small italic "with": the mark's teal, darkened to read as type on paper. */
  aside: "#1A8C91",
} as const;

/** The soft two-layer shadow under a phone and under every piece lifted off one. */
export const SHADOW = "0 40px 90px rgba(16, 36, 58, 0.22), 0 6px 18px rgba(16, 36, 58, 0.12)";
/** The same, as a filter, for something cut by its own outline (the watch, a sprite, Pixfin). */
export const DROP_SHADOW = "drop-shadow(0 30px 40px rgba(16, 36, 58, 0.25)) drop-shadow(0 6px 10px rgba(16, 36, 58, 0.10))";

/**
 * The display type: SF Pro Rounded, installed on the Mac the studio runs on, with each script's own
 * rounded or system face after it, so a Chinese headline never takes Japanese glyph forms.
 */
export function fontStack(locale: string): string {
  const cjk =
    locale === "ja"
      ? `"Hiragino Maru Gothic ProN", "Hiragino Sans"`
      : locale === "zh-Hans"
        ? `"PingFang SC"`
        : locale === "zh-Hant"
          ? `"PingFang TC"`
          : `"PingFang SC"`;
  return `"SF Pro Rounded", ${cjk}, -apple-system, "Helvetica Neue", sans-serif`;
}

/**
 * The plain white device body, as shares of its width: the bezel round the screen, and the
 * screen's corner radii (the folded iPhone Duo's are tight on the hinge side, the left, and round
 * on the other, 8 and 59 pt of its 466 as the simulator draws them). The body's own corners are
 * the screen's grown by the bezel, so the two stay concentric.
 */
export const DEVICES: Record<DeviceFrameKind, { readonly bezel: number; readonly left: number; readonly right: number }> = {
  iphone: { bezel: 0.0277, left: 0.122, right: 0.122 },
  ipad: { bezel: 0.03, left: 0.03, right: 0.03 },
  duo: { bezel: 0.03, left: (8 / 466) * 0.94, right: (59 / 466) * 0.94 },
};

/** Where a capture lands in a white device `width` wide: its screen's offset and the capture's scale. */
export function deviceScreen(kind: DeviceFrameKind, width: number, capture: PixelSize) {
  const bezel = DEVICES[kind].bezel * width;
  const screenWidth = width - 2 * bezel;
  const scale = screenWidth / capture[0];
  return { bezel, screenWidth, screenHeight: capture[1] * scale, scale };
}

/**
 * Pixfin's yellow suit, as the app paints it (`DiverPalette`, `DiverShell.metal`): every pixel
 * brighter than the middle of the gap between the gunmetal's brightest and the shell's darkest is
 * shell, and is painted through dark, base (at `baseStop` of the way) and light by its brightness.
 */
export const SUIT = {
  gunmetalCeiling: 0x5f6870,
  shellFloor: 0x9aa3aa,
  dark: 0x9c6a0c,
  base: 0xf2b632,
  light: 0xfff3cf,
  baseStop: 0.55,
  /** The eyes' glow, and the warm white lamps. */
  eyes: "#8FF0FF",
  lamp: "#FFF3B0",
} as const;

/**
 * Where things are on the diver's sprites, as `DiverGeometry` measures them: shares of the body
 * sprite (x of its width, y of its height, a radius of its width), and the arm sprite's.
 */
export const DIVER = {
  bodyAspect: 1116 / 1097,
  leftSocket: { x: 0.11349, y: 0.72312 },
  rightSocket: { x: 0.88469, y: 0.72401 },
  viewport: { x: 0.49681, y: 0.32527, radius: 0.17046 },
  leftLens: { x: 0.22653, y: 0.1922, radius: 0.05424 },
  rightLens: { x: 0.76755, y: 0.1922, radius: 0.05469 },
  /** The arm sprite's size as a share of the body's width: drawn at the body's pixel scale. */
  armSize: { width: 199 / 1097, height: 644 / 1097 },
  armPlug: { x: 0.46734, y: 0.85171 },
  /** How far the lamps' glow reaches, in lens radii. */
  lampReach: 2.4,
} as const;

/**
 * The poses the deck uses, as `DiverPose` gives the arms' angles (degrees clockwise from upright;
 * the left arm, the one on the screen's left, turns outward with a negative angle).
 */
export const POSES = {
  /** Both arms up, cheering: `raised`. */
  raised: { leftAngle: -28, rightAngle: 28 },
  /** `wave`'s arm up on the left, and the right one out to the side and a little up, reaching: `reach` mirrored. */
  waveAndReach: { leftAngle: -20, rightAngle: 70 },
} as const;
