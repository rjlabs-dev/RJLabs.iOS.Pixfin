// "Pixfin roasts your steps": Pixfin does a stand-up roast at a comedy club's mic, one step count
// at a time, from zero to thirty thousand, the crowd reacting to each, then turns sinister and tells
// you to comment yours. No story and no app: a bracket list people stay for to find their number,
// and a reason to comment. The swear in the 30,000 line is bleeped in the voice file itself.

import type React from "react";
import { AbsoluteFill, Easing, Img, staticFile } from "remotion";
import { Pixfin } from "../../diver/Pixfin";
import { type Bed, type Cue, type Episode, FONT, HEIGHT, type Line, lerp, shake, type ShotProps, type ShotSpan, type SpeakerStyle, WIDTH } from "../kit";

const SPEAKERS: Record<string, SpeakerStyle> = {
  pixfin: { name: "Pixfin", tag: "#F2B632", ink: "#3A2600" },
};

const LINES: readonly Line[] = [
  { id: "line01", speaker: "pixfin", at: 0.45 }, // Tell me your steps today... and I'll tell you who you are.
  { id: "line02", speaker: "pixfin", at: 4.15 }, // Zero steps. Are you okay? Blink twice.
  { id: "line03", speaker: "pixfin", at: 7.9 }, // Under a thousand. Your delivery driver walks more for you than you do.
  { id: "line04", speaker: "pixfin", at: 12.5 }, // Three thousand. Bed, fridge, bed. A trilogy.
  { id: "line05", speaker: "pixfin", at: 17.4 }, // Seven thousand. You took the stairs once, and you're still talking about it.
  { id: "line06", speaker: "pixfin", at: 22.45 }, // Ten thousand. You're the friend who says "it's only a forty minute walk."
  { id: "line07", speaker: "pixfin", at: 27.6 }, // Thirty thousand?! What the [bleep] are you running from?
  { id: "line08", speaker: "pixfin", at: 31.9 }, // Comment yours. I read every... single... one.
];

const DURATION = 38.2;

/** One beat a line: the number it roasts, how the camera sees it and Pixfin's face. */
type Beat = {
  readonly id: string;
  readonly from: number;
  readonly to: number;
  readonly card: readonly [string, string];
  readonly face: Expression;
};

type Expression = "smug" | "deadpan" | "shocked" | "menace";

const BEATS: readonly Beat[] = [
  { id: "intro", from: 0, to: 4.1, card: ["YOUR STEPS", "TODAY?"], face: "smug" },
  { id: "zero", from: 4.1, to: 7.85, card: ["0", "STEPS"], face: "deadpan" },
  { id: "under1k", from: 7.85, to: 12.45, card: ["UNDER", "1,000"], face: "deadpan" },
  { id: "3k", from: 12.45, to: 17.35, card: ["3,000", "STEPS"], face: "deadpan" },
  { id: "7k", from: 17.35, to: 22.4, card: ["7,000", "STEPS"], face: "smug" },
  { id: "10k", from: 22.4, to: 27.55, card: ["10,000", "STEPS"], face: "smug" },
  { id: "30k", from: 27.55, to: 31.8, card: ["30,000", "STEPS?!"], face: "shocked" },
  { id: "comment", from: 31.8, to: 36.6, card: ["COMMENT", "YOURS"], face: "menace" },
  { id: "tag", from: 36.6, to: DURATION, card: ["", ""], face: "menace" },
];

const SHOTS: readonly ShotSpan[] = BEATS.map(({ id, from, to }) => ({ id, from, to }));

/** The punchlines' crowd: when each reaction lands, and how hard the heads bounce. */
const REACTIONS: readonly { sound: string; at: number }[] = [
  { sound: "ooh", at: 7.45 },
  { sound: "laugh", at: 12.05 },
  { sound: "rimshot", at: 16.95 },
  { sound: "laugh", at: 17.25 },
  { sound: "ooh", at: 22.0 },
  { sound: "laugh", at: 27.1 },
  { sound: "gasp", at: 29.65 },
  { sound: "laugh", at: 30.95 },
];

const CUES: readonly Cue[] = [
  { sound: "feedback", at: 0, volume: 0.8 },
  // Each number slams in with a boom as Pixfin says it.
  ...BEATS.slice(1, 7).map((beat) => ({ sound: "boom", at: beat.from + 0.02 })),
  ...REACTIONS.map(({ sound, at }) => ({ sound, at })),
  { sound: "drone", at: 31.6 },
  { sound: "boom", at: 36.6 },
];

