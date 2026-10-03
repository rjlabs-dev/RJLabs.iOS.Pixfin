#!/usr/bin/env node
//
// Composes App Store-ready screenshots from the bare device captures that
// `fastlane screenshots` writes.
//
//   in   fastlane/screenshots/<locale>/{iPhone,iPad,watch}/NN_Name.png
//   out  marketing/screenshots/<locale>/{iPhone,iPad,watch}/NN_Name.png
//
// Each phone/tablet frame is redrawn on a themed gradient with its marketing
// caption above the device, in the "device bottom" layout, at the exact pixel
// size App Store Connect expects. Watch frames are copied through untouched:
// they are already at their own store size and take no device frame.
//
// WHY A BROWSER. The layout below is a port of the local screenshots-studio
// editor, which renders in Chrome. Every caption carries an emoji and three of
// the nine locales are CJK, so the renderer has to do per-glyph font fallback
// and colour-emoji bitmaps. Rendering the same HTML in headless Chrome gets
// both for free and keeps the output identical to what the editor previews;
// an SVG rasteriser was tried first and returns emoji as flat monochrome
// silhouettes, which is plainly wrong on a store listing.
//
// Deliberately dependency-free (no npm install, no venv) — it shells out to the
// Chrome already on the machine and uses nothing but the Node standard library.
// (--web additionally needs cwebp; the store path above does not.)
//
// --web renders the same framed phone for the rjlabs.app landing pages instead:
// no caption, transparent around the device, WebP, one flat directory per web
// locale. See the WEB block below.
//
//   out  <--out>/<webLocale>/NN_name.webp
//
// RETIRED FRAMES. Every output directory a run touches is left holding exactly the
// frames it can compose from the captures, whatever --frames narrows the render to,
// so a frame renamed or dropped from the capture suite loses its old output here
// rather than being uploaded beside its replacement. Without it, the retired
// 04_DeepSea jellyfish stayed fourth in every App Store deck and on the landing
// pages after 04_FloodedForest replaced it.
//
// Usage:
//   node compose.mjs [--locales en-US,ja] [--devices iPhone] [--frames 01,05]
//                    [--src DIR] [--out DIR] [--chrome PATH] [--jobs N] [--keep-html]
//   node compose.mjs --web --out ../../../../RJLabs.Web.RJLabs/public/apps/pixfin/img

import { spawn, spawnSync } from "node:child_process";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, copyFileSync, statSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

const SRC_DIR = path.dirname(fileURLToPath(import.meta.url));
const REPO = path.resolve(SRC_DIR, "..", "..", "..");
// The iPhone bezel lives with the studio that is replacing this renderer; both draw it.
const IPHONE_BEZEL = path.join(REPO, "marketing", "studio", "src", "devices", "iphone-bezel.png");

// ---------- Design constants (ported from the studio; keep in sync by hand) ----------

// "ocean-fresh" theme.
const THEME = { bg: "#E0F2FE", fg: "#0C4A6E", accent: "#0284C7" };

// Frame aspect ratios (width / height), matching the device art below.
const MK_RATIO = 1022 / 2082; // iPhone bezel PNG
const IPAD_RATIO = 0.77;

// Screen cut-out inside the iPhone bezel PNG, pre-measured, as percentages.
const PHONE_SCREEN = {
  L: (52 / 1022) * 100,
  T: (46 / 2082) * 100,
  W: (918 / 1022) * 100,
  H: (1990 / 2082) * 100,
  RX: (126 / 918) * 100,
  RY: (126 / 1990) * 100,
};

// Output canvases. These are App Store Connect display sizes and are the whole
// point of the lane: the raw iPhone capture is 6.9" (1320x2868) and is scaled
// down into the 6.5" canvas here, so the store slot is filled from one capture
// run rather than a second pass on a second simulator.
const DEVICES = {
  iPhone: { w: 1284, h: 2778, frame: "iphone", aspect: MK_RATIO, clamp: 0.84 },
  iPad: { w: 2064, h: 2752, frame: "ipad", aspect: IPAD_RATIO, clamp: 0.75 },
};

