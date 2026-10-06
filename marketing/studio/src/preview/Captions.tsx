// The preview's captions: the screenshots' headline type over the app's own screen, each in the
// band its screen leaves clear of the app's words and the creature.

import type React from "react";
import { useEffect, useLayoutEffect, useRef, useState } from "react";
import { Artifact, Easing, interpolate, Sequence, useCurrentFrame, useDelayRender, useVideoConfig } from "remotion";
import { FIT_ARTIFACT, type FitReport } from "../fit";
import type { CaptionPlace } from "../timeline";
import type { DeviceFrameKind, StagedCaption } from "../types";
import { DISPLAY_COLORS, displayLine, Runs } from "../typography";

/** Where a screen leaves room for a caption, as shares of the frame's height. */
type Band = { readonly top: number; readonly bottom: number };

type CaptionLayout = {
  /** The captions' type size before fitting, as a share of the frame's width. */
  readonly fontSize: number;
  /** The widest a caption's line may run, as a share of the width. */
  readonly textWidth: number;
  /** Each screen's clear band, measured off the takes. */
  readonly places: Record<CaptionPlace, Band>;
};

/**
 * The bands, measured off the takes, as shares of the frame's height:
 *
 * - **tank**, the growing tank: from under the day line ("Day 5 · Sub-adult", which ends at 0.14
 *   on the iPhone and 0.11 on the iPad) to above the tallest creature the takes show, the giant
 *   squid's upright juvenile and the firefly's spread wings (from 0.32 and 0.34). The same band
 *   on every growing tank, so a caption that holds across the stage-ups' cuts stays put while the
 *   creatures change under it.
 * - **finished**, the finished tank: from under "Your betta has fully matured." (0.22 and 0.17)
 *   to above the grown betta, wherever it swims (from 0.40 and 0.35). Below the betta was tried
 *   first: on the iPhone it left the caption a hair above the stats.
 *
 * The iPhone's type starts from the screenshots' headline size, as a share of the width, so the
 * video reads as one set with the two screenshots beside it in search, and comes down from there
 * until every caption fits: "Grow a companion." sets it. The iPad's frame is wider for its height
 * and its screen holds far more room, so its type starts from a smaller share of a wider frame,
 * where every caption fits as it is.
 */
const CAPTION_LAYOUTS: Record<DeviceFrameKind, CaptionLayout> = {
  iphone: {
    fontSize: 0.112,
    textWidth: 0.86,
    places: { tank: { top: 0.155, bottom: 0.31 }, finished: { top: 0.25, bottom: 0.38 } },
  },
  ipad: {
    fontSize: 0.08,
    textWidth: 0.84,
    places: { tank: { top: 0.13, bottom: 0.32 }, finished: { top: 0.2, bottom: 0.34 } },
  },
};

/**
 * The headline's shadow, with a wide soft halo under it: a caption sits over moving water, light
 * rays and the stage-ups' glow, where a headline sits over still water.
 */
const CAPTION_SHADOW = "0 0.03em 0.18em rgba(0, 0, 0, 0.34), 0 0 0.7em rgba(0, 0, 0, 0.24)";

/** Frames a caption takes to come in, and to fade where it fades. */
const POP_FRAMES = 5;
const FADE_FRAMES = 4;

/**
 * Every caption of a preview, each over its frames. One type size for all of them, the largest
 * at which every caption fits its band and every line the width, so the captions read as one
 * voice from the first to the last rather than each set to its own length. A render reports that
 * size from its first frame (`FitReport`), so a language whose captions run long shows in the
 * numbers.
 */
export const Captions: React.FC<{ captions: readonly StagedCaption[]; device: DeviceFrameKind }> = ({ captions, device }) => {
  const { width, height } = useVideoConfig();
  const frame = useCurrentFrame();
  const layout = CAPTION_LAYOUTS[device];
  const base = width * layout.fontSize;
  const measure = useRef<HTMLDivElement>(null);
  const fontSize = useSharedSize(measure, captions, layout, base, width, height);
  // Once per render: an artifact's file name may be emitted on one frame only.
  const report: FitReport | null = fontSize === null || frame !== 0 ? null : { kind: "captions", fontSize, scale: fontSize / base };

  return (
    <>
      {report && <Artifact filename={FIT_ARTIFACT} content={JSON.stringify(report)} />}
      <MeasureLayer layerRef={measure} captions={captions} fontSize={base} />
      {fontSize !== null &&
        captions.map((caption) => (
          <Sequence key={caption.caption} from={caption.from} durationInFrames={caption.durationInFrames} name={caption.caption}>
            <Caption caption={caption} fontSize={fontSize} band={layout.places[caption.place]} />
          </Sequence>
        ))}
    </>
  );
};

