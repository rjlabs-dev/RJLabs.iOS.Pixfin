// The App Store search asset: the open water, the gold iPhone playing the takes, the creatures and
// the payoff card over them, and the caption. Every frame's pose is resolved by the command line
// (cli/search.ts); this only draws them.

import type React from "react";
import { AbsoluteFill, Html5Audio, Img, interpolate, OffthreadVideo, Sequence, staticFile, useCurrentFrame } from "remotion";
import { capturePlacement, frameHeight, IPHONE, IPHONE_SCREEN } from "../devices/geometry";
import bezel from "../devices/iphone-bezel.png";
import { Headline } from "../screenshot/Headline";
import type { SearchLayer, SearchProps, StagedClip } from "../types";
import { DISPLAY_COLORS, FONT_STACK } from "../typography";

const percent = (part: number, whole: number) => `${(part / whole) * 100}%`;

/** A clip in its sequence, fading in over what is under it. Its values are the app's own sRGB. */
const Clip: React.FC<{ clip: StagedClip; style: React.CSSProperties }> = ({ clip, style }) => {
  const frame = useCurrentFrame();
  const opacity = clip.fadeInFrames > 0 ? interpolate(frame, [0, clip.fadeInFrames], [0, 1], { extrapolateRight: "clamp" }) : 1;
  return (
    <OffthreadVideo src={staticFile(clip.video)} trimBefore={clip.trimBefore} muted toneMapped={false} style={{ ...style, opacity }} />
  );
};

/** The phone: the bezel, and the takes on its screen, placed as a screenshot's capture is. */
const Phone: React.FC<{ phone: SearchProps["phone"]; shots: readonly StagedClip[] }> = ({ phone, shots }) => {
  const height = frameHeight("iphone", phone.width);
  const size = shots[0]?.videoSize ?? [1320, 2868];
  const placement = capturePlacement("iphone", phone.width, size);
  const screen = {
    left: (IPHONE_SCREEN.left / IPHONE.width) * phone.width,
    top: (IPHONE_SCREEN.top / IPHONE.height) * height,
  };
  return (
    <div
      style={{
        position: "absolute",
        left: phone.left,
        top: phone.top,
        width: phone.width,
        height,
        filter: "drop-shadow(0 30px 60px rgba(0, 0, 0, 0.35))",
      }}
    >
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
        {shots.map((shot) => (
          <Sequence key={shot.name} from={shot.from} durationInFrames={shot.durationInFrames} name={shot.name} layout="none">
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
        ))}
      </div>
    </div>
  );
};

/** An image drawn at its pose on this frame, or nothing on a frame it has no pose for. */
const Layer: React.FC<{ layer: SearchLayer }> = ({ layer }) => {
  const frame = useCurrentFrame();
  const first = layer.poses[0]?.frame ?? 0;
  const pose = layer.poses[frame - first];
  if (pose === undefined || pose.frame !== frame || pose.opacity <= 0) return null;
  const scale = pose.width / layer.crop.width;
  const width = layer.crop.width * scale;
  const height = layer.crop.height * scale * pose.squash;
  return (
    <div
      style={{
        position: "absolute",
        left: pose.x - width / 2,
        top: pose.y - height / 2,
        width,
        height,
        overflow: "hidden",
        borderRadius: layer.cornerRadius * scale,
        opacity: pose.opacity,
        transform: `rotate(${pose.rotation}rad)`,
        boxShadow: layer.lifted ? "0 18px 48px rgba(0, 0, 0, 0.38)" : undefined,
      }}
    >
      <Img
        src={staticFile(layer.image)}
        style={{
          position: "absolute",
          left: -layer.crop.x * scale,
          top: -layer.crop.y * scale * pose.squash,
          width: layer.imageSize[0] * scale,
          height: layer.imageSize[1] * scale * pose.squash,
          maxWidth: "none",
        }}
      />
    </div>
  );
};

export const SearchResults: React.FC<SearchProps> = ({ locale, phone, shots, water, layers, caption, audio }) => {
  const frame = useCurrentFrame();
  return (
    <AbsoluteFill lang={locale} style={{ fontFamily: FONT_STACK, background: "#000" }}>
      {water.map((stretch) => (
        <Sequence key={stretch.name} from={stretch.from} durationInFrames={stretch.durationInFrames} name={stretch.name}>
          <Clip clip={stretch} style={{ width: "100%", height: "100%" }} />
        </Sequence>
      ))}
      {/* The caption under the creatures, which swim in front of it, as in the open water. */}
      <div
        style={{
          position: "absolute",
          left: caption.centerX - caption.maxWidth / 2,
          width: caption.maxWidth,
          top: caption.top,
          height: caption.bottom - caption.top,
          display: "flex",
          flexDirection: "column",
          justifyContent: "center",
          opacity: caption.opacity[frame] ?? 1,
        }}
      >
        <Headline
          lines={caption.lines}
          style={{
            ...DISPLAY_COLORS,
            shadow: "0 0.03em 0.18em rgba(0, 0, 0, 0.34), 0 0 0.7em rgba(0, 0, 0, 0.24)",
            fontSize: caption.fontSize,
            maxWidth: caption.maxWidth,
          }}
        />
      </div>
      <Phone phone={phone} shots={shots} />
      {layers.map((layer) => (
        <Layer key={layer.name} layer={layer} />
      ))}
      {/* One track from the first frame, made to loop at the asset's length. None until one is delivered. */}
      {audio === null ? null : <Html5Audio src={staticFile(audio)} name="Sound" />}
    </AbsoluteFill>
  );
};
