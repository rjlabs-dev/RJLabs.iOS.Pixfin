// The drama shorts, one composition each. Their data (voice timings, mouth levels, staged art) is
// read from the staged public folder's drama.json before the render, so every frame has it.

import type React from "react";
import { Composition, staticFile } from "remotion";
import { Drama, DRAMA_FRAMES, type DramaData } from "./Drama";
import { FPS, HEIGHT, WIDTH } from "./script";

export const DramaRoot: React.FC = () => (
  <Composition
    id="Girlfriend"
    component={Drama}
    durationInFrames={DRAMA_FRAMES}
    fps={FPS}
    width={WIDTH}
    height={HEIGHT}
    defaultProps={{ data: null as DramaData | null }}
    calculateMetadata={async () => {
      const response = await fetch(staticFile("drama.json"));
      return { props: { data: (await response.json()) as DramaData } };
    }}
  />
);
