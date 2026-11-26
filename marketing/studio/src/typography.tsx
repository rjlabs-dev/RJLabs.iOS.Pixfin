// The display type the studio sets: the screenshots' and the header's headlines.

import type React from "react";
import { COLORS } from "./look";
import type { TextLine } from "./types";

/**
 * One line of display type at `fontSize`: SF Pro Rounded bold, tight, and never wrapped by the
 * browser. The copy places every break; `keep-all` would keep a Japanese or Chinese word whole
 * besides, were a line ever let wrap, since CJK text otherwise breaks between any two characters.
 */
export const displayLine = (fontSize: number): React.CSSProperties => ({
  fontSize,
  fontWeight: 700,
  lineHeight: 1.06,
  letterSpacing: "-0.01em",
  whiteSpace: "nowrap",
  wordBreak: "keep-all",
});

/**
 * A line's runs: the highlight in a span of its own (its ink mark is drawn round it, see
 * InkMark), the aside small, italic and teal, and a line-final full-width mark pulled in by its
 * blank (`TextRun.trim`), so the line centres on its ink.
 */
export const Runs: React.FC<{ line: TextLine; renderHighlight?: (text: string, key: number) => React.ReactNode }> = ({
  line,
  renderHighlight,
}) => (
  <>
    {line.map((run, index) => {
      const marginRight = run.trim === undefined ? undefined : `-${run.trim}em`;
      if (run.highlight && renderHighlight) return renderHighlight(run.text, index);
      if (run.aside) {
        return (
          <span
            key={index}
            style={{ fontSize: "0.38em", fontStyle: "italic", fontWeight: 500, color: COLORS.aside, letterSpacing: 0, marginRight }}
          >
            {run.text}
          </span>
        );
      }
      return (
        <span key={index} data-highlight={run.highlight ? "" : undefined} style={{ marginRight }}>
          {run.text}
        </span>
      );
    })}
  </>
);
