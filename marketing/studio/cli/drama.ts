// The animated drama shorts (TikTok / Reels, 9:16): stages the voices, sound and art the drama
// composition draws, then opens Remotion Studio on it or renders it.
//
//   node cli/drama.ts studio            Stage, then open Remotion Studio on the drama.
//   node cli/drama.ts render            Stage and render marketing/social/<id>.mp4.
//   node cli/drama.ts stills 2.5,14     Stage and render a still at each time (seconds) into
//                                       .stage/drama/stills, to check shots without a full render.
//
// The voices and sound effects live in drama/, made once with ElevenLabs on fal.ai (voices/timings.json
// holds each line's word timings from its TTS run); the creature, the diver, the capture and the icon
// come from the app and the site.

import { execFileSync, spawn } from "node:child_process";
import { copyFileSync, existsSync, mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";
import { bundle } from "@remotion/bundler";
import { ensureBrowser, renderMedia, renderStill, selectComposition } from "@remotion/renderer";
import { creatureSprite, diverSprites } from "./art.ts";
import { CAPTURES, DEFAULT_SITE, REPO, STAGE, STUDIO } from "./paths.ts";
import { pngSize, StudioError } from "./repo.ts";

const DRAMA = path.join(STUDIO, "drama");
const STAGE_DIR = path.join(STAGE, "drama");
const PUBLIC = path.join(STAGE_DIR, "public");
const ENTRY = path.join(STUDIO, "src", "drama", "index.ts");
const OUT = path.join(REPO, "marketing", "social");
const COMPOSITION = "Girlfriend";
const FPS = 30;
const RATE = 48000;

/** Each sound's loudness target in LUFS, so the composition plays everything at volume 1. */
const LOUDNESS: Record<string, number> = {
  room: -36,
  street: -33,
  park: -34,
  door: -22,
  steps: -27,
  whoosh: -25,
  jump: -22,
  hoodie: -27,
  "stage-up": -18,
  "freshwater-drift": -30,
};
/** The voices sit at -16; a whisper a little under. */
const VOICE_LOUDNESS: Record<string, number> = { line04: -19, line10: -18 };

type Word = { w: string; s: number; e: number };

function normalize(source: string, target: number, output: string) {
  execFileSync("ffmpeg", ["-y", "-v", "error", "-i", source, "-af", `loudnorm=I=${target}:TP=-1.5:LRA=11`, "-ar", String(RATE), "-ac", "2", output]);
}

/** A line's loudness a frame, 0 to 1 against its own loudest frame: what moves the speaker's mouth. */
function envelope(file: string): number[] {
  const raw = execFileSync("ffmpeg", ["-v", "error", "-i", file, "-f", "f32le", "-ac", "1", "-ar", String(RATE), "-"], {
    maxBuffer: 1 << 28,
  });
  const samples = new Float32Array(raw.buffer, raw.byteOffset, raw.byteLength / 4);
  const window = RATE / FPS;
  const levels: number[] = [];
  for (let start = 0; start < samples.length; start += window) {
    let sum = 0;
    const end = Math.min(samples.length, start + window);
    for (let index = start; index < end; index++) sum += samples[index]! ** 2;
    levels.push(Math.sqrt(sum / Math.max(1, end - start)));
  }
  const peak = Math.max(...levels, 1e-6);
  return levels.map((level) => Math.round((level / peak) * 100) / 100);
}

function duration(file: string): number {
  return Number(execFileSync("ffprobe", ["-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", file]).toString().trim());
}

function stage() {
  rmSync(PUBLIC, { recursive: true, force: true });
  mkdirSync(path.join(PUBLIC, "voices"), { recursive: true });
  mkdirSync(path.join(PUBLIC, "sfx"), { recursive: true });
  mkdirSync(path.join(PUBLIC, "art"), { recursive: true });

  const timings = JSON.parse(readFileSync(path.join(DRAMA, "voices", "timings.json"), "utf8")) as Record<string, { words: Word[] }>;
  const lines: Record<string, { file: string; duration: number; words: Word[]; envelope: number[] }> = {};
  for (const name of readdirSync(path.join(DRAMA, "voices")).filter((file) => file.endsWith(".mp3")).sort()) {
    const id = name.replace(/\.mp3$/, "");
    const file = `voices/${id}.wav`;
    normalize(path.join(DRAMA, "voices", name), VOICE_LOUDNESS[id] ?? -16, path.join(PUBLIC, file));
    const words = timings[name]?.words;
    if (!words) throw new StudioError(`drama/voices/timings.json has no words for ${name}`);
    lines[id] = { file, duration: duration(path.join(PUBLIC, file)), words, envelope: envelope(path.join(PUBLIC, file)) };
  }

  const sounds: Record<string, { file: string; duration: number }> = {};
  for (const name of readdirSync(path.join(DRAMA, "sfx")).filter((file) => /\.(mp3|m4a|wav)$/.test(file))) {
    const id = name.replace(/\.\w+$/, "");
    const target = LOUDNESS[id];
    if (target === undefined) throw new StudioError(`no loudness target for drama/sfx/${name}`);
    const file = `sfx/${id}.wav`;
    normalize(path.join(DRAMA, "sfx", name), target, path.join(PUBLIC, file));
    sounds[id] = { file, duration: duration(path.join(PUBLIC, file)) };
  }

  const art: Record<string, { image: string; size: readonly [number, number] }> = {};
  const add = (key: string, source: string) => {
    const image = `art/${key}${path.extname(source)}`;
    copyFileSync(source, path.join(PUBLIC, image));
    art[key] = { image, size: pngSize(source) };
  };
  const { body, arm } = diverSprites();
  add("diver-body", body.file);
  add("diver-arm", arm.file);
  add("goldfish-juvenile", creatureSprite("goldfish", "juvenile").file);
  add("goldfish-sub-adult", creatureSprite("goldfish", "sub-adult").file);
  add("capture", path.join(CAPTURES, "en-US", "iPhone", "02_Grow.png"));
  const icon = path.join(DEFAULT_SITE, "public", "apps", "pixfin", "img", "pixfin-icon.png");
  if (!existsSync(icon)) throw new StudioError(`no app icon at ${icon}`);
  add("icon", icon);

  writeFileSync(path.join(PUBLIC, "drama.json"), JSON.stringify({ lines, sounds, art }));
  console.log(`Staged ${Object.keys(lines).length} lines, ${Object.keys(sounds).length} sounds and ${Object.keys(art).length} images.`);
}

async function bundled() {
  rmSync(path.join(STAGE_DIR, "bundle"), { recursive: true, force: true });
  return bundle({ entryPoint: ENTRY, outDir: path.join(STAGE_DIR, "bundle"), publicDir: PUBLIC, symlinkPublicDir: true });
}

async function main() {
  const [command, arg] = process.argv.slice(2);
  stage();
  if (command === "studio") {
    spawn("npx", ["remotion", "studio", ENTRY, "--public-dir", PUBLIC], { cwd: STUDIO, stdio: "inherit" });
    return;
  }
  await ensureBrowser();
  const serveUrl = await bundled();
  const composition = await selectComposition({ serveUrl, id: COMPOSITION, inputProps: {} });
  if (command === "stills") {
    const dir = path.join(STAGE_DIR, "stills");
    mkdirSync(dir, { recursive: true });
    for (const seconds of (arg ?? "0").split(",").map(Number)) {
      const output = path.join(dir, `t${seconds.toFixed(2)}.png`);
      await renderStill({ composition, serveUrl, output, frame: Math.round(seconds * FPS), overwrite: true, logLevel: "warn" });
      console.log(output);
    }
    return;
  }
  if (command !== "render") throw new StudioError("usage: node cli/drama.ts studio | render | stills <seconds,...>");
  mkdirSync(OUT, { recursive: true });
  const raw = path.join(STAGE_DIR, "raw.mp4");
  await renderMedia({ composition, serveUrl, codec: "h264", outputLocation: raw, crf: 16, audioBitrate: "320k", overwrite: true, logLevel: "warn" });
  // Social platforms play at about -14 LUFS: bring the mix there, the picture untouched.
  const output = path.join(OUT, "pixfin-drama-girlfriend.mp4");
  execFileSync("ffmpeg", ["-y", "-v", "error", "-i", raw, "-c:v", "copy", "-af", "loudnorm=I=-14:TP=-1:LRA=11", "-ar", "48000", "-c:a", "aac", "-b:a", "256k", "-movflags", "+faststart", output]);
  console.log(output);
}

main().catch((error: unknown) => {
  console.error(error instanceof StudioError ? error.message : error);
  process.exit(1);
});
