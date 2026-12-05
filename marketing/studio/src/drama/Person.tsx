// A flat cartoon person with clean outlines, drawn in SVG about her feet: (0, 0) is between them,
// up is negative y, and standing she is about 1,060 units tall. Arms and legs are two-bone limbs
// posed by angle; the face takes an expression and a mouth opening the voice drives.

import type React from "react";

export const INK = "#2A2340";
const LINE = 6;

export type Look = {
  readonly skin: string;
  readonly hair: string;
  readonly hairStyle: "bob" | "bun" | "short" | "long";
  readonly brow: string;
  /** A hoodie's front pocket; otherwise a zip down the front. */
  readonly pocket: boolean;
  /** A cardigan: buttons down the front over a shirt of this colour, instead of the zip. */
  readonly shirt?: string;
  readonly moustache?: string;
  readonly glasses?: boolean;
  /** Shoulders a little broader. */
  readonly broad?: boolean;
  readonly top: string;
  readonly trim: string;
  readonly pants: string;
  readonly shoes: string;
};

export const JAKE: Look = { skin: "#F4C7A3", hair: "#5A3A24", hairStyle: "short", brow: "#3E2716", top: "#4A74B8", trim: "#355C99", pants: "#3A3A4A", shoes: "#F4F1EA", pocket: true, broad: true };
export const DAVE: Look = { skin: "#F2C4A0", hair: "#8C7B6E", hairStyle: "short", brow: "#5E4E42", top: "#C0703F", trim: "#9A5329", pants: "#5A5F6E", shoes: "#6B4A35", pocket: false, shirt: "#EAF2F8", moustache: "#6E5A4C", glasses: true, broad: true };
export const ZOE: Look = { skin: "#F7D0B2", hair: "#4A3128", hairStyle: "long", brow: "#3B261E", top: "#8A6BC4", trim: "#6E51A6", pants: "#2E2B3F", shoes: "#F4F1EA", pocket: true };
/** Zoe's boyfriend: green hoodie, fluffy pink slippers he never takes off. */
export const THEO: Look = { skin: "#E3AE86", hair: "#2B2230", hairStyle: "short", brow: "#231B26", top: "#3F9E6B", trim: "#2F7A52", pants: "#4A4A5E", shoes: "#F4A6B8", pocket: true, broad: true };
export const MIA: Look = { skin: "#F8D2B6", hair: "#E9B84E", hairStyle: "bun", brow: "#A8782C", top: "#2FA79B", trim: "#228077", pants: "#2E2B3F", shoes: "#FF8A65", pocket: false };

/** A limb's two angles in degrees: the upper bone out from hanging straight down, then the lower bone's bend on from it. Positive is outward. */
export type Limb = readonly [number, number];
export type Eyes = "open" | "narrow" | "wide" | "happy" | "closed";
export type Brows = "neutral" | "angry" | "worried" | "up";

export type Pose = {
  readonly x: number;
  readonly y: number;
  readonly scale?: number;
  /** Seated: hips at seat height, shins down to the feet. */
  readonly sit?: boolean;
  /** A walk's phase in strides; absent standing still. */
  readonly walk?: number;
  /** Lifted off the ground by this much (a jump). */
  readonly hop?: number;
  readonly armL?: Limb;
  readonly armR?: Limb;
  readonly lean?: number;
  readonly headTilt?: number;
  readonly eyes?: Eyes;
  readonly brows?: Brows;
  /** 0 shut to 1 wide open. */
  readonly mouth?: number;
  /** -1 a frown to 1 a smile, for the closed mouth. */
  readonly smile?: number;
  /** Where the pupils point, -1 to 1 each way. */
  readonly look?: readonly [number, number];
  readonly blush?: boolean;
  /** A phone in the right hand; `out` turns its lit screen to the viewer. */
  readonly phone?: "in" | "out";
  /** A dog lead hanging from the right hand, swung this many degrees. */
  readonly lead?: number;
  /** Something carried against the chest, drawn in the person's own units over the torso and under the arms. */
  readonly holding?: React.ReactNode;
  /** 0 to 1: tears running down the cheeks. */
  readonly tears?: number;
  /** 0 to 1: beads of sweat on the brow. */
  readonly sweat?: number;
  readonly opacity?: number;
};

