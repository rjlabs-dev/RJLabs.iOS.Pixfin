import type React from "react";
import { Composition, Folder, Still } from "remotion";
import { Header } from "./header/Header";
import { Screenshot } from "./screenshot/Screenshot";
import { SearchResults } from "./search/SearchResults";
import { stageData } from "./stage";
import type { HeaderStill, ScreenshotStill, SearchStill, WebShotStill } from "./types";
import { WebShot } from "./web/WebShot";

// Every asset the staged captures can draw, one composition each, filed the way the decks are:
// Screenshots / <locale> / <deck> / <frame>, the search asset's Search / <locale>, the header's
// Header / <locale>-Header and the landing pages' Web / <locale> / <frame>. The command line
// renders them by id.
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
    <Folder name="Search">
      {(stageData.search ?? []).map((still) => (
        <Still
          key={still.id}
          id={still.id}
          component={SearchResults}
          width={still.width}
          height={still.height}
          defaultProps={still.props}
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
function groupBy<Item extends ScreenshotStill | WebShotStill | SearchStill>(
  items: readonly Item[],
  key: (item: Item) => string,
) {
  const groups = new Map<string, Item[]>();
  for (const item of items) groups.set(key(item), [...(groups.get(key(item)) ?? []), item]);
  return [...groups];
}
