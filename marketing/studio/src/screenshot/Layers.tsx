// What a scene draws over its grounds, each layer placed in the scene's own pixels by the command
// line (cli/stage.ts), so the bundle only draws.

import type React from "react";
import { Img, staticFile } from "remotion";
import { Pixfin } from "../diver/Pixfin";
import { COLORS, DEVICES, DROP_SHADOW, deviceScreen, SHADOW } from "../look";
import type {
  DeviceFrameKind,
  StagedBadge,
  StagedBubble,
  StagedImage,
  StagedLayer,
  StagedPhone,
  StagedPiece,
  StagedSlot,
  StagedSprite,
  StagedWalker,
} from "../types";

/** The screen's corners, left and right, for a device `width` wide. */
export function screenCorners(kind: DeviceFrameKind, width: number) {
  const { left, right } = DEVICES[kind];
  const screenWidth = deviceScreen(kind, width, [1, 1]).screenWidth;
  return { left: left * screenWidth, right: right * screenWidth };
}

/** The dashed teal slot a lifted piece left behind, on the screen, in the capture's pixels times `scale`. */
const Slot: React.FC<{ slot: StagedSlot; scale: number }> = ({ slot, scale }) => (
  <div
    style={{
      position: "absolute",
      left: slot.rect.x * scale,
      top: slot.rect.y * scale,
      width: slot.rect.width * scale,
      height: slot.rect.height * scale,
      boxSizing: "border-box",
      borderRadius: slot.cornerRadius * scale,
      border: `${Math.max(3, 7 * scale * 1.39)}px dashed ${COLORS.mark}`,
      background: "#DDF2F3",
    }}
  />
);

/**
 * A plain white device body with a soft shadow, its screen the capture, cropped by whatever edge
 * of the frame it runs off. Its corners are concentric with the screen's.
 */
export const WhitePhone: React.FC<{
  device: DeviceFrameKind;
  capture: StagedImage;
  x: number;
  y: number;
  width: number;
  slots: readonly StagedSlot[];
  /** The deck's soft shadow; off where a caller draws its own (the landing pages'). */
  shadow?: boolean;
}> = ({ device, capture, x, y, width, slots, shadow = true }) => {
  const { bezel, screenWidth, screenHeight, scale } = deviceScreen(device, width, capture.size);
  const corners = screenCorners(device, width);
  const radius = (left: number, right: number) => `${left}px ${right}px ${right}px ${left}px`;
  return (
    <div
      style={{
        position: "absolute",
        left: x,
        top: y,
        width,
        height: screenHeight + 2 * bezel,
        borderRadius: radius(corners.left + bezel, corners.right + bezel),
        background: "#FFFFFF",
        boxShadow: shadow ? `${SHADOW}, 0 0 0 3px rgba(16, 36, 58, 0.06)` : "0 0 0 2px rgba(16, 36, 58, 0.06)",
      }}
    >
      <div
        style={{
          position: "absolute",
          left: bezel,
          top: bezel,
          width: screenWidth,
          height: screenHeight,
          borderRadius: radius(corners.left, corners.right),
          overflow: "hidden",
        }}
      >
        <Img src={staticFile(capture.image)} style={{ position: "absolute", left: 0, top: 0, width: screenWidth, height: screenHeight }} />
        {slots.map((slot, index) => (
          <Slot key={index} slot={slot} scale={scale} />
        ))}
      </div>
    </div>
  );
};

/**
 * The ink walker, multiplied over the ground so its white is the ground's colour, with the capture
 * under its device's window, laid in the window's rounded box at the size that covers it.
 */
export const Walker: React.FC<{ layer: StagedWalker }> = ({ layer }) => {
  const scale = layer.width / layer.art.size[0];
  const window = layer.window;
  const boxWidth = window.width * scale;
  const boxHeight = window.height * scale;
  const cover = Math.max(boxWidth / layer.capture.size[0], boxHeight / layer.capture.size[1]);
  return (
    <>
      <div
        style={{
          position: "absolute",
          left: layer.x + window.x * scale,
          top: layer.y + window.y * scale,
          width: boxWidth,
          height: boxHeight,
          borderRadius: window.radius * scale,
          overflow: "hidden",
        }}
      >
        <Img
          src={staticFile(layer.capture.image)}
          style={{
            position: "absolute",
            left: (boxWidth - layer.capture.size[0] * cover) / 2,
            top: 0,
            width: layer.capture.size[0] * cover,
            height: layer.capture.size[1] * cover,
          }}
        />
      </div>
      <Img
        src={staticFile(layer.art.image)}
        style={{
          position: "absolute",
          left: layer.x,
          top: layer.y,
          width: layer.width,
          height: layer.art.size[1] * scale,
          mixBlendMode: "multiply",
        }}
      />
    </>
  );
};

