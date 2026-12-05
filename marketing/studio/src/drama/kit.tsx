// What every drama short shares: the frame, the camera, the captions and headlines, the end card
// and the soundtrack mixer. An episode supplies its script (who speaks when, the shots, the sound
// cues) and a component that draws each shot; `EpisodeView` puts them together.

import type React from "react";
import { AbsoluteFill, Audio, Easing, Img, interpolate, Sequence, staticFile, useCurrentFrame } from "remotion";
import { Pixfin } from "../diver/Pixfin";
import type { PixfinFace, StagedImage } from "../types";
import { blinking, type Pose } from "./Person";

export const FPS = 30;
export const WIDTH = 1080;
export const HEIGHT = 1920;
export const FONT = `"SF Pro Rounded", -apple-system, "Helvetica Neue", sans-serif`;

/**
 * TikTok and Reels cover the bottom fifth with the caption and the right edge with their buttons:
 * captions sit above this line and stay narrow enough to clear the buttons.
 */
export const SAFE_BOTTOM = 1500;
const CAPTION_WIDTH = 800;

export type Word = { w: string; s: number; e: number };
export type DramaData = {
  lines: Record<string, { file: string; duration: number; words: Word[]; envelope: number[] }>;
  sounds: Record<string, { file: string; duration: number }>;
  art: Record<string, StagedImage>;
};

export type SpeakerStyle = { readonly name: string; readonly tag: string; readonly ink: string };
export type Line = { readonly id: string; readonly speaker: string; readonly at: number };
export type ShotSpan = { readonly id: string; readonly from: number; readonly to: number };
export type Cue = { readonly sound: string; readonly at: number; readonly volume?: number };
export type Bed = { readonly sound: string; readonly from: number; readonly to: number; readonly volume?: number; readonly fade?: number };
export type HeadlineSpec = { readonly text: string; readonly from: number; readonly to: number; readonly size?: number };

export type ShotProps = {
  readonly id: string;
  readonly t: number;
  readonly frame: number;
  readonly data: DramaData;
  /** How open a speaker's mouth is now. */
  readonly talk: (speaker: string) => number;
};

export type Episode = {
  /** Its folder under drama/ and in the staged public folder. */
  readonly slug: string;
  readonly composition: string;
  readonly duration: number;
  readonly speakers: Record<string, SpeakerStyle>;
  /** Each line's file (drama/<slug>/voices/<id>.mp3) and when it starts. */
  readonly lines: readonly Line[];
  readonly shots: readonly ShotSpan[];
  /** One-shot sounds, only for what is seen happening. */
  readonly cues: readonly Cue[];
  /** The ambience under each stretch, looped, faded in and out over `fade` seconds. */
  readonly beds: readonly Bed[];
  readonly headlines: readonly HeadlineSpec[];
  /** Where a shot's captions go; null for none. */
  readonly captionTop: (shot: string) => number | null;
  readonly Shot: React.FC<ShotProps>;
};

export const ease = Easing.bezier(0.33, 0, 0.2, 1);
export const lerp = (t: number, from: number, to: number, a: number, b: number, easing = ease) =>
  interpolate(t, [from, to], [a, b], { extrapolateLeft: "clamp", extrapolateRight: "clamp", easing });

/** How open a speaker's mouth is at `t`: the loudness of their line under way, if any. */
export function voiceLevel(data: DramaData, lines: readonly Line[], speaker: string, t: number): number {
  for (const line of lines) {
    if (line.speaker !== speaker) continue;
    const staged = data.lines[line.id];
    if (!staged || t < line.at || t > line.at + staged.duration) continue;
    const index = Math.floor((t - line.at) * FPS);
    const level = ((staged.envelope[index] ?? 0) + (staged.envelope[index + 1] ?? 0)) / 2;
    return Math.min(1, Math.max(0, (level - 0.12) * 1.5));
  }
  return 0;
}

export const pixfinFace = (level: number): PixfinFace => (level > 0.25 ? "cheering" : "happy");

export type Camera = { x: number; y: number; z: number };

