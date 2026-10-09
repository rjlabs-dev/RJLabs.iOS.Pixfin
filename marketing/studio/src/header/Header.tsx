// The App Store product page header: the app's own water, grown Bubbles and screenshot 1's line,
// centred, inside what an iPhone and an iPad both show (src/header.ts). Nothing else: the icon and the name sit right
// below the header on the product page.

import type React from "react";
import { AbsoluteFill, Img, staticFile } from "remotion";
import { HEADER_LAYOUT, HEADER_SAFE_AREA } from "../header";
import { Headline } from "../screenshot/Headline";
import type { HeaderProps } from "../types";
import { DISPLAY_COLORS, FONT_STACK } from "../typography";

/** The screenshots' headline shadow, which lifts the line off the water. */
const SHADOW = "0 0.03em 0.18em rgba(0, 0, 0, 0.28)";

/**
 * Bubbles' size in canvas pixels, as tall as the layout asks and never past its own pixels, and
 * the widest the line may run beside it.
 */
export function headerGeometry(spriteSize: readonly [number, number]) {
  const area = HEADER_SAFE_AREA;
  const height = Math.min(area.height * HEADER_LAYOUT.creatureHeight, spriteSize[1]);
  const width = (height * spriteSize[0]) / spriteSize[1];
  const gap = area.width * HEADER_LAYOUT.gap;
  return {
    creature: { width, height },
    gap,
    textMaxWidth: area.width - width - gap,
    fontSize: area.height * HEADER_LAYOUT.fontSize,
  };
}

export const Header: React.FC<HeaderProps> = ({ locale, water, sprite, spriteSize, headline }) => {
  const { creature, gap, textMaxWidth, fontSize } = headerGeometry(spriteSize);
  const area = HEADER_SAFE_AREA;
  return (
    <AbsoluteFill lang={locale} style={{ fontFamily: FONT_STACK, background: "#000" }}>
      <Img src={staticFile(water)} style={{ position: "absolute", inset: 0, width: "100%", height: "100%" }} />
      <div
        style={{
          position: "absolute",
          left: area.x,
          top: area.y,
          width: area.width,
          height: area.height,
          display: "flex",
          alignItems: "center",
          justifyContent: "center",
          gap,
        }}
      >
        <Img src={staticFile(sprite)} style={{ width: creature.width, height: creature.height, flexShrink: 0 }} />
        <div style={{ position: "relative", flexShrink: 0 }}>
          <Headline lines={headline} style={{ ...DISPLAY_COLORS, shadow: SHADOW, fontSize, maxWidth: textMaxWidth }} />
        </div>
      </div>
    </AbsoluteFill>
  );
};
