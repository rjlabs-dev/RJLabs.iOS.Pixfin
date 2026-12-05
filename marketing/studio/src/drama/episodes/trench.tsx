// "What if you sank to the bottom of the Mariana Trench?": a curiosity short, no story. You and
// Pixfin sink from the surface to Challenger Deep in one continuous dive: the water darkens, a depth
// counter runs, a gauge shows the air in your lungs squeezing, and each landmark rises past on the
// way down (the deepest scuba dive, the last sunlight, the Titanic, the deepest fish ever filmed),
// then the bottom: Everest would fit with two kilometres to spare, you aren't crushed flat, your
// lungs' air is down to a teaspoon, and a plastic bag got there first. Every number is a sourced
// record; the hold-your-breath-forever premise is said out loud.

import type React from "react";
import { AbsoluteFill, Easing, Img, staticFile } from "remotion";
import { Pixfin } from "../../diver/Pixfin";
import { type Bed, type Cue, type Episode, FONT, HEIGHT, type Line, lerp, shake, type ShotProps, type ShotSpan, type SpeakerStyle, WIDTH, withBlink } from "../kit";
import { JAKE, type Pose, Person } from "../Person";

const SPEAKERS: Record<string, SpeakerStyle> = {
  pixfin: { name: "Pixfin", tag: "#F2B632", ink: "#3A2600" },
};

const LINES: readonly Line[] = [
  { id: "line01", speaker: "pixfin", at: 0.3 }, // What happens if you sink to the very bottom of the Mariana Trench?
  { id: "line02", speaker: "pixfin", at: 4.3 }, // Let's say you can hold your breath forever. Let's go!
  { id: "line03", speaker: "pixfin", at: 7.9 }, // Ten metres. The pressure has already doubled. The air in your lungs? Half the size.
  { id: "line04", speaker: "pixfin", at: 13.8 }, // Three hundred and thirty two metres. The deepest anyone has ever scuba dived.
  { id: "line05", speaker: "pixfin", at: 18.9 }, // (nervous laugh) My suit's rated for sixty. I'm fine.
  { id: "line06", speaker: "pixfin", at: 23.2 }, // One thousand metres. The last of the sunlight is gone.
  { id: "line07", speaker: "pixfin", at: 27.1 }, // Three thousand eight hundred. Say hi to the Titanic.
  { id: "line08", speaker: "pixfin", at: 30.7 }, // Eight thousand three hundred. The deepest fish ever filmed. Below this, scientists think no fish can survive.
  { id: "line09", speaker: "pixfin", at: 38.4 }, // Ten thousand nine hundred and thirty five metres. Drop Mount Everest in here, and it'd still be two kilometres under water.
  { id: "line10", speaker: "pixfin", at: 46.4 }, // The water presses a thousand times harder than at the surface.
  { id: "line11", speaker: "pixfin", at: 50.0 }, // But you wouldn't be crushed flat. You're mostly water. The air in your lungs, though? Squeezed down to about a teaspoon.
  { id: "line12", speaker: "pixfin", at: 56.9 }, // And the worst part? Someone got here before you.
  { id: "line13", speaker: "pixfin", at: 60.1 }, // A plastic bag.
  { id: "line14", speaker: "pixfin", at: 62.3 }, // Tag the friend who'd make it the deepest.
];

const DURATION = 66.3;

const SHOTS: readonly ShotSpan[] = [
  { id: "dive", from: 0, to: 42.0 },
  // "Drop Mount Everest in here": the trench in cross-section, the mountain dropped into it.
  { id: "everest", from: 42.0, to: 46.2 },
  { id: "bottom", from: 46.2, to: 64.8 },
  { id: "tag", from: 64.8, to: DURATION },
];

/**
 * Where the dive stops: each depth is reached at `arrive` (as Pixfin says it) and left at `leave`,
 * the plunge between two stops a fast scroll. The records: Ahmed Gabr's 332.35 m scuba dive (2014);
 * the Titanic's wreck at about 3,800 m; a snailfish filmed at 8,336 m in the Izu-Ogasawara Trench
 * (2022); Challenger Deep at 10,935 m (Greenaway and others, 2021).
 */
const STOPS: readonly { depth: number; arrive: number; leave: number; label: string }[] = [
  { depth: 0, arrive: 0, leave: 7.2, label: "" },
  { depth: 10, arrive: 7.9, leave: 13.4, label: "2× THE PRESSURE" },
  { depth: 332, arrive: 13.85, leave: 22.6, label: "DEEPEST SCUBA DIVE EVER" },
  { depth: 1000, arrive: 23.2, leave: 26.75, label: "THE LAST SUNLIGHT" },
  { depth: 3800, arrive: 27.1, leave: 30.35, label: "THE TITANIC'S WRECK" },
  { depth: 8336, arrive: 30.7, leave: 37.95, label: "DEEPEST FISH EVER FILMED" },
  { depth: 10935, arrive: 38.45, leave: Infinity, label: "CHALLENGER DEEP · THE BOTTOM" },
];
const BOTTOM = STOPS.length - 1;
const CRACK = 22.33;
const BAG_LANDS = 60.0;

const CUES: readonly Cue[] = [
  { sound: "splash", at: 7.15 },
  ...STOPS.slice(2, BOTTOM).map((stop) => ({ sound: "ping", at: stop.arrive, volume: 0.8 })),
  { sound: "crack", at: CRACK },
  { sound: "creak", at: 27.7 },
  { sound: "thud", at: STOPS[BOTTOM]!.arrive },
  { sound: "thud", at: 42.7, volume: 0.8 },
  { sound: "sting", at: 61.55 },
];

const BEDS: readonly Bed[] = [{ sound: "deep", from: 0, to: 64.8, fade: 0.6 }];

// ---------------------------------------------------------------------------------------------

const inOut = Easing.inOut(Easing.cubic);