const BEDS: readonly Bed[] = [{ sound: "club", from: 0, to: 31.9, fade: 0.6 }];

// ---------------------------------------------------------------------------------------------

const PIXFIN = { centerX: 540, top: 700, width: 520 };
/** The viewport's centre at that size: what the close-ups hold on. */
const FACE = { x: 540, y: PIXFIN.top + 0.325 * PIXFIN.width * (1116 / 1097) };
const FLOOR = 1236;
const RED = "#FF4A4A";
const CYAN = "#8FF0FF";

type Camera = { z: number; x: number; y: number; tilt: number };
const WIDE: Camera = { z: 1, x: 540, y: 960, tilt: 0 };
const CLOSE: Camera = { z: 1.75, x: FACE.x, y: FACE.y + 40, tilt: 0 };

/** Each beat's camera, eased from where it opens to where it lands. */
function camera(beat: Beat, t: number): Camera {
  const local = t - beat.from;
  const mix = (a: Camera, b: Camera, k: number): Camera => ({
    z: a.z + (b.z - a.z) * k,
    x: a.x + (b.x - a.x) * k,
    y: a.y + (b.y - a.y) * k,
    tilt: a.tilt + (b.tilt - a.tilt) * k,
  });
  switch (beat.id) {
    case "intro":
      return mix(WIDE, { ...WIDE, z: 1.12 }, lerp(local, 0, 4, 0, 1, Easing.linear));
    case "zero":
      // Close on the face, then a snap in for "Blink twice."
      return local < 2.55 ? CLOSE : { ...CLOSE, z: 2.3, y: FACE.y + 10 };
    case "under1k":
      return mix({ ...WIDE, z: 1.05 }, { ...WIDE, z: 1.3, y: 920 }, lerp(local, 0, 4.4, 0, 1, Easing.linear));
    case "3k":
      // Deadpan close-up; "A trilogy." gets the snap.
      return local < 3.75 ? { ...CLOSE, z: 1.55 } : { ...CLOSE, z: 2.4, y: FACE.y + 10 };
    case "7k":
      return mix({ ...WIDE, z: 1.25, x: 600, tilt: 3 }, { ...WIDE, z: 1.45, x: 600, y: 900, tilt: 3 }, lerp(local, 0, 5, 0, 1, Easing.linear));
    case "10k":
      return local < 3 ? WIDE : { ...CLOSE, z: 1.9, tilt: -2 };
    case "30k":
      return { ...CLOSE, z: 1.5 + lerp(local, 0, 0.25, 0.4, 0, Easing.out(Easing.cubic)), tilt: -7 };
    case "comment":
    case "tag":
      return mix({ ...CLOSE, z: 1.3 }, { ...CLOSE, z: 2.9, y: FACE.y + 5 }, lerp(local, 0, 4.6, 0, 1, Easing.in(Easing.quad)));
    default:
      return WIDE;
  }
}

// ---------------------------------------------------------------------------------------------

