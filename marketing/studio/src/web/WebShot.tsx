import type React from "react";
import { AbsoluteFill } from "remotion";
import { DeviceFrame } from "../devices/DeviceFrame";
import type { WebShotProps } from "../types";
import { WEB_SHOT } from "../web";

/**
 * One landing-page screenshot: the frame's iPhone capture in the phone's bezel, alone, on
 * transparency, with its shadow baked in. No water, no headline and no zoom-out: the page draws
 * its own section behind it and writes its own heading beside it.
 */
export const WebShot: React.FC<WebShotProps> = ({ capture, captureSize }) => (
  <AbsoluteFill>
    <div
      style={{
        position: "absolute",
        left: WEB_SHOT.pad,
        top: WEB_SHOT.pad,
        width: WEB_SHOT.deviceWidth,
        filter: `drop-shadow(${WEB_SHOT.shadow})`,
      }}
    >
      <DeviceFrame kind="iphone" capture={capture} captureSize={captureSize} width={WEB_SHOT.deviceWidth} />
    </div>
  </AbsoluteFill>
);
