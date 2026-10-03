// The device frames the screenshots draw captures in: screenshots-studio's own two, its gold
// iPhone bezel artwork and the iPad body it draws in code. Nothing else frames a capture.

import type React from "react";
import { Img, staticFile } from "remotion";
import type { DeviceFrameKind, PixelSize } from "../types";
import bezel from "./iphone-bezel.png";

/** The bezel artwork's size in pixels, and the screen opening measured inside it. */
const IPHONE = { width: 1022, height: 2082 };
const IPHONE_SCREEN = { left: 52, top: 46, width: 918, height: 1990, cornerRadius: 126 };

/** The iPad body's proportions, and its screen as a share of the body. */
const IPAD = { width: 770, height: 1000 };
const IPAD_SCREEN = { left: 0.04, top: 0.028, width: 0.92, height: 0.944 };

/** A frame's height for a given width. */
export const frameHeight = (kind: DeviceFrameKind, width: number) =>
  kind === "iphone" ? (width * IPHONE.height) / IPHONE.width : (width * IPAD.height) / IPAD.width;

/** The screen opening inside a frame of the given width, from the frame's top left. */
export function screenOpening(kind: DeviceFrameKind, width: number) {
  const height = frameHeight(kind, width);
  if (kind === "iphone") {
    return {
      left: (IPHONE_SCREEN.left / IPHONE.width) * width,
      top: (IPHONE_SCREEN.top / IPHONE.height) * height,
      width: (IPHONE_SCREEN.width / IPHONE.width) * width,
      height: (IPHONE_SCREEN.height / IPHONE.height) * height,
    };
  }
  return {
    left: IPAD_SCREEN.left * width,
    top: IPAD_SCREEN.top * height,
    width: IPAD_SCREEN.width * width,
    height: IPAD_SCREEN.height * height,
  };
}

/**
 * Where the capture lands in a frame of the given width: its top left, from the frame's,
 * and the canvas pixels each of its own pixels takes. The capture covers the screen from
 * the top, so one a hair taller than the opening loses its bottom rows (the home
 * indicator's) rather than the status bar. Everything drawn over the phone from the capture,
 * a zoom-out or the creature, is placed by this, so it lands on the pixels it came from.
 */
export function capturePlacement(kind: DeviceFrameKind, width: number, capture: PixelSize) {
  const screen = screenOpening(kind, width);
  const scale = Math.max(screen.width / capture[0], screen.height / capture[1]);
  return {
    left: screen.left + (screen.width - capture[0] * scale) / 2,
    top: screen.top,
    scale,
  };
}

const percent = (part: number, whole: number) => `${(part / whole) * 100}%`;

const Capture: React.FC<{ kind: DeviceFrameKind; capture: string; captureSize: PixelSize; width: number }> = ({
  kind,
  capture,
  captureSize,
  width,
}) => {
  const screen = screenOpening(kind, width);
  const placement = capturePlacement(kind, width, captureSize);
  return (
    <Img
      src={staticFile(capture)}
      style={{
        position: "absolute",
        display: "block",
        left: placement.left - screen.left,
        top: placement.top - screen.top,
        width: captureSize[0] * placement.scale,
        height: captureSize[1] * placement.scale,
      }}
    />
  );
};

export const DeviceFrame: React.FC<{
  kind: DeviceFrameKind;
  capture: string;
  captureSize: PixelSize;
  width: number;
}> = ({ kind, capture, captureSize, width }) => {
  const height = frameHeight(kind, width);
  if (kind === "iphone") {
    return (
      <div style={{ position: "relative", width, height }}>
        <Img src={bezel} style={{ position: "absolute", inset: 0, width: "100%", height: "100%" }} />
        <div
          style={{
            position: "absolute",
            left: percent(IPHONE_SCREEN.left, IPHONE.width),
            top: percent(IPHONE_SCREEN.top, IPHONE.height),
            width: percent(IPHONE_SCREEN.width, IPHONE.width),
            height: percent(IPHONE_SCREEN.height, IPHONE.height),
            borderRadius: `${percent(IPHONE_SCREEN.cornerRadius, IPHONE_SCREEN.width)} / ${percent(
              IPHONE_SCREEN.cornerRadius,
              IPHONE_SCREEN.height,
            )}`,
            overflow: "hidden",
            background: "#111",
          }}
        >
          <Capture kind={kind} capture={capture} captureSize={captureSize} width={width} />
        </div>
      </div>
    );
  }
  return (
    <div
      style={{
        position: "relative",
        width,
        height,
        borderRadius: "5% / 3.6%",
        overflow: "hidden",
        background: "linear-gradient(180deg, #2C2C2E 0%, #1C1C1E 100%)",
        boxShadow: "inset 0 0 0 1px rgba(255,255,255,0.1), 0 8px 40px rgba(0,0,0,0.6)",
      }}
    >
      {/* The front camera, centred on the top bezel. */}
      <div
        style={{
          position: "absolute",
          top: "1.2%",
          left: "50%",
          transform: "translateX(-50%)",
          width: "0.9%",
          height: "0.65%",
          borderRadius: "50%",
          background: "#111113",
          zIndex: 1,
        }}
      />
      <div
        style={{
          position: "absolute",
          left: percent(IPAD_SCREEN.left, 1),
          top: percent(IPAD_SCREEN.top, 1),
          width: percent(IPAD_SCREEN.width, 1),
          height: percent(IPAD_SCREEN.height, 1),
          borderRadius: "2.2% / 1.6%",
          overflow: "hidden",
          background: "#000",
        }}
      >
        <Capture kind={kind} capture={capture} captureSize={captureSize} width={width} />
      </div>
    </div>
  );
};
