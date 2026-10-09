// The App Store product page header: the app's own water, grown Bubbles and screenshot 1's line,
// both inside Apple's safe area (src/header.ts). Nothing else: the icon and the name sit right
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
 * Where Bubbles and the line sit, in canvas pixels: Bubbles on the left of the safe area, as tall
 * as the layout asks and never wider than its own pixels, the line in the rest.
 */
export function headerGeometry(spriteSize: readonly [number, number]) {
  const area = HEADER_SAFE_AREA;
  const inset = area.width * HEADER_LAYOUT.inset;
  const left = area.x + inset;
  const right = area.x + area.width - inset;
  const height = Math.min(area.height * HEADER_LAYOUT.creatureHeight, spriteSize[1]);
  const width = Math.min((height * spriteSize[0]) / spriteSize[1], spriteSize[0]);
  const creature = { left, top: area.y + (area.height - height) / 2, width, height: (width * spriteSize[1]) / spriteSize[0] };
  const textLeft = left + width + area.width * HEADER_LAYOUT.gap;
  const text = { left: textLeft, top: area.y, width: right - textLeft, height: area.height };
  return { creature, text, fontSize: area.height * HEADER_LAYOUT.fontSize };
}

export const Header: React.FC<HeaderProps> = ({ locale, water, sprite, spriteSize, headline }) => {
  const { creature, text, fontSize } = headerGeometry(spriteSize);
  return (
    <AbsoluteFill lang={locale} style={{ fontFamily: FONT_STACK, background: "#000" }}>
      <Img src={staticFile(water)} style={{ position: "absolute", inset: 0, width: "100%", height: "100%" }} />
      <Img
        src={staticFile(sprite)}
        style={{ position: "absolute", left: creature.left, top: creature.top, width: creature.width, height: creature.height }}
      />
      <div
        style={{
          position: "absolute",
          left: text.left,
          top: text.top,
          width: text.width,
          height: text.height,
          display: "flex",
          flexDirection: "column",
          justifyContent: "center",
        }}
      >
        <Headline lines={headline} style={{ ...DISPLAY_COLORS, shadow: SHADOW, fontSize, maxWidth: text.width }} />
      </div>
    </AbsoluteFill>
  );
};