/** The stop under way at `t`, or the plunge into it: its index and how far the plunge has gone (1 once there). */
function leg(t: number): { index: number; plunge: number } {
  for (let index = 1; index < STOPS.length; index++) {
    const from = STOPS[index - 1]!.leave;
    const stop = STOPS[index]!;
    if (t < from) return { index: index - 1, plunge: 1 };
    if (t < stop.arrive) return { index, plunge: inOut((t - from) / (stop.arrive - from)) };
  }
  return { index: BOTTOM, plunge: 1 };
}

/** How deep you are at `t`, in metres: counted on a log scale through a plunge, creeping a little while stopped. */
function depthAt(t: number): number {
  const { index, plunge } = leg(t);
  const stop = STOPS[index]!;
  if (plunge < 1) {
    const from = STOPS[index - 1]!;
    if (from.depth === 0) return stop.depth * plunge;
    return Math.exp(Math.log(from.depth) + (Math.log(stop.depth) - Math.log(from.depth)) * plunge);
  }
  if (index === BOTTOM || index === 0) return stop.depth;
  return stop.depth * (1 + 0.03 * Math.min(1, (t - stop.arrive) / (stop.leave - stop.arrive)));
}

/** Fraction of the surface volume of the air in your lungs at a depth: Boyle's law, one atmosphere every 10 m. */
const lungAir = (depth: number) => 1 / (1 + depth / 10);

/** How far the water has scrolled past, in pixels: a slow drift, and a long rush through each plunge. */
function scroll(t: number): number {
  let total = 40 * t;
  for (let index = 1; index < STOPS.length; index++) {
    const from = STOPS[index - 1]!.leave;
    const to = STOPS[index]!.arrive;
    total += 2600 * inOut(Math.min(1, Math.max(0, (t - from) / (to - from))));
  }
  return total;
}

/**
 * Where a stop's landmark sits on screen, as a vertical offset from its resting place: it rises in
 * from below through the plunge that reaches it, drifts up a little while you're there, and leaves
 * up through the next plunge. Null while it's out of sight.
 */
function landmarkOffset(index: number, t: number): number | null {
  const stop = STOPS[index]!;
  const enter = STOPS[index - 1]?.leave ?? 0;
  const next = STOPS[index + 1];
  const travel = 1700;
  if (t < enter) return null;
  if (t < stop.arrive) return travel * (1 - inOut((t - enter) / (stop.arrive - enter)));
  const drift = index === BOTTOM ? 0 : 12;
  if (t < stop.leave || !next) return -drift * (t - stop.arrive);
  const gone = inOut((t - stop.leave) / (next.arrive - stop.leave));
  return gone >= 1 ? null : -drift * (stop.leave - stop.arrive) - travel * gone;
}

// ---------------------------------------------------------------------------------------------

const hex = (value: string) => [1, 3, 5].map((start) => parseInt(value.slice(start, start + 2), 16));
const mixHex = (a: string, b: string, k: number) =>
  `rgb(${hex(a)
    .map((channel, index) => Math.round(channel + (hex(b)[index]! - channel) * k))
    .join(",")})`;

/** The water's colour at a depth, top and bottom of the frame: sunlit blue fading to black by a kilometre. */
const WATER: readonly [number, string, string][] = [
  [0, "#5CCBEB", "#1F8CC9"],
  [10, "#2E9ED6", "#1670B0"],
  [332, "#104F8A", "#0A3364"],
  [1000, "#06192F", "#030C1A"],
  [3800, "#020912", "#01040A"],
];
function water(depth: number): [string, string] {
  const at = Math.log10(depth + 1);
  for (let index = 1; index < WATER.length; index++) {
    const [d0, top0, bottom0] = WATER[index - 1]!;
    const [d1, top1, bottom1] = WATER[index]!;
    const a = Math.log10(d0 + 1);
    const b = Math.log10(d1 + 1);
    if (at <= b) {
      const k = (at - a) / (b - a);
      return [mixHex(top0, top1, k), mixHex(bottom0, bottom1, k)];
    }
  }
  return [WATER[WATER.length - 1]![1], WATER[WATER.length - 1]![2]];
}

/** How dark it is past the lamps, 0 to 1: none in the sunlit water, nearly all past a kilometre. */
const darkness = (depth: number) => lerp(Math.log10(depth + 1), Math.log10(150), Math.log10(1400), 0, 0.94, Easing.linear);

const random = (seed: number) => {
  const x = Math.sin(seed * 127.1 + 311.7) * 43758.5453;
  return x - Math.floor(x);
};

// ---------------------------------------------------------------------------------------------

/** Where you and Pixfin hang in the frame, and the floor you land on. */
const YOU = { x: 360, feet: 1265, scale: 0.72 };
const PIXFIN = { centerX: 775, top: 850, width: 330 };
const FLOOR = 1268;
const LIGHT = { x: 600, y: 860 };

type Face = "talk" | "nervous" | "shocked" | "deadpan" | "smug";

function pixfinFace(t: number): Face {
  if (t >= 62.3) return "smug";
  if (t >= 60.1) return "deadpan";
  if (t >= CRACK && t < CRACK + 1.2) return "shocked";
  if (t >= 18.9 && t < CRACK) return "nervous";
  return "talk";
}

