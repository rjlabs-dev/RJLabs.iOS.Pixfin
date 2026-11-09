import type React from "react";
import { AbsoluteFill, Img, staticFile, useVideoConfig } from "remotion";
import { CREATIVE_COLORS } from "../creative";
import { HEADER_SAFE_AREA } from "../header";
import { Headline } from "../screenshot/Headline";
import { FONT_STACK, Runs } from "../typography";
import type { CreativeProps } from "../types";

/** The approved companion concept, composed separately for search and the header's safe area. */
export const CompanionArtwork: React.FC<CreativeProps & { placement: "header" | "search" }> = ({
  locale, creature, hatchling, headline, caption, placement,
}) => {
  const { width, height } = useVideoConfig();
  const header = placement === "header";
  const area = header ? HEADER_SAFE_AREA : { x: 0, y: 0, width, height };
  const fishWidth = Math.min(header ? 830 : width * 0.53, creature.spriteSize[0]);
  const fishHeight = fishWidth * creature.spriteSize[1] / creature.spriteSize[0];
  const fishRight = header ? 0 : width * 0.04;
  const ripple = width * 50 / 580;

  return (
    <AbsoluteFill lang={locale} style={{
      fontFamily: FONT_STACK,
      color: CREATIVE_COLORS.text,
      background: `radial-gradient(ellipse at 70% 66%, ${CREATIVE_COLORS.glow}, transparent 60%), ${CREATIVE_COLORS.water}`,
    }}>
      <AbsoluteFill style={{
        background: `repeating-radial-gradient(ellipse at 75% 90%, transparent 0 ${ripple}px, #b9f6e209 ${ripple + 1}px ${ripple + 5}px, transparent ${ripple + 6}px ${ripple * 2}px)`,
      }} />
      <div style={{ position: "absolute", left: area.x, top: area.y, width: area.width, height: area.height }}>
        <div style={{ position: "absolute", left: header ? 0 : width * 0.08, top: header ? 90 : height * 0.13 }}>
          <Headline lines={headline} style={{
            fontSize: header ? 134 : width * 0.084,
            maxWidth: header ? 1100 : width * 0.84,
            align: "left",
            color: CREATIVE_COLORS.text,
            highlight: CREATIVE_COLORS.highlight,
            shadow: "none",
          }} />
        </div>
        <div style={{
          position: "absolute",
          left: header ? 0 : width * 0.08,
          bottom: header ? 55 : height * 0.11,
          fontSize: header ? 60 : width * 0.031,
          fontWeight: 500,
          lineHeight: 1.3,
          whiteSpace: "nowrap",
        }}>
          {caption.map((line, index) => <div key={index}><Runs line={line} highlight={CREATIVE_COLORS.highlight} /></div>)}
        </div>
        {hatchling && (
          <div style={{
            position: "absolute",
            right: fishRight + fishWidth + 20,
            bottom: header ? 320 : height * 0.30,
            display: "flex",
            gap: 22,
            alignItems: "center",
          }}>
            <Img src={staticFile(hatchling)} style={{ display: "block", width: header ? 225 : width * 0.145 }} />
            <svg width={52} height={30} viewBox="0 0 52 30" aria-hidden="true">
              <path
                d="M3 15h43m-12-11 12 11-12 11"
                fill="none"
                stroke={CREATIVE_COLORS.text}
                strokeOpacity={0.62}
                strokeWidth={4}
                strokeLinecap="round"
                strokeLinejoin="round"
              />
            </svg>
          </div>
        )}
        <Img src={staticFile(creature.sprite)} style={{
          position: "absolute",
          right: fishRight,
          bottom: header ? 130 : height * 0.07,
          width: fishWidth,
          height: fishHeight,
          filter: "drop-shadow(0 36px 72px #001e2e66)",
        }} />
      </div>
    </AbsoluteFill>
  );
};
