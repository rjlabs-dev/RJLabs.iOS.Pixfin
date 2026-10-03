import type React from "react";
import { Folder, Still } from "remotion";
import { Screenshot } from "./screenshot/Screenshot";
import { stageData } from "./stage";
import type { ScreenshotStill } from "./types";

// Every asset the staged captures can draw, one composition each, filed the way the decks
// are: Screenshots / <locale> / <deck> / <frame>. The command line renders them by id.
export const Root: React.FC = () => (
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
);

/** Groups in first-seen order, which is the order the command line staged them in. */
function groupBy(stills: readonly ScreenshotStill[], key: (still: ScreenshotStill) => string) {
  const groups = new Map<string, ScreenshotStill[]>();
  for (const still of stills) groups.set(key(still), [...(groups.get(key(still)) ?? []), still]);
  return [...groups];
}
