// Pixfin in its default yellow suit, drawn from the app's own sprites as `DiverView` draws them:
// the arms behind the body, each plugged into its shoulder socket and turned about its plug, the
// left one the sprite mirrored; the lamps' warm light over their lenses; the face's cyan eyes and
// smile in the viewport. Still: no bob, no swing.

import type React from "react";
import { useEffect, useRef, useState } from "react";
import { staticFile, useDelayRender } from "remotion";
import { DIVER, SUIT } from "../look";
import type { PixfinFace, StagedImage } from "../types";

const channels = (hex: number) => [((hex >> 16) & 255) / 255, ((hex >> 8) & 255) / 255, (hex & 255) / 255] as const;
const luminance = (r: number, g: number, b: number) => 0.299 * r + 0.587 * g + 0.114 * b;

/**
 * The suit's paint, as the app's shell shader applies it: a pixel brighter than the middle of the
 * gap between the gunmetal and the shell is painted through the ramp by its brightness; a darker
 * one is left as drawn. Canvas pixels are straight (not premultiplied) colour, so the alpha is
 * kept as it is and a soft edge is painted as the shell it belongs to.
 */
function paintSuit(data: Uint8ClampedArray) {
  const ceiling = luminance(...channels(SUIT.gunmetalCeiling));
  const floor = luminance(...channels(SUIT.shellFloor));
  const cutoff = (ceiling + floor) / 2;
  const [dark, base, light] = [channels(SUIT.dark), channels(SUIT.base), channels(SUIT.light)];
  for (let index = 0; index < data.length; index += 4) {
    if (data[index + 3] === 0) continue;
    const brightness = luminance(data[index]! / 255, data[index + 1]! / 255, data[index + 2]! / 255);
    if (brightness <= cutoff) continue;
    const along = Math.min(1, Math.max(0, (brightness - floor) / (1 - floor)));
    const [from, to, t] = along < SUIT.baseStop ? [dark, base, along / SUIT.baseStop] : [base, light, (along - SUIT.baseStop) / (1 - SUIT.baseStop)];
    for (let channel = 0; channel < 3; channel++) {
      data[index + channel] = Math.round((from[channel]! + (to[channel]! - from[channel]!) * t) * 255);
    }
  }
}

/** A sprite painted in the suit's colour, on a canvas at its own pixels, drawn at `style`'s size. */
const PaintedSprite: React.FC<{ sprite: StagedImage; style: React.CSSProperties }> = ({ sprite, style }) => {
  const canvas = useRef<HTMLCanvasElement>(null);
  const { delayRender, continueRender, cancelRender } = useDelayRender();
  const [handle] = useState(() => delayRender(`Painting ${sprite.image}`));
  useEffect(() => {
    const image = new Image();
    image.onload = () => {
      const context = canvas.current?.getContext("2d", { willReadFrequently: true });
      if (!context) return cancelRender(new Error("No 2D canvas to paint the diver on"));
      context.drawImage(image, 0, 0);
      const pixels = context.getImageData(0, 0, sprite.size[0], sprite.size[1]);
      paintSuit(pixels.data);
      context.putImageData(pixels, 0, 0);
      continueRender(handle);
    };
    image.onerror = () => cancelRender(new Error(`Couldn't load ${sprite.image}`));
    image.src = staticFile(sprite.image);
  }, [sprite, handle, continueRender, cancelRender]);
  return <canvas ref={canvas} width={sprite.size[0]} height={sprite.size[1]} style={{ position: "absolute", ...style }} />;
};

/** A lamp's light over its lens: the lens washed warm, brightest in the middle, and a soft glow round it. */
const Lamp: React.FC<{ x: number; y: number; lens: number }> = ({ x, y, lens }) => {
  const reach = lens * DIVER.lampReach;
  return (
    <>
      <div
        style={{
          position: "absolute",
          left: x - reach,
          top: y - reach,
          width: reach * 2,
          height: reach * 2,
          borderRadius: "50%",
          background: `radial-gradient(circle closest-side, ${SUIT.lamp}80 ${(0.8 / DIVER.lampReach) * 100}%, ${SUIT.lamp}00 100%)`,
        }}
      />
      <div
        style={{
          position: "absolute",
          left: x - lens,
          top: y - lens,
          width: lens * 2,
          height: lens * 2,
          borderRadius: "50%",
          background: `radial-gradient(circle closest-side, #FFFFFF, ${SUIT.lamp})`,
        }}
      />
    </>
  );
};

