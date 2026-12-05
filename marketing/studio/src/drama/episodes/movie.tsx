// "My girlfriend keeps leaving movie night", a two-parter. Part 1: Theo watches Zoe (Dave's
// daughter, from the dog episode) pause the film and walk laps round the block, then hears a man's
// voice from her phone: "Keep it up and Noodle reaches..." Cliffhanger: who is Noodle? Part 2:
// he chases her in his slippers; Noodle is her electric eel, the voice was Pixfin reading its line
// aloud, and two hundred steps later Theo is the one asking for another lap.

import type React from "react";
import { AbsoluteFill, Easing } from "remotion";
import { type Bed, type Cue, EndCard, type Episode, FONT, HEIGHT, type Line, lerp, pixfinFace, shake, type ShotProps, type ShotSpan, type SpeakerStyle, WIDTH, withBlink, World } from "../kit";
import { INK, Person, type Pose, THEO, ZOE } from "../Person";
import { BLOCK, Block, FLAT_WINDOW, LOUNGE, Lounge, SEATS, TvLight } from "../Sets";
import { PhoneBody, SCREEN, TankScreen } from "../TankPhone";

const SPEAKERS: Record<string, SpeakerStyle> = {
  zoe: { name: "Zoe", tag: "#7E5BC2", ink: "#FFFFFF" },
  theo: { name: "Theo", tag: "#3F9E6B", ink: "#FFFFFF" },
  /** Part 1 never shows who the voice on her phone is. */
  phone: { name: "???", tag: "#1D1B33", ink: "#FFFFFF" },
  pixfin: { name: "Pixfin", tag: "#F2B632", ink: "#3A2600" },
};

// Where everyone is.
const SIT_Y = LOUNGE.floor + 40;
const SIT_SCALE = 0.9;
/** On the pavement, everyone at the street's scale. */
const WALK_Y = BLOCK.pavement + 10;
const STREET_SCALE = 0.6;
/** Theo standing in the flat's window, his top half showing. */
const IN_WINDOW = { x: FLAT_WINDOW.x + FLAT_WINDOW.width / 2, y: 1190, scale: 0.62 };

const THEO_SEED = 5;
const ZOE_SEED = 4;

/** The popcorn bowl Theo never puts down, drawn in a person's own units. */
const Popcorn: React.FC<{ y: number }> = ({ y }) => (
  <g transform={`translate(0 ${y})`}>
    {[-80, -40, 0, 40, 80, -60, -20, 20, 60].map((x, index) => (
      <circle key={index} cx={x} cy={index < 5 ? -24 : -52} r={30} fill="#FFF4D6" stroke={INK} strokeWidth={4} />
    ))}
    <path d="M -120 -20 L 120 -20 L 88 90 L -88 90 Z" fill="#FFFFFF" stroke={INK} strokeWidth={6} strokeLinejoin="round" />
    {[-72, -24, 24, 72].map((x) => (
      <path key={x} d={`M ${x - 12} -20 L ${x + 12} -20 L ${x * 0.72 + 9} 90 L ${x * 0.72 - 9} 90 Z`} fill="#E0463F" />
    ))}
    <path d="M -120 -20 L 120 -20 L 88 90 L -88 90 Z" fill="none" stroke={INK} strokeWidth={6} strokeLinejoin="round" />
  </g>
);

/** Arms round a bowl in front of the belly. */
const BOWL_ARMS: Pick<Pose, "armL" | "armR"> = { armL: [22, -80], armR: [22, -80] };

type Cast = {
  theo: (pose: Pose) => React.ReactNode;
  zoe: (pose: Pose) => React.ReactNode;
};

function cast(frame: number, talk: (speaker: string) => number): Cast {
  const theoTalk = talk("theo");
  const zoeTalk = talk("zoe");
  return {
    theo: (pose) => <Person look={THEO} pose={withBlink({ ...pose, mouth: theoTalk }, frame, THEO_SEED)} />,
    zoe: (pose) => <Person look={ZOE} pose={withBlink({ ...pose, mouth: zoeTalk }, frame, ZOE_SEED)} />,
  };
}