/** Pixfin's face for the dive, and the crack across its glass once it gives (it stays). */
function trenchFace(face: Face, talk: number, cracked: number) {
  return (x: number, y: number, radius: number) => {
    const ink = "#8FF0FF";
    const stroke = { stroke: ink, strokeWidth: 5, strokeLinecap: "round" as const, strokeLinejoin: "round" as const, fill: "none" };
    const open = Math.min(1, talk);
    const mouth = (cx: number, cy: number, width: number, rest: React.ReactNode) =>
      open > 0.12 ? <ellipse cx={cx} cy={cy + 2} rx={width * (0.75 - open * 0.2)} ry={3 + open * 10} fill={ink} /> : rest;
    let parts: React.ReactNode;
    if (face === "nervous") {
      // Brows up in the middle, a wobbly grin: not fine.
      parts = (
        <>
          {[33, 67].map((cx, side) => (
            <g key={cx}>
              <ellipse cx={cx} cy={42} rx={6} ry={9} fill={ink} />
              <path d={side === 0 ? `M ${cx - 12} 28 L ${cx + 8} 22` : `M ${cx - 8} 22 L ${cx + 12} 28`} style={stroke} />
            </g>
          ))}
          {mouth(50, 70, 14, <path d="M 34 70 Q 38 64 42 70 Q 46 76 50 70 Q 54 64 58 70 Q 62 76 66 70" style={stroke} />)}
        </>
      );
    } else if (face === "shocked") {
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
    } else if (face === "deadpan") {
      parts = (
        <>
          {[33, 67].map((cx) => (
            <g key={cx}>
              <path d={`M ${cx - 9} 44 A 9 9 0 0 0 ${cx + 9} 44 Z`} fill={ink} />
              <path d={`M ${cx - 12} 43 L ${cx + 12} 43`} style={stroke} />
            </g>
          ))}
          {mouth(50, 70, 13, <path d="M 37 70 L 63 70" style={stroke} />)}
        </>
      );
    } else if (face === "smug") {
      parts = (
        <>
          <path d="M 24 44 A 9 9 0 0 0 42 44 Z" fill={ink} />
          <path d="M 21 42 L 45 42" style={stroke} />
          <ellipse cx={67} cy={42} rx={6} ry={10} fill={ink} />
          <path d="M 57 24 Q 67 17 78 24" style={stroke} />
          {mouth(56, 70, 12, <path d="M 40 70 Q 56 76 68 63" style={stroke} />)}
        </>
      );
    } else {
      // The app's own face: tall oval eyes and a smile, the mouth opening as it talks.
      parts = (
        <>
          {[33, 67].map((cx) => (
            <ellipse key={cx} cx={cx} cy={45} rx={5} ry={8.5} fill={ink} />
          ))}
          {mouth(50, 68, 12, <path d="M 41 66 Q 50 74 59 66" style={stroke} />)}
        </>
      );
    }
    return (
      <svg
        viewBox="0 0 100 100"
        style={{ position: "absolute", left: x - radius, top: y - radius, width: radius * 2, height: radius * 2, overflow: "visible", filter: `drop-shadow(0 0 ${radius * 0.07}px ${ink})` }}
      >
        {parts}
        {cracked > 0 && (
          // The crack runs out from where it gave, upper right, a line at a time.
          <g stroke="#FFFFFF" strokeWidth={2.2} strokeLinecap="round" strokeLinejoin="round" fill="none" opacity={0.9}>
            <path d="M 80 14 L 66 30 L 70 38 L 56 50" pathLength={1} strokeDasharray={1} strokeDashoffset={1 - Math.min(1, cracked * 1.6)} />
            <path d="M 66 30 L 52 24 L 40 28" pathLength={1} strokeDasharray={1} strokeDashoffset={1 - Math.min(1, Math.max(0, cracked * 1.6 - 0.3))} />
            <path d="M 70 38 L 84 46" pathLength={1} strokeDasharray={1} strokeDashoffset={1 - Math.min(1, Math.max(0, cracked * 1.6 - 0.5))} />
          </g>
        )}
      </svg>
    );
  };
}

/** Your pose: treading water on the way down, then standing on the floor, reacting to what Pixfin says. */
function yourPose(t: number, frame: number): Pose {
  const landed = t >= STOPS[BOTTOM]!.arrive;
  const sway = Math.sin(t * 1.6);
  const tread: Pose = {
    x: YOU.x + Math.sin(t * 0.9) * 8,
    y: YOU.feet + Math.sin(t * 1.3) * 10,
    scale: YOU.scale,
    armL: [55 + sway * 18, 30 - sway * 12],
    armR: [55 - sway * 18, 30 + sway * 12],
    lean: Math.sin(t * 0.7) * 3,
    eyes: "open",
    smile: 0.2,
  };
  let pose: Pose = tread;
  if (t < 7.2) pose = { ...tread, smile: 0.5, look: [0.6, -0.2] };
  else if (t < 13.4) pose = { ...tread, eyes: "wide", brows: "worried", smile: 0 };
  else if (t >= CRACK && t < 26.8) pose = { ...tread, look: [1, -0.2], eyes: "wide", brows: "worried", smile: -0.4 };
  else if (t >= 30.7 && t < 37.95) pose = { ...tread, look: [Math.cos(t * 0.5), -0.3], eyes: "wide", brows: "up", smile: 0.1 };
  if (landed) {
    const stand: Pose = { ...tread, y: YOU.feet, lean: 0, armL: [10, 8], armR: [10, 8] };
    if (t < 46.4) pose = { ...stand, eyes: "wide", brows: "up", smile: 0.1 };
    else if (t < 50.0) pose = { ...stand, eyes: "narrow", brows: "worried", smile: -0.3, armL: [20, 40], armR: [20, 40] };
    else if (t < 53.0) pose = { ...stand, eyes: "happy", smile: 0.7, armR: [150, 30] };
    else if (t < 56.9) pose = { ...stand, eyes: "wide", brows: "worried", smile: -0.5 };
    else if (t < BAG_LANDS) pose = { ...stand, look: [0.8, -0.6], brows: "up", smile: 0 };
    else if (t < 62.3) pose = { ...stand, look: [0.8, 0.6], brows: "angry", smile: -0.6, armL: [25, 60], armR: [25, 60] };
    else pose = { ...stand, smile: 0.6, armL: [10, 8], armR: [150 + Math.sin(t * 9) * 12, 30] };
  }
  // Mid-water the shadow at the feet is lifted far out of sight; on the floor it's under them.
  const lift = landed ? 0 : 4000;
  return withBlink({ ...pose, y: (pose.y ?? YOU.feet) + lift, hop: lift }, frame, 7);
}

// ---------------------------------------------------------------------------------------------

