// The plan reel: the live water behind it all under the static ad's navy, the hook's spinning
// number, the plan's cards and weekly bars, the gold iPhone playing the take with its steps panel
// lifted out as a close-up, and the end card with Apple's badge. Every number and moment is
// resolved by the command line (cli/reel.ts); this only draws them. Everything is mounted for the
// whole reel and shown by opacity, so each fitted line measures itself once.

import type React from "react";
import { useEffect, useLayoutEffect, useRef, useState } from "react";
import { AbsoluteFill, Easing, Img, interpolate, OffthreadVideo, Sequence, staticFile, useCurrentFrame, useDelayRender } from "remotion";
import { capturePlacement, frameHeight, IPHONE, IPHONE_SCREEN } from "../devices/geometry";
import bezel from "../devices/iphone-bezel.png";
import { REEL_COLORS, REEL_FPS, REEL_FRAMES, REEL_LAYOUT, REEL_SCRIM, REEL_SIZE } from "../reel";
import type { ReelProps, ReelText, StagedClip, TextLine } from "../types";
import { displayLine, FONT_STACK, Runs } from "../typography";

const [WIDTH, HEIGHT] = REEL_SIZE;
const L = REEL_LAYOUT;
const C = REEL_COLORS;
const SHADOW = "0 0.03em 0.18em rgba(0, 0, 0, 0.34), 0 0 0.7em rgba(0, 0, 0, 0.24)";
const percent = (part: number, whole: number) => `${(part / whole) * 100}%`;
const clamp = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;
const out = Easing.out(Easing.cubic);
const inOut = Easing.inOut(Easing.cubic);
/** A plan step's crossfade, and a bar's rise: slow enough to read as calm, half a second or so. */
const STEP_FRAMES = 20;
const BAR_FRAMES = 18;

/** 0 to 1 over `[from, from + frames]`, eased. */
const ramp = (frame: number, from: number, frames: number, easing = out) => interpolate(frame, [from, from + frames], [0, 1], { ...clamp, easing });

/** Lines of display type, centred or left-aligned, scaled down as a whole when a line runs past `maxWidth`. */
const FitLines: React.FC<{
  lines: readonly TextLine[];
  fontSize: number;
  maxWidth: number;
  highlight: string;
  align?: "center" | "left";
  color?: string;
}> = ({ lines, fontSize, maxWidth, highlight, align = "center", color = C.white }) => {
  const { delayRender, continueRender } = useDelayRender();
  const [handle] = useState(() => delayRender("Fitting the reel's type"));
  const released = useRef(false);
  const measure = useRef<HTMLDivElement>(null);
  const [scale, setScale] = useState<number | null>(null);
  const key = JSON.stringify([lines, fontSize, maxWidth]);
  useLayoutEffect(() => {
    let live = true;
    void document.fonts.ready.then(() => {
      const box = measure.current;
      if (!live || box === null) return;
      const widths = Array.from(box.children, (line) => (line as HTMLElement).offsetWidth);
      setScale(Math.min(1, maxWidth / Math.max(1, ...widths)));
    });
    return () => {
      live = false;
    };
  }, [key, maxWidth]);
  useEffect(() => {
    if (scale === null || released.current) return;
    released.current = true;
    continueRender(handle);
  }, [scale, continueRender, handle]);
  return (
    <>
      <div ref={measure} aria-hidden style={{ position: "absolute", left: 0, top: 0, width: "max-content", visibility: "hidden" }}>
        {lines.map((line, index) => (
          <div key={index} style={{ ...displayLine(fontSize), width: "max-content" }}>
            <Runs line={line} highlight={highlight} />
          </div>
        ))}
      </div>
      <div style={{ textAlign: align, color, textShadow: SHADOW }}>
        {lines.map((line, index) => (
          <div key={index} style={displayLine(fontSize * (scale ?? 1))}>
            <Runs line={line} highlight={highlight} />
          </div>
        ))}
      </div>
    </>
  );
};

/** One line of plain words. */
const plainLine = (text: string): TextLine[] => [[{ text, highlight: false }]];

