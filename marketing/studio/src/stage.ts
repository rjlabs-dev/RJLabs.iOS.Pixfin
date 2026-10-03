import staged from "@stage/stage.json";
import type { StageData } from "./types";

/** Everything the command line staged for this bundle: see cli/stage.ts. */
export const stageData = staged as StageData;
