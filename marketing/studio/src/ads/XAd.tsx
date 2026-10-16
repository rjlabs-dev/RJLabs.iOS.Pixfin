// The X static ads (src/ads.ts): three 1080 x 1080 images over the app's own water, each a
// headline, an answer drawn from the app's arithmetic, and one button, with the icon and name at
// the foot. Modelled on the walking-plan statics that have run longest on Meta: a chart to find
// yourself in (WalkFit), "walk this much and see what happens" with a character breaking out of
// the frame (Slimkit), and a day-by-day timeline (Joon).

import type React from "react";
import { AbsoluteFill, Img, staticFile } from "remotion";
import { AD_CHART_WEEKS, AD_COPY, AD_SIZE, type AdCopy, type AdStage } from "../ads";
import { Headline } from "../screenshot/Headline";
import type { AdChartRow, AdProps, StagedSprite } from "../types";
import { DISPLAY_COLORS, FONT_STACK } from "../typography";

const SHADOW = "0 0.03em 0.18em rgba(0, 0, 0, 0.35)";
const GOLD = DISPLAY_COLORS.highlight;
const INK = "#0B1E2C";
const MARGIN = 60;

const grouped = (value: number) => value.toLocaleString("en-US");

/** The ad's words, which must be there for its kind: the command line renders only those. */
function copyFor<Kind extends AdProps["kind"]>(lang: AdProps["lang"], kind: Kind) {
  const copy = AD_COPY[lang];
  const words = copy[kind];
  if (words === undefined) throw new Error(`no ${lang} words for the ${kind} ad`);
  return { copy, words: words as NonNullable<AdCopy[Kind]> };
}

const dayLabel = (copy: AdCopy, day: number) => copy.day.replace("{n}", String(day));

export const XAd: React.FC<AdProps> = (props) => (
  <AbsoluteFill lang={props.lang} style={{ fontFamily: FONT_STACK, background: "#000", color: "#FFFFFF", lineBreak: "strict" }}>
    <Img
      src={staticFile(props.water)}
      style={{ position: "absolute", inset: 0, width: "100%", height: "100%", objectFit: "cover", objectPosition: "50% 0%" }}
    />
    {/* Darkens the water under the words and the foot, never the middle where the art is. */}
    <AbsoluteFill
      style={{
        background:
          "linear-gradient(180deg, rgba(0,0,0,0.30) 0%, rgba(0,0,0,0.05) 28%, rgba(0,0,0,0.05) 70%, rgba(0,0,0,0.45) 100%)",
      }}
    />
    <div style={{ position: "absolute", left: MARGIN, right: MARGIN, top: 64 }}>
      <Headline
        lines={copyFor(props.lang, props.kind).words.headline}
        style={{ ...DISPLAY_COLORS, shadow: SHADOW, fontSize: 78, maxWidth: AD_SIZE - MARGIN * 2 }}
      />
    </div>
    {props.kind === "chart" && <ChartBody {...props} />}
    {props.kind === "growth" && <GrowthBody {...props} />}
    {props.kind === "timeline" && <TimelineBody {...props} />}
  </AbsoluteFill>
);

// MARK: The chart

const ChartBody: React.FC<AdProps> = (props) => {
  const { chart, target, sprites, icon } = props;
  const label = 168;
  const cell = (AD_SIZE - MARGIN * 2 - label) / AD_CHART_WEEKS;
  const rowHeight = 66;
  const { copy, words: text } = copyFor(props.lang, "chart");
  return (
    <>
      <div style={{ position: "absolute", left: MARGIN, top: 278, width: AD_SIZE - MARGIN * 2 }}>
        <div style={{ display: "flex", height: 44, alignItems: "center" }}>
          <div style={{ width: label, fontSize: 19, fontWeight: 700, opacity: 0.8, lineHeight: 1.1 }}>{text.rowsLabel}</div>
          {Array.from({ length: AD_CHART_WEEKS }, (_, week) => (
            <div key={week} style={{ width: cell, textAlign: "center", fontSize: 19, fontWeight: 700, opacity: 0.8 }}>
              {week === 0 ? `${text.weekLabel} 1` : week + 1}
            </div>
          ))}
        </div>
        {chart.map((row) => (
          <ChartRow key={row.average} row={row} target={target} label={label} cell={cell} height={rowHeight} />
        ))}
      </div>
      <div style={{ position: "absolute", left: MARGIN, top: 690, width: 660, fontSize: 27, fontWeight: 600, lineHeight: 1.3, textShadow: SHADOW }}>
        {text.note}
      </div>
      <Creature sprite={sprites.mature} style={{ position: "absolute", right: MARGIN - 10, top: 664, width: 300, height: 170 }} />
      <div style={{ position: "absolute", left: MARGIN, right: MARGIN, top: 868, fontSize: 15, opacity: 0.6 }}>{text.source}</div>
      <Foot button={text.button} icon={icon} tagline={copy.tagline} />
    </>
  );
};

