// "My dad has walked the dog five times today": Zoe catches her dad Dave taking Biscuit out for the
// sixth time and gets the truth out of him: his betta, Sir Finsalot, is 120 steps from grown up. He
// carries the exhausted dog up and down the hall to finish the tank, and cries when it completes.

import type React from "react";
import { AbsoluteFill, Easing } from "remotion";
import { Dog } from "../Dog";
import { type Bed, type Cue, EndCard, type Episode, HEIGHT, type Line, lerp, pixfinFace, shake, type ShotProps, type ShotSpan, type SpeakerStyle, WIDTH, withBlink, World } from "../kit";
import { DAVE, Person, type Pose, ZOE } from "../Person";
import { HALL, Hall, STAIRS } from "../Sets";
import { PhoneBody, SCREEN, TankScreen } from "../TankPhone";

const SPEAKERS: Record<string, SpeakerStyle> = {
  dave: { name: "Dad", tag: "#E07A3F", ink: "#FFFFFF" },
  zoe: { name: "Zoe", tag: "#7E5BC2", ink: "#FFFFFF" },
  pixfin: { name: "Pixfin", tag: "#F2B632", ink: "#3A2600" },
};

const LINES: readonly Line[] = [
  { id: "line01", speaker: "dave", at: 0.9 }, // Walkies, buddy! Round six!
  { id: "line02", speaker: "zoe", at: 5.75 }, // Dad. He's been out five times. He's begging you.
  { id: "line03", speaker: "dave", at: 10.0 }, // Dogs love walks. Everyone knows that.
  { id: "line04", speaker: "zoe", at: 13.0 }, // What are you hiding?
  { id: "line05", speaker: "dave", at: 15.6 }, // ...Sir Finsalot is almost grown up.
  { id: "line06", speaker: "pixfin", at: 19.75 }, // A hundred and twenty steps left! Then he's all grown up!
  { id: "line07", speaker: "zoe", at: 25.3 }, // This is going in the family group chat.
  { id: "line08", speaker: "dave", at: 32.2 }, // He's all grown up...
  { id: "line09", speaker: "zoe", at: 35.4 }, // ...Okay. What's the app called?
  { id: "line10", speaker: "pixfin", at: 39.3 }, // It's me! Pixfin!
];

const SHOTS: readonly ShotSpan[] = [
  { id: "hallWide", from: 0, to: 3.5 },
  { id: "biscuitClose", from: 3.5, to: 5.6 },
  { id: "zoeStairs", from: 5.6, to: 10.0 },
  { id: "daveCasual", from: 10.0, to: 13.0 },
  { id: "zoeSuspicious", from: 13.0, to: 15.6 },
  { id: "daveSweat", from: 15.6, to: 19.5 },
  { id: "phoneHello", from: 19.5, to: 24.1 },
  { id: "carry", from: 24.1, to: 28.3 },
  { id: "phoneComplete", from: 28.3, to: 32.1 },
  { id: "daveCry", from: 32.1, to: 35.3 },
  { id: "zoeAsk", from: 35.3, to: 38.6 },
  { id: "endCard", from: 38.6, to: 43.2 },
];

const DURATION = 43.2;

/** Sir Finsalot's steps, honest to the app: the first tank's 40,000 across a betta's four segments; the last line completes it. */
const STEPS = { budget: 40_000, segments: 4, before: 39_880, carried: 39_962 };
/** When the bar fills and the tank completes. */
const COMPLETE_AT = 29.4;

const CUES: readonly Cue[] = [
  { sound: "leash", at: 0.25 },
  { sound: "leash", at: 2.0, volume: 0.7 },
  { sound: "whine", at: 4.65 },
  { sound: "leash", at: 10.9, volume: 0.5 },
  { sound: "pacing", at: 24.15 },
  { sound: "groan", at: 24.3 },
  { sound: "stage-up", at: COMPLETE_AT },
];