// Copied through as-is — already at store size, and a watch screenshot is
// conventionally bare rather than framed.
const PASSTHROUGH_DEVICES = ["watch"];

// --- Web mode (--web) ---------------------------------------------------------
//
// The landing pages at rjlabs.app/apps/pixfin/ want the same framed phone as the
// store, minus everything specific to a store slot: no caption (the page writes
// its own, in real translatable selectable text next to the image), no themed
// background (the page supplies the section colour), and a canvas that is just
// the device plus room for its shadow. iPhone only — the pages never draw the
// iPad deck, and the watch already appears inside 07_WidgetAndWatch.
const WEB = {
  // 720px of device covers the widest the phone is ever drawn on the page
  // (~360 CSS px) at 2x.
  deviceW: 720,
  // Room for the shadow, which is baked into the image rather than applied in
  // CSS: the frame is a transparent PNG, so a CSS box-shadow would trace its
  // rectangular bounding box instead of the phone's silhouette. drop-shadow()
  // follows the alpha channel, so it has to happen here, at render time.
  pad: 64,
  shadow: "0 24px 48px rgba(12,74,110,0.30)",
  quality: 78,
};

// App Store Connect locale -> the lowercase BCP-47 segment the site uses in its
// URLs (/apps/pixfin/pt-br/, not /pt-BR/). A store locale missing from this map
// is skipped in web mode rather than guessed at: the site ships exactly these
// nine, and a tenth would silently produce an image set no page references.
const WEB_LOCALES = {
  "en-US": "en",
  "de-DE": "de",
  "es-ES": "es",
  "fr-FR": "fr",
  it: "it",
  ja: "ja",
  "pt-BR": "pt-br",
  "zh-Hans": "zh-hans",
  "zh-Hant": "zh-hant",
};

const FONT_STACK = `-apple-system, "SF Pro Display", "Helvetica Neue", Arial, sans-serif`;

// Darken a hex colour by a percentage, the way the studio's gradient does.
function shade(hex, percent) {
  const n = parseInt(hex.replace("#", ""), 16);
  const amt = Math.round((255 * percent) / 100);
  const ch = [(n >> 16) & 255, (n >> 8) & 255, n & 255].map((v) => Math.max(0, Math.min(255, v + amt)));
  return `#${((ch[0] << 16) | (ch[1] << 8) | ch[2]).toString(16).padStart(6, "0")}`;
}

// Typography scales off this. Portrait canvases cap against height as well as
// width: a squat portrait canvas (iPad, 4:3) is much wider than a tall one
// (iPhone) while having less vertical room and a proportionally taller device,
// so scaling on width alone gives it the biggest type and the smallest gap to
// put it in, and a two-line headline then collides with the device's top edge.
function typeUnit(cW, cH) {
  return cH >= cW ? Math.min(cW, cH * 0.6) : Math.min(cW, cH);
}

// "device bottom": caption pinned top, whole device anchored to the bottom edge.
function layout(dev) {
  const { w: cW, h: cH, aspect, clamp } = dev;
  const widthFrac = Math.min(clamp, 0.72 * (cH / cW) * aspect);
  const deviceW = widthFrac * cW;
  const deviceH = deviceW / aspect;
  return {
    caption: { x: cW * 0.08, y: cH * 0.08, w: cW * 0.84, h: cH * 0.28 },
    device: { x: (cW - deviceW) / 2, y: cH - deviceH - cH * 0.02, w: deviceW, h: deviceH },
    unit: typeUnit(cW, cH),
  };
}

// ---------- HTML ----------

const esc = (s) => String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
const fileURL = (p) => `file://${encodeURI(path.resolve(p)).replace(/#/g, "%23")}`;