/** The face in the viewport for the roast: expressions the app doesn't have. */
function roastFace(expression: Expression, talk: number) {
  return (x: number, y: number, radius: number) => {
    const ink = expression === "menace" ? RED : CYAN;
    const stroke = { stroke: ink, strokeWidth: 5, strokeLinecap: "round" as const, fill: "none" };
    const open = Math.min(1, talk);
    // A mouth that opens with the voice: a line at rest, an oval while talking.
    const mouth = (cx: number, cy: number, width: number) =>
      open > 0.12 ? <ellipse cx={cx} cy={cy + 2} rx={width * (0.75 - open * 0.2)} ry={3 + open * 10} fill={ink} /> : <path d={`M ${cx - width} ${cy} L ${cx + width} ${cy}`} style={stroke} />;
    let parts: React.ReactNode;
    if (expression === "deadpan") {
      // Half-shut eyes under flat lids: thoroughly unimpressed.
      parts = (
        <>
          {[33, 67].map((cx) => (
            <g key={cx}>
              <path d={`M ${cx - 9} 44 A 9 9 0 0 0 ${cx + 9} 44 Z`} fill={ink} />
              <path d={`M ${cx - 12} 43 L ${cx + 12} 43`} style={stroke} />
            </g>
          ))}
          {mouth(50, 70, 13)}
        </>
      );
    } else if (expression === "smug") {
      // One lid down, one brow up, the mouth pulled to one side.
      parts = (
        <>
          <path d="M 24 44 A 9 9 0 0 0 42 44 Z" fill={ink} />
          <path d="M 21 42 L 45 42" style={stroke} />
          <ellipse cx={67} cy={42} rx={6} ry={10} fill={ink} />
          <path d="M 57 24 Q 67 17 78 24" style={stroke} />
          {open > 0.12 ? mouth(56, 70, 12) : <path d="M 40 70 Q 56 76 68 63" style={stroke} />}
        </>
      );
    } else if (expression === "shocked") {
      parts = (
        <>
          {[31, 69].map((cx) => (
            <g key={cx}>
              <circle cx={cx} cy={40} r={12} fill="none" stroke={ink} strokeWidth={5} />
              <circle cx={cx} cy={40} r={4} fill={ink} />
            </g>
          ))}
          <ellipse cx={50} cy={72} rx={8 + open * 2} ry={9 + open * 6} fill={ink} />
        </>
      );
    } else {
      // Narrow eyes slanting in, a thin wide grin.
      parts = (
        <>
          <path d="M 20 34 L 44 44 L 42 50 L 22 44 Z" fill={ink} />
          <path d="M 80 34 L 56 44 L 58 50 L 78 44 Z" fill={ink} />
          {open > 0.12 ? mouth(50, 70, 18) : <path d="M 26 66 Q 50 80 74 66" style={stroke} />}
        </>
      );
    }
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
          filter: `drop-shadow(0 0 ${radius * 0.08}px ${ink})`,
        }}
      >
        {parts}
      </svg>
    );
  };
}

/** The arms: at rest by the sides, one hand talking, up in alarm, or hanging still for the threat. */
function arms(beat: Beat, t: number, talk: number): { left: number; right: number } {
  const local = t - beat.from;
  if (beat.id === "30k") {
    const jitter = Math.sin(t * 40) * 4;
    return { left: lerp(local, 0, 0.2, -130, -24) + jitter, right: lerp(local, 0, 0.2, 130, 24) - jitter };
  }
  if (beat.face === "menace") return { left: -150, right: 150 };
  if (beat.face === "deadpan") return { left: -140, right: 140 };
  // Smug: the right hand works the room while it talks.
  return { left: -132, right: 92 + Math.sin(t * 6) * 10 * Math.min(1, talk * 2) + (1 - Math.min(1, talk * 2)) * 30 };
}

// ---------------------------------------------------------------------------------------------

/** The club: brick wall, curtains, a spotlight on the stage, the mic on its stand. */
const Club: React.FC<{ menace: number; spot: number }> = ({ menace, spot }) => (
  <svg width={WIDTH} height={HEIGHT} style={{ position: "absolute", left: 0, top: 0, overflow: "visible" }}>
    <defs>
      <pattern id="bricks" width={180} height={90} patternUnits="userSpaceOnUse">
        <rect width={180} height={90} fill="#4A2526" />
        <rect x={4} y={4} width={172} height={37} rx={4} fill="#6B3332" />
        <rect x={-86} y={49} width={172} height={37} rx={4} fill="#62302F" />
        <rect x={94} y={49} width={172} height={37} rx={4} fill="#62302F" />
      </pattern>
      <radialGradient id="spot" cx="50%" cy="50%" r="50%">
        <stop offset="0%" stopColor={menace > 0.5 ? "#FF6A5A" : "#FFE9B8"} stopOpacity={0.75} />
        <stop offset="55%" stopColor={menace > 0.5 ? "#C2302A" : "#FFD27A"} stopOpacity={0.35} />
        <stop offset="100%" stopColor="#000000" stopOpacity={0} />
      </radialGradient>
      <linearGradient id="curtain" x1="0" x2="1">
        <stop offset="0%" stopColor="#5E0F1C" />
        <stop offset="50%" stopColor="#8E1C2C" />
        <stop offset="100%" stopColor="#5E0F1C" />
      </linearGradient>
    </defs>
    <rect x={-1200} y={-1200} width={WIDTH + 2400} height={HEIGHT + 2400} fill="url(#bricks)" />
    <rect x={-1200} y={-1200} width={WIDTH + 2400} height={HEIGHT + 2400} fill="#000000" opacity={0.45 + menace * 0.35} />
    <ellipse cx={540} cy={880} rx={560 * spot} ry={640 * spot} fill="url(#spot)" />
    {/* Curtains either side, in folds. */}
    {[-1, 1].map((side) => (
      <g key={side} transform={side === 1 ? `translate(${WIDTH} 0) scale(-1 1)` : undefined}>
        <rect x={-600} y={-1200} width={720} height={2600} fill="url(#curtain)" />
        {[0, 1, 2].map((fold) => (
          <path key={fold} d={`M ${-60 + fold * 60} -1200 L ${-60 + fold * 60} 1400`} stroke="#4A0A16" strokeWidth={10} opacity={0.6} />
        ))}
      </g>
    ))}
    {/* The stage: boards and a lit front edge. */}
    <rect x={-1200} y={FLOOR} width={WIDTH + 2400} height={1400} fill="#2B1A14" />
    {[0, 1, 2, 3, 4].map((row) => (
      <path key={row} d={`M -1200 ${FLOOR + 30 + row * 34} L ${WIDTH + 1200} ${FLOOR + 30 + row * 34}`} stroke="#1E120D" strokeWidth={4} />
    ))}
    <rect x={-1200} y={FLOOR + 190} width={WIDTH + 2400} height={16} fill="#E8B04A" opacity={0.55} />
    <rect x={-1200} y={FLOOR + 206} width={WIDTH + 2400} height={1400} fill="#120B09" />
    <ellipse cx={540} cy={FLOOR + 14} rx={260} ry={22} fill="#000000" opacity={0.4} />
  </svg>
);

