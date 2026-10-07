// The landing pages' screenshots. `npm run web` renders each designed frame's iPhone capture as
// the phone alone on transparency (src/web.ts) into the site's repo, as WebP, one folder a page:
//
//   in   fastlane/screenshots/<locale>/iPhone/NN_Name.png
//   out  <site>/public/apps/pixfin/img/<siteLocale>/nn_name.webp
//
// `fastlane web_screenshots` runs it, then commits the images once the site's pages name nothing
// missing.
//
// The site owns which pages there are and the App Store Connect locale each one shows: its
// `LOCALE_MAP` (tools/pixfin/storefronts.mjs), which is read here rather than restated. A locale
// the site has no page for is noted and skipped.
//
// Every page's folder loses the frames no design draws any more, whichever locales a run renders:
// a frame retires for every page at once, and a WebP left behind would be served beside its
// replacement. The frames that are current stay, rendered or not: a page whose own screenshots
// aren't made yet shows another page's (the site's content.json says which), and its folder keeps
// whatever it has until a run renders it.

import { execFile } from "node:child_process";
import { copyFileSync, existsSync, mkdirSync, readdirSync, readFileSync, rmSync, statSync } from "node:fs";
import path from "node:path";
import { pathToFileURL } from "node:url";
import { promisify } from "node:util";
import { bundle } from "@remotion/bundler";
import { ensureBrowser, getCompositions, openBrowser, renderStill } from "@remotion/renderer";
import { SCREENSHOT_DESIGNS } from "../src/designs.ts";
import { WEB_SHOT, webCanvas, webShotFile } from "../src/web.ts";
import { ENTRY, IPHONE_BEZEL, REPO, siteImages, siteLocaleMap, sitePageBuilder, STAGE } from "./paths.ts";
import { type Deck, pngSize, StudioError } from "./repo.ts";
import { stageWeb } from "./stage.ts";
import { stageAlias } from "./webpack.ts";

const run = promisify(execFile);

export type WebOptions = {
  /** App Store Connect locales, as the Snapfile names them. */
  readonly locales: readonly string[];
  readonly decks: readonly Deck[];
  readonly frameQueries: readonly string[] | null;
  readonly captures: string;
  /** The site's repo root. */
  readonly site: string;
  readonly jobs: number;
};

/** A frame-named WebP in a page's folder: `nn_name.webp`. */
const WEB_FRAME_FILE = /^\d{2}_[a-z0-9]+\.webp$/;

export async function renderWeb(options: WebOptions) {
  const { site, jobs } = options;
  const shown = (file: string) => path.relative(REPO, file);
  if (!existsSync(path.join(site, ".git"))) {
    throw new StudioError(`No checkout of the site at ${site} - pass --site, or set PIXFIN_WEB_REPO.`);
  }
  requireCwebp();
  const pages = await sitePages(site);
  const canvas = webCanvas(pngSize(IPHONE_BEZEL));
  const notes: string[] = [];
  const declared = declaredShotSize(site);
  if (declared === null) {
    notes.push(`Couldn't read the size the pages draw a screenshot at from ${shown(sitePageBuilder(site))}, so it isn't checked`);
  } else if (declared[0] !== canvas[0] || declared[1] !== canvas[1]) {
    throw new StudioError(
      `The pages draw a screenshot at ${declared[0]} x ${declared[1]} (SHOT_W and SHOT_H in ${shown(sitePageBuilder(site))}), ` +
        `and the studio renders one at ${canvas[0]} x ${canvas[1]}: change one to match.`,
    );
  }

  const locales = options.locales.filter((locale) => pages.has(locale));
  for (const locale of options.locales) {
    if (!pages.has(locale)) notes.push(`The site has no page for ${locale}, so it gets no screenshots`);
  }

  const images = siteImages(site);
  const retired = prune(images, [...new Set(pages.values())]);
  if (retired.length > 0) {
    const names = [...new Set(retired.map((file) => path.basename(file)))].sort();
    const folders = [...new Set(retired.map((file) => path.basename(path.dirname(file))))].sort();
    console.log(
      `Removed ${retired.length} retired frame(s) no design draws any more, ${names.join(", ")}, ` +
        `from ${shown(images)}/{${folders.join(",")}}`,
    );
  }
  if (locales.length === 0) throw new StudioError("None of those locales has a page on the site.");

  const staged = stageWeb({
    locales,
    decks: options.decks,
    frameQueries: options.frameQueries,
    captures: options.captures,
    dir: path.join(STAGE, "web"),
  });
  for (const note of [...notes, ...staged.notes]) console.log(`  ! ${note}`);
  if (staged.web.length === 0) throw new StudioError("Nothing to render for that selection.");

  console.log(`Bundling the studio...`);
  const started = Date.now();
  const serveUrl = await bundle({
    entryPoint: ENTRY,
    outDir: path.join(staged.dir, "bundle"),
    publicDir: path.join(staged.dir, "public"),
    symlinkPublicDir: true,
    webpackOverride: stageAlias(staged.dir),
  });
  console.log(`  bundled in ${((Date.now() - started) / 1000).toFixed(1)}s`);

  const failures: string[] = [];
  const written: string[] = [];
  await ensureBrowser();
  const browser = await openBrowser("chrome", { logLevel: "warn" });
  try {
    const compositions = await getCompositions(serveUrl, { puppeteerInstance: browser, inputProps: {} });
    const queue = [...staged.web];
    const worker = async () => {
      for (let next = queue.shift(); next !== undefined; next = queue.shift()) {
        const { still, locale } = next;
        const page = pages.get(locale) as string;
        const file = webShotFile(still.props.frame);
        const label = `${page}/${file}`;
        // Rendered and converted inside the stage, and copied into the site only once both pass,
        // so a failed or interrupted run never leaves a PNG or half a WebP in the site's repo.
        const png = path.join(staged.dir, "png", page, file.replace(/\.webp$/, ".png"));
        const webp = path.join(staged.dir, "webp", page, file);
        const output = path.join(images, page, file);
        try {
          const composition = compositions.find((candidate) => candidate.id === still.id);
          if (!composition) throw new StudioError(`the bundle has no composition "${still.id}"`);
          mkdirSync(path.dirname(png), { recursive: true });
          mkdirSync(path.dirname(webp), { recursive: true });
          await renderStill({
            composition,
            serveUrl,
            output: png,
            puppeteerInstance: browser,
            imageFormat: "png",
            overwrite: true,
            logLevel: "warn",
          });
          const [width, height] = pngSize(png);
          if (width !== canvas[0] || height !== canvas[1]) {
            throw new StudioError(`${width}x${height}, but a web shot is ${canvas[0]}x${canvas[1]}`);
          }
          // The phone has to sit on transparency, so the page's section shows round it.
          if (!hasAlpha(png)) throw new StudioError("rendered with no alpha channel");
          await run("cwebp", ["-quiet", "-q", String(WEB_SHOT.quality), "-alpha_q", "100", png, "-o", webp]);
          mkdirSync(path.dirname(output), { recursive: true });
          copyFileSync(webp, output);
          written.push(output);
          console.log(`  ${label}`);
        } catch (error) {
          failures.push(`${label}: ${(error as Error).message.split("\n")[0]}`);
        }
      }
    };
    console.log(`Rendering ${queue.length} landing-page screenshot(s), ${Math.min(jobs, queue.length)} at a time`);
    await Promise.all(Array.from({ length: Math.max(1, Math.min(jobs, queue.length)) }, worker));
  } finally {
    await browser.close({ silent: false });
  }

  if (failures.length > 0) {
    throw new StudioError([`${failures.length} failed:`, ...failures.map((failure) => `  x ${failure}`)].join("\n"));
  }
  const bytes = written.reduce((total, file) => total + statSync(file).size, 0);
  console.log(`\nOK - ${written.length} landing-page screenshot(s), ${(bytes / 1e6).toFixed(1)} MB -> ${shown(images)}/`);
}

