// The App Store preview: the takes cut on their marks, full screen with hard cuts, under the
// captions, over the delivered track. No device frame, no logo card: Apple's guideline 2.3.4
// allows screen captures of the app with text over them, and the store shows the icon beside the
// video.

import type React from "react";
import { AbsoluteFill, Html5Audio, OffthreadVideo, Sequence, staticFile } from "remotion";
import type { PreviewProps } from "../types";
import { FONT_STACK } from "../typography";
import { Captions } from "./Captions";

export const Preview: React.FC<PreviewProps> = ({ locale, device, shots, captions, audio }) => (
  <AbsoluteFill lang={locale} style={{ fontFamily: FONT_STACK, background: "#000" }}>
    {shots.map((shot) => (
      <Sequence key={shot.name} from={shot.from} durationInFrames={shot.durationInFrames} name={shot.name}>
        {/* The take fills the frame: the iPad's is the frame's own 3:4, and the iPhone's is a few
            rows taller for its width than the frame, which loses them evenly top and bottom. Its
            values are the app's own sRGB values, so nothing maps them. */}
        <OffthreadVideo
          src={staticFile(shot.video)}
          trimBefore={shot.trimBefore}
          muted
          toneMapped={false}
          style={{ width: "100%", height: "100%", objectFit: "cover" }}
        />
      </Sequence>
    ))}
    <Captions captions={captions} device={device} />
    {/* One track for the whole preview, from its first frame, at its own level: it was made to
        this cut (the cue sheet) and mastered as it should play. With none, a render lays a silent
        stereo track, which App Store Connect needs. */}
    {audio === null ? null : <Html5Audio src={staticFile(audio)} name="Sound" />}
  </AbsoluteFill>
);
