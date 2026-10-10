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
import { REEL_COLORS, REEL_FPS, REEL_FRAMES, REEL_LAYOUT, REEL_RISE, REEL_SCRIM, REEL_SIZE } from "../reel";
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
  const { locale, words, start, unknown, weeks, target, targetText, captions, headlines, beats, water, phone, shot, panel, creature, badge } = props;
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

  // The hook: the question and the number, until the plan takes the number into its card.
  const hookOut = 1 - ramp(frame, planIn, 8);
  const loopIn = ramp(frame, loopBack + 6, REEL_FRAMES - 1 - (loopBack + 6), inOut);
  const landed = frame >= b("landed");
  const landPop = landed && frame < loopBack ? 1 + 0.06 * (1 - ramp(frame, b("landed"), 8)) : 1;
  const numberText = spinning(start, unknown, frame, beats);
  const answerIn = ramp(frame, b("answer"), 8);
  // The question gives way to the answer; it comes back as the loop does.
  const hookOpacity = frame < loopBack ? 1 - answerIn : loopIn;

  // The number's flight into the Now card.
  const cardWidth = (WIDTH - 2 * L.margin - L.cardGap) / 2;
  // From the loop's way back, the number is the hook's again.
  const flight = frame >= loopBack ? 0 : ramp(frame, planIn, 12, inOut);
  const cardNumberSize = 104;
  const cardNumberY = L.cardsTop + L.cardsHeight * 0.5;
  const flightX = interpolate(flight, [0, 1], [WIDTH / 2, L.margin + 40]);
  const flightY = interpolate(flight, [0, 1], [L.hookNumberY, cardNumberY]);
  const flightSize = interpolate(flight, [0, 1], [L.hookNumberSize, cardNumberSize]);

  // The plan: on from planIn until the phone's shot.
  const planOpacity = ramp(frame, planIn, 8) * (1 - ramp(frame, tankIn - 6, 6));
  const greenIn = ramp(frame, planIn + 5, 12);
  const chartHeight = L.chartBottom - L.chartTop;
  const barGap = 16;
  const barWidth = (L.chartRight - L.chartLeft - barGap * (weeks.length - 1)) / weeks.length;
  const flash = frame >= b(`week${weeks.length}`) ? 1 - ramp(frame, b(`week${weeks.length}`) + 4, 14) : 0;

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
  const toOutro = ramp(frame, outro, 10, inOut);
  const leaving = ramp(frame, loopBack, 8);
  const creatureWidth = interpolate(toOutro, [0, 1], [L.endCreatureWidth, 360]);
  const creatureHeight = (creatureWidth * creature.spriteSize[1]) / creature.spriteSize[0];
  const creatureY = interpolate(toOutro, [0, 1], [L.endCreatureY, 560]) + 12 * Math.sin((2 * Math.PI * frame) / (1.6 * REEL_FPS));
  const creatureX = interpolate(swim, [0, 1], [-L.endCreatureWidth, WIDTH / 2]);
  const endWordsOpacity = endOpacity * (1 - toOutro);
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
      {/* The number, the hook's and then the Now card's on its way there. */}
      <div
        style={{
          position: "absolute",
          left: flightX,
          top: flightY,
          transform: `translate(${-50 * (1 - flight)}%, -50%) scale(${landPop})`,
          transformOrigin: "left center",
          fontSize: flightSize,
          fontWeight: 900,
          letterSpacing: "-0.04em",
          lineHeight: 1,
          fontVariantNumeric: "tabular-nums",
          whiteSpace: "nowrap",
          color: landed || frame >= loopBack ? (frame >= loopBack ? C.soft : C.white) : C.soft,
          textShadow: SHADOW,
          opacity: frame < loopBack ? (frame < tankIn - 6 ? 1 : 1 - ramp(frame, tankIn - 6, 6)) : loopIn,
        }}
      >
        {frame >= loopBack ? unknown : numberText}
      </div>
      <div style={{ position: "absolute", left: 0, width: WIDTH, top: L.hookNumberY + 170, textAlign: "center", opacity: answerIn * hookOut * (frame < loopBack ? 1 : 0) }}>
        <div style={{ fontSize: 56, fontWeight: 800 }}>{words.stepsADay}</div>
        <div style={{ fontSize: 34, fontWeight: 600, color: C.soft, marginTop: 14 }}>{words.example}</div>
      </div>

      {/* The plan: the two cards, the goal line and the weekly bars, and their captions. */}
      <div style={{ position: "absolute", inset: 0, opacity: planOpacity }}>
        <div style={{ position: "absolute", left: L.margin, top: L.cardsTop, width: cardWidth, height: L.cardsHeight, borderRadius: 40, background: C.card, padding: 40, boxSizing: "border-box" }}>
          <div style={{ fontSize: 38, fontWeight: 700, color: C.soft }}>{words.now}</div>
          <div style={{ position: "absolute", left: 40, bottom: 40, fontSize: 32, fontWeight: 700 }}>{words.stepsADay}</div>
        </div>
        <div
          style={{
            position: "absolute",
            left: L.margin + cardWidth + L.cardGap,
            top: L.cardsTop,
            width: cardWidth,
            height: L.cardsHeight,
            borderRadius: 40,
            background: C.cardGreen,
            color: C.green,
            padding: 40,
            boxSizing: "border-box",
            opacity: greenIn,
            transform: `translateX(${(1 - greenIn) * 80}px)`,
          }}
        >
          <div style={{ fontSize: 38, fontWeight: 700, whiteSpace: "nowrap" }}>{words.inWeeks}</div>
          <div style={{ position: "absolute", left: 40, top: L.cardsHeight * 0.5, transform: "translateY(-50%)", fontSize: cardNumberSize, fontWeight: 900, letterSpacing: "-0.04em", fontVariantNumeric: "tabular-nums", lineHeight: 1 }}>
            {targetText}
          </div>
          <div style={{ position: "absolute", left: 40, bottom: 40, fontSize: 32, fontWeight: 700 }}>{words.stepsADay}</div>
        </div>
        {/* The goal line, with its flash as the last week touches it. */}
        <div style={{ position: "absolute", left: L.chartLeft, width: L.chartRight - L.chartLeft, top: L.chartTop, borderTop: `6px dashed ${C.gold}` }} />
        <div style={{ position: "absolute", right: WIDTH - L.chartRight, top: L.chartTop - 56, fontSize: 36, fontWeight: 800, color: C.gold }}>{words.goal}</div>
        <div
          style={{
            position: "absolute",
            left: L.chartLeft,
            width: L.chartRight - L.chartLeft,
            top: L.chartTop - 9,
            height: 12,
            borderRadius: 12,
            background: C.gold,
            opacity: flash,
            boxShadow: `0 0 ${40 * flash}px ${16 * flash}px rgba(255, 212, 94, 0.6)`,
          }}
        />
        {weeks.map((goal, index) => {
          const rise = ramp(frame, b(`week${index + 1}`), Math.round(REEL_RISE * REEL_FPS));
          const height = (goal / target) * chartHeight;
          const last = index === weeks.length - 1;
          const left = L.chartLeft + index * (barWidth + barGap);
          return (
            <div key={index}>
              <div
                style={{
                  position: "absolute",
                  left,
                  width: barWidth,
                  top: L.chartBottom - height,
                  height,
                  borderRadius: "14px 14px 0 0",
                  border: "4px dashed rgba(255, 255, 255, 0.16)",
                  boxSizing: "border-box",
                  opacity: 1 - rise,
                }}
              />
              <div
                style={{
                  position: "absolute",
                  left,
                  width: barWidth,
                  top: L.chartBottom - height * rise,
                  height: height * rise,
                  borderRadius: "14px 14px 0 0",
                  background: last ? C.green : C.bar,
                }}
              />
              <div style={{ position: "absolute", left: left - 20, width: barWidth + 40, top: L.axisTop, textAlign: "center", fontSize: 30, fontWeight: 600, color: C.soft, whiteSpace: "nowrap" }}>
                {words.axis[index]}
              </div>
            </div>
          );
        })}
        <Captions texts={captions} frame={frame} top={L.captionTop} height={200} fontSize={L.captionSize} maxWidth={L.chartRight - L.margin} align="left" left={L.margin} />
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
