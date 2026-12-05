// The drama shorts, one composition each. An episode's data (voice timings, mouth levels, staged
// art) is read from its staged folder's drama.json before the render, so every frame has it.

import type React from "react";
import { Composition, staticFile } from "remotion";
import { DOG } from "./episodes/dog";
import { GIRLFRIEND } from "./episodes/girlfriend";
import { MOVIE_1, MOVIE_2 } from "./episodes/movie";
import { ROAST } from "./episodes/roast";
import { TRENCH } from "./episodes/trench";
import { type DramaData, type Episode, EpisodeView, FPS, HEIGHT, WIDTH } from "./kit";

export const EPISODES: readonly Episode[] = [GIRLFRIEND, DOG, MOVIE_1, MOVIE_2, ROAST, TRENCH];

const Short: React.FC<{ slug: string; data: DramaData | null }> = ({ slug, data }) => (
  <EpisodeView episode={EPISODES.find((episode) => episode.slug === slug)!} data={data} />
);

export const DramaRoot: React.FC = () => (
  <>
    {EPISODES.map((episode) => (
      <Composition
        key={episode.slug}
        id={episode.composition}
        component={Short}
        durationInFrames={Math.round(episode.duration * FPS)}
        fps={FPS}
        width={WIDTH}
        height={HEIGHT}
        defaultProps={{ slug: episode.slug, data: null as DramaData | null }}
        calculateMetadata={async ({ props }) => {
          const response = await fetch(staticFile(`${props.slug}/drama.json`));
          return { props: { ...props, data: (await response.json()) as DramaData } };
        }}
      />
    ))}
  </>
);