/** The sky and the sea's surface for the opening, until you go under. */
const Surface: React.FC<{ line: number; t: number }> = ({ line, t }) => {
  if (line < -200) return null;
  const wave = (offset: number) =>
    Array.from({ length: 13 }, (_, index) => {
      const x = index * 90;
      return `${index === 0 ? "M" : "L"} ${x} ${line + Math.sin(index * 0.9 + t * 2.4 + offset) * 10}`;
    }).join(" ");
  return (
    <svg width={WIDTH} height={HEIGHT} style={{ position: "absolute", left: 0, top: 0 }}>
      <defs>
        <linearGradient id="sky" x1="0" x2="0" y1="0" y2="1">
          <stop offset="0%" stopColor="#7FCDF0" />
          <stop offset="100%" stopColor="#D8F1FA" />
        </linearGradient>
      </defs>
      <rect x={0} y={line - 2000} width={WIDTH} height={2000} fill="url(#sky)" />
      <circle cx={860} cy={line - 520} r={90} fill="#FFF3B0" />
      <circle cx={860} cy={line - 520} r={130} fill="#FFF3B0" opacity={0.3} />
      {[
        [180, line - 600, 1],
        [520, line - 380, 0.8],
      ].map(([x, y, k], index) => (
        <g key={index} fill="#FFFFFF" opacity={0.9}>
          <ellipse cx={x! + ((t * 12) % 60)} cy={y} rx={110 * k!} ry={40 * k!} />
          <ellipse cx={x! + 60 * k! + ((t * 12) % 60)} cy={y! - 26 * k!} rx={70 * k!} ry={44 * k!} />
        </g>
      ))}
      <path d={`${wave(0)} L ${WIDTH} ${line + 40} L 0 ${line + 40} Z`} fill="#BFEAF7" opacity={0.6} />
    </svg>
  );
};

/** The water in front of you below the surface line: a tint and the surface's lit edge. */
const SurfaceFront: React.FC<{ line: number; t: number }> = ({ line, t }) => {
  if (line < -200) return null;
  const d = Array.from({ length: 13 }, (_, index) => `${index === 0 ? "M" : "L"} ${index * 90} ${line + Math.sin(index * 0.9 + t * 2.4) * 10}`).join(" ");
  return (
    <svg width={WIDTH} height={HEIGHT} style={{ position: "absolute", left: 0, top: 0 }}>
      <path d={`${d} L ${WIDTH} ${HEIGHT} L 0 ${HEIGHT} Z`} fill="#2A9AD0" opacity={0.32} />
      <path d={d} stroke="#FFFFFF" strokeWidth={8} fill="none" opacity={0.85} strokeLinecap="round" />
    </svg>
  );
};

/** The splash as you go under: foam flung up and bubbles. */
const Splash: React.FC<{ t: number }> = ({ t }) => {
  const since = t - 7.15;
  if (since < 0 || since > 1.6) return null;
  return (
    <svg width={WIDTH} height={HEIGHT} style={{ position: "absolute", left: 0, top: 0 }}>
      {Array.from({ length: 34 }, (_, index) => {
        const angle = -Math.PI / 2 + (random(index) - 0.5) * 2.2;
        const speed = 500 + random(index + 50) * 900;
        const x = 520 + Math.cos(angle) * speed * since;
        const y = 760 + Math.sin(angle) * speed * since + 1400 * since * since;
        return <circle key={index} cx={x} cy={y} r={8 + random(index + 9) * 16} fill="#FFFFFF" opacity={Math.max(0, 1 - since / 1.2)} />;
      })}
    </svg>
  );
};

/** Sun rays from above, gone by a kilometre. */
const Rays: React.FC<{ depth: number; t: number }> = ({ depth, t }) => {
  const strength = lerp(Math.log10(depth + 1), 0, Math.log10(1000), 0.5, 0, Easing.linear);
  if (strength <= 0.01) return null;
  return (
    <svg width={WIDTH} height={HEIGHT} style={{ position: "absolute", left: 0, top: 0, mixBlendMode: "screen" }}>
      <defs>
        <linearGradient id="ray" x1="0" x2="0" y1="0" y2="1">
          <stop offset="0%" stopColor="#FFFFFF" stopOpacity={0.55} />
          <stop offset="100%" stopColor="#FFFFFF" stopOpacity={0} />
        </linearGradient>
      </defs>
      {[120, 380, 640, 900].map((x, index) => {
        const sway = Math.sin(t * 0.6 + index) * 40;
        return <path key={x} d={`M ${x - 40} 0 L ${x + 70} 0 L ${x + 260 + sway} 1500 L ${x - 60 + sway} 1500 Z`} fill="url(#ray)" opacity={strength * (0.6 + 0.4 * Math.sin(t * 0.8 + index * 2))} />;
      })}
    </svg>
  );
};

/** Specks of marine snow streaming up past you, stretched into streaks while you plunge. */
const Snow: React.FC<{ t: number; glow: number }> = ({ t, glow }) => {
  const now = scroll(t);
  const speed = (scroll(t + 1 / 30) - now) * 30;
  const stretch = Math.min(260, speed * 0.05);
  return (
    <svg width={WIDTH} height={HEIGHT} style={{ position: "absolute", left: 0, top: 0 }}>
      {Array.from({ length: 70 }, (_, index) => {
        const depthLayer = 0.5 + random(index + 3) * 0.8;
        const x = random(index) * WIDTH + Math.sin(t * 0.5 + index) * 10;
        const y = ((((random(index + 100) * 2200 - now * depthLayer) % 2200) + 2200) % 2200) - 140;
        const r = 2 + depthLayer * 2.4;
        const bio = index % 5 === 0 && glow > 0;
        return (
          <line
            key={index}
            x1={x}
            y1={y}
            x2={x}
            y2={y + stretch * depthLayer}
            stroke={bio ? "#7FF7FF" : "#E8F4FF"}
            strokeWidth={r * 2}
            strokeLinecap="round"
            opacity={bio ? 0.35 + glow * 0.6 * (0.5 + 0.5 * Math.sin(t * 3 + index)) : 0.4}
          />
        );
      })}
    </svg>
  );
};