/** A clip in its sequence, fading in over what is under it. Its values are the app's own sRGB. */
const Clip: React.FC<{ clip: StagedClip; style: React.CSSProperties }> = ({ clip, style }) => {
  const frame = useCurrentFrame();
  const opacity = clip.fadeInFrames > 0 ? interpolate(frame, [0, clip.fadeInFrames], [1 / clip.fadeInFrames, 1], clamp) : 1;
  return <OffthreadVideo src={staticFile(clip.video)} trimBefore={clip.trimBefore} muted toneMapped={false} style={{ ...style, opacity }} />;
};

/** A caption group: each line set shown from its frame to the next's, popping in over a few frames. */
const Captions: React.FC<{
  texts: readonly ReelText[];
  frame: number;
  top: number;
  height: number;
  fontSize: number;
  maxWidth: number;
  align: "center" | "left";
  left: number;
}> = ({ texts, frame, top, height, fontSize, maxWidth, align, left }) => (
  <>
    {texts.map((text) => {
      const shown = frame >= text.from && frame < text.to;
      const pop = ramp(frame, text.from, 6);
      return (
        <div
          key={text.id}
          style={{
            position: "absolute",
            left,
            top,
            width: maxWidth,
            height,
            display: "flex",
            flexDirection: "column",
            justifyContent: align === "center" ? "center" : "flex-start",
            opacity: shown ? pop : 0,
            transform: `translateY(${(1 - pop) * 18}px)`,
          }}
        >
          <FitLines lines={text.lines} fontSize={fontSize} maxWidth={maxWidth} highlight={C.gold} align={align} />
        </div>
      );
    })}
  </>
);

/** The hook's number: every digit spinning, then landing left to right on the example. */
function spinning(start: string, unknown: string, frame: number, beats: ReelProps["beats"]): string {
  const spinStart = beats.spinStart as number;
  const landStart = beats.landStart as number;
  const landed = beats.landed as number;
  if (frame < spinStart) return unknown;
  if (frame >= landed) return start;
  const digits = [...start].map((character, index) => ({ character, index })).filter(({ character }) => /\p{Nd}/u.test(character));
  const chars = [...unknown];
  digits.forEach(({ character, index }, order) => {
    const lands = landStart + ((landed - landStart) * (order + 1)) / digits.length;
    if (frame >= lands) {
      chars[index] = character;
      return;
    }
    // A digit that changes every other frame, the same on every render.
    const tick = Math.floor(frame / 2);
    const hash = Math.abs(Math.sin(tick * 12.9898 + order * 78.233) * 43758.5453);
    chars[index] = String(Math.floor((hash - Math.floor(hash)) * 10));
  });
  return chars.join("");
}

