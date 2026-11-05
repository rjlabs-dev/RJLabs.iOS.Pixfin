import type React from "react";
import { useEffect, useLayoutEffect, useRef, useState } from "react";
import { Artifact, useCurrentFrame, useDelayRender } from "remotion";
import { FIT_ARTIFACT, type FitReport } from "../fit";
import type { TextLine } from "../types";
import { displayLine, Runs } from "../typography";

export type HeadlineStyle = {
  /** The type size before fitting, in pixels. */
  readonly fontSize: number;
  /** The widest a line may run; a longer one scales the whole headline down to fit. */
  readonly maxWidth: number;
  readonly color: string;
  readonly highlight: string;
  /** Lifts the type off moving water. */
  readonly shadow: string;
  readonly align?: "left" | "center";
};

/**
 * A headline the copy breaks into lines, centred, each line on one line: the browser never
 * wraps it, so a line too long for the canvas scales the headline down rather than breaking
 * inside a word. Measured from a hidden copy at the full size, so fitting never feeds back
 * on itself. A render reports how far it scaled (`FitReport`), so a language whose copy runs
 * long shows in the numbers rather than only in the pictures.
 */
export const Headline: React.FC<{ lines: readonly TextLine[]; style: HeadlineStyle }> = ({ lines, style }) => {
  const { delayRender, continueRender } = useDelayRender();
  const [handle] = useState(() => delayRender("Fitting the headline to the canvas"));
  const released = useRef(false);
  const measure = useRef<HTMLDivElement>(null);
  const [scale, setScale] = useState<number | null>(null);
  const layoutKey = JSON.stringify([lines, style.fontSize, style.maxWidth]);

  useLayoutEffect(() => {
    let live = true;
    void document.fonts.ready.then(() => {
      const box = measure.current;
      if (!live || box === null) return;
      const widths = Array.from(box.children, (line) => (line as HTMLElement).offsetWidth);
      setScale(Math.min(1, style.maxWidth / Math.max(1, ...widths)));
    });
    return () => {
      live = false;
    };
    // layoutKey stands for everything the measurement reads.
  }, [layoutKey, style.maxWidth]);

  // Released once the fitted headline, and the report of its fit, are drawn: an effect runs only
  // after the render that drew them is committed.
  useEffect(() => {
    if (scale === null || released.current) return;
    released.current = true;
    continueRender(handle);
  }, [scale, continueRender, handle]);

  // Once per render: in a video an artifact's name may be emitted on one frame only.
  const frame = useCurrentFrame();
  const report: FitReport | null = scale === null || frame !== 0 ? null : { kind: "headline", scale };

  return (
    <>
      <div
        ref={measure}
        aria-hidden
        style={{ position: "absolute", left: 0, top: 0, width: "max-content", visibility: "hidden" }}
      >
        {lines.map((line, index) => (
          <div key={index} style={{ ...displayLine(style.fontSize), width: "max-content" }}>
            <Runs line={line} highlight={style.highlight} />
          </div>
        ))}
      </div>
      <div style={{ textAlign: style.align ?? "center", color: style.color, textShadow: style.shadow }}>
        {lines.map((line, index) => (
          <div key={index} style={displayLine(style.fontSize * (scale ?? 1))}>
            <Runs line={line} highlight={style.highlight} />
          </div>
        ))}
      </div>
      {report && <Artifact filename={FIT_ARTIFACT} content={JSON.stringify(report)} />}
    </>
  );
};
