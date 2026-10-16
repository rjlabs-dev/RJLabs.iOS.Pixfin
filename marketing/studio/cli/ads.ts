// The X static ads (src/ads.ts), staged and rendered: Bubbles' sprites from the app's art, the
// screenshots' water from fastlane/water and a frame of the app's water take, the icon's layers from the app, and the chart's goals
// from the app's own plan arithmetic. `npm run ads` runs it, writing
// marketing/ads/x/en/<today>/<file>.png.

import { spawnSync } from "node:child_process";
import { copyFileSync, existsSync, linkSync, mkdirSync, rmSync, statSync, writeFileSync } from "node:fs";
import path from "node:path";
import { bundle } from "@remotion/bundler";
import { ensureBrowser, getCompositions, openBrowser, renderStill } from "@remotion/renderer";
import {
  AD_CHART_AVERAGES,
  AD_CHART_WEEKS,
  AD_FIRST_TANK_STEPS,
  AD_COPY,
  type AdLanguage,
  AD_SIZE,
  AD_SPECIES,
  AD_STAGES,
  AD_STEPS_A_DAY,
  AD_WATER,
  ADS,
} from "../src/ads.ts";
import type { AdChartRow, AdStill, StageData, StagedSprite } from "../src/types.ts";
import { creatureSprite } from "./art.ts";
import { readPlanRules } from "./catalog.ts";
import { CAPTURES, ENTRY, REPO, SHARED_TAKES, STAGE, TAKES_ROOT, waterRoot } from "./paths.ts";
import { pngSize, StudioError } from "./repo.ts";
import { stageAlias } from "./webpack.ts";

/** Where the ads go: marketing/ads/x, one folder per language and day, as the earlier ones. */
export const ADS_OUT = path.join(REPO, "marketing", "ads", "x");

const ICON_LAYERS = ["01-background.png", "02-bubbles.png", "03-betta.png"].map((name) =>
  path.join(REPO, "App", "Resources", "AppIcon.icon", "Assets", name),
);

const today = () => {
  const now = new Date();
  const pad = (value: number) => String(value).padStart(2, "0");
  return `${now.getFullYear()}-${pad(now.getMonth() + 1)}-${pad(now.getDate())}`;
};

/** The chart's rows from the app's plan rules: each average's goal, rising each week to the target. */
function chartRows() {
  const rules = readPlanRules();
  const rows: AdChartRow[] = AD_CHART_AVERAGES.map((average) => {
    const first = Math.max(rules.minimumSteps, average + rules.stretchSteps);
    const goals = Array.from({ length: AD_CHART_WEEKS }, (_, week) => Math.min(rules.targetSteps, first + rules.weeklyRise * week));
    return { average, goals };
  });
  for (const row of rows) {
    if (!row.goals.includes(rules.targetSteps)) {
      throw new StudioError(`the chart's ${row.average} row doesn't reach ${rules.targetSteps} within ${AD_CHART_WEEKS} weeks`);
    }
  }
  return { rows, target: rules.targetSteps, stretch: rules.stretchSteps, rise: rules.weeklyRise };
}

/** The newest deck's copy of a screenshot's water, as the header draws its own. */
function waterFile(frame: string) {
  const root = waterRoot(CAPTURES);
  const candidates = ["iPad", "iPhone"].map((deck) => path.join(root, deck, `${frame}.png`)).filter((file) => existsSync(file));
  if (candidates.length === 0) {
    throw new StudioError(`no ${frame} water in ${path.relative(REPO, root)}; \`fastlane screenshots\` renders it`);
  }
  // The iPad's is the wider of the two, so its square crop loses the least.
  return candidates.sort((a, b) => pngSize(b)[0] - pngSize(a)[0] || statSync(b).mtimeMs - statSync(a).mtimeMs)[0] as string;
}

/**
 * One frame of a shared water take, turned back from the portrait screen it was filmed on and
 * cut to a square about its middle.
 */
function takeFrame(take: string, deck: string, seconds: number, out: string) {
  const video = path.join(TAKES_ROOT, SHARED_TAKES, deck, `${take}.mp4`);
  if (!existsSync(video)) {
    throw new StudioError(`no ${take} take in ${path.relative(REPO, path.dirname(video))}; \`npm run record -- --take ${take}\` records it`);
  }
  mkdirSync(path.dirname(out), { recursive: true });
  const result = spawnSync(
    "ffmpeg",
    ["-v", "error", "-y", "-ss", String(seconds), "-i", video, "-frames:v", "1", "-vf", "transpose=2,crop=min(iw\\,ih):min(iw\\,ih)", out],
    { encoding: "utf8" },
  );
  if (result.status !== 0 || !existsSync(out)) throw new StudioError(`couldn't take a frame of ${take}: ${result.stderr.trim()}`);
}