/** The Titanic's bow on the floor at 3,800 m, rusted, its rail and anchor. */
const Titanic: React.FC<{ y: number }> = ({ y }) => (
  <svg width={WIDTH} height={HEIGHT} style={{ position: "absolute", left: 90, top: y, overflow: "visible", filter: "brightness(1.6)" }}>
    <path d="M -260 1500 L -260 760 L 140 700 Q 360 680 470 560 L 520 1500 Z" fill="#7A4430" stroke="#1A0E0A" strokeWidth={8} />
    <path d="M -260 820 L 150 762 Q 360 742 482 640" stroke="#6E3E2C" strokeWidth={22} fill="none" />
    {/* The rail along the deck and the famous prow. */}
    <path d="M -260 760 L 140 700 Q 360 680 470 560" stroke="#8A5A40" strokeWidth={6} fill="none" />
    {Array.from({ length: 14 }, (_, index) => {
      const x = -240 + index * 50;
      const deck = x < 140 ? 760 - ((x + 260) / 400) * 60 : 700 - ((x - 140) / 330) * 140;
      return <path key={index} d={`M ${x} ${deck} L ${x} ${deck - 34}`} stroke="#8A5A40" strokeWidth={5} />;
    })}
    <path d="M -260 726 L 140 666 Q 360 646 470 526" stroke="#8A5A40" strokeWidth={5} fill="none" />
    {/* Portholes, the anchor and rusticles hanging off. */}
    {[-180, -80, 20, 120].map((x, index) => (
      <circle key={x} cx={x} cy={900 + index * -6} r={16} fill="#1A0E0A" stroke="#7A4A34" strokeWidth={5} />
    ))}
    <path d="M 330 760 L 330 860 M 300 840 Q 330 890 360 840" stroke="#2A1812" strokeWidth={12} fill="none" strokeLinecap="round" />
    {[0, 1, 2, 3, 4, 5, 6].map((index) => (
      <path key={index} d={`M ${-200 + index * 90} ${800 - index * 12} q 6 ${40 + (index % 3) * 20} 12 0`} fill="#9A5A2E" />
    ))}
  </svg>
);

/** A snailfish, pale and see-through, swimming across: the deepest fish ever filmed. */
const Snailfish: React.FC<{ t: number; y: number }> = ({ t, y }) => {
  const x = lerp(t, 30.4, 38.2, 1250, -260, Easing.linear);
  const wag = Math.sin(t * 6) * 12;
  return (
    <svg width={WIDTH} height={HEIGHT} style={{ position: "absolute", left: 0, top: y, overflow: "visible" }}>
      <g transform={`translate(${x} ${640 + Math.sin(t * 1.4) * 20}) scale(1.5)`}>
        <path d={`M 0 0 Q 10 -55 70 -48 Q 150 -36 230 ${-8 + wag * 0.4} L 270 ${-6 + wag} L 230 ${10 + wag * 0.4} Q 150 34 70 46 Q 8 52 0 0 Z`} fill="#F4C6CF" opacity={0.75} stroke="#E79AAA" strokeWidth={4} />
        <path d="M 60 -40 Q 140 -50 220 -10 M 60 40 Q 140 46 220 8" stroke="#F8DCE2" strokeWidth={10} fill="none" opacity={0.7} />
        <ellipse cx={70} cy={4} rx={32} ry={26} fill="#E4A0AE" opacity={0.6} />
        <circle cx={36} cy={-12} r={7} fill="#2A1C24" />
      </g>
    </svg>
  );
};

/** The floor of Challenger Deep: soft silt, a few amphipods, the puff you raise as you land. */
const Floor: React.FC<{ y: number; t: number }> = ({ y, t }) => {
  const since = t - STOPS[BOTTOM]!.arrive;
  return (
    <svg width={WIDTH} height={HEIGHT} style={{ position: "absolute", left: 0, top: y, overflow: "visible" }}>
      <path d={`M -100 ${FLOOR} Q 270 ${FLOOR - 24} 540 ${FLOOR - 6} T 1180 ${FLOOR - 10} L 1180 2600 L -100 2600 Z`} fill="#5A4E3E" />
      {Array.from({ length: 24 }, (_, index) => (
        <ellipse key={index} cx={random(index + 7) * WIDTH} cy={FLOOR + 30 + random(index + 70) * 400} rx={20 + random(index) * 40} ry={6 + random(index + 3) * 8} fill="#4A3F32" />
      ))}
      {[180, 860, 980].map((x, index) => {
        const walk = Math.sin(t * 3 + index) * 6;
        return (
          <g key={x} transform={`translate(${x + ((t * 8 * (index % 2 === 0 ? 1 : -1)) % 80)} ${FLOOR + 6}) scale(${index === 0 ? -1 : 1} 1)`}>
            <path d="M -26 0 Q -20 -24 4 -24 Q 24 -22 28 -6 Q 30 0 24 0 Z" fill="#E6D3C2" stroke="#B89C86" strokeWidth={3} />
            {[-16, -6, 4, 14].map((leg) => (
              <path key={leg} d={`M ${leg} -2 l ${walk / 2} 8`} stroke="#B89C86" strokeWidth={3} />
            ))}
            <path d="M 26 -14 q 16 -10 22 -26" stroke="#B89C86" strokeWidth={3} fill="none" />
          </g>
        );
      })}
      {since >= 0 && since < 2.5 && (
        <g opacity={Math.max(0, 1 - since / 2.5)}>
          {[-1, 1].map((side) => (
            <ellipse key={side} cx={YOU.x + side * (80 + since * 160)} cy={FLOOR - 20 - since * 30} rx={90 + since * 120} ry={36 + since * 30} fill="#8A7C66" opacity={0.5} />
          ))}
        </g>
      )}
    </svg>
  );
};

