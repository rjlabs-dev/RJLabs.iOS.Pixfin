import type React from "react";
import { AbsoluteFill, Img, staticFile, useVideoConfig } from "remotion";
import { capturePlacement, DeviceFrame, frameHeight } from "../devices/DeviceFrame";
import type { DeviceFrameKind, ScreenshotProps, StagedWalkProgress } from "../types";
import { FONT_STACK } from "../typography";
import { Headline, type HeadlineStyle } from "./Headline";
import { Breakout, type CaptureToCanvas, Cutout, cutoutPlacement } from "./Lifted";

/**
 * Where the headline and the device sit, as shares of the canvas. The iPhone is whole on the
 * canvas and narrow enough that a zoom-out drawn at its own pixels, the most it may be,
 * overhangs it clearly: the phone draws the screen at 0.72 of its pixels, so such a piece is
 * 1.39 times the phone's.
 *
 * The iPad is drawn at the width that gives the same 1.39, and from the same 0.2 of the height,
 * whole on the canvas with water under it: it fills its 3:4 canvas as the phone fills its own.
 * Its headline is sized against the canvas's height rather than its width, so the two decks'
 * headlines read alike side by side, where the phone's share of the wider canvas would set it
 * half as large again: 5.6% of the height against the phone's 5.2%, a little larger, since the
 * iPad's screen draws everything in it smaller.
 *
 * The folded iPhone Duo is drawn at the width that gives the same 1.39 too, from the same 0.2, and
 * its headline is the phone's against the height: 5.2% of it, which is 0.075 of the Duo's width.
 */
type Layout = {
  /** The headline's type size and widest line, as shares of the canvas width. */
  readonly fontSize: number;
  readonly textWidth: number;
  /** The device's width as a share of the canvas width, and its top as a share of the height. */
  readonly deviceWidth: number;
  readonly deviceTop: number;
};

const LAYOUTS: Record<DeviceFrameKind, Layout> = {
  iphone: { fontSize: 0.112, textWidth: 0.9, deviceWidth: 0.8, deviceTop: 0.2 },
  ipad: { fontSize: 0.075, textWidth: 0.86, deviceWidth: 0.78, deviceTop: 0.2 },
  duo: { fontSize: 0.075, textWidth: 0.9, deviceWidth: 0.774, deviceTop: 0.2 },
};

/**
 * The screenshots' headline colours, for the bright reef backdrop: deep navy words with one phrase
 * in deep coral pink, and a soft pale glow that keeps them clear of the sun rays. White and gold
 * vanish on this water: across the headline band's brightest twentieth white measures 1.1:1 and
 * the gold no better, where the navy measures 6:1 or more and the pink 5:1 on both decks' backdrops.
 */
export const HEADLINE_COLORS = {
  color: "#0B2545",
  highlight: "#C2185B",
  shadow: "0 0.02em 0.22em rgba(255, 255, 255, 0.55)",
} as const;

// Room between the sky controls and the hero fish on the tall screens, or below it on the Duo.
const WALK_PROGRESS_LAYOUT = {
  iphone: { top: 0.377, height: 0.108, width: 0.77 },
  ipad: { top: 0.345, height: 0.133, width: 0.61 },
  duo: { top: 0.642, height: 0.109, width: 0.74 },
} satisfies Record<DeviceFrameKind, { top: number; height: number; width: number }>;

// Today's count in the 01_Walk capture's fixed HealthKit demo history.
const WALK_DEMO_STEPS_TODAY = 6968;

