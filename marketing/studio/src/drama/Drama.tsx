// The short itself: the shots in order, each a camera on a set with the cast posed for that
// moment, speaker-tagged captions over them, and the voices, ambience and sound effects beneath.

import type React from "react";
import { AbsoluteFill, Audio, Easing, Img, interpolate, Sequence, staticFile, useCurrentFrame } from "remotion";
import { Pixfin } from "../diver/Pixfin";
import type { PixfinFace, StagedImage } from "../types";
import { blinking, JAKE, MIA, Person, type Pose } from "./Person";
import { BEDS, CUES, DURATION, FPS, HEIGHT, LINES, SHOTS, type ShotId, SPEAKERS, type Speaker, STAGE_UP_AT, STEPS, WIDTH } from "./script";
import { Bush, PARK, Park, Room, ROOM, Street, STREET } from "./Sets";
import { PhoneBody, SCREEN, TankScreen } from "./TankPhone";

const FONT = `"SF Pro Rounded", -apple-system, "Helvetica Neue", sans-serif`;

export type Word = { w: string; s: number; e: number };
export type DramaData = {
  lines: Record<string, { file: string; duration: number; words: Word[]; envelope: number[] }>;
  sounds: Record<string, { file: string; duration: number }>;
  art: Record<string, StagedImage>;
};

const ease = Easing.bezier(0.33, 0, 0.2, 1);
const lerp = (t: number, from: number, to: number, a: number, b: number, easing = ease) =>
  interpolate(t, [from, to], [a, b], { extrapolateLeft: "clamp", extrapolateRight: "clamp", easing });

/** How open a speaker's mouth is at `t`: the loudness of her line under way, if any. */
function voice(data: DramaData, speaker: Speaker, t: number): number {
  for (const line of LINES) {
    if (line.speaker !== speaker) continue;
    const staged = data.lines[line.id];
    if (!staged || t < line.at || t > line.at + staged.duration) continue;
    const index = Math.floor((t - line.at) * FPS);
    const level = ((staged.envelope[index] ?? 0) + (staged.envelope[index + 1] ?? 0)) / 2;
    return Math.min(1, Math.max(0, (level - 0.12) * 1.5));
  }
  return 0;
}

const pixfinFace = (level: number): PixfinFace => (level > 0.25 ? "cheering" : "happy");

type Camera = { x: number; y: number; z: number };

/** A set seen through a camera: its world drawn so that (x, y) sits mid-frame at zoom z. */
const World: React.FC<{ camera: Camera; blur?: number; width: number; height: number; svg: React.ReactNode; overlay?: React.ReactNode; filter?: string }> = ({
  camera,
  blur = 0,
  width,
  height,
  svg,
  overlay,
  filter,
}) => (
  <AbsoluteFill style={{ overflow: "hidden", filter }}>
    <svg width={0} height={0} style={{ position: "absolute" }}>
      <filter id="whip">
        <feGaussianBlur stdDeviation={`${blur} 0`} />
      </filter>
    </svg>
    <div
      style={{
        position: "absolute",
        left: 0,
        top: 0,
        width,
        height,
        transformOrigin: "0 0",
        transform: `translate(${WIDTH / 2 - camera.x * camera.z}px, ${HEIGHT / 2 - camera.y * camera.z}px) scale(${camera.z})`,
        filter: blur > 0.5 ? "url(#whip)" : undefined,
      }}
    >
      <svg width={width} height={height} style={{ position: "absolute", left: 0, top: 0, overflow: "visible" }}>
        {svg}
      </svg>
      {overlay}
    </div>
  </AbsoluteFill>
);

/** A shake for an impact: a few pixels, dying away over `length` seconds. */
const shake = (t: number, at: number, length: number, strength: number) => {
  const since = t - at;
  if (since < 0 || since > length) return { x: 0, y: 0 };
  const fade = 1 - since / length;
  return { x: Math.sin(since * 90) * strength * fade, y: Math.cos(since * 77) * strength * fade };
};

// The cast's blink seeds.
const JAKE_SEED = 1;
const MIA_SEED = 2;

const withBlink = (pose: Pose, frame: number, seed: number): Pose =>
  blinking(frame, seed) && (pose.eyes === undefined || pose.eyes === "open" || pose.eyes === "narrow" || pose.eyes === "wide") ? { ...pose, eyes: "closed" } : pose;

// ---------------------------------------------------------------------------------------------