const lounge = (frame: number, t: number, camera: { x: number; y: number; z: number }, content: React.ReactNode, tvOn: boolean, doorOpen = 0) => (
  <World
    camera={camera}
    width={LOUNGE.width}
    height={LOUNGE.height}
    svg={
      <>
        <Lounge frame={frame} doorOpen={doorOpen} />
        {content}
        <TvLight t={t} on={tvOn} width={LOUNGE.width} height={LOUNGE.height} />
      </>
    }
  />
);

const block = (frame: number, camera: { x: number; y: number; z: number }, content: React.ReactNode, inWindow?: React.ReactNode, blur = 0) => (
  <World camera={camera} blur={blur} width={BLOCK.width} height={BLOCK.height} svg={<><Block frame={frame} inWindow={inWindow} />{content}</>} />
);

/** The phone close up over a blurred night street, for the tank shots. */
const PhoneShot: React.FC<{ frame: number; t: number; screen: React.ReactNode; zoomIn: number; buzz: { x: number; y: number } }> = ({ frame, screen, zoomIn, buzz }) => {
  const phoneW = SCREEN.width + 60;
  const phoneH = SCREEN.height + 60;
  return (
    <AbsoluteFill style={{ background: "#0B1030" }}>
      <World camera={{ x: 1900, y: 1000, z: 1.4 }} width={BLOCK.width} height={BLOCK.height} filter="blur(16px) brightness(0.55)" svg={<Block frame={frame} />} />
      <div
        style={{
          position: "absolute",
          left: WIDTH / 2 - phoneW / 2 + buzz.x,
          top: HEIGHT / 2 - phoneH / 2 + 40 + buzz.y,
          width: phoneW,
          height: phoneH,
          transform: `scale(${zoomIn})`,
          transformOrigin: "50% 50%",
        }}
      >
        <PhoneBody>{screen}</PhoneBody>
      </div>
    </AbsoluteFill>
  );
};

// =============================================================================================
// Part 1

const LINES_1: readonly Line[] = [
  { id: "line01", speaker: "zoe", at: 0.55 }, // Pause it. Pause it. I'll be right back.
  { id: "line02", speaker: "theo", at: 3.5 }, // That's the fourth time. The movie is ninety minutes long.
  { id: "line03", speaker: "zoe", at: 7.65 }, // Two minutes!
  { id: "line04", speaker: "theo", at: 9.6 }, // She's not going anywhere. She's just... walking around the block.
  { id: "line05", speaker: "zoe", at: 14.45 }, // Come on, come on... talk to me.
  { id: "line06", speaker: "theo", at: 17.5 }, // Lap three.
  { id: "line07", speaker: "phone", at: 20.3 }, // Keep it up and Noodle reaches... (off her phone's speaker, walking away)
  { id: "line08", speaker: "theo", at: 23.7 }, // ...Who. Is. Noodle.
];

const SHOTS_1: readonly ShotSpan[] = [
  { id: "couchWide", from: 0, to: 3.4 },
  { id: "theoDeadpan", from: 3.4, to: 7.6 },
  { id: "zoeDoor", from: 7.6, to: 9.4 },
  { id: "theoWindow", from: 9.4, to: 14.3 },
  { id: "streetLap", from: 14.3, to: 17.4 },
  { id: "theoCount", from: 17.4, to: 19.9 },
  { id: "voicePass", from: 19.9, to: 23.6 },
  { id: "theoShock", from: 23.6, to: 28.2 },
  { id: "cliff", from: 28.2, to: 31.6 },
];

const DURATION_1 = 31.6;
/** When the film is paused. */
const PAUSED_AT = 0.9;
const CLIFF_AT = 28.2;

const CUES_1: readonly Cue[] = [
  { sound: "buzz", at: 0.15 },
  { sound: "pause", at: PAUSED_AT },
  { sound: "door", at: 8.8 },
  { sound: "steps", at: 9.4, volume: 0.6 },
  { sound: "steps", at: 14.3 },
  { sound: "steps", at: 19.9, volume: 0.8 },
  { sound: "sting", at: CLIFF_AT },
];