const BEDS: readonly Bed[] = [
  { sound: "house", from: 0, to: 19.6 },
  { sound: "freshwater-drift", from: 19.4, to: 24.2, fade: 0.4 },
  { sound: "house", from: 24.0, to: 28.4 },
  { sound: "freshwater-drift", from: 28.2, to: COMPLETE_AT + 0.1, fade: 0.3 },
  { sound: "tank-complete", from: COMPLETE_AT, to: 32.3, fade: 0.3 },
  { sound: "house", from: 32.0, to: 38.7, volume: 0.8 },
  { sound: "snore", from: 32.1, to: 38.6, volume: 0.8, fade: 0.5 },
  { sound: "freshwater-drift", from: 38.5, to: DURATION, volume: 0.8, fade: 0.5 },
];

// Where everyone is in the hall.
const DAVE_AT = { x: 1320, y: 1640 };
const BISCUIT_AT = { x: 1760, y: 1680 };
/** Zoe on the third stair, feet on the floor. */
const ZOE_AT = { x: STAIRS.x, y: HALL.floor - 2 };

// The cast's blink seeds.
const DAVE_SEED = 3;
const ZOE_SEED = 4;

const backdrop = (frame: number, leadOnHook = false) => <Hall frame={frame} leadOnHook={leadOnHook} />;

/** Dave's arms round a dog held against his chest. */
const CARRY: Pick<Pose, "armL" | "armR"> = { armL: [25, -105], armR: [25, -105] };