export const PlanReel: React.FC<ReelProps> = (props) => {
  const { locale, words, start, unknown, weeks, target, planSteps, captions, headlines, beats, water, phone, shot, panel, creature, badge } = props;
  const frame = useCurrentFrame();
  const b = (name: string) => beats[name] as number;
  const planIn = b("planIn");
  const tankIn = b("tankIn");
  const endIn = b("endIn");
  const outro = b("outro");
  const loopBack = b("loopBack");

  // The navy over the water: darker under the type, lighter behind the phone.
  const scrim =
    frame < tankIn - 6
      ? REEL_SCRIM.text
      : frame < endIn
        ? interpolate(frame, [tankIn - 6, tankIn + 4], [REEL_SCRIM.text, REEL_SCRIM.phone], clamp)
        : interpolate(frame, [endIn, endIn + 8], [REEL_SCRIM.phone, REEL_SCRIM.text], clamp);

  // The hook: the question, then the number landing on the example, which then becomes the plan.
  // The answer clears just before the plan's headline comes in where it was, so the two never overlap.
  const hookOut = 1 - ramp(frame, planIn - 8, 8);
  const loopIn = ramp(frame, loopBack + 6, REEL_FRAMES - 1 - (loopBack + 6), inOut);
  const landed = frame >= b("landed");
  const landPop = landed && frame < loopBack ? 1 + 0.06 * (1 - ramp(frame, b("landed"), 8)) : 1;
  const answerIn = ramp(frame, b("answer"), 8);
  // The question gives way to the answer; it comes back as the loop does.
  const hookOpacity = frame < loopBack ? 1 - answerIn : loopIn;

  // The plan: one headline, and the hook's own number taking a few calm steps to the target -
  // never counting, which reads as noise - with its week under it and the bars beneath rising in
  // the same steps. Each step fades the number before it up and out while the next rises in.
  const lastWeek = weeks.length;
  const current = planSteps.reduce((found, step, index) => (frame >= step.frame ? index : found), -1);
  const step = planSteps[current];
  const previous = planSteps[current - 1];
  const change = step === undefined ? 1 : ramp(frame, step.frame, STEP_FRAMES, inOut);
  const goalStep = planSteps[planSteps.length - 1] as ReelProps["planSteps"][number];
  // Green once 8,000 has risen in, not while the number before it is still leaving.
  const atGoal = frame >= goalStep.frame + STEP_FRAMES / 2 && frame < loopBack;
  const planOpacity = ramp(frame, planIn, 8) * (1 - ramp(frame, tankIn - 6, 6));
  const chartWidth = L.chartRight - L.chartLeft;
  const chartHeight = L.chartBottom - L.chartTop;
  const barGap = 14;
  const barWidth = (chartWidth - barGap * (lastWeek - 1)) / lastWeek;
  const flash = frame >= goalStep.frame + STEP_FRAMES ? 1 - ramp(frame, goalStep.frame + STEP_FRAMES, 16) : 0;
  /** The frame a week's bar starts to rise: with the first step that reaches its week, a little after the bar before it. */
  const barStart = (index: number) => {
    const reaches = planSteps.findIndex((candidate) => candidate.week >= index + 1);
    const at = planSteps[reaches] as ReelProps["planSteps"][number];
    const first = (planSteps[reaches - 1]?.week ?? 0) + 1;
    return at.frame + (index + 1 - first) * 3;
  };
  const numberStyle = (color: string): React.CSSProperties => ({
    position: "absolute",
    left: WIDTH / 2,
    top: L.hookNumberY,
    fontSize: L.hookNumberSize,
    fontWeight: 900,
    letterSpacing: "-0.04em",
    lineHeight: 1,
    fontVariantNumeric: "tabular-nums",
    whiteSpace: "nowrap",
    color,
    textShadow: SHADOW,
  });

  // The phone's shot.
  const tankOpacity = ramp(frame, tankIn, 6) * (1 - ramp(frame, endIn - 4, 4));
  const phoneHeight = frameHeight("iphone", phone.width);
  const placement = capturePlacement("iphone", phone.width, shot.videoSize);
  const screen = { left: (IPHONE_SCREEN.left / IPHONE.width) * phone.width, top: (IPHONE_SCREEN.top / IPHONE.height) * phoneHeight };
  const lift = ramp(frame, tankIn + 6, 10, inOut);
  const closeScale = interpolate(lift, [0, 1], [1 / REEL_LAYOUT.panelZoom, 1]);

  // The end card and the outro.
  const endOpacity = ramp(frame, endIn, 6);
  const swim = ramp(frame, endIn, 18);
  // The end card's words clear before the outro comes in, so the two never overlap.
  const wordsOut = ramp(frame, outro, 5);
  const toOutro = ramp(frame, outro + 5, 10, inOut);
  const leaving = ramp(frame, loopBack, 8);
  const creatureWidth = interpolate(toOutro, [0, 1], [L.endCreatureWidth, 360]);
  const creatureHeight = (creatureWidth * creature.spriteSize[1]) / creature.spriteSize[0];
  const creatureY = interpolate(toOutro, [0, 1], [L.endCreatureY, 560]) + 12 * Math.sin((2 * Math.PI * frame) / (1.6 * REEL_FPS));
  const creatureX = interpolate(swim, [0, 1], [-L.endCreatureWidth, WIDTH / 2]);
  const endWordsOpacity = endOpacity * (1 - wordsOut);
  const outroOpacity = toOutro * (1 - leaving);
  // The pill grows back toward the hook's number as the loop comes round.
  const back = ramp(frame, loopBack, REEL_FRAMES - loopBack, inOut);
  const pillScale = interpolate(back, [0, 1], [1, 2.2]);
  const pillY = interpolate(back, [0, 1], [L.outroTop + 60, L.hookNumberY]);
  const pillOpacity = toOutro * (1 - ramp(frame, loopBack + 4, REEL_FRAMES - 1 - (loopBack + 4)));

  return (
    <AbsoluteFill lang={locale} style={{ fontFamily: FONT_STACK, background: REEL_SCRIM.navy, color: C.white }}>
      {/* The water, live, its last second crossfading into the second before its first. */}
      <Sequence from={water.main.from} durationInFrames={water.main.durationInFrames} name="water" layout="none">
        <Clip clip={water.main} style={{ position: "absolute", left: 0, top: 0, width: WIDTH, height: HEIGHT }} />
      </Sequence>
      <Sequence from={water.tail.from} durationInFrames={water.tail.durationInFrames} name="water loop" layout="none">
        <Clip clip={water.tail} style={{ position: "absolute", left: 0, top: 0, width: WIDTH, height: HEIGHT }} />
      </Sequence>
      <AbsoluteFill style={{ background: REEL_SCRIM.navy, opacity: scrim }} />

      {/* The hook. */}
      <div style={{ position: "absolute", left: 0, width: WIDTH, top: L.hookTop, opacity: hookOpacity }}>
        <div style={{ position: "absolute", left: (WIDTH - L.centredWidth) / 2, width: L.centredWidth, top: 0 }}>
          <FitLines lines={words.hook} fontSize={L.hookQuestionSize} maxWidth={L.centredWidth} highlight={C.gold} />
        </div>
      </div>
      <div style={{ position: "absolute", left: 0, width: WIDTH, top: L.hookTop + 30, display: "flex", justifyContent: "center", opacity: answerIn * hookOut * (frame < loopBack ? 1 : 0) }}>
        <div style={{ background: C.cardGreen, borderRadius: 999, padding: "22px 44px", transform: `scale(${0.9 + 0.1 * answerIn})` }}>
          <FitLines lines={words.answer} fontSize={58} maxWidth={L.centredWidth} highlight={C.green} />
        </div>
      </div>
      <div style={{ position: "absolute", left: 0, width: WIDTH, top: L.hookNumberY + 170, textAlign: "center", opacity: answerIn * (frame < tankIn - 6 ? 1 : 1 - ramp(frame, tankIn - 6, 6)) * (frame < loopBack ? 1 : 0) }}>
        <div style={{ fontSize: 56, fontWeight: 800, color: atGoal ? C.green : C.white }}>{words.stepsADay}</div>
        <div style={{ position: "relative", fontSize: 40, fontWeight: 700, marginTop: 14, height: 48 }}>
          {frame < planIn ? (
            <span style={{ color: C.soft, opacity: hookOut }}>{words.example}</span>
          ) : (
            <>
              {previous && previous.label !== "" ? (
                <div style={{ position: "absolute", inset: 0, color: C.soft, opacity: Math.max(0, 1 - 2 * change) }}>{previous.label}</div>
              ) : null}
              {/* The old label leaves in the first half of the step, the new one comes in in the second. */}
              {step ? (
                <div style={{ position: "absolute", inset: 0, color: step === goalStep ? C.green : C.soft, opacity: previous && previous.label !== "" ? Math.max(0, 2 * change - 1) : change }}>
                  {step.label}
                </div>
              ) : null}
            </>
          )}
        </div>
      </div>

      {/* The plan: its headline where the question was, and the bars under the number. */}
      <div style={{ position: "absolute", inset: 0, opacity: planOpacity }}>
        <Captions texts={captions} frame={frame} top={L.hookTop - 40} height={240} fontSize={L.planHeadlineSize} maxWidth={L.centredWidth} align="center" left={(WIDTH - L.centredWidth) / 2} />
        <div style={{ position: "absolute", left: L.chartLeft, width: chartWidth, top: L.chartTop, borderTop: `6px dashed ${C.gold}` }} />
        <div
          style={{
            position: "absolute",
            left: L.chartLeft,
            width: chartWidth,
            top: L.chartTop - 9,
            height: 12,
            borderRadius: 12,
            background: C.gold,
            opacity: flash,
            boxShadow: `0 0 ${40 * flash}px ${16 * flash}px rgba(255, 212, 94, 0.6)`,
          }}
        />
        {weeks.map((goal, index) => {
          const rise = ramp(frame, barStart(index), BAR_FRAMES, inOut);
          const height = (goal / target) * chartHeight;
          return (
            <div
              key={index}
              style={{
                position: "absolute",
                left: L.chartLeft + index * (barWidth + barGap),
                width: barWidth,
                top: L.chartBottom - height * rise,
                height: height * rise,
                borderRadius: "12px 12px 0 0",
                background: index === lastWeek - 1 ? C.green : C.bar,
              }}
            />
          );
        })}
      </div>

      {/* The number: the hook's, landing on the example, then stepping calmly up the plan. */}
      <div style={{ position: "absolute", inset: 0, opacity: frame < loopBack ? (frame < tankIn - 6 ? 1 : 1 - ramp(frame, tankIn - 6, 6)) : loopIn }}>
        {frame >= loopBack || frame < planIn || step === undefined ? (
          <div style={{ ...numberStyle(frame >= loopBack || !landed ? C.soft : C.white), transform: `translate(-50%, -50%) scale(${landPop})` }}>
            {frame >= loopBack ? unknown : spinning(start, unknown, frame, beats)}
          </div>
        ) : (
          <>
            {/* One after the other, never both: the number before leaves in the first half of the step, the next rises in the second. */}
            {previous && change < 0.5 ? (
              <div style={{ ...numberStyle(C.white), opacity: 1 - 2 * change, transform: `translate(-50%, calc(-50% - ${60 * change}px))` }}>{previous.text}</div>
            ) : null}
            <div
              style={{
                ...numberStyle(step === goalStep ? C.green : C.white),
                opacity: previous ? Math.max(0, 2 * change - 1) : 1,
                transform: `translate(-50%, calc(-50% + ${previous ? 30 * (1 - Math.max(0, 2 * change - 1)) : 0}px))`,
              }}
            >
              {step.text}
            </div>
          </>
        )}
      </div>
      {/* The phone's shot: its headlines, the phone playing the take, and the panel lifted out of it. */}
      <div style={{ position: "absolute", inset: 0, opacity: tankOpacity }}>
        <Captions
          texts={headlines}
          frame={frame}
          top={L.tankHeadlineTop}
          height={L.tankHeadlineBottom - L.tankHeadlineTop}
          fontSize={L.tankHeadlineSize}
          maxWidth={WIDTH - 2 * L.margin}
          align="center"
          left={L.margin}
        />
        <div style={{ position: "absolute", left: phone.left, top: phone.top, width: phone.width, height: phoneHeight, filter: "drop-shadow(0 30px 60px rgba(0, 0, 0, 0.35))" }}>
          <Img src={bezel} style={{ position: "absolute", inset: 0, width: "100%", height: "100%" }} />
          <div
            style={{
              position: "absolute",
              left: percent(IPHONE_SCREEN.left, IPHONE.width),
              top: percent(IPHONE_SCREEN.top, IPHONE.height),
              width: percent(IPHONE_SCREEN.width, IPHONE.width),
              height: percent(IPHONE_SCREEN.height, IPHONE.height),
              borderRadius: `${percent(IPHONE_SCREEN.cornerRadius, IPHONE_SCREEN.width)} / ${percent(IPHONE_SCREEN.cornerRadius, IPHONE_SCREEN.height)}`,
              overflow: "hidden",
              background: "#111",
            }}
          >
            <Sequence from={shot.from} durationInFrames={shot.durationInFrames} name="tank" layout="none">
              <Clip
                clip={shot}
                style={{
                  position: "absolute",
                  left: placement.left - screen.left,
                  top: placement.top - screen.top,
                  width: shot.videoSize[0] * placement.scale,
                  height: shot.videoSize[1] * placement.scale,
                }}
              />
            </Sequence>
          </div>
        </div>
        <div
          style={{
            position: "absolute",
            left: panel.left,
            top: panel.top,
            width: panel.crop.width * panel.scale,
            height: panel.crop.height * panel.scale,
            overflow: "hidden",
            borderRadius: panel.cornerRadius * panel.scale,
            transform: `scale(${closeScale})`,
            transformOrigin: `${panel.originX}px ${panel.originY}px`,
            boxShadow: `0 ${30 * lift}px ${60 * lift}px rgba(0, 0, 0, ${0.55 * lift})`,
          }}
        >
          <Sequence from={shot.from} durationInFrames={shot.durationInFrames} name="close-up" layout="none">
            <Clip
              clip={shot}
              style={{
                position: "absolute",
                left: -panel.crop.x * panel.scale,
                top: -panel.crop.y * panel.scale,
                width: shot.videoSize[0] * panel.scale,
                height: shot.videoSize[1] * panel.scale,
                maxWidth: "none",
              }}
            />
          </Sequence>
        </div>
      </div>

      {/* The end card: the creature swims in, the line, then the outro with the badge. */}
      <div style={{ position: "absolute", inset: 0, opacity: endOpacity * (frame >= endIn ? 1 : 0) }}>
        <Img
          src={staticFile(creature.sprite)}
          style={{
            position: "absolute",
            left: creatureX - creatureWidth / 2,
            top: creatureY - creatureHeight / 2,
            width: creatureWidth,
            height: creatureHeight,
            opacity: 1 - leaving,
            filter: "drop-shadow(0 20px 40px rgba(0, 0, 0, 0.35))",
          }}
        />
        <div style={{ position: "absolute", left: (WIDTH - L.centredWidth) / 2, width: L.centredWidth, top: L.endHeadlineTop, opacity: endWordsOpacity }}>
          <FitLines lines={words.endHeadline} fontSize={L.endHeadlineSize} maxWidth={L.centredWidth} highlight={C.gold} />
          <div style={{ marginTop: 34 }}>
            <FitLines lines={plainLine(words.endLine)} fontSize={L.endLineSize} maxWidth={L.centredWidth} highlight={C.gold} color={C.soft} />
          </div>
        </div>
        <div style={{ position: "absolute", left: (WIDTH - L.centredWidth) / 2, width: L.centredWidth, top: L.outroTop + 150, opacity: outroOpacity, textAlign: "center" }}>
          <div style={{ fontSize: 120, fontWeight: 900, letterSpacing: "-0.03em", lineHeight: 1, textShadow: SHADOW }}>Pixfin</div>
          <div style={{ marginTop: 24 }}>
            <FitLines lines={plainLine(words.tagline)} fontSize={40} maxWidth={L.centredWidth} highlight={C.gold} color={C.soft} />
          </div>
          <div style={{ marginTop: 40, display: "flex", justifyContent: "center" }}>
            {badge === null ? (
              <div
                style={{
                  height: L.badgeHeight,
                  width: L.badgeHeight * 3,
                  border: "4px dashed #FF3B6B",
                  borderRadius: 20,
                  display: "flex",
                  flexDirection: "column",
                  alignItems: "center",
                  justifyContent: "center",
                  fontSize: 24,
                  fontWeight: 800,
                  color: "#FF3B6B",
                  background: "rgba(0, 0, 0, 0.5)",
                }}
              >
                <div>BADGE PLACEHOLDER</div>
                <div style={{ fontSize: 18, fontWeight: 600 }}>Apple's App Store badge goes here</div>
              </div>
            ) : (
              <Img src={staticFile(badge)} style={{ height: L.badgeHeight, width: "auto" }} />
            )}
          </div>
        </div>
      </div>
      {/* The pill: from the outro until it grows back into the hook's number. */}
      <div
        style={{
          position: "absolute",
          left: 0,
          width: WIDTH,
          top: pillY,
          display: "flex",
          justifyContent: "center",
          transform: `translateY(-50%) scale(${pillScale})`,
          opacity: pillOpacity * (frame >= outro ? 1 : 0),
        }}
      >
        <div style={{ background: C.cardGreen, color: C.green, borderRadius: 999, padding: "18px 48px", fontSize: 64, fontWeight: 900, fontVariantNumeric: "tabular-nums", whiteSpace: "nowrap" }}>
          {words.pill}
        </div>
      </div>
    </AbsoluteFill>
  );
};