const BEDS_1: readonly Bed[] = [
  { sound: "lounge", from: 0, to: PAUSED_AT + 0.1, fade: 0.1 },
  // With the film paused, only the night outside comes in through the window.
  { sound: "night", from: PAUSED_AT, to: 9.4, volume: 0.35, fade: 0.4 },
  { sound: "night", from: 9.4, to: CLIFF_AT + 0.2, fade: 0.2 },
];

/** Zoe's lap past the flat: walking left to right along the pavement over `span` seconds from `from`. */
const lapX = (t: number, from: number, span: number, x0: number, x1: number) => lerp(t, from, from + span, x0, x1, Easing.linear);

const Shot1: React.FC<ShotProps> = ({ id, t, frame, talk }) => {
  const { theo, zoe } = cast(frame, talk);
  const tvOn = t < PAUSED_AT;
  switch (id) {
    case "couchWide": {
      const camera = { x: 1080, y: lerp(t, 0, 3.4, 1000, 980), z: lerp(t, 0, 3.4, 0.9, 0.98) };
      const reading = t < 0.5;
      return lounge(
        frame,
        t,
        camera,
        <>
          {theo({ x: SEATS.left, y: SIT_Y, scale: SIT_SCALE, sit: true, ...BOWL_ARMS, holding: <Popcorn y={-470} />, look: t < 1.2 ? [0, 0.1] : [0.8, 0], eyes: "open", smile: t < 1.2 ? 0.4 : -0.1 })}
          {zoe({
            x: SEATS.right,
            y: SIT_Y,
            scale: SIT_SCALE,
            sit: true,
            phone: "in",
            armR: [-6, -104],
            armL: t > 0.6 && t < 1.2 ? [60, 40] : [-12, -118],
            look: reading ? [0.2, 0.6] : [-0.8, 0],
            eyes: reading ? "wide" : "open",
            brows: "up",
            smile: 0.2,
            headTilt: reading ? 4 : -4,
          })}
        </>,
        tvOn,
      );
    }
    case "theoDeadpan": {
      const camera = { x: SEATS.left + 30, y: 900, z: lerp(t, 3.4, 7.6, 1.65, 1.8) };
      return lounge(
        frame,
        t,
        camera,
        theo({ x: SEATS.left, y: SIT_Y, scale: SIT_SCALE, sit: true, ...BOWL_ARMS, holding: <Popcorn y={-470} />, look: t < 5.2 ? [0.9, 0] : [0, 0.1], eyes: "narrow", brows: "neutral", smile: -0.3, headTilt: t < 5.2 ? 4 : -2 }),
        tvOn,
      );
    }
    case "zoeDoor": {
      const doorOpen = t < 8.7 ? lerp(t, 7.6, 7.8, 0, 1) : lerp(t, 8.7, 8.85, 1, 0);
      const x = lerp(t, 7.6, 8.7, 1560, 1920, Easing.linear);
      const camera = { x: 1760, y: 880, z: 1.25 };
      return lounge(
        frame,
        t,
        camera,
        t < 8.7 && zoe({ x, y: SIT_Y, scale: SIT_SCALE, walk: t * 2.6, phone: "in", armR: [-6, -104], look: [-0.7, 0], eyes: "happy", smile: 0.8, opacity: lerp(t, 8.45, 8.7, 1, 0) }),
        tvOn,
        doorOpen,
      );
    }
    case "theoWindow":
    case "voicePass": {
      const pass = id === "voicePass";
      const from = pass ? 19.9 : 9.4;
      const camera = pass ? { x: 1210, y: 1040, z: 0.95 } : { x: lerp(t, 9.4, 14.3, 1260, 1180), y: 1020, z: lerp(t, 9.4, 14.3, 0.9, 0.96) };
      const x = lapX(t, from, pass ? 3.7 : 4.9, pass ? 820 : 520, pass ? 1620 : 1900);
      const heard = pass && t > 20.6;
      return block(
        frame,
        camera,
        zoe({ x, y: WALK_Y, scale: STREET_SCALE, walk: t * 2.4, phone: pass ? "out" : "in", armR: pass ? [30, -128] : [-6, -104], look: [0.4, 0.4], eyes: "open", smile: 0.5 }),
        theo({ ...IN_WINDOW, ...BOWL_ARMS, holding: <Popcorn y={-500} />, look: [(x - IN_WINDOW.x) / 900, 0.8], eyes: heard ? "wide" : "narrow", brows: heard ? "up" : "neutral", smile: heard ? -0.4 : -0.2, headTilt: heard ? -6 : 3 }),
      );
    }
    case "streetLap": {
      const x = lapX(t, 14.3, 3.1, 1650, 2350);
      const camera = { x: x + 30, y: lerp(t, 14.3, 17.4, 1290, 1270), z: 1.45 };
      return block(
        frame,
        camera,
        zoe({ x, y: WALK_Y, scale: STREET_SCALE, walk: t * 2.4, phone: "in", armR: [-6, -104], look: [0.2, 0.6], eyes: "open", brows: "worried", smile: 0.1, headTilt: 3 }),
        theo({ ...IN_WINDOW, ...BOWL_ARMS, holding: <Popcorn y={-500} />, look: [0.8, 0.8], eyes: "narrow" }),
      );
    }
    case "theoCount":
    case "theoShock":
    case "cliff": {
      const shock = id !== "theoCount";
      const at = id === "cliff" ? CLIFF_AT - 0.05 : t;
      const camera = shock ? { x: 1210, y: 700, z: lerp(at, 23.6, 28.2, 2.3, 2.75, Easing.inOut(Easing.quad)) } : { x: 1210, y: 700, z: lerp(t, 17.4, 19.9, 2.1, 2.25) };
      const view = block(
        frame,
        camera,
        null,
        theo({
          ...IN_WINDOW,
          ...BOWL_ARMS,
          holding: <Popcorn y={-500} />,
          look: shock ? [0, 0.2] : [-0.6, 0.85],
          eyes: shock ? "wide" : "narrow",
          brows: shock ? "up" : "angry",
          smile: shock ? -0.5 : -0.3,
          headTilt: shock ? 0 : 4,
          // The popcorn drops a little when it hits him.
          hop: shock ? -lerp(at, 23.6, 23.9, 0, 18) : 0,
        }),
      );
      if (id !== "cliff") return view;
      const since = t - CLIFF_AT;
      const hit = shake(t, CLIFF_AT, 0.3, 10);
      return (
        <AbsoluteFill>
          <AbsoluteFill style={{ filter: `brightness(${lerp(since, 0, 0.25, 1, 0.38)}) saturate(0.7)`, transform: `translate(${hit.x}px, ${hit.y}px)` }}>{view}</AbsoluteFill>
          <div
            style={{
              position: "absolute",
              left: 60,
              right: 60,
              top: 640,
              textAlign: "center",
              fontFamily: FONT,
              fontSize: 132,
              fontWeight: 900,
              lineHeight: 1.02,
              color: "#FFFFFF",
              WebkitTextStroke: "18px #1D1B33",
              paintOrder: "stroke fill",
              transform: `scale(${lerp(since, 0, 0.25, 1.5, 1, Easing.out(Easing.back(1.8)))})`,
              opacity: lerp(since, 0, 0.12, 0, 1),
            }}
          >
            WHO IS
            <br />
            <span style={{ color: "#F2B632" }}>NOODLE?</span>
          </div>
          <div
            style={{
              position: "absolute",
              left: 0,
              right: 0,
              top: 1060,
              display: "flex",
              justifyContent: "center",
              opacity: lerp(since, 0.9, 1.2, 0, 1),
              transform: `translateY(${lerp(since, 0.9, 1.3, 30, 0)}px)`,
            }}
          >
            <div style={{ padding: "22px 48px", borderRadius: 40, background: "#FFFFFF", color: "#1D1B33", fontFamily: FONT, fontSize: 60, fontWeight: 800, boxShadow: "0 12px 30px rgba(0,0,0,0.35)" }}>
              Follow for part 2
            </div>
          </div>
        </AbsoluteFill>
      );
    }
  }
  return null;
};

