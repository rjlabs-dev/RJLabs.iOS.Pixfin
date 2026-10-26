// The App Store product page header: the reef backdrop, screenshot 1's line and three grown reef
// creatures under it, centred inside what an iPhone and an iPad both show (src/header.ts). Nothing
// else: the icon and the name sit right below the header on the product page.

import type React from "react";
import { AbsoluteFill, Img, staticFile } from "remotion";
import { HEADER_LAYOUT, HEADER_SAFE_AREA } from "../header";
import { Headline } from "../screenshot/Headline";
import { HEADLINE_COLORS } from "../screenshot/Screenshot";
import type { HeaderCreature, HeaderProps } from "../types";
import { FONT_STACK } from "../typography";

/**
 * Each creature's size in canvas pixels: its share of the row's height, never past its own pixels.
 * The row is scaled down as a whole if the creatures and their gaps would run wider than the area.
 */
export function headerGeometry(creatures: readonly HeaderCreature[]) {
  const area = HEADER_SAFE_AREA;
  const rowHeight = area.height * HEADER_LAYOUT.rowHeight;
  const creatureGap = area.width * HEADER_LAYOUT.creatureGap;
  const sized = creatures.map(({ spriteSize, height }) => {
    const h = Math.min(rowHeight * height, spriteSize[1]);
    return { width: (h * spriteSize[0]) / spriteSize[1], height: h };
  });
  const rowWidth = sized.reduce((sum, { width }) => sum + width, 0) + creatureGap * (sized.length - 1);
  const fit = Math.min(1, area.width / rowWidth);
  return {
    sizes: sized.map(({ width, height }) => ({ width: width * fit, height: height * fit })),
    creatureGap: creatureGap * fit,
    gap: area.height * HEADER_LAYOUT.gap,
    fontSize: area.height * HEADER_LAYOUT.fontSize,
    headlineLift: area.height * HEADER_LAYOUT.headlineLift,
  };
}

export const Header: React.FC<HeaderProps> = ({ locale, backdrop, creatures, headline }) => {
  const { sizes, creatureGap, gap, fontSize, headlineLift } = headerGeometry(creatures);
  const area = HEADER_SAFE_AREA;
  return (
    <AbsoluteFill lang={locale} style={{ fontFamily: FONT_STACK, background: "#000" }}>
      <Img src={staticFile(backdrop)} style={{ position: "absolute", inset: 0, width: "100%", height: "100%" }} />
      <div
        style={{
          position: "absolute",
          left: area.x,
          top: area.y,
          width: area.width,
          height: area.height,
          display: "flex",
          flexDirection: "column",
          alignItems: "center",
          justifyContent: "center",
          gap,
        }}
      >
        <div style={{ position: "relative", flexShrink: 0, transform: `translateY(-${headlineLift}px)` }}>
          <Headline lines={headline} style={{ ...HEADLINE_COLORS, fontSize, maxWidth: area.width }} />
        </div>
        <div style={{ display: "flex", alignItems: "center", gap: creatureGap, flexShrink: 0 }}>
          {creatures.map((creature, index) => (
            <Img
              key={creature.sprite}
              src={staticFile(creature.sprite)}
              style={{
                width: sizes[index]!.width,
                height: sizes[index]!.height,
                flexShrink: 0,
                transform: creature.mirrored ? "scaleX(-1)" : undefined,
              }}
            />
          ))}
        </div>
      </div>
    </AbsoluteFill>
  );
};
