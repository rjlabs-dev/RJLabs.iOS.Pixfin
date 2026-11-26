import type React from "react";
import { useEffect, useLayoutEffect, useRef, useState } from "react";
import { Artifact, useCurrentFrame, useDelayRender } from "remotion";
import { FIT_ARTIFACT, type FitReport } from "../fit";
import { COLORS } from "../look";
import type { InkMarkKind, TextLine } from "../types";
import { displayLine, Runs } from "../typography";

/**
 * A run the circle would ring is underlined instead once it is more than this many times as wide
 * as it is tall: a loose circle round a long phrase is a flat oval that reads as a box.
 */
const CIRCLE_MOST = 3.5;

/**
 * The hand-drawn teal mark round the highlighted run: an SVG stretched over the run's own box, so it
 * wraps that run whatever its words measure in a language. Its stroke is drawn at a fixed width
 * (`non-scaling-stroke`) in ems, so it scales with a headline that had to shrink. The two paths are
 * the approved mocks' own: a loose loop that overshoots where it closes, and two strokes, the
 * second shorter, under the run.
 */
export const InkMark: React.FC<{ kind: InkMarkKind; cjk?: boolean; children: React.ReactNode }> = ({ kind, cjk = false, children }) => {
  const stroke = { fill: "none", stroke: COLORS.mark, strokeLinecap: "round", vectorEffect: "non-scaling-stroke", strokeWidth: "0.06em" } as const;
  // Japanese and Chinese set no space round a word and fill the em box top to bottom, so there
  // the circled run is given room on each side and the loop is taller, clear of its neighbours.
  const svg: React.CSSProperties =
    kind === "circle" && cjk
      ? { position: "absolute", left: "-0.3em", top: "-0.26em", width: "calc(100% + 0.6em)", height: "calc(100% + 0.48em)", overflow: "visible" }
      : kind === "circle"
      ? { position: "absolute", left: "-0.36em", top: "-0.18em", width: "calc(100% + 0.68em)", height: "calc(100% + 0.32em)", overflow: "visible" }
      : { position: "absolute", left: "-0.04em", bottom: "-0.26em", width: "calc(100% + 0.08em)", height: "0.27em", overflow: "visible" };
  return (
    <span style={{ position: "relative", display: "inline-block", margin: kind === "circle" && cjk ? "0 0.24em" : undefined }}>
      {children}
      <svg viewBox="0 0 100 50" preserveAspectRatio="none" style={svg} aria-hidden>
        {kind === "circle" ? (
          <path d="M8 30 C 6 8, 70 2, 92 14 C 104 24, 80 46, 40 44 C 12 42, 2 30, 14 16 C 24 6, 60 4, 78 8" style={stroke} />
        ) : (
          <path d="M2 20 C 30 8, 70 6, 98 14 M10 34 C 40 22, 70 22, 90 28" style={stroke} />
        )}
      </svg>
    </span>
  );
};

export type HeadlineStyle = {
  /** The type size before fitting, in pixels. */
  readonly fontSize: number;
  /** The widest a line may run; a longer one scales the whole headline down to fit. */
  readonly maxWidth: number;
  readonly mark: InkMarkKind | null;
  /** Japanese or Chinese, whose circle needs room it doesn't between Latin words. */
  readonly cjk?: boolean;
};

/**
 * A headline the copy breaks into lines, centred, each line on one line: the browser never wraps
 * it, so a line too long for the canvas scales the headline down rather than breaking inside a
 * word. Measured from a hidden copy at the full size, which also measures the highlight, so the
 * circle that would be too long for it is an underline. A render reports how far it scaled
 * (`FitReport`).
 */
export const Headline: React.FC<{ lines: readonly TextLine[]; style: HeadlineStyle; report: boolean }> = ({ lines, style, report }) => {
  const { delayRender, continueRender } = useDelayRender();
  const [handle] = useState(() => delayRender("Fitting the headline to the canvas"));
  const released = useRef(false);
  const measure = useRef<HTMLDivElement>(null);
  const [fit, setFit] = useState<{ scale: number; mark: InkMarkKind | null } | null>(null);
  const layoutKey = JSON.stringify([lines, style.fontSize, style.maxWidth, style.mark]);

  useLayoutEffect(() => {
    let live = true;
    void document.fonts.ready.then(() => {
      const box = measure.current;
      if (!live || box === null) return;
      const widths = Array.from(box.children, (line) => (line as HTMLElement).offsetWidth);
      const highlight = box.querySelector<HTMLElement>("[data-highlight]");
      const long = highlight !== null && highlight.offsetWidth > CIRCLE_MOST * highlight.offsetHeight;
      setFit({
        scale: Math.min(1, style.maxWidth / Math.max(1, ...widths)),
        mark: style.mark === "circle" && long ? "underline" : style.mark,
      });
    });
    return () => {
      live = false;
    };
    // layoutKey stands for everything the measurement reads.
  }, [layoutKey, style.maxWidth, style.mark]);

  useEffect(() => {
    if (fit === null || released.current) return;
    released.current = true;
    continueRender(handle);
  }, [fit, continueRender, handle]);

  // Once per render: in a video an artifact's name may be emitted on one frame only.
  const frame = useCurrentFrame();
  const fitReport: FitReport | null = !report || fit === null || frame !== 0 ? null : { kind: "headline", scale: fit.scale };
  const mark = fit?.mark ?? null;

  return (
    <>
      <div ref={measure} aria-hidden style={{ position: "absolute", left: 0, top: 0, width: "max-content", visibility: "hidden" }}>
        {lines.map((line, index) => (
          <div key={index} style={{ ...displayLine(style.fontSize), width: "max-content" }}>
            <Runs line={line} />
          </div>
        ))}
      </div>
      <div style={{ textAlign: "center", color: COLORS.ink }}>
        {lines.map((line, index) => (
          <div
            key={index}
            style={{
              ...displayLine(style.fontSize * (fit?.scale ?? 1)),
              // An underline hangs below its line: a line under it is moved down clear of it.
              marginBottom: mark === "underline" && index < lines.length - 1 && line.some((run) => run.highlight) ? "0.2em" : undefined,
            }}
          >
            <Runs
              line={line}
              renderHighlight={(text, key) =>
                mark === null ? <span key={key}>{text}</span> : <InkMark key={key} kind={mark} cjk={style.cjk}>{text}</InkMark>
              }
            />
          </div>
        ))}
      </div>
      {fitReport && <Artifact filename={FIT_ARTIFACT} content={JSON.stringify(fitReport)} />}
    </>
  );
};
