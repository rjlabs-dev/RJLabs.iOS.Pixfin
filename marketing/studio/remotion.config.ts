// Remotion Studio's configuration. `npm run studio` stages everything the captures on disk
// can draw into .stage/studio, then starts Studio on it; renders stage and bundle on their
// own (cli/render.ts) and don't read this file.

import path from "node:path";
import { Config } from "@remotion/cli/config";
import { stageAlias } from "./cli/webpack.ts";

// Remotion runs this file from the project root.
const stageDir = path.join(process.cwd(), ".stage", "studio");

Config.setEntryPoint("./src/index.ts");
Config.setPublicDir(path.join(stageDir, "public"));
Config.overrideWebpackConfig(stageAlias(stageDir));
Config.setStillImageFormat("png");