/** The mic on its stand, in front of Pixfin and to one side. */
const Mic: React.FC = () => (
  <svg width={WIDTH} height={HEIGHT} style={{ position: "absolute", left: 0, top: 0, overflow: "visible" }}>
    <ellipse cx={680} cy={FLOOR + 8} rx={70} ry={14} fill="#15151A" />
    <path d={`M 680 ${FLOOR + 6} L 680 1150`} stroke="#2A2A33" strokeWidth={14} strokeLinecap="round" />
    {/* Head below the viewport, so the face stays clear. */}
    <g transform="translate(80 110)">
      <path d="M 600 1040 L 560 970" stroke="#2A2A33" strokeWidth={12} strokeLinecap="round" />
      <rect x={530} y={920} width={46} height={74} rx={20} fill="#1C1C22" transform="rotate(-30 553 957)" />
      <ellipse cx={538} cy={928} rx={30} ry={34} fill="#9A9AA6" stroke="#1C1C22" strokeWidth={6} transform="rotate(-30 538 928)" />
      {[-14, 0, 14].map((offset) => (
        <path key={offset} d={`M ${524 + offset} 910 L ${546 + offset} 950`} stroke="#5A5A66" strokeWidth={3} />
      ))}
    </g>
  </svg>
);

/** The crowd's heads along the bottom, bouncing when they laugh. */
const Crowd: React.FC<{ t: number; dark: number }> = ({ t, dark }) => {
  const bounce = REACTIONS.reduce((most, reaction) => {
    const since = t - reaction.at;
    return since < 0 || since > 1.6 ? most : Math.max(most, Math.abs(Math.sin(since * 14)) * (1 - since / 1.6));
  }, 0);
  return (
    <svg width={WIDTH} height={HEIGHT} style={{ position: "absolute", left: 0, top: 0, opacity: 1 - dark }}>
      {Array.from({ length: 9 }, (_, index) => {
        const x = -40 + index * 145 + (index % 2) * 30;
        const lift = bounce * (18 + (index % 3) * 8) * (index % 2 === 0 ? 1 : 0.7);
        const y = 1620 + (index % 2) * 50 - lift;
        return (
          <g key={index}>
            <ellipse cx={x} cy={y + 200} rx={120} ry={150} fill="#0B0708" />
            <circle cx={x} cy={y} r={78 + (index % 3) * 8} fill="#0B0708" />
          </g>
        );
      })}
    </svg>
  );
};