function deviceHTML(dev, shot) {
  const shotImg = `<img src="${fileURL(shot)}" style="display:block;width:100%;height:100%;object-fit:cover;object-position:top">`;
  if (dev.frame === "iphone") {
    return `
      <img src="${fileURL(IPHONE_BEZEL)}" style="display:block;width:100%;height:100%">
      <div style="position:absolute;z-index:10;overflow:hidden;
                  left:${PHONE_SCREEN.L}%;top:${PHONE_SCREEN.T}%;
                  width:${PHONE_SCREEN.W}%;height:${PHONE_SCREEN.H}%;
                  border-radius:${PHONE_SCREEN.RX}% / ${PHONE_SCREEN.RY}%;background:#111">${shotImg}</div>`;
  }
  return `
    <div style="width:100%;height:100%;border-radius:5% / 3.6%;position:relative;overflow:hidden;
                background:linear-gradient(180deg,#2C2C2E 0%,#1C1C1E 100%);
                box-shadow:inset 0 0 0 1px rgba(255,255,255,0.1), 0 8px 40px rgba(0,0,0,0.6)">
      <div style="position:absolute;top:1.2%;left:50%;transform:translateX(-50%);
                  width:0.9%;height:0.65%;border-radius:50%;background:#111113;z-index:20"></div>
      <div style="position:absolute;left:4%;top:2.8%;width:92%;height:94.4%;
                  border-radius:2.2% / 1.6%;overflow:hidden;background:#000">${shotImg}</div>
    </div>`;
}

function buildHTML(dev, caption, shot) {
  const { w: cW, h: cH } = dev;
  const L = layout(dev);
  const u = L.unit;
  const blob = (x, y, size, opacity) =>
    `<div style="position:absolute;left:${x}%;top:${y}%;width:${size}%;aspect-ratio:1/1;
                 background:${THEME.accent};border-radius:50%;filter:blur(${cW * 0.06}px);opacity:${opacity}"></div>`;

  return `<!doctype html><html><head><meta charset="utf-8"><style>
  html,body{margin:0;padding:0}
  body{width:${cW}px;height:${cH}px;overflow:hidden;font-family:${FONT_STACK};
       background:linear-gradient(160deg, ${THEME.bg} 0%, ${shade(THEME.bg, -6)} 100%)}
  </style></head><body>
  ${blob(-15, -10, 55, 0.32)}
  ${blob(70, 75, 45, 0.25)}
  <div style="position:absolute;left:${L.caption.x}px;top:${L.caption.y}px;
              width:${L.caption.w}px;height:${L.caption.h}px;text-align:center">
    <div style="font-size:${u * 0.028}px;font-weight:600;letter-spacing:${u * 0.0015}px;
                color:${THEME.accent};text-transform:uppercase;
                margin-bottom:${u * 0.018}px;min-height:${u * 0.03}px">${esc(caption.label)}</div>
    <div style="font-size:${u * 0.092}px;font-weight:700;line-height:0.96;
                letter-spacing:${-u * 0.001}px;color:${THEME.fg};white-space:pre-line">${esc(caption.headline)}</div>
  </div>
  <div style="position:absolute;left:${L.device.x}px;top:${L.device.y}px;
              width:${L.device.w}px;height:${L.device.h}px">${deviceHTML(dev, shot)}</div>
  </body></html>`;
}

// The web canvas: one framed phone, centred, with `pad` of empty space on every
// side for the baked shadow to fall into.
function webCanvas() {
  const deviceW = WEB.deviceW;
  const deviceH = Math.round(deviceW / MK_RATIO);
  return { w: deviceW + WEB.pad * 2, h: deviceH + WEB.pad * 2, deviceW, deviceH };
}

function buildWebHTML(shot) {
  const c = webCanvas();
  return `<!doctype html><html><head><meta charset="utf-8"><style>
  html,body{margin:0;padding:0;background:transparent}
  body{width:${c.w}px;height:${c.h}px;overflow:hidden}
  </style></head><body>
  <div style="position:absolute;left:${WEB.pad}px;top:${WEB.pad}px;
              width:${c.deviceW}px;height:${c.deviceH}px;
              filter:drop-shadow(${WEB.shadow})">${deviceHTML(DEVICES.iPhone, shot)}</div>
  </body></html>`;
}

// ---------- Chrome ----------

