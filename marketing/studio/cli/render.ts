// Rendering: stage the selection, bundle once, open one browser, render every still through
// it several at a time, check every output's pixel size against the device table, delete the
// frames no capture produces any more, and copy the decks without a frame through untouched.

import { copyFileSync, existsSync, mkdirSync, readdirSync, rmSync } from "node:fs";
import path from "node:path";
import { bundle } from "@remotion/bundler";
import { ensureBrowser, getCompositions, openBrowser, renderStill } from "@remotion/renderer";
import { ENTRY, REPO, STAGE } from "./paths.ts";
import { FRAME_FILE, pngSize, StudioError, type Deck } from "./repo.ts";
import { requireNoProblems, stage, type OwnedDeck } from "./stage.ts";
import { stageAlias } from "./webpack.ts";

export type RenderOptions = {
  readonly locales: readonly string[];
  readonly decks: readonly Deck[];
  readonly frameQueries: readonly string[] | null;
  readonly captures: string;
  readonly out: string;
  readonly jobs: number;
};

export async function render(options: RenderOptions) {
  const { out, jobs } = options;
  const shown = (file: string) => path.relative(REPO, file);
  const staged = stage({ ...options, mode: "render", dir: path.join(STAGE, "render") });
  for (const note of staged.notes) console.log(`  ! ${note}`);
  requireNoProblems(staged);
  if (staged.screenshots.length === 0 && staged.passthrough.length === 0) {
    throw new StudioError("Nothing to render for that selection.");
  }

  const retired = prune(staged.owned, out);
  if (retired.length > 0) {
    console.log(`Removed ${retired.length} retired frame(s) no capture produces any more: ${retired.map(shown).join(", ")}`);
  }

  const failures: string[] = [];
  const written: string[] = [];

  if (staged.screenshots.length > 0) {
    console.log(`Bundling the studio...`);
    const started = Date.now();
    const serveUrl = await bundle({
      entryPoint: ENTRY,
      // Inside the stage, which the next render clears, rather than a temp folder per run.
      outDir: path.join(staged.dir, "bundle"),
      publicDir: path.join(staged.dir, "public"),
      // The bundle is as disposable as the stage, so its public folder can point at the stage.
      symlinkPublicDir: true,
      webpackOverride: stageAlias(staged.dir),
    });
    console.log(`  bundled in ${((Date.now() - started) / 1000).toFixed(1)}s`);

    await ensureBrowser();
    const browser = await openBrowser("chrome", { logLevel: "warn" });
    try {
      const compositions = await getCompositions(serveUrl, { puppeteerInstance: browser, inputProps: {} });
      const queue = [...staged.screenshots];
      console.log(`Rendering ${queue.length} screenshot(s), ${Math.min(jobs, queue.length)} at a time`);
      const worker = async () => {
        for (let next = queue.shift(); next !== undefined; next = queue.shift()) {
          const { still, deck } = next;
          const label = `${still.props.locale}/${deck.name}/${still.props.frame}`;
          const output = path.join(out, still.props.locale, deck.name, `${still.props.frame}.png`);
          try {
            const composition = compositions.find((candidate) => candidate.id === still.id);
            if (!composition) throw new StudioError(`the bundle has no composition "${still.id}"`);
            mkdirSync(path.dirname(output), { recursive: true });
            await renderStill({
              composition,
              serveUrl,
              output,
              puppeteerInstance: browser,
              imageFormat: "png",
              overwrite: true,
              logLevel: "warn",
            });
            checkSize(output, deck);
            written.push(output);
            console.log(`  ${label}`);
          } catch (error) {
            rmSync(output, { force: true });
            failures.push(`${label}: ${(error as Error).message.split("\n")[0]}`);
          }
        }
      };
      await Promise.all(Array.from({ length: Math.max(1, Math.min(jobs, queue.length)) }, worker));
    } finally {
      await browser.close({ silent: false });
    }
  }

  for (const { locale, deck, frame, source } of staged.passthrough) {
    const output = path.join(out, locale, deck.name, `${frame}.png`);
    try {
      checkSize(source, deck);
      mkdirSync(path.dirname(output), { recursive: true });
      copyFileSync(source, output);
      written.push(output);
    } catch (error) {
      failures.push(`${locale}/${deck.name}/${frame}: ${(error as Error).message}`);
    }
  }

  if (failures.length > 0) {
    throw new StudioError([`${failures.length} failed:`, ...failures.map((failure) => `  x ${failure}`)].join("\n"));
  }
  const copied = staged.passthrough.length;
  console.log(`\nOK - ${written.length - copied} rendered + ${copied} copied through -> ${shown(out)}/`);
}

/** Every output must be exactly the size App Store Connect takes for its deck. */
function checkSize(file: string, deck: Deck) {
  const [width, height] = pngSize(file);
  const [expectedWidth, expectedHeight] = deck.screenshot;
  if (width !== expectedWidth || height !== expectedHeight) {
    throw new StudioError(`${width}x${height}, but the ${deck.name} deck takes ${expectedWidth}x${expectedHeight}`);
  }
}

/**
 * Deletes every frame-named file, in each output deck the run owns, that no capture produces
 * any more, whatever the frame selection narrows the render to: a renamed or retired frame
 * loses its old output here instead of being uploaded beside its replacement.
 */
function prune(owned: readonly OwnedDeck[], out: string): string[] {
  const retired: string[] = [];
  for (const { locale, deck, keep } of owned) {
    const folder = path.join(out, locale, deck.name);
    if (!existsSync(folder)) continue;
    for (const file of readdirSync(folder)) {
      if (!FRAME_FILE.test(file) || keep.has(file.replace(/\.png$/, ""))) continue;
      rmSync(path.join(folder, file), { force: true });
      retired.push(path.join(folder, file));
    }
  }
  return retired.sort();
}
