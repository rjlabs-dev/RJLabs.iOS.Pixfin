// The display type the studio sets: the screenshots' headlines and the previews' captions are one
// style, so the video in search reads as one set with the two screenshots beside it.

import type React from "react";
import type { TextLine } from "./types";

/** System type, as on the device: SF on the Mac, with the system's own CJK fallbacks. */
export const FONT_STACK = `-apple-system, "SF Pro Display", "Helvetica Neue", Arial, sans-serif`;

/** White words with one warm phrase, which carries against every blue of the water. */
export const DISPLAY_COLORS = {
  color: "#FFFFFF",
  highlight: "#FFD45E",
} as const;

/**
 * One line of display type at `fontSize`: heavy, tight, and never wrapped by the browser. The copy
 * places every break; `keep-all` would keep a Japanese or Chinese word whole besides, were a line
 * ever let wrap, since CJK text otherwise breaks between any two characters.
 */
export const displayLine = (fontSize: number): React.CSSProperties => ({
  fontSize,
  fontWeight: 800,
  lineHeight: 1.06,
  letterSpacing: "-0.01em",
  whiteSpace: "nowrap",
  wordBreak: "keep-all",
});

/**
 * A line's runs, the highlighted ones in the highlight colour, and a line-final full-width mark
 * pulled in by its blank (`TextRun.trim`), so the line centres on its ink.
 */
export const Runs: React.FC<{ line: TextLine; highlight: string }> = ({ line, highlight }) => (
  <>
    {line.map((run, index) => {
      const trim = run.trim === undefined ? undefined : `-${run.trim}em`;
      return run.highlight || trim !== undefined ? (
        <span key={index} style={{ color: run.highlight ? highlight : undefined, marginRight: trim }}>
          {run.text}
        </span>
      ) : (
        <span key={index}>{run.text}</span>
      );
    })}
  </>
);