/** The bag, drifting down into the lamplight and settling on the silt beside you. */
const Bag: React.FC<{ t: number }> = ({ t }) => {
  if (t < 57.2) return null;
  const fall = lerp(t, 57.2, BAG_LANDS, 0, 1, Easing.out(Easing.quad));
  const x = 700 + Math.sin(t * 1.8) * 60 * (1 - fall);
  const y = -200 + fall * (FLOOR - 40 + 200);
  const tilt = Math.sin(t * 2.2) * 24 * (1 - fall) + 12 * fall;
  return (
    <svg width={WIDTH} height={HEIGHT} style={{ position: "absolute", left: 0, top: 0 }}>
      <g transform={`translate(${x} ${y}) rotate(${tilt})`} opacity={0.92}>
        <path d="M -60 -50 L -60 40 Q 0 60 60 40 L 60 -50 Q 40 -40 30 -50 L 26 -86 Q 14 -96 6 -84 L 10 -50 L -10 -50 L -6 -84 Q -14 -96 -26 -86 L -30 -50 Q -40 -40 -60 -50 Z" fill="#F4F6F8" opacity={0.85} stroke="#C9D2DA" strokeWidth={4} />
        <path d="M -40 -30 L -36 30 M 0 -40 L 4 44 M 40 -30 L 36 30" stroke="#D7DEE4" strokeWidth={4} />
      </g>
    </svg>
  );
};

/** The dark past the lamps: everything beyond Pixfin's light falls away to black. */
const Dark: React.FC<{ amount: number; t: number }> = ({ amount, t }) => {
  if (amount <= 0.01) return null;
  const flicker = 1 + Math.sin(t * 13) * 0.01;
  return (
    <AbsoluteFill
      style={{
        background: `radial-gradient(circle at ${LIGHT.x}px ${LIGHT.y}px, rgba(0,0,0,0) ${300 * flicker}px, rgba(0,2,6,${amount * 0.7}) ${560 * flicker}px, rgba(0,2,6,${amount}) ${900 * flicker}px)`,
      }}
    />
  );
};

// ---------------------------------------------------------------------------------------------

const ink = { fontFamily: FONT, fontWeight: 900, color: "#FFFFFF", WebkitTextStroke: "12px #08131F", paintOrder: "stroke fill" as const };

/** The depth, big, top left, and the stop's label under it while you're there. */
const Counter: React.FC<{ t: number; depth: number }> = ({ t, depth }) => {
  if (t < 7.3) return null;
  const { index, plunge } = leg(t);
  const stop = STOPS[index]!;
  const showLabel = plunge >= 1 && stop.label && t - stop.arrive > 0.15 && (index !== BOTTOM || t < 46.4);
  const pop = showLabel ? lerp(t - stop.arrive, 0.15, 0.35, 0.85, 1, Easing.out(Easing.back(2))) : 1;
  const landed = shake(t, STOPS[BOTTOM]!.arrive, 0.4, 16);
  return (
    <div style={{ position: "absolute", left: 64, top: 200, transform: `translate(${landed.x}px, ${landed.y}px)` }}>
      <div style={{ ...ink, fontSize: 132, lineHeight: 1, opacity: lerp(t, 7.3, 7.6, 0, 1) }}>
        {Math.round(depth).toLocaleString("en-US")}
        <span style={{ fontSize: 72 }}> m</span>
      </div>
      {showLabel && (
        <div
          style={{
            display: "inline-block",
            marginTop: 14,
            padding: "10px 22px",
            borderRadius: 16,
            background: "#F2B632",
            color: "#2A1C00",
            fontFamily: FONT,
            fontSize: 38,
            fontWeight: 900,
            transform: `scale(${pop}) rotate(-2deg)`,
            transformOrigin: "0 50%",
            boxShadow: "0 8px 20px rgba(0,0,0,0.35)",
          }}
        >
          {stop.label}
        </div>
      )}
    </div>
  );
};

const percent = (fraction: number) => {
  const value = fraction * 100;
  return `${value >= 10 ? value.toFixed(0) : value >= 1 ? value.toFixed(1) : value.toFixed(2)}%`;
};

/** The air in your lungs, top right: a balloon squeezing by Boyle's law as you sink. */
const Lungs: React.FC<{ t: number; depth: number }> = ({ t, depth }) => {
  if (t < 9.6 || t >= 53.0) return null;
  const air = lungAir(depth);
  const r = Math.max(3, 62 * Math.cbrt(air));
  return (
    <div
      style={{
        position: "absolute",
        right: 56,
        top: 206,
        width: 200,
        padding: "18px 0 16px",
        borderRadius: 26,
        background: "rgba(4,16,30,0.55)",
        border: "3px solid rgba(255,255,255,0.25)",
        textAlign: "center",
        fontFamily: FONT,
        color: "#FFFFFF",
        opacity: lerp(t, 9.6, 9.9, 0, 1),
      }}
    >
      <div style={{ fontSize: 24, fontWeight: 800, letterSpacing: 1, opacity: 0.85 }}>AIR IN LUNGS</div>
      <svg width={200} height={140} style={{ display: "block" }}>
        <circle cx={100} cy={70} r={62} fill="none" stroke="rgba(255,255,255,0.3)" strokeWidth={3} strokeDasharray="8 8" />
        <circle cx={100} cy={70} r={r} fill="#FF8FA8" stroke="#FFFFFF" strokeWidth={3} />
      </svg>
      <div style={{ fontSize: 44, fontWeight: 900 }}>{percent(air)}</div>
    </div>
  );
};

/** A big two-line card mid-frame for the facts at the bottom. */
const Fact: React.FC<{ t: number; from: number; to: number; top: string; bottom?: string; color?: string }> = ({ t, from, to, top, bottom, color = "#FFD84A" }) => {
  if (t < from || t >= to) return null;
  const local = t - from;
  const scale = lerp(local, 0, 0.14, 2, 1, Easing.out(Easing.cubic));
  const jolt = shake(t, from + 0.1, 0.25, 10);
  return (
    <div
      style={{
        position: "absolute",
        left: 0,
        right: 0,
        top: 395,
        textAlign: "center",
        ...ink,
        color,
        WebkitTextStroke: "14px #08131F",
        lineHeight: 0.95,
        transform: `translate(${jolt.x}px, ${jolt.y}px) scale(${scale}) rotate(-2deg)`,
        opacity: Math.min(lerp(local, 0, 0.05, 0, 1), lerp(t, to - 0.15, to, 1, 0)),
      }}
    >
      <div style={{ fontSize: 150 }}>{top}</div>
      {bottom && <div style={{ fontSize: 64, color: "#FFFFFF", marginTop: 10 }}>{bottom}</div>}
    </div>
  );
};