export const MOVIE_1: Episode = {
  slug: "movie1",
  composition: "MovieNight1",
  duration: DURATION_1,
  speakers: SPEAKERS,
  lines: LINES_1,
  shots: SHOTS_1,
  cues: CUES_1,
  beds: BEDS_1,
  headlines: [{ text: "My girlfriend keeps leaving movie night", from: 0, to: 3.3, size: 74 }],
  captionTop: (shot) => (shot === "cliff" ? null : shot === "voicePass" || shot === "theoWindow" || shot === "streetLap" ? 280 : 1180),
  Shot: Shot1,
};

// =============================================================================================
// Part 2

const LINES_2: readonly Line[] = [
  { id: "line01", speaker: "theo", at: 0.25 }, // Okay. I'm going out there.
  { id: "line02", speaker: "theo", at: 5.9 }, // Zoe! Who is Noodle?!
  { id: "line03", speaker: "zoe", at: 8.4 }, // ...He's an electric eel.
  { id: "line04", speaker: "pixfin", at: 11.9 }, // Keep it up and Noodle reaches the next stage today!
  { id: "line05", speaker: "theo", at: 15.7 }, // You paused the movie... for an eel?
  { id: "line06", speaker: "zoe", at: 19.05 }, // Two hundred steps, Theo! My dad carried the dog for his.
  { id: "line07", speaker: "theo", at: 23.6 }, // (sighs) ...Fine. One lap.
  { id: "line08", speaker: "zoe", at: 32.1 }, // He grew!
  { id: "line09", speaker: "theo", at: 34.5 }, // Wait. What does he turn into next? Another lap!
  { id: "line10", speaker: "pixfin", at: 39.1 }, // Every step counts! I'm Pixfin!
];