function link(source: string, target: string) {
  mkdirSync(path.dirname(target), { recursive: true });
  try {
    linkSync(source, target);
  } catch {
    copyFileSync(source, target);
  }
}

export type AdsOptions = { readonly out: string; readonly lang: AdLanguage };

export async function ads(options: AdsOptions) {
  // The words promise these; refuse to render if the app's numbers ever stop making them true.
  const plan = chartRows();
  if (plan.stretch !== 500 || plan.rise !== 500 || plan.target !== 8_000) {
    throw new StudioError(
      `the ads say "your average plus 500, rising 500 a week to 8,000", but the app's plan is +${plan.stretch}, +${plan.rise} a week, to ${plan.target}`,
    );
  }
  const stageSteps = AD_FIRST_TANK_STEPS / (AD_STAGES.length - 1);
  if (stageSteps !== 10_000 || AD_FIRST_TANK_STEPS / AD_STEPS_A_DAY !== 8) {
    throw new StudioError("the growth ads' days (a stage every 2 days, grown on day 8) no longer follow from the first tank's budget");
  }

  const dir = path.join(STAGE, "ads");
  rmSync(dir, { recursive: true, force: true });
  const publicDir = path.join(dir, "public");

  const sprites: Record<string, StagedSprite> = {};
  for (const stage of AD_STAGES) {
    const sprite = creatureSprite(AD_SPECIES, stage);
    const file = `ads/${AD_SPECIES}-${stage}.png`;
    link(sprite.file, path.join(publicDir, file));
    sprites[stage] = { file, size: sprite.size };
  }
  const icon = ICON_LAYERS.map((layer) => {
    if (!existsSync(layer)) throw new StudioError(`the app icon has no layer ${path.relative(REPO, layer)}`);
    const file = `ads/icon-${path.basename(layer)}`;
    link(layer, path.join(publicDir, file));
    return file;
  });
  const water: Record<string, string> = {};
  for (const [key, source] of Object.entries(AD_WATER)) {
    if (source.kind === "screenshot") {
      const file = `ads/water-${source.frame}.png`;
      link(waterFile(source.frame), path.join(publicDir, file));
      water[key] = file;
    } else {
      const file = `ads/water-${source.take}.png`;
      takeFrame(source.take, source.deck, source.seconds, path.join(publicDir, file));
      water[key] = file;
    }
  }

  const written = ADS.filter((ad) => AD_COPY[options.lang][ad.kind] !== undefined);
  const stills: AdStill[] = written.map((ad) => ({
    id: `Ad-${options.lang}-${ad.kind}`,
    width: AD_SIZE,
    height: AD_SIZE,
    props: {
      kind: ad.kind,
      lang: options.lang,
      water: water[ad.water] as string,
      sprites,
      icon,
      chart: ad.kind === "chart" ? plan.rows : [],
      target: plan.target,
    },
  }));
  const data: StageData = { screenshots: [], previews: [], web: [], search: [], header: [], ads: stills };
  writeFileSync(path.join(dir, "stage.json"), `${JSON.stringify(data, null, 2)}\n`);

  console.log("Bundling the studio...");
  const serveUrl = await bundle({
    entryPoint: ENTRY,
    outDir: path.join(dir, "bundle"),
    publicDir,
    symlinkPublicDir: true,
    webpackOverride: stageAlias(dir),
  });
  await ensureBrowser();
  const browser = await openBrowser("chrome", { logLevel: "warn" });
  const folder = path.join(options.out, options.lang, today());
  mkdirSync(folder, { recursive: true });
  try {
    const compositions = await getCompositions(serveUrl, { puppeteerInstance: browser, inputProps: {} });
    for (const [index, still] of stills.entries()) {
      const composition = compositions.find((candidate) => candidate.id === still.id);
      if (!composition) throw new StudioError(`the bundle has no composition "${still.id}"`);
      const output = path.join(folder, (written[index] as (typeof written)[number]).file);
      await renderStill({ composition, serveUrl, output, puppeteerInstance: browser, imageFormat: "png", overwrite: true, logLevel: "warn" });
      const [width, height] = pngSize(output);
      if (width !== AD_SIZE || height !== AD_SIZE) throw new StudioError(`${output} came out ${width} x ${height}`);
      console.log(`  ${path.relative(REPO, output)}`);
    }
  } finally {
    await browser.close({ silent: false });
  }
}