const ChartRow: React.FC<{ row: AdChartRow; target: number; label: number; cell: number; height: number }> = ({
  row,
  target,
  label,
  cell,
  height,
}) => {
  const reached = row.goals.indexOf(target);
  return (
    <div style={{ display: "flex", height, alignItems: "center" }}>
      <div style={{ width: label, fontSize: 30, fontWeight: 800 }}>{grouped(row.average)}</div>
      {Array.from({ length: AD_CHART_WEEKS }, (_, week) => {
        const goal = row.goals[week] ?? target;
        const isReach = week === reached;
        const after = reached !== -1 && week > reached;
        return (
          <div key={week} style={{ width: cell, height: height - 8, padding: "0 3px" }}>
            <div
              style={{
                height: "100%",
                borderRadius: 10,
                display: "flex",
                alignItems: "center",
                justifyContent: "center",
                fontSize: 21,
                fontWeight: isReach ? 900 : 700,
                fontVariantNumeric: "tabular-nums",
                background: isReach ? GOLD : after ? "rgba(255,255,255,0.04)" : "rgba(255,255,255,0.13)",
                color: isReach ? INK : "#FFFFFF",
                opacity: after ? 0.35 : 1,
              }}
            >
              {grouped(goal)}
            </div>
          </div>
        );
      })}
    </div>
  );
};

// MARK: Walk and see what happens

/** The day each stage is reached at 5,000 a day on a first tank: 10,000 steps a stage. */
const GROWTH_DAYS: readonly { day: number; stage: AdStage | null }[] = [
  { day: 1, stage: "hatchling" },
  { day: 2, stage: "fry" },
  { day: 3, stage: null },
  { day: 4, stage: "juvenile" },
  { day: 5, stage: null },
  { day: 6, stage: "sub-adult" },
  { day: 7, stage: null },
  { day: 8, stage: "mature" },
];

const GrowthBody: React.FC<AdProps> = (props) => {
  const { sprites, icon } = props;
  const { copy, words: text } = copyFor(props.lang, "growth");
  const gap = 10;
  const width = (AD_SIZE - MARGIN * 2 - gap * 3) / 4;
  return (
    <>
      <div style={{ position: "absolute", left: MARGIN, right: MARGIN, top: 236, textAlign: "center", fontSize: 38, fontWeight: 800, color: GOLD, textShadow: SHADOW }}>
        {text.subhead}
      </div>
      <div style={{ position: "absolute", left: MARGIN, top: 306, display: "grid", gridTemplateColumns: `repeat(4, ${width}px)`, gap }}>
        {GROWTH_DAYS.map(({ day, stage }) => (
          <div
            key={day}
            style={{
              height: 150,
              borderRadius: 18,
              background: stage === "mature" ? "rgba(255,255,255,0.18)" : "rgba(255,255,255,0.10)",
              border: stage === "mature" ? `2px solid ${GOLD}` : "2px solid rgba(255,255,255,0.12)",
              padding: "12px 14px",
              position: "relative",
            }}
          >
            <div style={{ fontSize: 20, fontWeight: 700, opacity: 0.75 }}>
              {dayLabel(copy, day)}
            </div>
            {stage !== null && (
              <>
                <Creature sprite={sprites[stage]} style={{ position: "absolute", left: 14, right: 14, top: 40, height: 74 }} />
                <div style={{ position: "absolute", left: 14, bottom: 10, fontSize: 18, fontWeight: 700 }}>{copy.stageNames[stage]}</div>
              </>
            )}
          </div>
        ))}
      </div>
      {/* Grown Bubbles swims out of the calendar, the way Slimkit's walker breaks its frame. */}
      <Creature sprite={sprites.mature} style={{ position: "absolute", left: 6, top: 560, width: 520, height: 320 }} />
      <div style={{ position: "absolute", left: 540, right: MARGIN, top: 640, textShadow: SHADOW }}>
        {text.lines.map((line, index) => (
          <div key={index} style={{ fontSize: 31, fontWeight: line.highlight ? 800 : 600, color: line.highlight ? GOLD : "#FFFFFF", lineHeight: 1.22, marginBottom: 14, whiteSpace: "pre-line" }}>
            {line.text}
          </div>
        ))}
      </div>
      <Foot button={text.button} icon={icon} tagline={copy.tagline} />
    </>
  );
};