/** A set seen through a camera: its world drawn so that (x, y) sits mid-frame at zoom z. */
export const World: React.FC<{ camera: Camera; blur?: number; width: number; height: number; svg: React.ReactNode; overlay?: React.ReactNode; filter?: string }> = ({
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
export const shake = (t: number, at: number, length: number, strength: number) => {
  const since = t - at;
  if (since < 0 || since > length) return { x: 0, y: 0 };
  const fade = 1 - since / length;
  return { x: Math.sin(since * 90) * strength * fade, y: Math.cos(since * 77) * strength * fade };
};

export const withBlink = (pose: Pose, frame: number, seed: number): Pose =>
  blinking(frame, seed) && (pose.eyes === undefined || pose.eyes === "open" || pose.eyes === "narrow" || pose.eyes === "wide") ? { ...pose, eyes: "closed" } : pose;

// ---------------------------------------------------------------------------------------------

/**
 * The closing card: the promise, the app on a phone, the icon and name, and Pixfin waving beside
 * the phone. Everything stays clear of the platform's caption and buttons.
 */
export const EndCard: React.FC<{ t: number; from: number; data: DramaData; talk: number }> = ({ t, from, data, talk }) => {
  const since = t - from;
  const rise = (delay: number) => ({
    opacity: lerp(since, delay, delay + 0.3, 0, 1),
    transform: `translateY(${lerp(since, delay, delay + 0.4, 40, 0)}px)`,
  });
  const capture = data.art.capture!;
  const phoneWidth = 380;
  const phoneLeft = WIDTH / 2 - phoneWidth / 2 + 60;
  const screenHeight = (phoneWidth - 24) * (capture.size[1] / capture.size[0]);
  return (
    <AbsoluteFill style={{ background: "linear-gradient(#DCEFF6, #BFE3F0)", fontFamily: FONT, color: "#10243A" }}>
      <div style={{ position: "absolute", top: 200, width: "100%", textAlign: "center", fontSize: 88, fontWeight: 800, lineHeight: 1.05, ...rise(0) }}>
        Grow a creature
        <br />
        <span style={{ color: "#1FA3A8" }}>just by walking</span>
      </div>
      <div
        style={{
          position: "absolute",
          left: phoneLeft,
          top: 430,
          width: phoneWidth,
          height: screenHeight + 24,
          borderRadius: 64,
          background: "#FFFFFF",
          boxShadow: "0 30px 80px rgba(16,36,58,0.25)",
          ...rise(0.15),
        }}
      >
        <Img src={staticFile(capture.image)} style={{ position: "absolute", left: 12, top: 12, width: phoneWidth - 24, borderRadius: 54 }} />
      </div>
      <div style={{ position: "absolute", left: 0, right: 0, top: 1270, display: "flex", justifyContent: "center", alignItems: "center", gap: 28, ...rise(0.4) }}>
        <Img src={staticFile(data.art.icon!.image)} style={{ width: 132, height: 132, borderRadius: 30, boxShadow: "0 10px 30px rgba(16,36,58,0.25)" }} />
        <div>
          <div style={{ fontSize: 70, fontWeight: 800 }}>Pixfin</div>
          <div style={{ fontSize: 38, fontWeight: 600, opacity: 0.75 }}>On the App Store</div>
        </div>
      </div>
      <div style={{ position: "absolute", left: 0, top: 0, width: WIDTH, height: HEIGHT, opacity: lerp(since, 0.6, 0.9, 0, 1) }}>
        <Pixfin
          body={data.art["diver-body"]!}
          arm={data.art["diver-arm"]!}
          centerX={phoneLeft - 110}
          top={lerp(since, 0.6, 1.0, 1100, 820, Easing.out(Easing.back(1.4))) + Math.sin(t * 2.4) * 8}
          width={250}
          leftAngle={-130}
          rightAngle={20 + Math.sin(t * 7) * 18}
          face={pixfinFace(talk)}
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

const Captions: React.FC<{ t: number; data: DramaData; episode: Episode; top: number }> = ({ t, data, episode, top }) => {
  for (const line of episode.lines) {
    const staged = data.lines[line.id];
    if (!staged) continue;
    const local = t - line.at;
    const last = staged.words[staged.words.length - 1];
    if (local < (staged.words[0]?.s ?? 0) - 0.05 || last === undefined || local > last.e + 0.35) continue;
    // The hold after the last word never crosses a cut.
    const endShot = episode.shots.find((shot) => line.at + last.e >= shot.from && line.at + last.e < shot.to);
    if (endShot && t >= endShot.to) continue;
    const groups = chunks(staged.words);
    const group = groups.findLast((candidate) => candidate[0]!.s - 0.05 <= local) ?? groups[0]!;
    const shownFor = local - group[0]!.s;
    const speaker = episode.speakers[line.speaker]!;
    const pop = interpolate(shownFor, [0, 0.08, 0.16], [0.9, 1.04, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
    return (
      <div style={{ position: "absolute", left: 0, right: 0, top, display: "flex", justifyContent: "center", fontFamily: FONT }}>
        <div style={{ position: "relative", transform: `scale(${pop}) rotate(-1deg)`, maxWidth: CAPTION_WIDTH }}>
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
              padding: "40px 44px 30px",
              borderRadius: 26,
              background: "#FFFFFF",
              color: "#1D1B33",
              fontSize: 64,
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

const Headline: React.FC<{ spec: HeadlineSpec; t: number }> = ({ spec, t }) => {
  const { text, from, to, size = 80 } = spec;
  if (t < from || t > to) return null;
  const opacity = Math.min(lerp(t, from, from + 0.15, 0, 1), lerp(t, to - 0.2, to, 1, 0));
  return (
    <div
      style={{
        position: "absolute",
        left: 80,
        right: 80,
        top: 230,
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

/** An episode, whole: the shot under way, its headline and captions, and the mix beneath. */
export const EpisodeView: React.FC<{ episode: Episode; data: DramaData | null }> = ({ episode, data }) => {
  const frame = useCurrentFrame();
  if (!data) return null;
  const t = frame / FPS;
  const shot = episode.shots.find((candidate) => t >= candidate.from && t < candidate.to) ?? episode.shots[episode.shots.length - 1]!;
  const at = (seconds: number) => Math.round(seconds * FPS);
  const talk = (speaker: string) => voiceLevel(data, episode.lines, speaker, t);
  const captionTop = episode.captionTop(shot.id);
  return (
    <AbsoluteFill style={{ background: "#000000" }}>
      <episode.Shot id={shot.id} t={t} frame={frame} data={data} talk={talk} />
      {episode.headlines.map((spec) => (
        <Headline key={spec.text} spec={spec} t={t} />
      ))}
      {captionTop !== null && <Captions t={t} data={data} episode={episode} top={captionTop} />}

      {episode.lines.map((line) => {
        const staged = data.lines[line.id]!;
        return (
          <Sequence key={line.id} from={at(line.at)} durationInFrames={Math.ceil(staged.duration * FPS) + 2} layout="none">
            <Audio src={staticFile(staged.file)} />
          </Sequence>
        );
      })}
      {episode.cues.map((cue, index) => {
        const sound = data.sounds[cue.sound]!;
        return (
          <Sequence key={index} from={at(cue.at)} durationInFrames={Math.ceil(sound.duration * FPS) + 2} layout="none">
            <Audio src={staticFile(sound.file)} volume={cue.volume ?? 1} />
          </Sequence>
        );
      })}
      {episode.beds.map((bed, index) => {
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