/** A piece cut from a capture, on its own corners or cut by the app's artwork, tilted, lifted. */
export const Piece: React.FC<{ piece: StagedPiece }> = ({ piece }) => {
  const { source, rect, cornerRadius, scale, rotate, mask } = piece;
  const width = rect.width * scale;
  const height = rect.height * scale;
  const capture = (
    <Img
      src={staticFile(source.image)}
      style={{
        position: "absolute",
        display: "block",
        left: -rect.x * scale,
        top: -rect.y * scale,
        width: source.size[0] * scale,
        height: source.size[1] * scale,
      }}
    />
  );
  const box: React.CSSProperties = {
    position: "absolute",
    left: piece.centerX - width / 2,
    top: piece.centerY - height / 2,
    width,
    height,
    transform: rotate === 0 ? undefined : `rotate(${rotate}deg)`,
  };
  if (mask === null) {
    return <div style={{ ...box, borderRadius: cornerRadius * scale, overflow: "hidden", boxShadow: SHADOW }}>{capture}</div>;
  }
  const artwork = staticFile(mask.image);
  const size = `${mask.rect.width * scale}px ${mask.rect.height * scale}px`;
  const position = `${(mask.rect.x - rect.x) * scale}px ${(mask.rect.y - rect.y) * scale}px`;
  return (
    <>
      {/* The shadow on a wrapper: a filter on the masked element itself would be masked away. */}
      <div style={{ ...box, filter: DROP_SHADOW }}>
        <div
          style={{
            position: "absolute",
            inset: 0,
            overflow: "hidden",
            maskImage: `url("${artwork}")`,
            maskSize: size,
            maskPosition: position,
            maskRepeat: "no-repeat",
            WebkitMaskImage: `url("${artwork}")`,
            WebkitMaskSize: size,
            WebkitMaskPosition: position,
            WebkitMaskRepeat: "no-repeat",
          }}
        >
          {capture}
        </div>
      </div>
      {/* A CSS mask isn't something Remotion waits for: loading the artwork through <Img> too
          holds the still until it has loaded. */}
      <Img src={artwork} style={{ position: "absolute", left: 0, top: 0, width: 1, height: 1, opacity: 0 }} />
    </>
  );
};

/**
 * Pixfin's line in a white bubble with an ink outline, tilted a little, its tail leaving the bottom
 * corner toward Pixfin. Its words wrap inside its width; it is centred down on the app's own line.
 */
export const Bubble: React.FC<{ bubble: StagedBubble; fontFamily: string }> = ({ bubble, fontFamily }) => {
  const border = bubble.fontSize * 0.095;
  const tail = bubble.fontSize * 1.1;
  return (
    <div
      style={{
        position: "absolute",
        left: bubble.x,
        top: bubble.centerY,
        width: bubble.width,
        transform: `translateY(-50%) rotate(${bubble.rotate}deg)`,
      }}
    >
      <div
        style={{
          position: "relative",
          boxSizing: "border-box",
          padding: `${bubble.fontSize * 0.62}px ${bubble.fontSize * 0.74}px`,
          background: "#FFFFFF",
          border: `${border}px solid ${COLORS.ink}`,
          borderRadius: bubble.fontSize * 1.1,
          boxShadow: "0 18px 40px rgba(16, 36, 58, 0.15)",
          color: COLORS.ink,
          fontFamily,
          fontWeight: 500,
          fontSize: bubble.fontSize,
          lineHeight: 1.18,
          lineBreak: "strict",
          wordBreak: "normal",
          overflowWrap: "normal",
        }}
      >
        {bubble.text}
        <div
          style={{
            position: "absolute",
            [bubble.tail]: tail * 1.2,
            bottom: -tail * 0.78,
            width: tail,
            height: tail,
            background: "#FFFFFF",
            borderRight: `${border}px solid ${COLORS.ink}`,
            borderBottom: `${border}px solid ${COLORS.ink}`,
            transform: bubble.tail === "right" ? "skewX(30deg) rotate(30deg)" : "skewX(-30deg) rotate(60deg)",
          }}
        />
      </div>
    </div>
  );
};

/**
 * The Works with Apple Health badge exactly as Apple supplies it - never altered, tilted or
 * shadowed - with clear space of a quarter of its height to the caption under it.
 */
export const Badge: React.FC<{ badge: StagedBadge; fontFamily: string }> = ({ badge, fontFamily }) => {
  const width = (badge.height * badge.badge.size[0]) / badge.badge.size[1];
  return (
    <>
      <Img
        src={staticFile(badge.badge.image)}
        style={{ position: "absolute", left: badge.centerX - width / 2, top: badge.top, width, height: badge.height }}
      />
      <div
        style={{
          position: "absolute",
          left: badge.centerX - 600,
          width: 1200,
          top: badge.top + badge.height * 1.25,
          textAlign: "center",
          color: COLORS.ink,
          fontFamily,
          fontWeight: 600,
          fontSize: badge.captionSize,
          lineHeight: 1.2,
          whiteSpace: "nowrap",
        }}
      >
        {badge.caption.map((line, index) => (
          <div key={index}>{line}</div>
        ))}
      </div>
    </>
  );
};

/** The app's own creature art, with the deck's shadow following its outline. */
export const Sprite: React.FC<{ sprite: StagedSprite }> = ({ sprite }) => {
  const height = (sprite.width * sprite.sprite.size[1]) / sprite.sprite.size[0];
  return (
    <Img
      src={staticFile(sprite.sprite.image)}
      style={{
        position: "absolute",
        left: sprite.centerX - sprite.width / 2,
        top: sprite.centerY - height / 2,
        width: sprite.width,
        height,
        transform: sprite.rotate === 0 ? undefined : `rotate(${sprite.rotate}deg)`,
        filter: DROP_SHADOW,
      }}
    />
  );
};

export const Layer: React.FC<{ layer: StagedLayer; fontFamily: string }> = ({ layer, fontFamily }) => {
  switch (layer.kind) {
    case "phone":
      return <WhitePhone {...(layer satisfies StagedPhone)} />;
    case "walker":
      return <Walker layer={layer} />;
    case "piece":
      return <Piece piece={layer} />;
    case "pixfin":
      return <Pixfin {...layer} />;
    case "bubble":
      return <Bubble bubble={layer} fontFamily={fontFamily} />;
    case "badge":
      return <Badge badge={layer} fontFamily={fontFamily} />;
    case "sprite":
      return <Sprite sprite={layer} />;
  }
};
