// Rendering: stage the selection, bundle once, open one browser, render every still through
// it several at a time, check every output against what App Store Connect takes (its pixel size),
// delete the frames no capture produces any more, and copy the decks without a frame through
// untouched.

import { execFileSync } from "node:child_process";
import { closeSync, copyFileSync, existsSync, mkdirSync, openSync, readdirSync, readSync, rmSync } from "node:fs";
import path from "node:path";
import { bundle } from "@remotion/bundler";
import { type EmittedArtifact, ensureBrowser, getCompositions, openBrowser, renderStill } from "@remotion/renderer";
import { FIT_ARTIFACT, type FitReport } from "../src/fit.ts";
import { HEADER_FILE, HEADER_SIZE } from "../src/header.ts";
import { SEARCH_FILE, SEARCH_SIZE } from "../src/search.ts";
import { ENTRY, REPO, STAGE } from "./paths.ts";
import { FRAME_FILE, pngSize, StudioError, type Deck } from "./repo.ts";
import { requireNoProblems, stage, type OwnedDeck, type Stage } from "./stage.ts";
import { stageAlias } from "./webpack.ts";

export type RenderOptions = {
  readonly locales: readonly string[];
  readonly decks: readonly Deck[];
  readonly frameQueries: readonly string[] | null;
  readonly captures: string;
  /** The screenshots' root: <locale>/<deck>/NN_Name.png. */
  readonly out: string;
  /** The creative assets' root: <locale>/search-results.png and <locale>/header.png. */
  readonly creativeOut: string;
  readonly jobs: number;
};

