// Biscuit, a round little corgi-ish dog, flat and outlined like the people. Three poses: `flat` (a
// pancake on the floor, chin on its paws, facing the viewer; (0, 0) is the floor under its chin),
// `carried` (held sideways against someone's chest, legs dangling; (0, 0) is its middle) and
// `asleep` (the same, curled in, eyes shut, breathing).

import type React from "react";
import { INK } from "./Person";

const LINE = 6;
const COAT = "#E89B47";
const COAT_DARK = "#C97A2C";
const CREAM = "#FFF3E0";
const EAR_PINK = "#F6B3A6";

export type DogPose = {
  readonly x: number;
  readonly y: number;
  readonly scale?: number;
  readonly pose: "flat" | "carried" | "asleep";
  /** 0 shut to 1 open; for `flat`, the right eye only can open alone with `oneEye`. */
  readonly eyes?: number;
  readonly oneEye?: boolean;
  /** Where the open pupils point, -1 to 1 each way. */
  readonly look?: readonly [number, number];
  /** Seconds, for breathing and the tail. */
  readonly t: number;
  /** Faces left instead of right (carried and asleep). */
  readonly flip?: boolean;
};

const Eye: React.FC<{ cx: number; cy: number; open: number; look: readonly [number, number] }> = ({ cx, cy, open, look }) => {
  if (open < 0.15) return <path d={`M ${cx - 20} ${cy} Q ${cx} ${cy + 12} ${cx + 20} ${cy}`} stroke={INK} strokeWidth={7} fill="none" strokeLinecap="round" />;
  return (
    <g>
      <ellipse cx={cx} cy={cy} rx={20} ry={22 * open} fill={INK} />
      <circle cx={cx + 5 + look[0] * 4} cy={cy - 7 * open + look[1] * 4} r={6 * open} fill="#FFFFFF" />
      {/* A heavy, unimpressed lid. */}
      <path d={`M ${cx - 26} ${cy - 22 * open + 6} L ${cx + 26} ${cy - 22 * open + 6} L ${cx + 26} ${cy - 30} L ${cx - 26} ${cy - 30} Z`} fill={COAT} opacity={open < 0.9 ? 1 : 0} />
    </g>
  );
};

/** The head, facing the viewer, centred on (0, 0): ears, coat, cream blaze and muzzle, eyes, nose. */
const Head: React.FC<{ eyesL: number; eyesR: number; look: readonly [number, number]; droop?: number }> = ({ eyesL, eyesR, look, droop = 0 }) => (
  <g>
    {[-1, 1].map((side) => (
      <g key={side} transform={`rotate(${side * (18 + droop * 50)} ${side * 70} -70)`}>
        <path d={`M ${side * 40} -80 L ${side * 120} -250 L ${side * 150} -50 Z`} fill={COAT} stroke={INK} strokeWidth={LINE} strokeLinejoin="round" />
        <path d={`M ${side * 66} -96 L ${side * 116} -200 L ${side * 128} -78 Z`} fill={EAR_PINK} />
      </g>
    ))}
    <ellipse cx={0} cy={0} rx={150} ry={124} fill={COAT} stroke={INK} strokeWidth={LINE} />
    <path d="M -20 -120 Q 0 -60 -24 0 L 24 0 Q 0 -60 20 -120 Z" fill={CREAM} />
    <ellipse cx={0} cy={52} rx={92} ry={62} fill={CREAM} stroke={INK} strokeWidth={4} />
    <ellipse cx={0} cy={20} rx={26} ry={18} fill={INK} />
    <path d="M 0 38 L 0 62 M -26 70 Q 0 82 26 70" stroke={INK} strokeWidth={5} fill="none" strokeLinecap="round" />
    <Eye cx={-58} cy={-26} open={eyesL} look={look} />
    <Eye cx={58} cy={-26} open={eyesR} look={look} />
    {/* Brows tilted up in the middle: everything about it is tired. */}
    <path d="M -84 -70 L -36 -60" stroke={COAT_DARK} strokeWidth={9} strokeLinecap="round" />
    <path d="M 84 -70 L 36 -60" stroke={COAT_DARK} strokeWidth={9} strokeLinecap="round" />
  </g>
);