const SHOTS_2: readonly ShotSpan[] = [
  { id: "theoUp", from: 0, to: 3.0 },
  { id: "slipperRun", from: 3.0, to: 5.8 },
  { id: "confront", from: 5.8, to: 8.4 },
  { id: "zoeSheepish", from: 8.4, to: 11.6 },
  { id: "phoneHello", from: 11.6, to: 15.6 },
  { id: "theoDisbelief", from: 15.6, to: 19.0 },
  { id: "zoeDefend", from: 19.0, to: 23.6 },
  { id: "theoGives", from: 23.6, to: 28.0 },
  { id: "walkTogether", from: 28.0, to: 31.0 },
  { id: "phoneStageUp", from: 31.0, to: 34.4 },
  { id: "theoHooked", from: 34.4, to: 38.3 },
  { id: "endCard", from: 38.3, to: 42.8 },
];

const DURATION_2 = 42.8;

/**
 * Noodle's steps, honest to the app: the first tank's 40,000 across an electric eel's four growth
 * segments (five stages), so the third stage line (juvenile to sub-adult) is at 30,000.
 */
const STEPS = { budget: 40_000, segments: 4, before: 29_800, lap: 29_960, line: 30_000 };
const STAGE_UP_AT = 31.6;

const CUES_2: readonly Cue[] = [
  { sound: "door", at: 2.7 },
  { sound: "whoosh", at: 2.9, volume: 0.6 },
  { sound: "slippers", at: 3.0 },
  { sound: "steps", at: 28.0 },
  { sound: "stage-up", at: STAGE_UP_AT },
];

const BEDS_2: readonly Bed[] = [
  { sound: "night", from: 0, to: 3.0, volume: 0.35 },
  { sound: "night", from: 3.0, to: 11.7 },
  { sound: "freshwater-drift", from: 11.5, to: 15.7, fade: 0.4 },
  { sound: "night", from: 15.5, to: 31.1 },
  { sound: "freshwater-drift", from: 30.9, to: 34.5, fade: 0.3 },
  { sound: "night", from: 34.3, to: 38.4 },
  { sound: "freshwater-drift", from: 38.2, to: DURATION_2, volume: 0.8, fade: 0.5 },
];

// The confrontation under the middle lamp.
const ZOE_STOP = 2120;
const THEO_STOP = 1690;

