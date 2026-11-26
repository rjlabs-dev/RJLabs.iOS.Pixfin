import type React from "react";
import { AbsoluteFill } from "remotion";
import { WhitePhone } from "../screenshot/Layers";
import type { WebShotProps } from "../types";
import { WEB_SHOT } from "../web";

/**
 * One landing-page screenshot: the frame's iPhone capture in the deck's white phone, alone, on
 * transparency, with its shadow baked in. No ground, no headline and no pieces: the page draws its
 * own section behind it and writes its own heading beside it.
 */
export const WebShot: React.FC<WebShotProps> = ({ capture, captureSize }) => (
  <AbsoluteFill>
    <div style={{ position: "absolute", left: 0, top: 0, filter: `drop-shadow(${WEB_SHOT.shadow})` }}>
      <WhitePhone
        device="iphone"
        capture={{ image: capture, size: captureSize }}
        x={WEB_SHOT.pad}
        y={WEB_SHOT.pad}
        width={WEB_SHOT.deviceWidth}
        slots={[]}
        shadow={false}
      />
    </div>
  </AbsoluteFill>
);