/** The site's pages, as the App Store Connect locale each one shows -> its folder (`de-DE` -> `de`). */
async function sitePages(site: string): Promise<Map<string, string>> {
  const file = siteLocaleMap(site);
  if (!existsSync(file)) throw new StudioError(`No ${file}: the site's map of its pages, which says which locale each shows.`);
  const { LOCALE_MAP: map } = (await import(pathToFileURL(file).href)) as { LOCALE_MAP?: Record<string, { asc?: unknown }> };
  if (map === undefined || typeof map !== "object") throw new StudioError(`${file} exports no LOCALE_MAP.`);
  const pages = new Map<string, string>();
  for (const [page, entry] of Object.entries(map)) {
    if (typeof entry?.asc !== "string") throw new StudioError(`${file}: the ${page} page names no App Store Connect locale (asc).`);
    if (pages.has(entry.asc)) throw new StudioError(`${file}: two pages show ${entry.asc}.`);
    pages.set(entry.asc, page);
  }
  return pages;
}

/** The size the pages draw a screenshot at (SHOT_W and SHOT_H), or null when it can't be read. */
function declaredShotSize(site: string): [number, number] | null {
  const file = sitePageBuilder(site);
  if (!existsSync(file)) return null;
  const source = readFileSync(file, "utf8");
  const width = /^const SHOT_W = (\d+);/m.exec(source)?.[1];
  const height = /^const SHOT_H = (\d+);/m.exec(source)?.[1];
  return width === undefined || height === undefined ? null : [Number(width), Number(height)];
}

/** Deletes every frame-named WebP, in each page's folder, that no design draws any more. */
function prune(images: string, pages: readonly string[]): string[] {
  const keep = new Set(SCREENSHOT_DESIGNS.map((design) => webShotFile(design.frame)));
  const retired: string[] = [];
  for (const page of pages) {
    const folder = path.join(images, page);
    if (!existsSync(folder)) continue;
    for (const file of readdirSync(folder)) {
      if (!WEB_FRAME_FILE.test(file) || keep.has(file)) continue;
      rmSync(path.join(folder, file), { force: true });
      retired.push(path.join(folder, file));
    }
  }
  return retired.sort();
}

/** Whether a PNG carries alpha: its colour type, in the header, is greyscale or RGB with alpha. */
function hasAlpha(file: string): boolean {
  const colorType = readFileSync(file).readUInt8(25);
  return colorType === 4 || colorType === 6;
}

/** cwebp converts the renders, as it did for the pages before the studio: checked before rendering. */
function requireCwebp() {
  const found = (process.env.PATH ?? "").split(path.delimiter).some((dir) => dir !== "" && existsSync(path.join(dir, "cwebp")));
  if (!found) throw new StudioError("cwebp isn't on the PATH, and the landing pages' screenshots are WebP: brew install webp");
}