/** Your lungs' air at the bottom: a full breath squeezed to a dot, next to a teaspoon. */
const Teaspoon: React.FC<{ t: number }> = ({ t }) => {
  if (t < 53.0 || t >= 56.9) return null;
  const squeeze = lerp(t, 54.45, 55.2, 0, 1, Easing.inOut(Easing.cubic));
  const r = 190 * (1 - squeeze) + 19 * squeeze;
  const spoon = lerp(t, 55.6, 55.9, 0, 1);
  return (
    <div style={{ position: "absolute", left: 0, top: 300, width: WIDTH, height: 700, opacity: Math.min(lerp(t, 53.0, 53.25, 0, 1), lerp(t, 56.65, 56.9, 1, 0)) }}>
      <div style={{ position: "absolute", left: 90, right: 90, top: 0, bottom: 40, borderRadius: 44, background: "rgba(4,16,30,0.72)", border: "3px solid rgba(255,255,255,0.25)" }} />
      <svg width={WIDTH} height={700} style={{ position: "absolute", left: 0, top: 0 }}>
        <circle cx={spoon > 0 ? 400 : 540} cy={330} r={r} fill="#FF8FA8" stroke="#FFFFFF" strokeWidth={5} />
        <g opacity={spoon} transform="translate(600 330) rotate(-20)">
          <ellipse cx={0} cy={0} rx={70} ry={46} fill="#D9DEE4" stroke="#FFFFFF" strokeWidth={5} />
          <ellipse cx={0} cy={0} rx={50} ry={30} fill="#B8C0C8" />
          <rect x={64} y={-12} width={230} height={24} rx={12} fill="#D9DEE4" stroke="#FFFFFF" strokeWidth={5} />
        </g>
      </svg>
      <div style={{ position: "absolute", left: 0, right: 0, top: 46, textAlign: "center", fontFamily: FONT, fontSize: 52, fontWeight: 900, color: "#FFFFFF" }}>
        {squeeze < 1 ? "A FULL BREATH: 6 L" : "≈ 1 TEASPOON"}
      </div>
      <div style={{ position: "absolute", left: 0, right: 0, top: 560, textAlign: "center", fontFamily: FONT, fontSize: 40, fontWeight: 800, color: "rgba(255,255,255,0.8)" }}>
        1,000× the pressure = 1/1,000 the volume
      </div>
    </div>
  );
};

/** A faint film grain over everything, so the flat colour reads as print. */
const Grain: React.FC<{ frame: number }> = ({ frame }) => (
  <svg width={WIDTH} height={HEIGHT} style={{ position: "absolute", left: 0, top: 0, opacity: 0.09, mixBlendMode: "overlay", pointerEvents: "none" }}>
    <filter id={`grain-${frame % 4}`}>
      <feTurbulence type="fractalNoise" baseFrequency={0.9} numOctaves={2} seed={frame % 4} />
      <feColorMatrix type="saturate" values="0" />
    </filter>
    <rect width={WIDTH} height={HEIGHT} filter={`url(#grain-${frame % 4})`} />
  </svg>
);

// ---------------------------------------------------------------------------------------------

/** The dive, start to bottom: one frame on you and Pixfin while the sea goes by. */
const Dive: React.FC<ShotProps> = ({ t, frame, data, talk }) => {
  const depth = depthAt(t);
  const [top, bottom] = water(depth);
  const dark = darkness(depth);
  const surfaceLine = t < 7.2 ? 770 : lerp(t, 7.2, 7.9, 770, -400, Easing.in(Easing.quad));
  const pixTalk = talk("pixfin");
  const face = pixfinFace(t);
  const cracked = t < CRACK ? 0 : Math.min(1, (t - CRACK) / 0.5);
  const jolt = shake(t, CRACK, 0.35, 12);
  const landing = shake(t, STOPS[BOTTOM]!.arrive, 0.4, 14);
  const bob = Math.sin(t * 2.1) * 10;
  const titanic = landmarkOffset(4, t);
  const fish = landmarkOffset(5, t);
  const floor = landmarkOffset(BOTTOM, t);
  const armSwing = Math.sin(t * 6) * 10 * Math.min(1, pixTalk * 2);
  return (
    <AbsoluteFill style={{ background: `linear-gradient(${top}, ${bottom})`, overflow: "hidden" }}>
      <div style={{ position: "absolute", inset: 0, transform: `translate(${jolt.x + landing.x}px, ${jolt.y + landing.y}px)` }}>
        <Rays depth={depth} t={t} />
        <Snow t={t} glow={dark} />
        {titanic !== null && <Titanic y={titanic} />}
        {fish !== null && <Snailfish t={t} y={fish} />}
        {floor !== null && <Floor y={floor} t={t} />}
        <Surface line={surfaceLine} t={t} />
        <svg width={WIDTH} height={HEIGHT} style={{ position: "absolute", left: 0, top: 0, overflow: "visible" }}>
          <Person look={JAKE} pose={yourPose(t, frame)} />
        </svg>
        <Pixfin
          body={data.art["diver-body"]!}
          arm={data.art["diver-arm"]!}
          centerX={PIXFIN.centerX}
          top={PIXFIN.top + bob}
          width={PIXFIN.width}
          leftAngle={-128 + Math.sin(t * 1.7) * 10}
          rightAngle={face === "shocked" ? 40 : 112 - armSwing - pixTalk * 20}
          face="happy"
          drawFace={trenchFace(face, pixTalk, cracked)}
        />
        <Bag t={t} />
        <SurfaceFront line={surfaceLine} t={t} />
        <Splash t={t} />
        <Dark amount={dark} t={t} />
      </div>
      <Counter t={t} depth={depth} />
      <Lungs t={t} depth={depth} />
      <Fact t={t} from={46.45} to={50.0} top="1,000×" bottom="THE SURFACE PRESSURE" />
      <Fact t={t} from={50.05} to={51.75} top="NOT" bottom="CRUSHED FLAT" color="#7DF0A6" />
      <Fact t={t} from={51.75} to={53.0} top="~60%" bottom="OF YOU IS WATER" color="#7FD8FF" />
      <Teaspoon t={t} />
      <Fact t={t} from={60.1} to={62.3} top="10,898 m" bottom="DEEPEST PLASTIC EVER FOUND" color="#FF8FA8" />
      <Fact t={t} from={62.35} to={64.8} top="TAG" bottom="WHO'D MAKE IT DEEPEST" />
      <Grain frame={frame} />
    </AbsoluteFill>
  );
};

