import type React from "react";
import { Composition, Folder, Still } from "remotion";
import { Preview } from "./preview/Preview";
import { Screenshot } from "./screenshot/Screenshot";
import { stageData } from "./stage";
import type { PreviewVideo, ScreenshotStill } from "./types";

// Every asset the staged captures and takes can draw, one composition each, filed the way the
// decks are: Screenshots / <locale> / <deck> / <frame>, and Previews / <locale> / <deck>. The
// command line renders them by id.
export const Root: React.FC = () => (
  <>
    <Folder name="Screenshots">
      {groupBy(stageData.screenshots, (still) => still.props.locale).map(([locale, stills]) => (
        <Folder key={locale} name={locale}>
          {groupBy(stills, (still) => still.props.deck).map(([deck, deckStills]) => (
            <Folder key={deck} name={deck}>
              {deckStills.map((still) => (
                <Still
                  key={still.id}
                  id={still.id}
                  component={Screenshot}
                  width={still.width}
                  height={still.height}
                  defaultProps={still.props}
                />
              ))}
            </Folder>
          ))}
        </Folder>
      ))}
    </Folder>
    <Folder name="Previews">
      {groupBy(stageData.previews, (video) => video.props.locale).map(([locale, videos]) => (
        <Folder key={locale} name={locale}>
          {videos.map((video) => (
            <Composition
              key={video.id}
              id={video.id}
              component={Preview}
              width={video.width}
              height={video.height}
              fps={video.fps}
              durationInFrames={video.durationInFrames}
              defaultProps={video.props}
            />
          ))}
        </Folder>
      ))}
    </Folder>
  </>
);

/** Groups in first-seen order, which is the order the command line staged them in. */
function groupBy<Item extends ScreenshotStill | PreviewVideo>(items: readonly Item[], key: (item: Item) => string) {
  const groups = new Map<string, Item[]>();
  for (const item of items) groups.set(key(item), [...(groups.get(key(item)) ?? []), item]);
  return [...groups];
}