const CHROME_CANDIDATES = [
  "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
  "/Applications/Chromium.app/Contents/MacOS/Chromium",
  "/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge",
];

function findChrome(override) {
  const found = (override ? [override] : CHROME_CANDIDATES).find((p) => existsSync(p));
  if (!found) {
    throw new Error(
      `No Chrome/Chromium found. Install Google Chrome or pass --chrome PATH.\nLooked in:\n  ${CHROME_CANDIDATES.join("\n  ")}`,
    );
  }
  return found;
}

const SHOT_TIMEOUT_MS = 60_000;

function shoot(chrome, html, out, w, h, transparent = false) {
  return new Promise((resolve, reject) => {
    const args = [
      "--headless",
      "--disable-gpu",
      "--no-sandbox",
      "--hide-scrollbars",
      "--force-device-scale-factor=1",
      "--allow-file-access-from-files",
      // Store frames paint their own opaque background; web frames must keep the
      // alpha around the phone so the page's section colour shows through.
      ...(transparent ? ["--default-background-color=00000000"] : []),
      // The page pulls two local PNGs; without a virtual-time budget Chrome can
      // capture before the larger one has decoded and bake an empty screen.
      "--virtual-time-budget=5000",
      `--window-size=${w},${h}`,
      `--screenshot=${out}`,
      fileURL(html),
    ];
    // Deliberately NO --user-data-dir. Headless Chrome already runs on a
    // throwaway profile, and passing an explicit one makes it write the
    // screenshot and then never exit, which wedges the whole run. Concurrent
    // instances without it were verified clean.
    const p = spawn(chrome, args, { stdio: ["ignore", "ignore", "pipe"] });
    let err = "";
    p.stderr.on("data", (d) => (err += d));
    const watchdog = setTimeout(() => p.kill("SIGKILL"), SHOT_TIMEOUT_MS);
    p.on("close", (code, signal) => {
      clearTimeout(watchdog);
      if (signal) reject(new Error(`chrome killed (${signal}) after ${SHOT_TIMEOUT_MS / 1000}s`));
      else if (code !== 0 || !existsSync(out)) reject(new Error(`chrome exited ${code}: ${err.trim().split("\n").slice(-3).join(" ")}`));
      else resolve();
    });
  });
}

// PNG header: width and height are big-endian uint32 at byte 16 and 20.
function pngSize(file) {
  const b = readFileSync(file).subarray(0, 24);
  return { w: b.readUInt32BE(16), h: b.readUInt32BE(20) };
}

// ---------- WebP (web mode only) ----------
//
// Chrome only screenshots PNG, and a landing page should not ship 63 of those.
// cwebp is the one extra binary this script needs, and only in web mode - the
// store path stays PNG-only and dependency-free.
function requireCwebp() {
  const probe = spawnSync("cwebp", ["-version"], { stdio: "ignore" });
  if (probe.error) {
    throw new Error("cwebp not found — web mode needs it. Install with: brew install webp");
  }
}

function toWebp(png, webp, quality) {
  return new Promise((resolve, reject) => {
    const p = spawn("cwebp", ["-quiet", "-q", String(quality), "-alpha_q", "100", png, "-o", webp], {
      stdio: ["ignore", "ignore", "pipe"],
    });
    let err = "";
    p.stderr.on("data", (d) => (err += d));
    p.on("close", (code) => {
      if (code !== 0 || !existsSync(webp)) reject(new Error(`cwebp exited ${code}: ${err.trim()}`));
      else resolve();
    });
  });
}

// ---------- Main ----------

function parseArgs(argv) {
  const out = {};
  for (let i = 0; i < argv.length; i++) {
    if (!argv[i].startsWith("--")) continue;
    const key = argv[i].slice(2);
    const next = argv[i + 1];
    if (next === undefined || next.startsWith("--")) out[key] = true;
    else { out[key] = next; i++; }
  }
  return out;
}