/** "Drop Mount Everest in here": the trench in cross-section, the mountain dropped in, the water left above its peak. */
const Everest: React.FC<ShotProps> = ({ t, frame }) => {
  const SURFACE = 330;
  const BED = 1250;
  const perMetre = (BED - SURFACE) / 10935;
  const peak = BED - 8849 * perMetre;
  const drop = lerp(t, 42.2, 42.7, -900, 0, Easing.in(Easing.quad));
  const landed = shake(t, 42.7, 0.4, 18);
  const bracket = lerp(t, 44.4, 44.7, 0, 1);
  return (
    <AbsoluteFill style={{ background: "#06192F", overflow: "hidden" }}>
      <div style={{ position: "absolute", inset: 0, transform: `translate(${landed.x}px, ${landed.y}px)` }}>
        <svg width={WIDTH} height={HEIGHT} style={{ position: "absolute", left: 0, top: 0 }}>
          <defs>
            <linearGradient id="column" x1="0" x2="0" y1="0" y2="1">
              <stop offset="0%" stopColor="#2E9ED6" />
              <stop offset="25%" stopColor="#0E3F70" />
              <stop offset="100%" stopColor="#020912" />
            </linearGradient>
          </defs>
          <rect x={0} y={0} width={WIDTH} height={SURFACE} fill="#9FDCF5" />
          <rect x={0} y={SURFACE} width={WIDTH} height={BED - SURFACE} fill="url(#column)" />
          <path d={`M 0 ${SURFACE} L ${WIDTH} ${SURFACE}`} stroke="#FFFFFF" strokeWidth={8} />
          {/* The trench walls and floor. */}
          <path d={`M 0 ${SURFACE + 200} L 120 ${SURFACE + 260} L 190 ${BED} L 890 ${BED} L 960 ${SURFACE + 260} L ${WIDTH} ${SURFACE + 200} L ${WIDTH} ${HEIGHT} L 0 ${HEIGHT} Z`} fill="#2B241D" />
          <g transform={`translate(0 ${drop})`}>
            <path d={`M 250 ${BED} L 470 ${peak + 120} L 540 ${peak} L 610 ${peak + 90} L 830 ${BED} Z`} fill="#8C8F99" stroke="#1C1E24" strokeWidth={8} strokeLinejoin="round" />
            <path d={`M 470 ${peak + 120} L 540 ${peak} L 610 ${peak + 90} L 580 ${peak + 130} L 545 ${peak + 100} L 505 ${peak + 140} Z`} fill="#FFFFFF" />
          </g>
          {/* Water left over the peak. */}
          <g opacity={bracket}>
            <path d={`M 700 ${SURFACE + 6} L 740 ${SURFACE + 6} L 740 ${peak} L 700 ${peak}`} stroke="#FFD84A" strokeWidth={8} fill="none" strokeLinecap="round" />
          </g>
        </svg>
        <div style={{ position: "absolute", left: 770, top: (SURFACE + peak) / 2 - 50, ...ink, fontSize: 72, color: "#FFD84A", opacity: bracket, lineHeight: 1 }}>
          2 km
          <div style={{ fontSize: 34, color: "#FFFFFF" }}>STILL ABOVE</div>
        </div>
        <div style={{ position: "absolute", left: 0, right: 0, top: peak + 220 + drop, textAlign: "center", ...ink, fontSize: 52, lineHeight: 1.05 }}>
          MOUNT EVEREST
          <div style={{ fontSize: 40 }}>8,849 m</div>
        </div>
        <div style={{ position: "absolute", left: 40, top: BED - 76, ...ink, fontSize: 44 }}>10,935 m</div>
        <div style={{ position: "absolute", left: 40, top: SURFACE - 70, ...ink, fontSize: 44 }}>0 m</div>
      </div>
      <Grain frame={frame} />
    </AbsoluteFill>
  );
};

/** The last beat after the line: black, then the app's icon and name, small. */
const Tag: React.FC<{ t: number; from: number; data: ShotProps["data"] }> = ({ t, from, data }) => {
  const since = t - from;
  return (
    <AbsoluteFill style={{ background: "#000000", fontFamily: FONT, justifyContent: "center", alignItems: "center" }}>
      <div style={{ display: "flex", alignItems: "center", gap: 28, opacity: lerp(since, 0.2, 0.5, 0, 1), transform: `translateY(${lerp(since, 0.2, 0.6, 30, 0)}px)` }}>
        <Img src={staticFile(data.art.icon!.image)} style={{ width: 132, height: 132, borderRadius: 30 }} />
        <div style={{ color: "#FFFFFF" }}>
          <div style={{ fontSize: 70, fontWeight: 800 }}>Pixfin</div>
          <div style={{ fontSize: 38, fontWeight: 600, opacity: 0.7 }}>On the App Store</div>
        </div>
      </div>
    </AbsoluteFill>
  );
};

const Shot: React.FC<ShotProps> = (props) => {
  if (props.id === "everest") return <Everest {...props} />;
  if (props.id === "tag") return <Tag t={props.t} from={64.8} data={props.data} />;
  return <Dive {...props} />;
};

export const TRENCH: Episode = {
  slug: "trench",
  composition: "MarianaTrench",
  duration: DURATION,
  speakers: SPEAKERS,
  lines: LINES,
  shots: SHOTS,
  cues: CUES,
  beds: BEDS,
  headlines: [{ text: "What if you sank to the bottom of the Mariana Trench?", from: 0, to: 7.2, size: 78 }],
  captionTop: (shot) => (shot === "tag" ? null : 1300),
  Shot,
};