export async function render(options: RenderOptions) {
  const { out, creativeOut, jobs } = options;
  const shown = (file: string) => path.relative(REPO, file);
  const staged = stage({ ...options, mode: "render", dir: path.join(STAGE, "render") });
  for (const note of staged.notes) console.log(`  ! ${note}`);
  requireNoProblems(staged);
  if (
    staged.screenshots.length === 0 &&
    staged.search.length === 0 &&
    staged.header.length === 0 &&
    staged.passthrough.length === 0
  ) {
    throw new StudioError("Nothing to render for that selection.");
  }

  const retired = prune(staged.owned, out);
  if (retired.length > 0) {
    console.log(`Removed ${retired.length} retired frame(s) no capture produces any more: ${retired.map(shown).join(", ")}`);
  }

  const failures: string[] = [];
  const written: string[] = [];
  /** How far each asset's type had to shrink, as the bundle reports it. */
  const fits: Fit[] = [];

  if (staged.screenshots.length > 0 || staged.search.length > 0 || staged.header.length > 0) {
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
              onArtifact: (artifact) => {
                const report = fitReport(artifact);
                if (report) fits.push({ locale: still.props.locale, deck: deck.name, asset: still.props.frame, report });
              },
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
      if (queue.length > 0) {
        console.log(`Rendering ${queue.length} screenshot(s), ${Math.min(jobs, queue.length)} at a time`);
        await Promise.all(Array.from({ length: Math.max(1, Math.min(jobs, queue.length)) }, worker));
      }

      // The creative assets, the product page header and the search asset, one of each a locale:
      // stills, flattened to opaque RGB and checked against what App Store Connect takes for them.
      const creative = [
        ...staged.header.map(({ still, locale }) => ({ still, locale, file: HEADER_FILE, size: HEADER_SIZE, asset: "header" })),
        ...staged.search.map(({ still, locale }) => ({ still, locale, file: SEARCH_FILE, size: SEARCH_SIZE, asset: "search" })),
      ];
      for (const { still, locale, file, size, asset } of creative) {
        const label = `${locale}/${file}`;
        const output = path.join(creativeOut, locale, file);
        const pending = path.join(creativeOut, locale, `.rendered-${file}`);
        try {
          const composition = compositions.find((candidate) => candidate.id === still.id);
          if (!composition) throw new StudioError(`the bundle has no composition "${still.id}"`);
          mkdirSync(path.dirname(output), { recursive: true });
          await renderStill({
            composition,
            serveUrl,
            output: pending,
            puppeteerInstance: browser,
            imageFormat: "png",
            overwrite: true,
            logLevel: "warn",
            onArtifact: (artifact) => {
              const report = fitReport(artifact);
              if (report) fits.push({ locale, deck: "creative", asset, report });
            },
          });
          flattenStill(pending, output, size);
          written.push(output);
          console.log(`  ${label}`);
        } catch (error) {
          rmSync(output, { force: true });
          failures.push(`${label}: ${(error as Error).message.split("\n")[0]}`);
        } finally {
          rmSync(pending, { force: true });
        }
      }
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

  if (fits.length > 0) console.log(`\n${fitTable(fits)}`);

  if (failures.length > 0) {
    throw new StudioError([`${failures.length} failed:`, ...failures.map((failure) => `  x ${failure}`)].join("\n"));
  }
  const copied = staged.passthrough.length;
  const search = staged.search.length;
  const header = staged.header.length;
  console.log(
    `\nOK - ${written.length - copied - search - header} rendered + ${copied} copied through -> ${shown(out)}/` +
      (search > 0 ? `, ${search} search asset(s) -> ${shown(creativeOut)}/` : "") +
      (header > 0 ? `, ${header} header(s) -> ${shown(creativeOut)}/` : ""),
  );
}

type Fit = { readonly locale: string; readonly deck: string; readonly asset: string; readonly report: FitReport };

/** The fit an asset reports, or null for any other artifact. */
function fitReport(artifact: EmittedArtifact): FitReport | null {
  if (artifact.filename !== FIT_ARTIFACT || typeof artifact.content !== "string") return null;
  return JSON.parse(artifact.content) as FitReport;
}

/**
 * A table of how far the display type shrank: for each locale's deck, every headline's size as a
 * share of its full size (100% is a headline whose every line fits). The numbers are what say a
 * language's copy still reads at search-result size; the pictures say the rest.
 */
function fitTable(fits: readonly Fit[]): string {
  const frames = [...new Set(fits.map((fit) => fit.asset))].sort();
  const rows = [...new Set(fits.map((fit) => `${fit.locale}/${fit.deck}`))];
  const cell = (locale: string, deck: string, asset: string) => {
    const report = fits.find((fit) => fit.locale === locale && fit.deck === deck && fit.asset === asset)?.report;
    return report === undefined ? "" : `${Math.round(report.scale * 100)}%`;
  };
  const header = ["", "", ...frames.map((frame) => (/^\d/.test(frame) ? frame.slice(0, 2) : frame))];
  const body = rows.map((row) => {
    const [locale, deck] = row.split("/") as [string, string];
    return [locale, deck, ...frames.map((frame) => cell(locale, deck, frame))];
  });
  const widths = header.map((_, column) => Math.max(...[header, ...body].map((line) => (line[column] ?? "").length)));
  const format = (line: readonly string[]) =>
    `  ${line.map((value, column) => (column < 2 ? value.padEnd(widths[column] ?? 0) : value.padStart(widths[column] ?? 0))).join("  ")}`.trimEnd();
  return ["Fit: each headline's size as a share of its full size (the header's too):", format(header), ...body.map(format)].join("\n");
}

/**
 * A creative asset as App Store Connect takes it: the render flattened to opaque 8-bit RGB (neither
 * may carry an alpha channel), then checked: exactly its size, and RGB with no alpha.
 */
function flattenStill(rendered: string, output: string, size: readonly [number, number]) {
  execFileSync("ffmpeg", ["-y", "-v", "error", "-i", rendered, "-pix_fmt", "rgb24", "-frames:v", "1", output], {
    stdio: ["ignore", "ignore", "pipe"],
  });
  const [width, height] = pngSize(output);
  if (width !== size[0] || height !== size[1]) {
    throw new StudioError(`${width}x${height}, but App Store Connect takes ${size[0]}x${size[1]} for it`);
  }
  const colorType = pngColorType(output);
  if (colorType !== 2) throw new StudioError(`PNG colour type ${colorType}, but it takes RGB with no alpha (2)`);
}

/** A PNG's colour type, from its IHDR: 2 is RGB, 6 RGBA, 3 a palette (which may carry alpha). */
function pngColorType(file: string): number {
  const header = Buffer.alloc(26);
  const handle = openSync(file, "r");
  try {
    readSync(handle, header, 0, 26, 0);
  } finally {
    closeSync(handle);
  }
  return header.readUInt8(25);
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