const Shot: React.FC<{ id: ShotId; t: number; frame: number; data: DramaData }> = ({ id, t, frame, data }) => {
  const jakeTalk = voice(data, "jake", t);
  const miaTalk = voice(data, "mia", t);
  const pixTalk = voice(data, "pixfin", t);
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
      return <EndCard t={t} data={data} />;
  }
};

// ---------------------------------------------------------------------------------------------

const EndCard: React.FC<{ t: number; data: DramaData }> = ({ t, data }) => {
  const since = t - 39.6;
  const rise = (delay: number) => ({
    opacity: lerp(since, delay, delay + 0.3, 0, 1),
    transform: `translateY(${lerp(since, delay, delay + 0.4, 40, 0)}px)`,
  });
  const capture = data.art.capture!;
  const phoneWidth = 450;
  const screenHeight = (phoneWidth - 28) * (capture.size[1] / capture.size[0]);
  return (
    <AbsoluteFill style={{ background: "linear-gradient(#DCEFF6, #BFE3F0)", fontFamily: FONT, color: "#10243A" }}>
      <div style={{ position: "absolute", top: 200, width: "100%", textAlign: "center", fontSize: 92, fontWeight: 800, lineHeight: 1.05, ...rise(0) }}>
        Grow a creature
        <br />
        <span style={{ color: "#1FA3A8" }}>just by walking</span>
      </div>
      <div
        style={{
          position: "absolute",
          left: WIDTH / 2 - phoneWidth / 2,
          top: 450,
          width: phoneWidth,
          height: screenHeight + 28,
          borderRadius: 74,
          background: "#FFFFFF",
          boxShadow: "0 30px 80px rgba(16,36,58,0.25)",
          ...rise(0.15),
        }}
      >
        <Img src={staticFile(capture.image)} style={{ position: "absolute", left: 14, top: 14, width: phoneWidth - 28, borderRadius: 64 }} />
      </div>
      <div style={{ position: "absolute", left: 0, right: 0, top: 1560, display: "flex", justifyContent: "center", alignItems: "center", gap: 30, ...rise(0.4) }}>
        <Img src={staticFile(data.art.icon!.image)} style={{ width: 150, height: 150, borderRadius: 34, boxShadow: "0 10px 30px rgba(16,36,58,0.25)" }} />
        <div>
          <div style={{ fontSize: 76, fontWeight: 800 }}>Pixfin</div>
          <div style={{ fontSize: 40, fontWeight: 600, opacity: 0.75 }}>On the App Store</div>
        </div>
      </div>
      <div style={{ position: "absolute", left: 0, top: 0, width: WIDTH, height: HEIGHT, opacity: lerp(since, 0.6, 0.9, 0, 1) }}>
        <Pixfin
          body={data.art["diver-body"]!}
          arm={data.art["diver-arm"]!}
          centerX={850}
          top={lerp(since, 0.6, 1.0, 1300, 1040, Easing.out(Easing.back(1.4))) + Math.sin(t * 2.4) * 8}
          width={280}
          leftAngle={-130}
          rightAngle={20 + Math.sin(t * 7) * 18}
          face="happy"
        />
      </div>
    </AbsoluteFill>
  );
};

// ---------------------------------------------------------------------------------------------

/** A line's words in chunks of up to four, broken after punctuation: one card at a time. */
function chunks(words: Word[]): Word[][] {
  const out: Word[][] = [];
  let current: Word[] = [];
  for (const word of words) {
    current.push(word);
    if (current.length >= 4 || /[.!?,]$/.test(word.w)) {
      out.push(current);
      current = [];
    }
  }
  if (current.length > 0) out.push(current);
  return out;
}

