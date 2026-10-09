// The device frames the screenshots draw captures in: screenshots-studio's own two, its gold
// iPhone bezel artwork and the iPad body it draws in code. Nothing else frames a capture.

import type React from "react";
import { Img, staticFile } from "remotion";
import type { DeviceFrameKind, PixelSize } from "../types";
import {
  capturePlacement,
  frameHeight,
  IPAD_SCREEN,
  IPHONE,
  IPHONE_SCREEN,
  screenOpening,
} from "./geometry";
import bezel from "./iphone-bezel.png";

export { capturePlacement, frameHeight, screenOpening };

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
