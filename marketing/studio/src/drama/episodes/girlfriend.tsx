// "My girlfriend disappears every night": Jake suspects his girlfriend Mia of seeing someone else,
// follows her out at dusk and finds Gerald, the goldfish Mia grows by walking, with Pixfin.

import type React from "react";
import { AbsoluteFill, Easing } from "remotion";
import { Pixfin } from "../../diver/Pixfin";
import { type Bed, type Cue, EndCard, type Episode, HEIGHT, type Line, lerp, pixfinFace, shake, type ShotProps, type ShotSpan, type SpeakerStyle, WIDTH, withBlink, World } from "../kit";
import { JAKE, MIA, Person, type Pose } from "../Person";
import { Bush, PARK, Park, Room, ROOM, Street, STREET } from "../Sets";
import { PhoneBody, SCREEN, TankScreen } from "../TankPhone";

const SPEAKERS: Record<string, SpeakerStyle> = {
  jake: { name: "Jake", tag: "#FF7A59", ink: "#FFFFFF" },
  mia: { name: "Mia", tag: "#20A69A", ink: "#FFFFFF" },
  pixfin: { name: "Pixfin", tag: "#F2B632", ink: "#3A2600" },
};

const LINES: readonly Line[] = [
  { id: "line01", speaker: "jake", at: 2.1 }, // Third night in a row. Where are you going?
  { id: "line02", speaker: "mia", at: 5.9 }, // Nowhere! Just... out.
  { id: "line03", speaker: "jake", at: 10.0 }, // Oh, she is NOT getting away with this.
  { id: "line04", speaker: "jake", at: 13.3 }, // She keeps smiling at her phone. I knew it.
  { id: "line05", speaker: "jake", at: 17.35 }, // WHO IS HE?!
  { id: "line06", speaker: "mia", at: 19.4 }, // ...His name is Gerald.
  { id: "line07", speaker: "pixfin", at: 22.3 }, // Hi! I'm Pixfin! Every step Mia walks, Gerald grows.
  { id: "line08", speaker: "mia", at: 27.7 }, // Watch. Just a few more steps...
  { id: "line09", speaker: "mia", at: 31.4 }, // He grew up!
  { id: "line10", speaker: "jake", at: 33.9 }, // ...Can I have one?
  { id: "line11", speaker: "pixfin", at: 36.2 }, // Two walkers now! What will you name yours?
];

const SHOTS: readonly ShotSpan[] = [
  { id: "roomWide", from: 0, to: 2.0 },
  { id: "jakeSofa", from: 2.0, to: 5.8 },
  { id: "miaDoor", from: 5.8, to: 9.3 },
  { id: "jakeUp", from: 9.3, to: 12.9 },
  { id: "street", from: 12.9, to: 17.2 },
  { id: "parkJump", from: 17.2, to: 19.3 },
  { id: "miaPhone", from: 19.3, to: 21.9 },
  { id: "phoneHello", from: 21.9, to: 27.6 },
  { id: "parkWalk", from: 27.6, to: 30.6 },
  { id: "phoneStageUp", from: 30.6, to: 33.7 },
  { id: "jakeAmazed", from: 33.7, to: 35.6 },
  { id: "nextNight", from: 35.6, to: 39.6 },
  { id: "endCard", from: 39.6, to: 44.0 },
];

const DURATION = 44.0;

const CUES: readonly Cue[] = [
  { sound: "door", at: 9.2 },
  { sound: "hoodie", at: 9.45 },
  { sound: "whoosh", at: 12.75 },
  { sound: "steps", at: 12.95 },
  { sound: "whoosh", at: 17.1, volume: 0.6 },
  { sound: "jump", at: 17.2 },
  { sound: "steps", at: 27.6 },
  { sound: "stage-up", at: 31.05 },
];

