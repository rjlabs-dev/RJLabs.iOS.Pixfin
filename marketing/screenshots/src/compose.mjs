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
//
// Usage:
//   node compose.mjs [--locales en-US,ja] [--devices iPhone] [--frames 01,05]
//                    [--src DIR] [--out DIR] [--chrome PATH] [--jobs N] [--keep-html]

import { spawn } from "node:child_process";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, copyFileSync, statSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

const SRC_DIR = path.dirname(fileURLToPath(import.meta.url));
const REPO = path.resolve(SRC_DIR, "..", "..", "..");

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
    const bezel = path.join(SRC_DIR, "assets", "mockup.png");
    return `
      <img src="${fileURL(bezel)}" style="display:block;width:100%;height:100%">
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

function shoot(chrome, html, out, w, h) {
  return new Promise((resolve, reject) => {
    const args = [
      "--headless",
      "--disable-gpu",
      "--no-sandbox",
      "--hide-scrollbars",
      "--force-device-scale-factor=1",
      "--allow-file-access-from-files",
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
const srcRoot = path.resolve(args.src || path.join(REPO, "fastlane", "screenshots"));
const outRoot = path.resolve(args.out || path.join(REPO, "marketing", "screenshots"));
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
const captions = JSON.parse(readFileSync(captionsPath, "utf8")).frames;
const dirs = (p) => readdirSync(p, { withFileTypes: true }).filter((e) => e.isDirectory()).map((e) => e.name);

let locales = dirs(srcRoot).sort();
if (wantLocales) locales = locales.filter((l) => wantLocales.includes(l));
if (!locales.length) { console.error("No matching locales."); process.exit(1); }

const tmpHtml = mkdtempSync(path.join(tmpdir(), "pixfin-html-"));
const tasks = [];
const passthrough = [];
const warnings = [];

for (const locale of locales) {
  for (const device of dirs(path.join(srcRoot, locale)).sort()) {
    if (wantDevices && !wantDevices.includes(device)) continue;
    const inDir = path.join(srcRoot, locale, device);
    const outDir = path.join(outRoot, locale, device);
    const shots = readdirSync(inDir).filter((f) => f.endsWith(".png")).sort();

    for (const file of shots) {
      const frameId = file.replace(/\.png$/, "");
      if (wantFrames && !wantFrames.some((f) => frameId.startsWith(f) || frameId === f)) continue;
      const src = path.join(inDir, file);
      const dst = path.join(outDir, file);

      if (PASSTHROUGH_DEVICES.includes(device)) { passthrough.push({ src, dst, outDir }); continue; }

      const dev = DEVICES[device];
      if (!dev) { warnings.push(`skipped ${locale}/${device} — no output size defined for that device`); continue; }

      const perLocale = captions[frameId];
      if (!perLocale) { warnings.push(`skipped ${locale}/${device}/${file} — no caption for frame "${frameId}"`); continue; }
      const caption = perLocale[locale] || perLocale["en-US"];
      if (!perLocale[locale]) warnings.push(`${locale}: frame "${frameId}" has no caption, fell back to en-US`);

      const html = path.join(tmpHtml, `${locale}-${device}-${frameId}.html`);
      writeFileSync(html, buildHTML(dev, caption, src));
      tasks.push({ locale, device, frameId, html, dst, outDir, w: dev.w, h: dev.h });
    }
  }
}

for (const { outDir } of [...tasks, ...passthrough]) mkdirSync(outDir, { recursive: true });
for (const { src, dst } of passthrough) copyFileSync(src, dst);

console.log(`Composing ${tasks.length} screenshots across ${locales.length} locale(s) — ${jobs} at a time`);
if (passthrough.length) console.log(`Copied ${passthrough.length} watch frame(s) through unchanged`);

let done = 0;
const failures = [];
const queue = tasks.slice();

async function worker() {
  for (;;) {
    const t = queue.shift();
    if (!t) return;
    try {
      await shoot(chrome, t.html, t.dst, t.w, t.h);
      const { w, h } = pngSize(t.dst);
      if (w !== t.w || h !== t.h) throw new Error(`wrote ${w}x${h}, expected ${t.w}x${t.h}`);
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
console.log(`\nOK — ${tasks.length} composed + ${passthrough.length} copied -> ${path.relative(REPO, outRoot)}/`);