/** The face in the viewport, as `DiverFace` draws it, in a square the viewport's diameter across. */
const Face: React.FC<{ face: PixfinFace; x: number; y: number; radius: number }> = ({ face, x, y, radius }) => {
  const at = (dx: number, dy: number) => `${50 + dx * 50} ${50 + dy * 50}`;
  const line = { stroke: SUIT.eyes, strokeWidth: 4, strokeLinecap: "round" as const, strokeLinejoin: "round" as const, fill: "none" };
  return (
    <svg
      viewBox="0 0 100 100"
      style={{
        position: "absolute",
        left: x - radius,
        top: y - radius,
        width: radius * 2,
        height: radius * 2,
        overflow: "visible",
        filter: `drop-shadow(0 0 ${radius * 0.06}px ${SUIT.eyes}B3)`,
      }}
    >
      {face === "happy" ? (
        <>
          {[-0.34, 0.34].map((eye) => (
            <ellipse key={eye} cx={50 + eye * 50} cy={50 - 0.1 * 50} rx={0.1 * 50} ry={0.17 * 50} fill={SUIT.eyes} />
          ))}
          <path d={`M ${at(-0.17, 0.32)} Q ${at(0, 0.48)} ${at(0.17, 0.32)}`} style={line} />
        </>
      ) : (
        <>
          {[-0.34, 0.34].map((eye) => (
            <path key={eye} d={`M ${at(eye - 0.14, -0.02)} Q ${at(eye, -0.3)} ${at(eye + 0.14, -0.02)}`} style={line} />
          ))}
          <path d={`M ${at(-0.24, 0.22)} L ${at(0.24, 0.22)} Q ${at(0, 0.66)} ${at(-0.24, 0.22)} Z`} fill={SUIT.eyes} />
        </>
      )}
    </svg>
  );
};

/**
 * One arm, plugged into its socket and turned `angle` degrees about its plug. The sprite is a right
 * arm; the left is its mirror, so its plug sits mirrored across the sprite.
 */
const Arm: React.FC<{ arm: StagedImage; side: "left" | "right"; angle: number; socketX: number; socketY: number; bodyWidth: number }> = ({
  arm,
  side,
  angle,
  socketX,
  socketY,
  bodyWidth,
}) => {
  const width = DIVER.armSize.width * bodyWidth;
  const height = DIVER.armSize.height * bodyWidth;
  const plugX = side === "left" ? 1 - DIVER.armPlug.x : DIVER.armPlug.x;
  return (
    <div
      style={{
        position: "absolute",
        left: socketX - plugX * width,
        top: socketY - DIVER.armPlug.y * height,
        width,
        height,
        transformOrigin: `${plugX * 100}% ${DIVER.armPlug.y * 100}%`,
        transform: `rotate(${angle}deg)`,
      }}
    >
      <PaintedSprite sprite={arm} style={{ inset: 0, width: "100%", height: "100%", transform: side === "left" ? "scaleX(-1)" : undefined }} />
    </div>
  );
};

export const Pixfin: React.FC<{
  body: StagedImage;
  arm: StagedImage;
  centerX: number;
  top: number;
  width: number;
  leftAngle: number;
  rightAngle: number;
  face: PixfinFace;
  /** Draws a face the app doesn't have in the viewport instead (the drama shorts' expressions): its centre and radius. */
  drawFace?: (x: number, y: number, radius: number) => React.ReactNode;
}> = ({ body, arm, centerX, top, width, leftAngle, rightAngle, face, drawFace }) => {
  const left = centerX - width / 2;
  const height = width * DIVER.bodyAspect;
  const onBody = (point: { x: number; y: number }) => ({ x: left + point.x * width, y: top + point.y * height });
  const leftSocket = onBody(DIVER.leftSocket);
  const rightSocket = onBody(DIVER.rightSocket);
  const viewport = onBody(DIVER.viewport);
  return (
    <>
      <Arm arm={arm} side="left" angle={leftAngle} socketX={leftSocket.x} socketY={leftSocket.y} bodyWidth={width} />
      <Arm arm={arm} side="right" angle={rightAngle} socketX={rightSocket.x} socketY={rightSocket.y} bodyWidth={width} />
      <PaintedSprite sprite={body} style={{ left, top, width, height }} />
      {[DIVER.leftLens, DIVER.rightLens].map((lens, index) => {
        const centre = onBody(lens);
        return <Lamp key={index} x={centre.x} y={centre.y} lens={lens.radius * width} />;
      })}
      {drawFace ? (
        drawFace(viewport.x, viewport.y, DIVER.viewport.radius * width)
      ) : (
        <Face face={face} x={viewport.x} y={viewport.y} radius={DIVER.viewport.radius * width} />
      )}
    </>
  );
};