const Captions: React.FC<{ t: number; data: DramaData; top: number }> = ({ t, data, top }) => {
  for (const line of LINES) {
    const staged = data.lines[line.id];
    if (!staged) continue;
    const local = t - line.at;
    const last = staged.words[staged.words.length - 1];
    if (local < (staged.words[0]?.s ?? 0) - 0.05 || last === undefined || local > last.e + 0.35) continue;
    // The hold after the last word never crosses a cut.
    const endShot = SHOTS.find((shot) => line.at + last.e >= shot.from && line.at + last.e < shot.to);
    if (endShot && t >= endShot.to) continue;
    const groups = chunks(staged.words);
    const group = groups.findLast((candidate) => candidate[0]!.s - 0.05 <= local) ?? groups[0]!;
    const shownFor = local - group[0]!.s;
    const speaker = SPEAKERS[line.speaker];
    const pop = interpolate(shownFor, [0, 0.08, 0.16], [0.9, 1.04, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
    return (
      <div style={{ position: "absolute", left: 0, right: 0, top, display: "flex", justifyContent: "center", fontFamily: FONT }}>
        <div style={{ position: "relative", transform: `scale(${pop}) rotate(-1deg)`, maxWidth: 880 }}>
          <div
            style={{
              position: "absolute",
              left: 24,
              top: -40,
              padding: "6px 22px",
              borderRadius: 14,
              background: speaker.tag,
              color: speaker.ink,
              fontSize: 36,
              fontWeight: 800,
              transform: "rotate(-3deg)",
              boxShadow: "0 4px 10px rgba(0,0,0,0.2)",
            }}
          >
            {speaker.name}
          </div>
          <div
            style={{
              padding: "40px 46px 30px",
              borderRadius: 26,
              background: "#FFFFFF",
              color: "#1D1B33",
              fontSize: 66,
              fontWeight: 800,
              lineHeight: 1.12,
              textAlign: "center",
              boxShadow: "0 12px 30px rgba(0,0,0,0.28)",
            }}
          >
            {group.map((word, index) => (
              <span key={index} style={{ color: local >= word.s - 0.02 ? "#1D1B33" : "rgba(29,27,51,0.35)" }}>
                {index > 0 ? " " : ""}
                {word.w}
              </span>
            ))}
          </div>
        </div>
      </div>
    );
  }
  return null;
};

const Headline: React.FC<{ text: string; t: number; from: number; to: number; top?: number; size?: number }> = ({ text, t, from, to, top = 230, size = 80 }) => {
  if (t < from || t > to) return null;
  const opacity = Math.min(lerp(t, from, from + 0.15, 0, 1), lerp(t, to - 0.2, to, 1, 0));
  return (
    <div
      style={{
        position: "absolute",
        left: 70,
        right: 70,
        top,
        textAlign: "center",
        fontFamily: FONT,
        fontSize: size,
        fontWeight: 800,
        lineHeight: 1.1,
        color: "#FFFFFF",
        WebkitTextStroke: "14px #1D1B33",
        paintOrder: "stroke fill",
        textShadow: "0 8px 20px rgba(0,0,0,0.35)",
        opacity,
      }}
    >
      {text}
    </div>
  );
};

// ---------------------------------------------------------------------------------------------

export const Drama: React.FC<{ data: DramaData | null }> = ({ data }) => {
  const frame = useCurrentFrame();
  if (!data) return null;
  const t = frame / FPS;
  const shot = SHOTS.find((candidate) => t >= candidate.from && t < candidate.to) ?? SHOTS[SHOTS.length - 1]!;
  const at = (seconds: number) => Math.round(seconds * FPS);
  return (
    <AbsoluteFill style={{ background: "#000000" }}>
      <Shot id={shot.id} t={t} frame={frame} data={data} />
      <Headline text="Where does she go every night?" t={t} from={0} to={3.6} />
      <Headline text="The next night..." t={t} from={35.6} to={37.6} size={70} />
      {shot.id !== "endCard" && <Captions t={t} data={data} top={shot.id.startsWith("phone") ? 330 : 1300} />}

      {LINES.map((line) => {
        const staged = data.lines[line.id]!;
        return (
          <Sequence key={line.id} from={at(line.at)} durationInFrames={Math.ceil(staged.duration * FPS) + 2} layout="none">
            <Audio src={staticFile(staged.file)} />
          </Sequence>
        );
      })}
      {CUES.map((cue, index) => {
        const sound = data.sounds[cue.sound]!;
        return (
          <Sequence key={index} from={at(cue.at)} durationInFrames={Math.ceil(sound.duration * FPS) + 2} layout="none">
            <Audio src={staticFile(sound.file)} volume={cue.volume ?? 1} />
          </Sequence>
        );
      })}
      {BEDS.map((bed, index) => {
        const sound = data.sounds[bed.sound]!;
        const length = at(bed.to) - at(bed.from);
        const fade = at(bed.fade ?? 0.25);
        return (
          <Sequence key={index} from={at(bed.from)} durationInFrames={length} layout="none">
            <Audio
              src={staticFile(sound.file)}
              loop
              volume={(f) => (bed.volume ?? 1) * Math.min(1, f / Math.max(1, fade), (length - f) / Math.max(1, fade))}
            />
          </Sequence>
        );
      })}
    </AbsoluteFill>
  );
};

export const DRAMA_FRAMES = Math.round(DURATION * FPS);
