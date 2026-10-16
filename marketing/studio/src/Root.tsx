import type React from "react";
import { XAd } from "./ads/XAd";
import { Composition, Folder, Still } from "remotion";
import { Header } from "./header/Header";
import { Preview } from "./preview/Preview";
import { PlanReel } from "./reel/PlanReel";
import { Screenshot } from "./screenshot/Screenshot";
import { SearchResults } from "./search/SearchResults";
import { stageData } from "./stage";
import type { HeaderStill, PreviewVideo, ReelVideo, ScreenshotStill, SearchVideo, WebShotStill } from "./types";
import { WebShot } from "./web/WebShot";

// Every asset the staged captures and takes can draw, one composition each, filed the way the
// decks are: Screenshots / <locale> / <deck> / <frame>, Previews / <locale> / <deck>, the search
// asset's Search / <locale>, the header's Header / <locale>-Header, the landing pages' Web / <locale> / <frame>, and the plan
// reels `npm run reel -- --studio` stages, Reels / <locale>, and the X ads `npm run ads` stages, Ads. The command line renders them by id.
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
    <Folder name="Search">
      {(stageData.search ?? []).map((video) => (
        <Composition
          key={video.id}
          id={video.id}
          component={SearchResults}
          width={video.width}
          height={video.height}
          fps={video.fps}
          durationInFrames={video.durationInFrames}
          defaultProps={video.props}
        />
      ))}
    </Folder>
    <Folder name="Header">
      {(stageData.header ?? []).map((still) => (
        <Still
          key={still.id}
          id={still.id}
          component={Header}
          width={still.width}
          height={still.height}
          defaultProps={still.props}
        />
      ))}
    </Folder>
    <Folder name="Reels">
      {groupBy(stageData.reels ?? [], (video) => video.props.locale).map(([locale, videos]) => (
        <Folder key={locale} name={locale}>
          {videos.map((video) => (
            <Composition
              key={video.id}
              id={video.id}
              component={PlanReel}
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
    <Folder name="Ads">
      {(stageData.ads ?? []).map((still) => (
        <Still
          key={still.id}
          id={still.id}
          component={XAd}
          width={still.width}
          height={still.height}
          defaultProps={still.props}
        />
      ))}
    </Folder>
    <Folder name="Web">
      {groupBy(stageData.web, (still) => still.props.locale).map(([locale, stills]) => (
        <Folder key={locale} name={locale}>
          {stills.map((still) => (
            <Still
              key={still.id}
              id={still.id}
              component={WebShot}
              width={still.width}
              height={still.height}
              defaultProps={still.props}
            />
          ))}
        </Folder>
      ))}
    </Folder>
  </>
);

/** Groups in first-seen order, which is the order the command line staged them in. */
function groupBy<Item extends ScreenshotStill | PreviewVideo | WebShotStill | SearchVideo | ReelVideo>(
  items: readonly Item[],
  key: (item: Item) => string,
) {
  const groups = new Map<string, Item[]>();
  for (const item of items) groups.set(key(item), [...(groups.get(key(item)) ?? []), item]);
  return [...groups];
}