const BEDS: readonly Bed[] = [
  { sound: "room", from: 0, to: 12.9 },
  { sound: "street", from: 12.9, to: 17.2 },
  { sound: "park", from: 17.2, to: 22.3 },
  { sound: "freshwater-drift", from: 21.7, to: 27.8, fade: 0.5 },
  { sound: "park", from: 27.4, to: 30.8 },
  { sound: "freshwater-drift", from: 30.5, to: 33.8, fade: 0.3 },
  { sound: "park", from: 33.6, to: 35.7 },
  { sound: "street", from: 35.6, to: 39.7 },
  { sound: "freshwater-drift", from: 39.5, to: DURATION, volume: 0.8, fade: 0.5 },
];

/** Gerald's steps on the phone, honest to the app: the first tank's 40,000 across four segments. */
const STEPS = { budget: 40_000, segments: 4, before: 29_880, after: 30_000 };
/** When the bar reaches the stage line and Gerald changes form. */
const STAGE_UP_AT = 31.05;

// The cast's blink seeds.
const JAKE_SEED = 1;
const MIA_SEED = 2;

const Shot: React.FC<ShotProps> = ({ id, t, frame, data, talk }) => {
  const jakeTalk = talk("jake");
  const miaTalk = talk("mia");
  const pixTalk = talk("pixfin");
  const jake = (pose: Pose) => <Person look={JAKE} pose={withBlink({ ...pose, mouth: jakeTalk }, frame, JAKE_SEED)} />;
  const mia = (pose: Pose) => <Person look={MIA} pose={withBlink({ ...pose, mouth: miaTalk }, frame, MIA_SEED)} />;
  const room = (doorOpen = 0) => (
    <>
      <rect x={-2000} y={-2000} width={ROOM.width + 4000} height={2000 + ROOM.floor} fill="#F1D3A6" />
      <rect x={-2000} y={ROOM.floor} width={ROOM.width + 4000} height={3000} fill="#B97F52" />
      <Room frame={frame} doorOpen={doorOpen} />
    </>
  );

  switch (id) {
    case "roomWide": {
      const camera = { x: lerp(t, 0, 2, 1120, 1140), y: lerp(t, 0, 2, 1000, 980), z: lerp(t, 0, 2, 0.74, 0.8) };
      return (
        <World
          camera={camera}
          width={ROOM.width}
          height={ROOM.height}
          svg={
            <>
              {room()}
              {jake({ x: 620, y: 1450, sit: true, look: [0.9, 0], eyes: "narrow", brows: "angry", smile: -0.2, armL: [-12, -118], armR: [-12, -118] })}
              {mia({ x: 1640, y: 1470, armR: [20, 4], armL: [10, 8], look: [0.6, -0.2], smile: 0.5, headTilt: 4 })}
            </>
          }
        />
      );
    }
    case "jakeSofa": {
      const camera = { x: 640, y: lerp(t, 2, 5.8, 880, 820), z: lerp(t, 2, 5.8, 1.25, 1.55) };
      return (
        <World
          camera={camera}
          width={ROOM.width}
          height={ROOM.height}
          svg={
            <>
              {room()}
              {jake({ x: 620, y: 1450, sit: true, look: [0.9, -0.1], eyes: "narrow", brows: "angry", smile: -0.3, headTilt: -5, armL: [-12, -118], armR: [-12, -118] })}
            </>
          }
        />
      );
    }
    case "miaDoor": {
      const leave = lerp(t, 8.85, 9.15, 0, 1);
      const doorOpen = t < 9.12 ? lerp(t, 8.8, 8.95, 0, 1) : lerp(t, 9.12, 9.22, 1, 0);
      const camera = { x: 1640, y: lerp(t, 5.8, 9.3, 830, 800), z: lerp(t, 5.8, 9.3, 1.3, 1.45) };
      return (
        <World
          camera={camera}
          width={ROOM.width}
          height={ROOM.height}
          svg={
            <>
              {room(doorOpen)}
              {mia({
                x: 1640 + leave * 90,
                y: 1470,
                armR: [20, 4],
                armL: t < 7.6 ? [10, 8] : [-8, -128],
                look: [-0.8, 0],
                eyes: t < 6.1 ? "wide" : "open",
                brows: "worried",
                smile: 0.6,
                blush: true,
                headTilt: -6,
                opacity: 1 - leave,
              })}
            </>
          }
        />
      );
    }
    case "jakeUp": {
      const standing = t > 9.6;
      const camera = { x: 640 - lerp(t, 12.7, 12.9, 0, 500, Easing.in(Easing.quad)), y: lerp(t, 9.3, 9.8, 860, 740), z: 1.3 };
      return (
        <World
          camera={camera}
          blur={lerp(t, 12.72, 12.9, 0, 40)}
          width={ROOM.width}
          height={ROOM.height}
          svg={
            <>
              {room()}
              {jake({
                x: 620,
                y: 1450,
                sit: !standing,
                hop: standing ? lerp(t, 9.6, 9.75, 40, 0) : 0,
                look: [0.7, -0.1],
                eyes: "narrow",
                brows: "angry",
                smile: 0.6,
                armR: standing ? [40, 112] : [-12, -118],
                armL: standing ? [8, 4] : [-12, -118],
                headTilt: 3,
              })}
            </>
          }
        />
      );
    }
    case "street": {
      const whip = lerp(t, 12.9, 13.15, 700, 0);
      const camera = { x: lerp(t, 12.9, 17.2, 1880, 1680) + whip, y: 1100, z: 0.9 };
      const miaX = lerp(t, 12.9, 17.2, 2420, 1900, Easing.linear);
      return (
        <World
          camera={camera}
          blur={lerp(t, 12.9, 13.15, 40, 0)}
          width={STREET.width}
          height={STREET.height}
          svg={
            <>
              <rect x={-2000} y={-2000} width={STREET.width + 4000} height={2100} fill="#262463" />
              <rect x={-2000} y={1900} width={STREET.width + 4000} height={2000} fill="#3D3A55" />
              <Street frame={frame} parallax={camera.x - 1600} />
              {mia({ x: miaX, y: 1540, scale: 0.82, walk: t * 1.6, phone: "in", armR: [-6, -104], look: [0, 0.9], eyes: "happy", smile: 0.9, blush: true, headTilt: -4 })}
              {jake({ x: 1420, y: 1960, scale: 1.05, lean: -6, look: [0.95, -0.1], eyes: "narrow", brows: "angry", smile: -0.1, armL: [-30, -120], armR: [12, 8] })}
              <Bush x={1390} y={1840} scale={1.0} />
            </>
          }
        />
      );
    }
    case "parkJump": {
      const s = shake(t, 17.25, 0.45, 18);
      const camera = { x: 1360 + s.x, y: 1050 + s.y, z: 0.98 };
      const rise = t < 17.22 ? 560 : lerp(t, 17.22, 17.4, 560, -70, Easing.out(Easing.quad)) + lerp(t, 17.4, 17.6, 0, 70);
      const startled = t > 17.3;
      return (
        <World
          camera={camera}
          width={PARK.width}
          height={PARK.height}
          svg={
            <>
              <rect x={-2000} y={-2000} width={PARK.width + 4000} height={3100} fill="#1F2259" />
              <rect x={-2000} y={1080} width={PARK.width + 4000} height={3000} fill="#3F6E4A" />
              <Park frame={frame} />
              {mia({
                x: 1120,
                y: 1560,
                sit: true,
                phone: "in",
                armR: [-6, -104],
                armL: startled ? [60, 70] : [8, 6],
                look: startled ? [0.9, -0.2] : [0, 0.9],
                eyes: startled ? "wide" : "happy",
                brows: startled ? "up" : "neutral",
                smile: startled ? -0.2 : 0.9,
                lean: startled ? -6 : 0,
              })}
              {jake({ x: 1780, y: 1700 + rise, look: [-0.9, 0], eyes: "wide", brows: "angry", armL: [120, 20], armR: [120, 20], lean: 4 })}
              <Bush x={1800} y={1680} scale={0.95} />
            </>
          }
        />
      );
    }
    case "miaPhone": {
      const turned = t > 20.7;
      const camera = { x: 1130, y: lerp(t, 19.3, 21.9, 880, 900), z: lerp(t, 19.3, 21.9, 1.45, 1.6) };
      return (
        <World
          camera={camera}
          width={PARK.width}
          height={PARK.height}
          svg={
            <>
              <rect x={-2000} y={-2000} width={PARK.width + 4000} height={3100} fill="#1F2259" />
              <rect x={-2000} y={1080} width={PARK.width + 4000} height={3000} fill="#3F6E4A" />
              <Park frame={frame} />
              {mia({
                x: 1120,
                y: 1560,
                sit: true,
                phone: turned ? "out" : "in",
                armR: turned ? [30, -128] : [-6, -104],
                look: turned ? [0.3, -0.1] : [-0.4, 0.4],
                eyes: "open",
                brows: "worried",
                smile: 0.45,
                blush: true,
                headTilt: turned ? 4 : -7,
              })}
            </>
          }
        />
      );
    }
    case "phoneHello":
    case "phoneStageUp": {
      const hello = id === "phoneHello";
      const zoomIn = hello ? lerp(t, 21.9, 22.3, 0.42, 0.92, Easing.out(Easing.cubic)) : 0.92;
      const s = shake(t, STAGE_UP_AT, 0.35, 22);
      const steps = hello ? STEPS.before : lerp(t, 30.7, STAGE_UP_AT, STEPS.before, STEPS.after, Easing.linear);
      const grown = !hello && t >= STAGE_UP_AT;
      const swing = Math.sin(t * 7) * 18;
      const arms: readonly [number, number] = grown ? [-28, 28] : pixTalk > 0 || (t > 22.3 && t < 27.4) ? [-130, 20 + swing] : [-130, 130];
      const phoneW = SCREEN.width + 60;
      const phoneH = SCREEN.height + 60;
      return (
        <AbsoluteFill style={{ background: "#151634" }}>
          <World
            camera={{ x: 1130, y: 900, z: 1.6 }}
            width={PARK.width}
            height={PARK.height}
            filter="blur(16px) brightness(0.55)"
            svg={
              <>
                <rect x={-2000} y={-2000} width={PARK.width + 4000} height={3100} fill="#1F2259" />
                <rect x={-2000} y={1080} width={PARK.width + 4000} height={3000} fill="#3F6E4A" />
                <Park frame={frame} />
              </>
            }
          />
          <div
            style={{
              position: "absolute",
              left: WIDTH / 2 - phoneW / 2 + s.x,
              top: HEIGHT / 2 - phoneH / 2 + 40 + s.y,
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
                before="goldfish-juvenile"
                after="goldfish-sub-adult"
                sinceStageUp={hello ? -1 : t - STAGE_UP_AT}
                pixfinUp={hello ? lerp(t, 22.0, 22.4, 0, 1, Easing.out(Easing.back(1.6))) : 1}
                pixfinFace={grown ? "cheering" : pixfinFace(pixTalk)}
                pixfinArms={arms}
              />
            </PhoneBody>
          </div>
        </AbsoluteFill>
      );
    }
    case "parkWalk": {
      const miaX = lerp(t, 27.6, 30.6, 880, 1300, Easing.linear);
      const jakeX = lerp(t, 27.6, 30.6, 640, 1040, Easing.linear);
      const camera = { x: (miaX + jakeX) / 2 + 60, y: 1080, z: 1.05 };
      return (
        <World
          camera={camera}
          width={PARK.width}
          height={PARK.height}
          svg={
            <>
              <rect x={-2000} y={-2000} width={PARK.width + 4000} height={3100} fill="#1F2259" />
              <rect x={-2000} y={1080} width={PARK.width + 4000} height={3000} fill="#3F6E4A" />
              <Park frame={frame} />
              {jake({ x: jakeX, y: 1620, scale: 0.9, walk: t * 1.7 + 0.5, look: [0.8, 0.3], eyes: "open", brows: "up", smile: 0.2 })}
              {mia({ x: miaX, y: 1680, scale: 0.95, walk: t * 1.7, phone: "in", armR: [-6, -104], look: [0, 0.9], eyes: "open", smile: 0.9, blush: true })}
            </>
          }
        />
      );
    }
    case "jakeAmazed": {
      const camera = { x: 1040, y: 880, z: lerp(t, 33.7, 35.6, 1.5, 1.7) };
      return (
        <World
          camera={camera}
          width={PARK.width}
          height={PARK.height}
          svg={
            <>
              <rect x={-2000} y={-2000} width={PARK.width + 4000} height={3100} fill="#1F2259" />
              <rect x={-2000} y={1080} width={PARK.width + 4000} height={3000} fill="#3F6E4A" />
              <Park frame={frame} />
              {jake({ x: 1040, y: 1620, scale: 0.9, look: [0.5, 0.2], eyes: "wide", brows: "up", smile: 0.7, blush: true, armL: [-14, -130], armR: [-14, -130], headTilt: 5 })}
            </>
          }
        />
      );
    }
    case "nextNight": {
      const miaX = lerp(t, 35.6, 39.6, 1250, 1850, Easing.linear);
      const jakeX = miaX - 330;
      const camera = { x: miaX - 120, y: 1040, z: 1.0 };
      const hand = { x: (jakeX + miaX) / 2, y: 820 };
      const appear = lerp(t, 35.9, 36.25, 0, 1, Easing.out(Easing.back(2)));
      const pixWidth = 230 * appear;
      return (
        <World
          camera={camera}
          width={STREET.width}
          height={STREET.height}
          svg={
            <>
              <rect x={-2000} y={-2000} width={STREET.width + 4000} height={2100} fill="#262463" />
              <rect x={-2000} y={1900} width={STREET.width + 4000} height={2000} fill="#3D3A55" />
              <Street frame={frame} parallax={camera.x - 1600} />
              {jake({ x: jakeX, y: 1590, scale: 0.9, walk: t * 1.6 + 0.5, phone: "out", armR: [-6, -104], look: [0.6, -0.4], eyes: "happy", smile: 0.9 })}
              {mia({ x: miaX, y: 1600, scale: 0.9, walk: t * 1.6, phone: "in", armR: [-6, -104], look: [-0.7, -0.1], eyes: "open", smile: 0.9, blush: true })}
              <circle cx={hand.x} cy={hand.y - 260} r={190 * appear} fill="#8FF0FF" opacity={0.18} />
            </>
          }
          overlay={
            appear > 0.02 && (
              <Pixfin
                body={data.art["diver-body"]!}
                arm={data.art["diver-arm"]!}
                centerX={hand.x}
                top={hand.y - 260 - pixWidth * 0.5 + Math.sin(t * 2.6) * 10}
                width={pixWidth}
                leftAngle={-130}
                rightAngle={20 + Math.sin(t * 7) * 18}
                face={pixfinFace(pixTalk)}
              />
            )
          }
        />
      );
    }
    case "endCard":
      return <EndCard t={t} from={39.6} data={data} talk={pixTalk} />;
  }
};

export const GIRLFRIEND: Episode = {
  slug: "girlfriend",
  composition: "Girlfriend",
  duration: DURATION,
  speakers: SPEAKERS,
  lines: LINES,
  shots: SHOTS,
  cues: CUES,
  beds: BEDS,
  headlines: [
    { text: "Where does she go every night?", from: 0, to: 3.6 },
    { text: "The next night...", from: 35.6, to: 37.6, size: 70 },
  ],
  captionTop: (shot) => (shot === "endCard" ? null : shot.startsWith("phone") ? 330 : 1180),
  Shot,
};