/** Every caption's lines at the base size, hidden, for `useSharedSize` to measure, one block each. */
const MeasureLayer: React.FC<{
  layerRef: React.RefObject<HTMLDivElement | null>;
  captions: readonly StagedCaption[];
  fontSize: number;
}> = ({ layerRef, captions, fontSize }) => (
  <div ref={layerRef} aria-hidden style={{ position: "absolute", left: 0, top: 0, visibility: "hidden" }}>
    {captions.map((caption) => (
      <div key={caption.caption}>
        {caption.lines.map((line, index) => (
          <div key={index} style={{ ...displayLine(fontSize), width: "max-content" }}>
            <Runs line={line} highlight={DISPLAY_COLORS.highlight} />
          </div>
        ))}
      </div>
    ))}
  </div>
);

/**
 * The type size every caption fits at, measured once the fonts have loaded: the base size, scaled
 * down by the widest line against the width and by the tallest caption against its band. Holds
 * the render until it is known, so no frame is drawn at a size it then changes from.
 */
function useSharedSize(
  measure: React.RefObject<HTMLDivElement | null>,
  captions: readonly StagedCaption[],
  layout: CaptionLayout,
  base: number,
  width: number,
  height: number,
) {
  const { delayRender, continueRender } = useDelayRender();
  const [handle] = useState(() => delayRender("Fitting the captions to the frame"));
  const [size, setSize] = useState<number | null>(null);
  const released = useRef(false);
  const key = JSON.stringify([captions.map((caption) => [caption.lines, caption.place]), base, width, height]);

  useLayoutEffect(() => {
    let live = true;
    void document.fonts.ready.then(() => {
      const layer = measure.current;
      if (!live || layer === null) return;
      let scale = 1;
      captions.forEach((caption, index) => {
        const block = layer.children[index];
        const widths = Array.from(block?.children ?? [], (line) => (line as HTMLElement).offsetWidth);
        scale = Math.min(scale, (layout.textWidth * width) / Math.max(1, ...widths));
        const band = layout.places[caption.place];
        const tall = caption.lines.length * base * 1.06;
        scale = Math.min(scale, ((band.bottom - band.top) * height) / tall);
      });
      setSize(base * scale);
    });
    return () => {
      live = false;
    };
    // `key` stands for everything the measurement reads.
  }, [key, measure]);

  // Released once the captions at their size, and the report of it, are drawn: an effect runs
  // only after the render that drew them is committed.
  useEffect(() => {
    if (size === null || released.current) return;
    released.current = true;
    continueRender(handle);
  }, [size, continueRender, handle]);

  return size;
}

/**
 * One caption, centred in its band. It pops in - a fade and a slight grow, over five frames -
 * unless it is on the preview's first frame, which has to be whole when it autoplays muted; and
 * fades over four where it leaves on its own, rather than at a cut or under the caption that
 * follows.
 */
const Caption: React.FC<{ caption: StagedCaption; fontSize: number; band: Band }> = ({ caption, fontSize, band }) => {
  const frame = useCurrentFrame();
  const { height } = useVideoConfig();
  const clamp = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;
  // Counted from the frame before its first, so its first frame already shows it - half in - and
  // a caption that takes another's place never leaves a frame with none.
  const pop = caption.pops ? interpolate(frame + 1, [0, POP_FRAMES], [0, 1], { ...clamp, easing: Easing.out(Easing.cubic) }) : 1;
  const fade = caption.fades
    ? interpolate(frame, [caption.durationInFrames - FADE_FRAMES, caption.durationInFrames], [1, 0], clamp)
    : 1;

  return (
    <div
      style={{
        position: "absolute",
        left: 0,
        right: 0,
        top: band.top * height,
        height: (band.bottom - band.top) * height,
        display: "flex",
        flexDirection: "column",
        justifyContent: "center",
        alignItems: "center",
      }}
    >
      <div
        style={{
          textAlign: "center",
          color: DISPLAY_COLORS.color,
          textShadow: CAPTION_SHADOW,
          opacity: pop * fade,
          transform: `scale(${0.92 + 0.08 * pop})`,
        }}
      >
        {caption.lines.map((line, index) => (
          <div key={index} style={displayLine(fontSize)}>
            <Runs line={line} highlight={DISPLAY_COLORS.highlight} />
          </div>
        ))}
      </div>
    </div>
  );
};