const WalkProgress: React.FC<{
  progress: StagedWalkProgress;
  device: DeviceFrameKind;
  locale: string;
  stepsPanelTop?: number;
}> = ({
  progress,
  device,
  locale,
  stepsPanelTop,
}) => {
  const canvas = useVideoConfig();
  const layout = WALK_PROGRESS_LAYOUT[device];
  const top = canvas.height * layout.top;
  // The Duo card sits immediately above the live steps panel, which can grow in translation.
  const bottom = stepsPanelTop === undefined ? canvas.height : stepsPanelTop - canvas.height * 0.004;
  const height = Math.min(canvas.height * layout.height, bottom - top);
  if (height <= 0) return null;
  const width = canvas.width * layout.width;
  const { labels } = progress;
  const stage = (sprite: string, label: string) => (
    <div style={{ display: "grid", justifyItems: "center", gap: height * 0.03 }}>
      <Img src={staticFile(sprite)} style={{ width: "90%", height: height * 0.46, objectFit: "contain" }} />
      <span>{label}</span>
    </div>
  );

  return (
    <div
      style={{
        position: "absolute",
        top,
        left: (canvas.width - width) / 2,
        width,
        height,
        display: "grid",
        gridTemplateColumns: "1fr 1.12fr 1fr",
        alignItems: "center",
        textAlign: "center",
        borderRadius: height * 0.19,
        background: "#EAF9F8",
        color: HEADLINE_COLORS.color,
        boxShadow: "0 18px 48px rgba(11, 37, 69, 0.35)",
        fontSize: height * 0.18,
        fontWeight: 700,
        lineHeight: 1.15,
      }}
    >
      {stage(progress.hatchling, labels.before)}
      <div>
        <div style={{ fontSize: height * 0.39, fontWeight: 800, lineHeight: 1, fontVariantNumeric: "tabular-nums" }}>
          {new Intl.NumberFormat(locale).format(WALK_DEMO_STEPS_TODAY)}
        </div>
        <div style={{ marginTop: height * 0.05 }}>{labels.steps}</div>
      </div>
      {stage(progress.subAdult, labels.after)}
    </div>
  );
};

export const Screenshot: React.FC<ScreenshotProps> = ({
  locale,
  device,
  capture,
  captureSize,
  headline,
  backdrop,
  cutouts,
  creature,
  walkProgress,
}) => {
  const { width, height } = useVideoConfig();
  const layout = LAYOUTS[device];
  const deviceWidth = width * layout.deviceWidth;
  const deviceLeft = (width - deviceWidth) / 2;
  const deviceTop = height * layout.deviceTop;
  const placement = capturePlacement(device, deviceWidth, captureSize);
  const map: CaptureToCanvas = {
    left: deviceLeft + placement.left,
    top: deviceTop + placement.top,
    scale: placement.scale,
    centerX: deviceLeft + placement.left + (captureSize[0] * placement.scale) / 2,
  };
  const style: HeadlineStyle = {
    ...HEADLINE_COLORS,
    fontSize: width * layout.fontSize,
    maxWidth: width * layout.textWidth,
  };
  const stepsPanelTop = walkProgress && device === "duo" && cutouts[0]
    ? cutoutPlacement(cutouts[0], map).top
    : undefined;

  return (
    <AbsoluteFill lang={locale} style={{ fontFamily: FONT_STACK, background: "#000" }}>
      {/* The deck's sunlit reef, exactly the canvas size, so it is drawn whole. */}
      <Img
        src={staticFile(backdrop)}
        style={{ position: "absolute", inset: 0, width: "100%", height: "100%", objectFit: "cover" }}
      />
      {/* Centred above the device, so a headline that had to shrink to fit stays balanced. */}
      <div
        style={{
          position: "absolute",
          left: 0,
          right: 0,
          top: 0,
          height: deviceTop,
          display: "flex",
          flexDirection: "column",
          justifyContent: "center",
        }}
      >
        <Headline lines={headline} style={style} />
      </div>
      <div
        style={{
          position: "absolute",
          left: deviceLeft,
          top: deviceTop,
          width: deviceWidth,
          height: frameHeight(device, deviceWidth),
          filter: "drop-shadow(0 30px 60px rgba(0, 0, 0, 0.35))",
        }}
      >
        <DeviceFrame kind={device} capture={capture} captureSize={captureSize} width={deviceWidth} />
      </div>
      {creature && <Breakout creature={creature} canvasWidth={width} map={map} />}
      {walkProgress && <WalkProgress progress={walkProgress} device={device} locale={locale} stepsPanelTop={stepsPanelTop} />}
      {cutouts.map((cutout, index) => (
        <Cutout key={index} cutout={cutout} map={map} />
      ))}
    </AbsoluteFill>
  );
};