// MARK: The timeline

const TimelineBody: React.FC<AdProps> = (props) => {
  const { sprites, icon } = props;
  const { copy, words: text } = copyFor(props.lang, "timeline");
  const top = 270;
  const step = 142;
  return (
    <>
      {text.rows.map((row, index) => (
        <div key={row.day} style={{ position: "absolute", left: MARGIN, right: MARGIN, top: top + index * step, height: 120, display: "flex", alignItems: "center" }}>
          <div
            style={{
              width: 264,
              height: 120,
              flexShrink: 0,
              borderRadius: 22,
              background: row.stage === "mature" ? "rgba(255,255,255,0.18)" : "rgba(255,255,255,0.12)",
              border: row.stage === "mature" ? `2px solid ${GOLD}` : "2px solid rgba(255,255,255,0.14)",
              position: "relative",
            }}
          >
            <Creature sprite={sprites[row.stage]} style={{ position: "absolute", inset: "12px 18px" }} />
          </div>
          <div style={{ marginLeft: 36, textShadow: SHADOW }}>
            <div style={{ fontSize: 38, fontWeight: 800 }}>
              <span style={{ color: GOLD }}>{dayLabel(copy, row.day)}</span> · {row.title}
            </div>
            <div style={{ fontSize: 27, fontWeight: 600, opacity: 0.85, marginTop: 6 }}>
              {copy.stageNames[row.stage]}. {row.detail}
            </div>
          </div>
        </div>
      ))}
      <div style={{ position: "absolute", left: MARGIN, right: MARGIN, top: 840, textAlign: "center", fontSize: 27, fontWeight: 700, textShadow: SHADOW }}>
        {text.footnote}
      </div>
      <Foot button={text.button} icon={icon} tagline={copy.tagline} />
    </>
  );
};

// MARK: Shared pieces

/** A sprite fitted inside its box at its own aspect, never past its own pixels. */
const Creature: React.FC<{ sprite: StagedSprite | undefined; style: React.CSSProperties }> = ({ sprite, style }) =>
  sprite === undefined ? null : (
    <div style={{ ...style, display: "flex", alignItems: "center", justifyContent: "center" }}>
      <Img
        src={staticFile(sprite.file)}
        style={{ width: "100%", height: "100%", objectFit: "contain" }}
      />
    </div>
  );

/** The icon, the name and the tagline on the left; the one button on the right. */
const Foot: React.FC<{ button: string; icon: readonly string[]; tagline: string }> = ({ button, icon, tagline }) => {
  return (
    <div style={{ position: "absolute", left: MARGIN, right: MARGIN, bottom: 52, height: 92, display: "flex", alignItems: "center", justifyContent: "space-between" }}>
      <IconAndName icon={icon} tagline={tagline} />
      <div
        style={{
          height: 84,
          padding: "0 40px",
          borderRadius: 42,
          background: GOLD,
          color: INK,
          fontSize: 32,
          fontWeight: 900,
          letterSpacing: "0.02em",
          display: "flex",
          alignItems: "center",
          boxShadow: "0 8px 24px rgba(0,0,0,0.35)",
        }}
      >
        {button}
      </div>
    </div>
  );
};

const IconAndName: React.FC<{ icon: readonly string[]; tagline: string }> = ({ icon, tagline }) => (
  <div style={{ display: "flex", alignItems: "center", gap: 18 }}>
    <div style={{ width: 84, height: 84, borderRadius: 19, overflow: "hidden", position: "relative", boxShadow: "0 6px 18px rgba(0,0,0,0.35)" }}>
      {icon.map((layer) => (
        <Img key={layer} src={staticFile(layer)} style={{ position: "absolute", inset: 0, width: "100%", height: "100%" }} />
      ))}
    </div>
    <div style={{ textShadow: SHADOW }}>
      <div style={{ fontSize: 34, fontWeight: 800 }}>Pixfin</div>
      <div style={{ fontSize: 21, fontWeight: 600, opacity: 0.8 }}>{tagline}</div>
    </div>
  </div>
);