const toward = (angle: number) => {
  const radians = (angle * Math.PI) / 180;
  return [-Math.sin(radians), Math.cos(radians)] as const;
};

/** Shoulder (or hip) to elbow to hand: the joint points of a limb on `side` (-1 left, 1 right). */
function joints(origin: readonly [number, number], limb: Limb, side: number, upper: number, lower: number) {
  const first = -side * limb[0];
  const [ux, uy] = toward(first);
  const elbow = [origin[0] + ux * upper, origin[1] + uy * upper] as const;
  const [lx, ly] = toward(first - side * limb[1]);
  const end = [elbow[0] + lx * lower, elbow[1] + ly * lower] as const;
  return { elbow, end };
}

const Bone: React.FC<{ points: readonly (readonly [number, number])[]; color: string; width: number }> = ({ points, color, width }) => {
  const d = points.map(([x, y], index) => `${index === 0 ? "M" : "L"} ${x} ${y}`).join(" ");
  return (
    <>
      <path d={d} stroke={INK} strokeWidth={width + LINE * 2} fill="none" strokeLinecap="round" strokeLinejoin="round" />
      <path d={d} stroke={color} strokeWidth={width} fill="none" strokeLinecap="round" strokeLinejoin="round" />
    </>
  );
};

const Eye: React.FC<{ cx: number; cy: number; eyes: Eyes; look: readonly [number, number]; skin: string; side: number }> = ({ cx, cy, eyes, look, skin, side }) => {
  if (eyes === "happy") {
    return <path d={`M ${cx - 24} ${cy + 6} Q ${cx} ${cy - 24} ${cx + 24} ${cy + 6}`} stroke={INK} strokeWidth={8} fill="none" strokeLinecap="round" />;
  }
  if (eyes === "closed") {
    return <path d={`M ${cx - 24} ${cy} Q ${cx} ${cy + 12} ${cx + 24} ${cy}`} stroke={INK} strokeWidth={7} fill="none" strokeLinecap="round" />;
  }
  const wide = eyes === "wide";
  const rx = wide ? 31 : 26;
  const ry = wide ? 37 : 31;
  const pupil = wide ? 11 : 14;
  const px = cx + look[0] * (rx - pupil - 4);
  const py = cy + look[1] * (ry - pupil - 6) + (eyes === "narrow" ? 6 : 0);
  return (
    <g>
      <ellipse cx={cx} cy={cy} rx={rx} ry={ry} fill="#FFFFFF" stroke={INK} strokeWidth={LINE} />
      <circle cx={px} cy={py} r={pupil} fill={INK} />
      <circle cx={px + 4} cy={py - 5} r={4.5} fill="#FFFFFF" />
      {eyes === "narrow" && (
        <path
          d={`M ${cx - rx - 4} ${cy + 2} L ${cx + rx + 4} ${cy + 2} L ${cx + rx + 4} ${cy - ry - 6} L ${cx - rx - 4} ${cy - ry - 6} Z`}
          fill={skin}
          stroke={INK}
          strokeWidth={LINE}
          strokeLinejoin="round"
        />
      )}
    </g>
  );
};

function browPath(side: number, brows: Brows) {
  const outer = side * 70;
  const inner = side * 20;
  const [yOuter, yInner] =
    brows === "angry" ? [-918, -896] : brows === "worried" ? [-900, -922] : brows === "up" ? [-936, -940] : [-910, -912];
  const arch = brows === "up" ? -14 : brows === "neutral" ? -6 : 0;
  return `M ${outer} ${yOuter} Q ${(outer + inner) / 2} ${(yOuter + yInner) / 2 + arch} ${inner} ${yInner}`;
}