const args = parseArgs(process.argv.slice(2));
const webMode = Boolean(args.web);
const srcRoot = path.resolve(args.src || path.join(REPO, "fastlane", "screenshots"));
const outRoot = path.resolve(
  args.out || path.join(REPO, "marketing", webMode ? "screenshots-web" : "screenshots"),
);
const captionsPath = path.join(SRC_DIR, "captions.json");
const jobs = Math.max(1, parseInt(args.jobs || "6", 10));
const only = (v) => (typeof v === "string" ? v.split(",").map((s) => s.trim()).filter(Boolean) : null);
const wantLocales = only(args.locales);
const wantDevices = only(args.devices);
const wantFrames = only(args.frames);

if (!existsSync(srcRoot)) {
  console.error(`No captures at ${srcRoot} — run \`fastlane screenshots\` first.`);
  process.exit(1);
}

const chrome = findChrome(typeof args.chrome === "string" ? args.chrome : null);
if (webMode) requireCwebp();
const captions = JSON.parse(readFileSync(captionsPath, "utf8")).frames;
const dirs = (p) => readdirSync(p, { withFileTypes: true }).filter((e) => e.isDirectory()).map((e) => e.name);

const tmpHtml = mkdtempSync(path.join(tmpdir(), "pixfin-html-"));
const tasks = [];
const passthrough = [];
const warnings = [];
// Every output directory this run owns, with the frame files it should hold when done.
const decks = [];
const webC = webCanvas();
const wanted = (frameId) => !wantFrames || wantFrames.some((f) => frameId.startsWith(f) || frameId === f);

let locales = dirs(srcRoot).sort();
if (wantLocales) locales = locales.filter((l) => wantLocales.includes(l));
if (webMode) {
  locales = locales.filter((l) => {
    if (WEB_LOCALES[l]) return true;
    warnings.push(`skipped ${l} — no web locale mapped for it (see WEB_LOCALES)`);
    return false;
  });
}
if (!locales.length) { console.error("No matching locales."); process.exit(1); }

for (const locale of locales) {
  for (const device of dirs(path.join(srcRoot, locale)).sort()) {
    if (wantDevices && !wantDevices.includes(device)) continue;
    // The pages only ever draw the phone: the iPad deck is never shown, and the
    // watch appears inside 07_WidgetAndWatch rather than as its own image.
    if (webMode && device !== "iPhone") continue;
    const passthroughDevice = !webMode && PASSTHROUGH_DEVICES.includes(device);
    const dev = DEVICES[device];
    if (!webMode && !passthroughDevice && !dev) {
      warnings.push(`skipped ${locale}/${device} — no output size defined for that device`);
      continue;
    }
    const inDir = path.join(srcRoot, locale, device);
    const outDir = webMode
      ? path.join(outRoot, WEB_LOCALES[locale])
      : path.join(outRoot, locale, device);
    const shots = readdirSync(inDir).filter((f) => f.endsWith(".png")).sort();
    // Filled for every capture that can be composed, BEFORE the --frames filter, so a
    // narrowed run never mistakes the frames it isn't re-rendering for retired ones.
    const keep = new Set();
    decks.push({ outDir, keep });

    for (const file of shots) {
      const frameId = file.replace(/\.png$/, "");
      const src = path.join(inDir, file);

      if (webMode) {
        // Lowercased on the way out: these become URL path segments.
        const name = `${frameId.toLowerCase()}.webp`;
        keep.add(name);
        if (!wanted(frameId)) continue;
        const dst = path.join(outDir, name);
        const html = path.join(tmpHtml, `web-${locale}-${frameId}.html`);
        writeFileSync(html, buildWebHTML(src));
        tasks.push({ locale, device, frameId, html, dst, outDir, w: webC.w, h: webC.h, web: true });
        continue;
      }

      const dst = path.join(outDir, file);
      if (passthroughDevice) {
        keep.add(file);
        if (wanted(frameId)) passthrough.push({ src, dst, outDir });
        continue;
      }

      const perLocale = captions[frameId];
      if (!perLocale) { warnings.push(`skipped ${locale}/${device}/${file} — no caption for frame "${frameId}"`); continue; }
      keep.add(file);
      if (!wanted(frameId)) continue;
      const caption = perLocale[locale] || perLocale["en-US"];
      if (!perLocale[locale]) warnings.push(`${locale}: frame "${frameId}" has no caption, fell back to en-US`);

      const html = path.join(tmpHtml, `${locale}-${device}-${frameId}.html`);
      writeFileSync(html, buildHTML(dev, caption, src));
      tasks.push({ locale, device, frameId, html, dst, outDir, w: dev.w, h: dev.h });
    }
  }
}

