import type React from "react";
import { AbsoluteFill, useVideoConfig } from "remotion";
import { COLORS, fontStack } from "../look";
import type { SceneProps } from "../types";
import { Headline } from "./Headline";
import { Layer } from "./Layers";

const CJK = new Set(["ja", "zh-Hans", "zh-Hant"]);

/**
 * One frame of a scene: the whole scene drawn and shifted so this frame's slice fills the canvas.
 * Frames 1 to 3 are one scene, so each renders the same picture, and their seams meet exactly.
 * Only this frame's headline is set (it alone reports its fit); the others are off the canvas.
 */
export const Scene: React.FC<SceneProps> = ({ locale, frames, index, headline, layers }) => {
  const { width, height } = useVideoConfig();
  const fontFamily = fontStack(locale);
  const own = frames[index]!;
  return (
    <AbsoluteFill lang={locale} style={{ fontFamily, background: COLORS.water, overflow: "hidden" }}>
      <div style={{ position: "absolute", left: -index * width, top: 0, width: width * frames.length, height }}>
        {frames.map((frame, slice) => (
          <div
            key={frame.name}
            style={{ position: "absolute", left: slice * width, top: 0, width, height, background: frame.ground }}
          />
        ))}
        {layers.map((layer, key) => (
          <Layer key={key} layer={layer} fontFamily={fontFamily} />
        ))}
      </div>
      {own.headline.length > 0 && (
        <div style={{ position: "absolute", left: 0, right: 0, top: headline.top }}>
          <Headline lines={own.headline} style={{ fontSize: headline.fontSize, maxWidth: headline.maxWidth, mark: own.mark, cjk: CJK.has(locale) }} report />
        </div>
      )}
    </AbsoluteFill>
  );
};