export const Dog: React.FC<DogPose> = ({ x, y, scale = 1, pose, eyes = 0, oneEye = false, look = [0, 0.4], t, flip = false }) => {
  const breath = Math.sin(t * (pose === "asleep" ? 2.2 : 3)) * 0.025;
  if (pose === "flat") {
    const eyesL = oneEye ? 0 : eyes;
    return (
      <g transform={`translate(${x} ${y}) scale(${scale})`}>
        <ellipse cx={0} cy={6} rx={360} ry={34} fill="#000000" opacity={0.16} />
        {/* The body behind, spread flat, back legs splayed out to the sides. */}
        <g transform={`scale(${1 + breath} ${1 - breath})`} style={{ transformOrigin: "0 0" }}>
          <ellipse cx={-300} cy={-24} rx={80} ry={34} fill={COAT} stroke={INK} strokeWidth={LINE} />
          <ellipse cx={300} cy={-24} rx={80} ry={34} fill={COAT} stroke={INK} strokeWidth={LINE} />
          <ellipse cx={-352} cy={-20} rx={34} ry={24} fill={CREAM} stroke={INK} strokeWidth={5} />
          <ellipse cx={352} cy={-20} rx={34} ry={24} fill={CREAM} stroke={INK} strokeWidth={5} />
          <ellipse cx={0} cy={-90} rx={290} ry={96} fill={COAT} stroke={INK} strokeWidth={LINE} />
        </g>
        <g transform="translate(0 -120)">
          <Head eyesL={eyesL} eyesR={eyes} look={look} droop={0.4} />
        </g>
        {/* Front paws, the chin resting on them. */}
        <ellipse cx={-110} cy={-22} rx={66} ry={30} fill={CREAM} stroke={INK} strokeWidth={LINE} />
        <ellipse cx={110} cy={-22} rx={66} ry={30} fill={CREAM} stroke={INK} strokeWidth={LINE} />
      </g>
    );
  }
  // Carried or asleep: a sausage of a body held sideways, head at one end, legs hanging.
  const asleep = pose === "asleep";
  const sway = Math.sin(t * 5) * (asleep ? 1 : 4);
  return (
    <g transform={`translate(${x} ${y}) scale(${(flip ? -1 : 1) * scale} ${scale}) rotate(${sway})`}>
      {[-150, -90, 70, 130].map((legX, index) => {
        const dangle = asleep ? 0 : Math.sin(t * 5 + index) * 8;
        return (
          <g key={legX} transform={`rotate(${dangle} ${legX} 40)`}>
            <rect x={legX - 26} y={30} width={52} height={asleep ? 60 : 110} rx={24} fill={COAT} stroke={INK} strokeWidth={LINE} />
            <ellipse cx={legX} cy={asleep ? 88 : 138} rx={32} ry={20} fill={CREAM} stroke={INK} strokeWidth={5} />
          </g>
        );
      })}
      <path d="M -230 -40 Q -290 -90 -270 -120 Q -240 -90 -214 -60 Z" fill={COAT} stroke={INK} strokeWidth={LINE} strokeLinejoin="round" />
      <g transform={`scale(${1 + breath} ${1 + breath})`}>
        <ellipse cx={-10} cy={0} rx={240} ry={100} fill={COAT} stroke={INK} strokeWidth={LINE} />
        <ellipse cx={0} cy={50} rx={170} ry={44} fill={CREAM} />
      </g>
      <g transform={`translate(230 -60) rotate(${asleep ? 14 : 8}) scale(0.82)`}>
        <Head eyesL={asleep ? 0 : eyes} eyesR={asleep ? 0 : eyes} look={look} droop={asleep ? 0.8 : 0.5} />
      </g>
      {asleep && (
        <g transform={flip ? "scale(-1 1)" : undefined} opacity={0.5 + 0.5 * Math.sin(t * 2.2)}>
          <text x={flip ? -390 : 330} y={-250 - ((t * 30) % 40)} fontFamily="SF Pro Rounded, -apple-system, sans-serif" fontSize={80} fontWeight={800} fill="#FFFFFF" stroke={INK} strokeWidth={6} paintOrder="stroke">
            z
          </text>
          <text x={flip ? -330 : 390} y={-330 - ((t * 30) % 40)} fontFamily="SF Pro Rounded, -apple-system, sans-serif" fontSize={110} fontWeight={800} fill="#FFFFFF" stroke={INK} strokeWidth={7} paintOrder="stroke">
            Z
          </text>
        </g>
      )}
    </g>
  );
};
