import type React from "react";
import { AbsoluteFill, useVideoConfig } from "remotion";
import { DeviceFrame, frameHeight } from "../devices/DeviceFrame";
import type { DeviceFrameKind, ScreenshotProps } from "../types";
import { Headline, type HeadlineStyle } from "./Headline";

/** System type, as on the device: SF on the Mac, with the system's own CJK fallbacks. */
const FONT_STACK = `-apple-system, "SF Pro Display", "Helvetica Neue", Arial, sans-serif`;

/**
 * Where the headline and the device sit, as shares of the canvas. A bigger device than the
 * old decks drew, running off the bottom edge, so the capture reads at search size.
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
  iphone: { fontSize: 0.106, textWidth: 0.88, deviceWidth: 0.86, deviceTop: 0.212 },
  ipad: { fontSize: 0.074, textWidth: 0.84, deviceWidth: 0.74, deviceTop: 0.198 },
};

/** White headlines with one warm phrase, which carries against every blue of the water. */
const HEADLINE_COLORS = {
  color: "#FFFFFF",
  highlight: "#FFD45E",
  shadow: "0 0.03em 0.18em rgba(0, 0, 0, 0.28)",
} as const;

export const Screenshot: React.FC<ScreenshotProps> = ({ locale, device, capture, headline, water }) => {
  const { width, height } = useVideoConfig();
  const layout = LAYOUTS[device];
  const deviceWidth = width * layout.deviceWidth;
  const style: HeadlineStyle = {
    ...HEADLINE_COLORS,
    fontSize: width * layout.fontSize,
    maxWidth: width * layout.textWidth,
  };

  return (
    <AbsoluteFill
      lang={locale}
      style={{
        // The app's own water, top to bottom, as its water gradient draws it.
        background: `linear-gradient(180deg, ${water.join(", ")})`,
        fontFamily: FONT_STACK,
      }}
    >
      {/* Centred above the device, so a headline that had to shrink to fit stays balanced. */}
      <div
        style={{
          position: "absolute",
          left: 0,
          right: 0,
          top: 0,
          height: height * layout.deviceTop,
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
          left: (width - deviceWidth) / 2,
          top: height * layout.deviceTop,
          width: deviceWidth,
          height: frameHeight(device, deviceWidth),
          filter: "drop-shadow(0 30px 60px rgba(0, 0, 0, 0.35))",
        }}
      >
        <DeviceFrame kind={device} capture={capture} width={deviceWidth} />
      </div>
    </AbsoluteFill>
  );
};