/** The number for the beat, slammed in from big, shaking as it lands. */
const Card: React.FC<{ beat: Beat; t: number }> = ({ beat, t }) => {
  if (!beat.card[0]) return null;
  const local = t - beat.from;
  const scale = lerp(local, 0, 0.14, 2.4, 1, Easing.out(Easing.cubic));
  const jolt = shake(t, beat.from + 0.12, 0.3, 14);
  const menace = beat.face === "menace";
  const big = beat.card[0].length <= 6 ? 210 : 150;
  return (
    <div
      style={{
        position: "absolute",
        left: 0,
        right: 0,
        top: 230,
        textAlign: "center",
        fontFamily: FONT,
        fontWeight: 900,
        lineHeight: 0.95,
        color: menace ? RED : "#FFD84A",
        WebkitTextStroke: "16px #120B09",
        paintOrder: "stroke fill",
        textShadow: "0 10px 0 #120B09, 0 18px 30px rgba(0,0,0,0.5)",
        transform: `translate(${jolt.x}px, ${jolt.y}px) scale(${scale}) rotate(${beat.id === "30k" ? -4 : -2}deg)`,
        opacity: lerp(local, 0, 0.05, 0, 1),
      }}
    >
      <div style={{ fontSize: big }}>{beat.card[0]}</div>
      <div style={{ fontSize: 96, color: "#FFFFFF" }}>{beat.card[1]}</div>
    </div>
  );
};

/** The last beat after the line: black, then the app's icon and name, small. */
const Tag: React.FC<{ t: number; from: number; data: ShotProps["data"] }> = ({ t, from, data }) => {
  const since = t - from;
  return (
    <AbsoluteFill style={{ background: "#000000", fontFamily: FONT, justifyContent: "center", alignItems: "center" }}>
      <div style={{ display: "flex", alignItems: "center", gap: 28, opacity: lerp(since, 0.3, 0.6, 0, 1), transform: `translateY(${lerp(since, 0.3, 0.7, 30, 0)}px)` }}>
        <Img src={staticFile(data.art.icon!.image)} style={{ width: 132, height: 132, borderRadius: 30 }} />
        <div style={{ color: "#FFFFFF" }}>
          <div style={{ fontSize: 70, fontWeight: 800 }}>Pixfin</div>
          <div style={{ fontSize: 38, fontWeight: 600, opacity: 0.7 }}>On the App Store</div>
        </div>
      </div>
    </AbsoluteFill>
  );
};

const Shot: React.FC<ShotProps> = ({ id, t, data, talk }) => {
  const beat = BEATS.find((candidate) => candidate.id === id)!;
  if (beat.id === "tag") return <Tag t={t} from={beat.from} data={data} />;
  const pixTalk = talk("pixfin");
  const view = camera(beat, t);
  const jolt = shake(t, beat.from, 0.35, beat.id === "30k" ? 26 : 10);
  const menace = beat.face === "menace" ? lerp(t - beat.from, 0, 0.6, 0, 1) : 0;
  const spot = beat.face === "menace" ? lerp(t - beat.from, 0, 1.2, 1, 0.62) : 1;
  const arm = arms(beat, t, pixTalk);
  const bob = Math.sin(t * 2.2) * 6 + (beat.id === "30k" ? Math.sin(t * 50) * 4 : 0);
  return (
    <AbsoluteFill style={{ background: "#120B09", overflow: "hidden" }}>
      <div
        style={{
          position: "absolute",
          left: 0,
          top: 0,
          width: WIDTH,
          height: HEIGHT,
          transformOrigin: "0 0",
          transform: `translate(${540 + jolt.x}px, ${860 + jolt.y}px) rotate(${view.tilt}deg) scale(${view.z}) translate(${-view.x}px, ${-view.y}px)`,
        }}
      >
        <Club menace={menace} spot={spot} />
        <Pixfin
          body={data.art["diver-body"]!}
          arm={data.art["diver-arm"]!}
          centerX={PIXFIN.centerX}
          top={PIXFIN.top + bob}
          width={PIXFIN.width}
          leftAngle={arm.left}
          rightAngle={arm.right}
          face="happy"
          drawFace={roastFace(beat.face, pixTalk)}
        />
        <Mic />
      </div>
      {/* The threat: the room drops into red and a vignette closes in. */}
      <AbsoluteFill style={{ background: `radial-gradient(circle at 50% 46%, rgba(0,0,0,0) 30%, rgba(40,0,0,${0.75 * menace}) 80%)` }} />
      <Crowd t={t} dark={menace} />
      <Card beat={beat} t={t} />
    </AbsoluteFill>
  );
};

export const ROAST: Episode = {
  slug: "roast",
  composition: "PixfinRoast",
  duration: DURATION,
  speakers: SPEAKERS,
  lines: LINES,
  shots: SHOTS,
  cues: CUES,
  beds: BEDS,
  headlines: [],
  captionTop: (shot) => (shot === "tag" ? null : 1290),
  Shot,
};