export const Person: React.FC<{ look: Look; pose: Pose }> = ({ look, pose }) => {
  const {
    x,
    y,
    scale = 1,
    sit = false,
    walk,
    hop = 0,
    armL = [8, 6],
    armR = [8, 6],
    lean = 0,
    headTilt = 0,
    eyes = "open",
    brows = "neutral",
    mouth = 0,
    smile = 0.3,
    look: gaze = [0, 0],
    blush = false,
    phone,
    lead,
    holding,
    tears = 0,
    sweat = 0,
    opacity = 1,
  } = pose;

  const stride = walk === undefined ? 0 : Math.sin(walk * Math.PI * 2);
  const bob = walk === undefined ? 0 : -Math.abs(Math.cos(walk * Math.PI * 2)) * 14;
  const drop = sit ? 130 : 0;
  const body = drop + bob;

  // Legs, from the hips at y -380 (standing).
  const legs = [-1, 1].map((side) => {
    const hip = [side * 42, -380 + drop] as const;
    if (sit) {
      const knee = [side * 50, -205] as const;
      return { hip, knee, ankle: [side * 50, -26] as const, side };
    }
    const swing = side * stride * 20;
    const { elbow: knee, end: ankle } = joints(hip, [swing * side, walk === undefined ? 0 : Math.max(0, side * stride) * 18], side, 180, 175);
    return { hip, knee, ankle, side };
  });

  // Arms, from the shoulders. A walk swings them against the legs.
  const shoulderY = -652 + body;
  const swingArm = walk === undefined ? 0 : stride * 14;
  const left = joints([-96, shoulderY], [armL[0] - swingArm, armL[1]], -1, 150, 140);
  const right = joints([96, shoulderY], [armR[0] + swingArm, armR[1]], 1, 150, 140);

  const head = { x: 0, y: -850 + body };
  const faceTransform = `rotate(${headTilt} ${head.x} ${head.y + 100})`;
  const openMouth = mouth > 0.08;

  return (
    <g transform={`translate(${x} ${y - hop}) scale(${scale})`} opacity={opacity}>
      <ellipse cx={0} cy={hop / scale + 6} rx={150} ry={26} fill="#000000" opacity={0.18 / (1 + hop / 200)} />
      <g transform={`rotate(${lean} 0 ${-380 + drop})`}>
        {/* Legs and shoes */}
        {legs.map(({ hip, knee, ankle, side }) => (
          <g key={side}>
            <Bone points={[hip, knee, ankle]} color={look.pants} width={60} />
            <ellipse cx={ankle[0] + side * 14} cy={ankle[1] + 8} rx={46} ry={25} fill={look.shoes} stroke={INK} strokeWidth={LINE} />
          </g>
        ))}

        {/* Back hair */}
        <g transform={faceTransform}>
          {look.hairStyle === "bob" && (
            <rect x={-146} y={head.y - 150} width={292} height={290} rx={120} fill={look.hair} stroke={INK} strokeWidth={LINE} />
          )}
          {look.hairStyle === "long" && (
            <path
              d={`M ${head.x - 140} ${head.y - 40} C ${head.x - 160} ${head.y - 190} ${head.x + 160} ${head.y - 190} ${head.x + 140} ${head.y - 40} L ${head.x + 150} ${head.y + 230} Q ${head.x} ${head.y + 270} ${head.x - 150} ${head.y + 230} Z`}
              fill={look.hair}
              stroke={INK}
              strokeWidth={LINE}
              strokeLinejoin="round"
            />
          )}
          {look.hairStyle === "bun" && <circle cx={head.x + 6} cy={head.y - 150} r={58} fill={look.hair} stroke={INK} strokeWidth={LINE} />}
        </g>

        {/* Torso */}
        <g transform={`translate(0 ${body})`}>
          <path
            transform={look.broad ? "scale(1.1 1)" : undefined}
            d="M -100 -660 Q -100 -706 -56 -708 L 56 -708 Q 100 -706 100 -660 L 104 -392 Q 104 -362 76 -362 L -76 -362 Q -104 -362 -104 -392 Z"
            fill={look.top}
            stroke={INK}
            strokeWidth={LINE}
            strokeLinejoin="round"
          />
          <path d="M -100 -420 L 104 -420" stroke={look.trim} strokeWidth={18} />
          <path d="M -40 -706 Q 0 -660 40 -706" fill={look.trim} stroke={INK} strokeWidth={LINE} strokeLinejoin="round" />
          {look.shirt ? (
            <>
              <path d="M -46 -704 L 0 -640 L 46 -704 L 34 -420 L -34 -420 Z" fill={look.shirt} stroke={INK} strokeWidth={4} strokeLinejoin="round" />
              <path d="M -46 -704 L -6 -650 L -30 -620 Z M 46 -704 L 6 -650 L 30 -620 Z" fill="#FFFFFF" stroke={INK} strokeWidth={4} strokeLinejoin="round" />
              {[-600, -530, -460].map((y) => (
                <circle key={y} cx={44} cy={y} r={9} fill={look.trim} stroke={INK} strokeWidth={3} />
              ))}
            </>
          ) : look.pocket ? (
            <path d="M -60 -560 Q 0 -540 60 -560 L 60 -470 Q 0 -450 -60 -470 Z" fill={look.trim} stroke={INK} strokeWidth={4} opacity={0.9} />
          ) : (
            <path d="M 0 -700 L 0 -420" stroke={look.trim} strokeWidth={6} />
          )}
          <rect x={-24} y={-742} width={48} height={44} fill={look.skin} stroke={INK} strokeWidth={LINE} />
        </g>

        {holding && <g transform={`translate(0 ${body})`}>{holding}</g>}

        {/* Arms */}
        {[
          { side: -1, at: [-96, shoulderY] as const, ...left },
          { side: 1, at: [96, shoulderY] as const, ...right },
        ].map(({ side, at, elbow, end }) => (
          <g key={side}>
            <Bone points={[at, elbow, end]} color={look.top} width={46} />
            <circle cx={end[0]} cy={end[1]} r={27} fill={look.skin} stroke={INK} strokeWidth={LINE} />
          </g>
        ))}
        {lead !== undefined && (
          <g transform={`translate(${right.end[0]} ${right.end[1]}) rotate(${lead})`}>
            <path d="M 0 0 C 30 120 -30 240 10 360" stroke="#D2443C" strokeWidth={14} fill="none" strokeLinecap="round" />
            <path d="M 0 0 C 30 120 -30 240 10 360" stroke={INK} strokeWidth={3} fill="none" strokeLinecap="round" opacity={0.5} />
            <rect x={-4} y={356} width={28} height={40} rx={8} fill="#C9CED8" stroke={INK} strokeWidth={4} />
            <circle cx={0} cy={0} r={27} fill={look.skin} stroke={INK} strokeWidth={LINE} />
          </g>
        )}
        {phone && (
          <g transform={`translate(${right.end[0] - 4} ${right.end[1] - 52})`}>
            <rect x={-40} y={-62} width={80} height={140} rx={16} fill={phone === "out" ? "#16202E" : "#2C3446"} stroke={INK} strokeWidth={LINE} />
            {phone === "out" ? (
              <>
                <rect x={-32} y={-52} width={64} height={120} rx={10} fill="#4FB4DA" />
                <path d="M -20 8 Q 0 -6 18 6 L 26 0 L 24 14 Z" fill="#F7A23B" />
              </>
            ) : (
              <rect x={-32} y={-52} width={64} height={120} rx={10} fill="#1E2738" />
            )}
            <circle cx={8} cy={30} r={25} fill={look.skin} stroke={INK} strokeWidth={LINE} />
          </g>
        )}

        {/* Head and face */}
        <g transform={faceTransform}>
          <circle cx={head.x - 120} cy={head.y + 12} r={24} fill={look.skin} stroke={INK} strokeWidth={LINE} />
          <circle cx={head.x + 120} cy={head.y + 12} r={24} fill={look.skin} stroke={INK} strokeWidth={LINE} />
          <ellipse cx={head.x} cy={head.y} rx={122} ry={130} fill={look.skin} stroke={INK} strokeWidth={LINE} />
          {phone === "in" && <ellipse cx={head.x} cy={head.y + 60} rx={110} ry={70} fill="#BFEFFF" opacity={0.06} />}
          <g transform={`translate(0 ${body})`}>
            {blush && (
              <>
                <circle cx={-74} cy={-800} r={20} fill="#FF7F8E" opacity={0.45} />
                <circle cx={74} cy={-800} r={20} fill="#FF7F8E" opacity={0.45} />
              </>
            )}
            <Eye cx={-46} cy={-852} eyes={eyes} look={gaze} skin={look.skin} side={-1} />
            <Eye cx={46} cy={-852} eyes={eyes} look={gaze} skin={look.skin} side={1} />
            <path d={browPath(-1, brows)} stroke={look.brow} strokeWidth={10} fill="none" strokeLinecap="round" />
            <path d={browPath(1, brows)} stroke={look.brow} strokeWidth={10} fill="none" strokeLinecap="round" />
            <path d="M -6 -822 Q 4 -808 -8 -800" stroke={INK} strokeWidth={5} fill="none" strokeLinecap="round" opacity={0.6} />
            {look.glasses && (
              <g fill="none" stroke={INK} strokeWidth={7}>
                <rect x={-92} y={-892} width={88} height={78} rx={24} />
                <rect x={4} y={-892} width={88} height={78} rx={24} />
                <path d="M -4 -862 Q 0 -870 4 -862 M -92 -860 L -118 -868 M 92 -860 L 118 -868" />
              </g>
            )}
            {tears > 0 && (
              <g opacity={Math.min(1, tears * 1.5)}>
                {[-1, 1].map((side) => (
                  <path
                    key={side}
                    d={`M ${side * 60} -820 Q ${side * 72} ${-820 + 90 * tears} ${side * 64} ${-820 + 150 * tears} Q ${side * 50} ${-820 + 160 * tears} ${side * 52} ${-820 + 130 * tears} Q ${side * 52} -800 ${side * 48} -820 Z`}
                    fill="#7FD3F7"
                    stroke={INK}
                    strokeWidth={4}
                    strokeLinejoin="round"
                  />
                ))}
              </g>
            )}
            {openMouth ? (
              <g>
                <ellipse cx={0} cy={-770 + mouth * 6} rx={20 + mouth * 8} ry={6 + mouth * 24} fill="#5A1A2A" stroke={INK} strokeWidth={LINE} />
                <ellipse cx={0} cy={-760 + mouth * 22} rx={11 + mouth * 4} ry={3 + mouth * 6} fill="#FF7F8E" />
              </g>
            ) : (
              <path d={`M -24 -774 Q 0 ${-774 + smile * 22} 24 -774`} stroke={INK} strokeWidth={7} fill="none" strokeLinecap="round" />
            )}
            {look.moustache && (
              <path
                d={`M 0 ${-800 + mouth * 4} C -20 ${-812 + mouth * 4} -70 ${-808 + mouth * 4} -78 ${-776 + mouth * 4} C -50 ${-786 + mouth * 4} -20 ${-784 + mouth * 4} 0 ${-790 + mouth * 4} C 20 ${-784 + mouth * 4} 50 ${-786 + mouth * 4} 78 ${-776 + mouth * 4} C 70 ${-808 + mouth * 4} 20 ${-812 + mouth * 4} 0 ${-800 + mouth * 4} Z`}
                fill={look.moustache}
                stroke={INK}
                strokeWidth={5}
                strokeLinejoin="round"
              />
            )}
          </g>
          {/* Front hair */}
          {look.hairStyle === "short" ? (
            <path
              d={`M ${head.x - 126} ${head.y - 2} C ${head.x - 140} ${head.y - 190} ${head.x + 140} ${head.y - 196} ${head.x + 126} ${head.y - 2} C ${head.x + 118} ${head.y - 58} ${head.x + 80} ${head.y - 82} ${head.x + 40} ${head.y - 76} C ${head.x + 10} ${head.y - 104} ${head.x - 50} ${head.y - 100} ${head.x - 80} ${head.y - 68} C ${head.x - 104} ${head.y - 50} ${head.x - 118} ${head.y - 30} ${head.x - 126} ${head.y - 2} Z`}
              fill={look.hair}
              stroke={INK}
              strokeWidth={LINE}
              strokeLinejoin="round"
            />
          ) : look.hairStyle === "long" ? (
            <path
              d={`M ${head.x - 132} ${head.y + 60} C ${head.x - 150} ${head.y - 170} ${head.x + 150} ${head.y - 180} ${head.x + 134} ${head.y + 60} C ${head.x + 112} ${head.y - 40} ${head.x + 60} ${head.y - 86} ${head.x + 10} ${head.y - 96} C ${head.x - 50} ${head.y - 76} ${head.x - 112} ${head.y - 30} ${head.x - 132} ${head.y + 60} Z`}
              fill={look.hair}
              stroke={INK}
              strokeWidth={LINE}
              strokeLinejoin="round"
            />
          ) : look.hairStyle === "bob" ? (
            <path
              d={`M ${head.x - 128} ${head.y + 20} C ${head.x - 140} ${head.y - 170} ${head.x + 140} ${head.y - 175} ${head.x + 130} ${head.y + 10} C ${head.x + 100} ${head.y - 60} ${head.x + 20} ${head.y - 86} ${head.x - 30} ${head.y - 70} C ${head.x - 70} ${head.y - 60} ${head.x - 110} ${head.y - 30} ${head.x - 128} ${head.y + 20} Z`}
              fill={look.hair}
              stroke={INK}
              strokeWidth={LINE}
              strokeLinejoin="round"
            />
          ) : (
            <path
              d={`M ${head.x - 124} ${head.y - 4} C ${head.x - 128} ${head.y - 160} ${head.x + 128} ${head.y - 160} ${head.x + 124} ${head.y - 4} C ${head.x + 90} ${head.y - 84} ${head.x - 90} ${head.y - 84} ${head.x - 124} ${head.y - 4} Z`}
              fill={look.hair}
              stroke={INK}
              strokeWidth={LINE}
              strokeLinejoin="round"
            />
          )}
          {sweat > 0 &&
            [
              [-96, -930, 0],
              [104, -900, 0.4],
              [70, -960, 0.75],
            ].map(([sx, sy, delay]) => {
              const drip = ((sweat * 3 + delay!) % 1) * 40;
              return (
                <path
                  key={sx}
                  d={`M ${sx} ${sy! + body + drip - 26} Q ${sx! + 16} ${sy! + body + drip} ${sx} ${sy! + body + drip + 10} Q ${sx! - 16} ${sy! + body + drip} ${sx} ${sy! + body + drip - 26} Z`}
                  fill="#9EE0FA"
                  stroke={INK}
                  strokeWidth={4}
                  opacity={Math.min(1, sweat * 2)}
                />
              );
            })}
        </g>
      </g>
    </g>
  );
};

/** Blinks: shut for three frames every few seconds, offset per character so they don't blink together. */
export function blinking(frame: number, seed: number): boolean {
  const period = 96 + (seed % 3) * 17;
  return (frame + seed * 31) % period < 3;
}