// Retired frames: anything named like a frame, in a directory this run owns, that no
// capture produces any more. Only frame-named files are candidates, so nothing else a
// directory might hold is at risk.
const FRAME_FILE = webMode ? /^\d{2}_.+\.webp$/ : /^\d{2}_.+\.png$/;
const retired = [];
for (const { outDir, keep } of decks) {
  if (!existsSync(outDir)) continue;
  for (const entry of readdirSync(outDir, { withFileTypes: true })) {
    if (!entry.isFile() || !FRAME_FILE.test(entry.name) || keep.has(entry.name)) continue;
    rmSync(path.join(outDir, entry.name), { force: true });
    retired.push(path.relative(outRoot, path.join(outDir, entry.name)));
  }
}

for (const { outDir } of [...tasks, ...passthrough]) mkdirSync(outDir, { recursive: true });
for (const { src, dst } of passthrough) copyFileSync(src, dst);

const what = webMode ? `web frames (${webC.w}x${webC.h})` : "screenshots";
if (retired.length) console.log(`Removed ${retired.length} retired frame(s) no capture produces any more: ${retired.sort().join(", ")}`);
console.log(`Composing ${tasks.length} ${what} across ${locales.length} locale(s) — ${jobs} at a time`);
if (passthrough.length) console.log(`Copied ${passthrough.length} watch frame(s) through unchanged`);

let done = 0;
const failures = [];
const queue = tasks.slice();

async function worker() {
  for (;;) {
    const t = queue.shift();
    if (!t) return;
    try {
      if (t.web) {
        // Chrome only screenshots PNG, so the size assertion still runs against
        // one; the WebP is derived from it and the intermediate is dropped.
        const tmpPng = `${t.dst}.png`;
        await shoot(chrome, t.html, tmpPng, t.w, t.h, true);
        const { w, h } = pngSize(tmpPng);
        if (w !== t.w || h !== t.h) throw new Error(`wrote ${w}x${h}, expected ${t.w}x${t.h}`);
        await toWebp(tmpPng, t.dst, WEB.quality);
        rmSync(tmpPng, { force: true });
      } else {
        await shoot(chrome, t.html, t.dst, t.w, t.h);
        const { w, h } = pngSize(t.dst);
        if (w !== t.w || h !== t.h) throw new Error(`wrote ${w}x${h}, expected ${t.w}x${t.h}`);
      }
    } catch (e) {
      failures.push(`${t.locale}/${t.device}/${t.frameId}: ${e.message}`);
    }
    done++;
    if (done % 10 === 0 || done === tasks.length) console.log(`  ${done}/${tasks.length}`);
  }
}

await Promise.all(Array.from({ length: Math.min(jobs, tasks.length) }, worker));

if (!args["keep-html"]) rmSync(tmpHtml, { recursive: true, force: true });
else console.log(`HTML kept at ${tmpHtml}`);

for (const w of [...new Set(warnings)]) console.log(`  ! ${w}`);
if (failures.length) {
  console.error(`\n${failures.length} failed:`);
  for (const f of failures) console.error(`  x ${f}`);
  process.exit(1);
}
if (webMode) {
  const bytes = tasks.reduce((n, t) => n + (existsSync(t.dst) ? statSync(t.dst).size : 0), 0);
  console.log(`\nOK — ${tasks.length} web frames, ${(bytes / 1e6).toFixed(1)} MB -> ${outRoot}/`);
} else {
  console.log(`\nOK — ${tasks.length} composed + ${passthrough.length} copied -> ${path.relative(REPO, outRoot)}/`);
}