const Shot: React.FC<ShotProps> = ({ id, t, frame, data, talk }) => {
  const daveTalk = talk("dave");
  const zoeTalk = talk("zoe");
  const pixTalk = talk("pixfin");
  const dave = (pose: Pose) => <Person look={DAVE} pose={withBlink({ ...pose, mouth: daveTalk }, frame, DAVE_SEED)} />;
  const zoe = (pose: Pose) => <Person look={ZOE} pose={withBlink({ ...pose, mouth: zoeTalk }, frame, ZOE_SEED)} />;
  const jingle = Math.sin(t * 16) * 14;
  const hall = (camera: { x: number; y: number; z: number }, content: React.ReactNode, leadOnHook = false, blur = 0) => (
    <World camera={camera} blur={blur} width={HALL.width} height={HALL.height} svg={<>{backdrop(frame, leadOnHook)}{content}</>} />
  );

  switch (id) {
    case "hallWide": {
      const camera = { x: lerp(t, 0, 3.5, 1340, 1420), y: 1060, z: lerp(t, 0, 3.5, 0.74, 0.82) };
      return hall(
        camera,
        <>
          <Dog x={BISCUIT_AT.x} y={BISCUIT_AT.y} scale={0.7} pose="flat" t={t} />
          {dave({ ...DAVE_AT, armR: [70, 30], lead: jingle, armL: [8, 6], look: [0.8, 0.4], eyes: "happy", smile: 0.9, headTilt: 5, hop: Math.abs(Math.sin(t * 5)) * 18 })}
        </>,
      );
    }
    case "biscuitClose": {
      const open = t < 3.85 ? 0 : t < 4.55 ? lerp(t, 3.85, 4.0, 0, 1) : lerp(t, 4.55, 4.7, 1, 0);
      const camera = { x: BISCUIT_AT.x, y: lerp(t, 3.5, 5.6, 1520, 1540), z: lerp(t, 3.5, 5.6, 1.75, 1.95) };
      return hall(camera, <Dog x={BISCUIT_AT.x} y={BISCUIT_AT.y} scale={0.7} pose="flat" t={t} eyes={open} oneEye look={[-0.8, -0.2]} />);
    }
    case "zoeStairs": {
      const camera = { x: ZOE_AT.x + 20, y: lerp(t, 5.6, 10, 880, 860), z: lerp(t, 5.6, 10, 1.35, 1.48) };
      return hall(
        camera,
        zoe({ ...ZOE_AT, sit: true, phone: t < 6.3 ? "in" : undefined, armR: t < 6.3 ? [-6, -104] : [-12, -118], armL: [-12, -118], look: [0.85, 0], eyes: "narrow", brows: "neutral", smile: -0.15, headTilt: -4 }),
      );
    }
    case "daveCasual": {
      const camera = { x: DAVE_AT.x + 40, y: 960, z: lerp(t, 10, 13, 1.3, 1.36) };
      return hall(
        camera,
        <>
          <Dog x={BISCUIT_AT.x} y={BISCUIT_AT.y} scale={0.7} pose="flat" t={t} />
          {dave({ ...DAVE_AT, armR: [40, 20], lead: jingle * 0.6, armL: [50, 70], look: [-0.7, -0.1], eyes: "open", smile: 0.8, headTilt: lerp(t, 10, 11, 0, 8) })}
        </>,
      );
    }
    case "zoeSuspicious": {
      const camera = { x: ZOE_AT.x + 10, y: lerp(t, 13, 15.6, 760, 700), z: lerp(t, 13, 15.6, 1.6, 2.15, Easing.inOut(Easing.quad)) };
      return hall(camera, zoe({ ...ZOE_AT, sit: true, armR: [-12, -118], armL: [-12, -118], look: [0.9, 0], eyes: "narrow", brows: "angry", smile: -0.3, headTilt: 3 }));
    }
    case "daveSweat": {
      const phoneOut = t > 18.4;
      const camera = { x: DAVE_AT.x, y: lerp(t, 15.6, 19.5, 820, 860), z: lerp(t, 15.6, 19.5, 1.7, 2.1, Easing.inOut(Easing.quad)) };
      return hall(
        camera,
        dave({
          ...DAVE_AT,
          armR: phoneOut ? [30, -128] : [8, 6],
          phone: phoneOut ? "out" : undefined,
          lead: phoneOut ? undefined : jingle * 0.2,
          armL: [8, 6],
          look: phoneOut ? [0.2, 0.5] : [0.9, -0.4],
          eyes: t < 16.3 ? "wide" : "open",
          brows: "worried",
          smile: phoneOut ? 0.5 : -0.2,
          sweat: t - 15.6,
          blush: phoneOut,
          headTilt: phoneOut ? 6 : -4,
        }),
      );
    }
    case "phoneHello":
    case "phoneComplete": {
      const hello = id === "phoneHello";
      const zoomIn = hello ? lerp(t, 19.5, 19.9, 0.42, 0.92, Easing.out(Easing.cubic)) : 0.92;
      // The completion lands as two quick buzzes.
      const a = shake(t, COMPLETE_AT, 0.25, 24);
      const b = shake(t, COMPLETE_AT + 0.3, 0.35, 24);
      const steps = hello ? STEPS.before : lerp(t, 28.4, COMPLETE_AT, STEPS.carried, STEPS.budget, Easing.linear);
      const done = !hello && t >= COMPLETE_AT;
      const swing = Math.sin(t * 7) * 18;
      const arms: readonly [number, number] = done ? [-28, 28 + swing * 0.5] : pixTalk > 0 || (t > 19.8 && t < 23.6) ? [-130, 20 + swing] : [-130, 130];
      const phoneW = SCREEN.width + 60;
      const phoneH = SCREEN.height + 60;
      return (
        <AbsoluteFill style={{ background: "#151634" }}>
          <World
            camera={{ x: DAVE_AT.x, y: 900, z: 1.5 }}
            width={HALL.width}
            height={HALL.height}
            filter="blur(16px) brightness(0.6)"
            svg={backdrop(frame)}
          />
          <div
            style={{
              position: "absolute",
              left: WIDTH / 2 - phoneW / 2 + a.x + b.x,
              top: HEIGHT / 2 - phoneH / 2 + 40 + a.y + b.y,
              width: phoneW,
              height: phoneH,
              transform: `scale(${zoomIn})`,
              transformOrigin: "50% 50%",
            }}
          >
            <PhoneBody>
              <TankScreen
                t={t}
                art={data.art}
                steps={steps}
                budget={STEPS.budget}
                segments={STEPS.segments}
                before="betta-sub-adult"
                after="betta-mature"
                completes
                sinceStageUp={hello ? -1 : t - COMPLETE_AT}
                pixfinUp={hello ? lerp(t, 19.6, 20.0, 0, 1, Easing.out(Easing.back(1.6))) : 1}
                pixfinFace={done ? "cheering" : pixfinFace(pixTalk)}
                pixfinArms={arms}
              />
            </PhoneBody>
          </div>
        </AbsoluteFill>
      );
    }
    case "carry": {
      // Up and down the hall, turning at each end.
      const phase = (t - 24.1) / 2.1;
      const leg = Math.floor(phase);
      const along = phase - leg;
      const toward = leg % 2 === 0 ? 1 : -1;
      const x = toward > 0 ? lerp(along, 0, 1, 900, 1450, Easing.inOut(Easing.sin)) : lerp(along, 0, 1, 1450, 900, Easing.inOut(Easing.sin));
      const camera = { x: lerp(t, 24.1, 28.3, 1040, 1080), y: 1080, z: 0.74 };
      return hall(
        camera,
        <>
          {zoe({ ...ZOE_AT, sit: true, phone: "out", armR: [30, -128], armL: [-12, -118], look: [0.8, 0], eyes: "narrow", smile: 0.3, headTilt: -3 })}
          {dave({
            x,
            y: DAVE_AT.y,
            walk: t * 2.2,
            ...CARRY,
            holding: <Dog x={0} y={-500} scale={0.72} pose="carried" eyes={0.35} look={[0, 0.6]} t={t} flip={toward < 0} />,
            look: [toward * 0.4, 0.5],
            eyes: "open",
            brows: "up",
            smile: 0.8,
            sweat: t,
          })}
        </>,
        true,
      );
    }
    case "daveCry": {
      const camera = { x: DAVE_AT.x, y: 880, z: lerp(t, 32.1, 35.3, 1.5, 1.65) };
      const wobble = Math.sin(t * 22) * (daveTalk > 0 ? 1.5 : 0.6);
      return hall(
        camera,
        dave({
          ...DAVE_AT,
          ...CARRY,
          holding: <Dog x={0} y={-500} scale={0.72} pose="asleep" t={t} />,
          look: [0, 0.5],
          eyes: "happy",
          brows: "worried",
          smile: 0.35,
          tears: lerp(t, 32.3, 33.4, 0, 1),
          headTilt: -6 + wobble,
        }),
        true,
      );
    }
    case "zoeAsk": {
      const camera = { x: ZOE_AT.x + 10, y: 760, z: lerp(t, 35.3, 38.6, 1.75, 1.85) };
      const caved = t > 36.7;
      return hall(
        camera,
        zoe({
          ...ZOE_AT,
          sit: true,
          armR: [-12, -118],
          armL: [-12, -118],
          look: caved ? [0.6, -0.1] : [0.2, 0.5],
          eyes: caved ? "open" : "narrow",
          brows: caved ? "up" : "neutral",
          smile: caved ? 0.15 : -0.2,
          headTilt: caved ? 5 : -3,
        }),
        true,
      );
    }
    case "endCard":
      return <EndCard t={t} from={38.6} data={data} talk={pixTalk} />;
  }
  return null;
};

export const DOG: Episode = {
  slug: "dog",
  composition: "Dog",
  duration: DURATION,
  speakers: SPEAKERS,
  lines: LINES,
  shots: SHOTS,
  cues: CUES,
  beds: BEDS,
  headlines: [{ text: "My dad has walked the dog five times today", from: 0, to: 3.4, size: 74 }],
  captionTop: (shot) => (shot === "endCard" ? null : shot.startsWith("phone") || shot === "daveCry" ? 330 : 1180),
  Shot,
};