const Shot2: React.FC<ShotProps> = ({ id, t, frame, data, talk }) => {
  const { theo, zoe } = cast(frame, talk);
  const pixTalk = talk("pixfin");
  switch (id) {
    case "theoUp": {
      const camera = { x: SEATS.left + 40, y: lerp(t, 0, 3, 860, 840), z: lerp(t, 0, 3, 1.35, 1.5) };
      return lounge(
        frame,
        t,
        camera,
        theo({ x: SEATS.left, y: SIT_Y, scale: SIT_SCALE, ...BOWL_ARMS, holding: <Popcorn y={-520} />, look: [0.8, 0], eyes: "narrow", brows: "angry", smile: -0.2, headTilt: -3, hop: t > 0.1 && t < 0.4 ? Math.sin(((t - 0.1) / 0.3) * Math.PI) * 30 : 0 }),
        false,
      );
    }
    case "slipperRun": {
      const x = lerp(t, 3.0, 5.8, 700, 1600, Easing.linear);
      const camera = { x: x + 330, y: 1200, z: 1.05 };
      return block(
        frame,
        camera,
        <>
          {zoe({ x: lerp(t, 3.0, 5.8, 1900, ZOE_STOP, Easing.linear), y: WALK_Y, scale: STREET_SCALE, walk: t * 2.2, phone: "in", armR: [-6, -104], look: [0.3, 0.6] })}
          {theo({ x, y: WALK_Y, scale: STREET_SCALE, walk: t * 3.6, ...BOWL_ARMS, holding: <Popcorn y={-520} />, lean: 6, look: [0.9, 0], eyes: "narrow", brows: "angry", smile: -0.3 })}
        </>,
        undefined,
        t < 3.2 ? lerp(t, 3.0, 3.2, 20, 0) : 0,
      );
    }
    case "confront": {
      const camera = { x: (ZOE_STOP + THEO_STOP) / 2, y: 1180, z: 1.35 };
      const jump = t < 6.3 ? Math.sin(Math.min(1, (t - 5.8) / 0.4) * Math.PI) * 70 : 0;
      const startled = t > 5.95;
      return block(
        frame,
        camera,
        <>
          {zoe({ x: ZOE_STOP, y: WALK_Y, scale: STREET_SCALE, phone: "in", armR: [-6, -104], armL: startled ? [60, 50] : [8, 6], look: [-0.9, 0], eyes: startled ? "wide" : "open", brows: "up", smile: -0.2, hop: startled && t < 6.2 ? 20 : 0, headTilt: 5 })}
          {theo({ x: THEO_STOP, y: WALK_Y, scale: STREET_SCALE, armL: [22, -80], armR: [100, 10], holding: <Popcorn y={-520} />, look: [0.9, 0], eyes: "wide", brows: "angry", smile: -0.4, hop: jump, lean: 4 })}
        </>,
      );
    }
    case "zoeSheepish":
    case "zoeDefend": {
      const sheepish = id === "zoeSheepish";
      const camera = { x: ZOE_STOP - 20, y: 1170, z: sheepish ? lerp(t, 8.4, 11.6, 2.0, 2.15) : lerp(t, 19, 23.6, 2.05, 2.25) };
      return block(
        frame,
        camera,
        zoe({
          x: ZOE_STOP,
          y: WALK_Y,
          scale: STREET_SCALE,
          phone: sheepish && t > 9.6 ? "out" : "in",
          armR: sheepish && t > 9.6 ? [30, -128] : [-6, -104],
          armL: sheepish ? [8, 6] : [70, 40],
          look: sheepish ? [-0.4, 0.5] : [-0.8, -0.1],
          eyes: sheepish ? "open" : "narrow",
          brows: sheepish ? "worried" : "angry",
          smile: sheepish ? 0.25 : 0,
          blush: sheepish,
          headTilt: sheepish ? 8 : -5,
        }),
      );
    }
    case "phoneHello":
    case "phoneStageUp": {
      const hello = id === "phoneHello";
      const steps = hello ? STEPS.before : lerp(t, 31.0, STAGE_UP_AT, STEPS.lap, STEPS.line, Easing.linear);
      const a = shake(t, STAGE_UP_AT, 0.25, 22);
      const swing = Math.sin(t * 7) * 18;
      const grown = !hello && t >= STAGE_UP_AT;
      const arms: readonly [number, number] = grown ? [-28, 28 + swing * 0.5] : pixTalk > 0 ? [-130, 20 + swing] : [-130, 130];
      return (
        <PhoneShot
          frame={frame}
          t={t}
          zoomIn={hello ? lerp(t, 11.6, 12.0, 0.42, 0.92, Easing.out(Easing.cubic)) : 0.92}
          buzz={a}
          screen={
            <TankScreen
              t={t}
              art={data.art}
              steps={steps}
              budget={STEPS.budget}
              segments={STEPS.segments}
              before="electric-eel-juvenile"
              after="electric-eel-sub-adult"
              sinceStageUp={hello ? -1 : t - STAGE_UP_AT}
              pixfinUp={hello ? lerp(t, 11.7, 12.1, 0, 1, Easing.out(Easing.back(1.6))) : 1}
              pixfinFace={grown ? "cheering" : pixfinFace(pixTalk)}
              pixfinArms={arms}
            />
          }
        />
      );
    }
    case "theoDisbelief":
    case "theoGives": {
      const gives = id === "theoGives";
      const sighing = gives && t < 25.8;
      const camera = { x: THEO_STOP + 20, y: 1170, z: gives ? lerp(t, 23.6, 28, 2.05, 2.2) : lerp(t, 15.6, 19, 2.0, 2.2) };
      return block(
        frame,
        camera,
        theo({
          x: THEO_STOP,
          y: WALK_Y,
          scale: STREET_SCALE,
          ...BOWL_ARMS,
          holding: <Popcorn y={-520} />,
          look: gives ? [0.8, 0.1] : [0.9, 0],
          eyes: sighing ? "closed" : gives ? "open" : "wide",
          brows: gives ? "worried" : "up",
          smile: gives ? 0.15 : -0.35,
          headTilt: sighing ? -10 + Math.sin(t * 2) * 3 : gives ? 4 : -4,
        }),
      );
    }
    case "walkTogether": {
      const x = lerp(t, 28, 31, 900, 1500, Easing.linear);
      const camera = { x: x + 150, y: 1220, z: 1.1 };
      return block(
        frame,
        camera,
        <>
          {theo({ x, y: WALK_Y, scale: STREET_SCALE, walk: t * 2.4, ...BOWL_ARMS, holding: <Popcorn y={-520} />, look: [0.5, 0], eyes: "open", smile: 0.1 })}
          {zoe({ x: x + 300, y: WALK_Y, scale: STREET_SCALE, walk: t * 2.4 + 0.3, phone: "in", armR: [-6, -104], look: [-0.5, 0.2], eyes: "happy", smile: 0.9 })}
        </>,
      );
    }
    case "theoHooked": {
      const x = 1500;
      const camera = { x: x + 150, y: lerp(t, 34.4, 38.3, 1150, 1130), z: lerp(t, 34.4, 38.3, 1.55, 1.7) };
      const tug = t > 36.8;
      return block(
        frame,
        camera,
        <>
          {zoe({ x: x + 300, y: WALK_Y, scale: STREET_SCALE, phone: "in", armR: [-6, -104], armL: tug ? [70, 10] : [8, 6], look: [-0.7, 0], eyes: "happy", smile: 1, headTilt: 6 })}
          {theo({ x: x + (tug ? 40 : 0), y: WALK_Y, scale: STREET_SCALE, armL: [22, -80], armR: tug ? [95, 0] : [22, -80], holding: <Popcorn y={-520} />, look: [0.8, -0.1], eyes: "wide", brows: "up", smile: 0.9, hop: Math.abs(Math.sin(t * 6)) * (tug ? 16 : 6), lean: tug ? 8 : 0 })}
        </>,
      );
    }
    case "endCard":
      return <EndCard t={t} from={38.3} data={data} talk={pixTalk} />;
  }
  return null;
};

export const MOVIE_2: Episode = {
  slug: "movie2",
  composition: "MovieNight2",
  duration: DURATION_2,
  speakers: SPEAKERS,
  lines: LINES_2,
  shots: SHOTS_2,
  cues: CUES_2,
  beds: BEDS_2,
  headlines: [{ text: "Part 2: Who is Noodle?", from: 0, to: 2.8, size: 84 }],
  captionTop: (shot) => (shot === "endCard" ? null : shot.startsWith("phone") ? 330 : 1180),
  Shot: Shot2,
};
