import type React from "react";
import { AbsoluteFill, Img, staticFile, useVideoConfig } from "remotion";
import { capturePlacement, DeviceFrame, frameHeight } from "../devices/DeviceFrame";
import type { DeviceFrameKind, ScreenshotProps } from "../types";
import { FONT_STACK } from "../typography";
import { Headline, type HeadlineStyle } from "./Headline";
import { Breakout, type CaptureToCanvas, Cutout } from "./Lifted";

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

export const Screenshot: React.FC<ScreenshotProps> = ({
  locale,
  device,
  capture,
  captureSize,
  headline,
  backdrop,
  cutouts,
  creature,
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
      {cutouts.map((cutout, index) => (
        <Cutout key={index} cutout={cutout} map={map} />
      ))}
    </AbsoluteFill>
  );
};
