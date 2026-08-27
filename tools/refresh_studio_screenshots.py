#!/usr/bin/env python3
"""Refresh the screenshot-studio deck inputs from the latest `fastlane screenshots` capture.

    python3 tools/refresh_studio_screenshots.py
    python3 tools/refresh_studio_screenshots.py --dry-run
    python3 tools/refresh_studio_screenshots.py --locales all

This is the "regenerate the App Store screenshots" step: an **image-only** refresh of
`tools/screenshots-studio/`, the vendored Next.js editor that adds device frames, the gradient
and the captions on top of the raw device screens. Raw capture is a separate layer and already
done - `fastlane screenshots` owns it.

It copies

    fastlane/screenshots/<language>/<device>/NN_Name.png

to

    tools/screenshots-studio/public/screenshots/apple/<deck>/<locale>/NN.png

which is where the studio project's slides point (`/screenshots/apple/iphone/{locale}/01.png`).

Three things it deliberately does NOT do:

* **It never rewrites `app-store-screenshots.json`.** Slides reference fixed paths, so
  overwriting the PNGs refreshes every deck and preserves all slide copy. Editing the JSON is a
  separate job (seeding a new device deck, changing wording) and needs the dev server stopped
  first, or its autosave clobbers the edit.
* **It never touches the `watch/` deck.** Those two frames are already at their exact App Store
  size (422 x 514, an Apple Watch Ultra 3) and are uploaded raw - the studio has no watch deck to
  compose them into. They are reported so you know they are there.
* **It never exports.** The studio has no headless export; that is a manual browser step
  (hard-reload, then "Export bundle" once per device).

Dependencies: python3 and `sips` (both stock macOS), plus `ffmpeg` - but only when a source
frame actually carries an alpha channel, which is the one case a plain copy gets wrong.
"""

from __future__ import annotations

import argparse
import json
import re
import shutil
import subprocess
import sys
from pathlib import Path

# The studio's deck keys are the lowercase form of the capture's device folders
# (`iPhone` -> `iphone`), so the mapping is derived rather than tabulated - which
# is what keeps a Snapfile device swap from needing an edit here. `watch` has no
# deck key and drops out of the join on its own; it is reported separately.
FRAME_RE = re.compile(r"^(\d{2})_.+\.png$")

# Where the studio's slides point. `{locale}` in the project JSON resolves to the
# short locale code, not the App Store Connect one the capture folders use.
DECK_ROOT = Path("public") / "screenshots" / "apple"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    repo = Path(__file__).resolve().parent.parent
    parser.add_argument("--raw", type=Path, default=repo / "fastlane" / "screenshots",
                        help="capture directory (default: fastlane/screenshots)")
    parser.add_argument("--studio", type=Path, default=repo / "tools" / "screenshots-studio",
                        help="studio project directory (default: tools/screenshots-studio)")
    parser.add_argument("--locales", default="project",
                        help="'project' (default) refreshes only the locales the studio declares; "
                             "'all' seeds every captured language; or a comma-separated list")
    parser.add_argument("--dry-run", action="store_true", help="report what would change, write nothing")
    args = parser.parse_args()

    if not args.raw.is_dir():
        return fail(f"No capture at {args.raw} - run `fastlane screenshots` first.")

    project_file = args.studio / "app-store-screenshots.json"
    if not project_file.is_file():
        return fail(f"No studio project at {project_file}.")
    project = json.loads(project_file.read_text(encoding="utf-8"))

    # Decks that actually hold slides. An empty deck (the android ones) has nothing
    # to refresh, and seeding one is a JSON edit rather than an image copy.
    decks = {name: slides for name, slides in project.get("slidesByDevice", {}).items() if slides}
    if not decks:
        return fail("The studio project declares no slides - seed a deck before refreshing images.")

    languages = sorted(p.name for p in args.raw.iterdir() if p.is_dir())
    if not languages:
        return fail(f"{args.raw} holds no language folders.")

    locales = resolve_locales(args.locales, project, languages)
    if not locales:
        return fail(f"No locale matched. Studio declares {project.get('locales')}, capture has {languages}.")

    copied = flattened = 0
    problems: list[str] = []

    for locale in locales:
        language = match_language(locale, languages)
        if language is None:
            problems.append(f"locale '{locale}': no capture folder (have {', '.join(languages)})")
            continue

        for deck, slides in sorted(decks.items()):
            source_dir = match_device_dir(args.raw / language, deck)
            if source_dir is None:
                problems.append(f"{deck}/{locale}: no '{deck}' folder in {args.raw / language}"
                                + unorganized_hint(args.raw / language))
                continue

            frames = collect_frames(source_dir)
            if not frames:
                problems.append(f"{deck}/{locale}: {source_dir} holds no NN_Name.png frames")
                continue

            destination = args.studio / DECK_ROOT / deck / locale
            # Clear only the decks this run rebuilds, so refreshing one locale can't
            # strand another - and so a frame that disappeared from the capture
            # doesn't linger and quietly keep feeding a slide.
            if not args.dry_run:
                shutil.rmtree(destination, ignore_errors=True)
                destination.mkdir(parents=True, exist_ok=True)

            sizes = set()
            for number, source in sorted(frames.items()):
                target = destination / f"{number}.png"
                size = png_size(source)
                if size:
                    sizes.add(size)
                if args.dry_run:
                    copied += 1
                    continue
                if has_alpha(source):
                    # The editor renders a transparent PNG's alpha as BLACK, so an
                    # alpha channel has to go. Dropping the plane keeps RGB exactly,
                    # which is what PIL's `.convert("RGB")` did before it.
                    flatten(source, target)
                    flattened += 1
                else:
                    shutil.copy2(source, target)
                copied += 1

            report_deck(deck, locale, frames, slides, sizes, problems)

    report_watch(args.raw, locales, languages)

    verb = "would copy" if args.dry_run else "copied"
    print(f"\n{verb} {copied} frames" + (f" ({flattened} flattened from RGBA)" if flattened else ""))
    if problems:
        print("\nproblems:")
        for problem in problems:
            print(f"  ! {problem}")
        return 1
    if not args.dry_run:
        print("Now hard-reload the studio (⌘⇧R) and Export bundle once per device.")
    return 0


# --- resolution -------------------------------------------------------------


def resolve_locales(requested: str, project: dict, languages: list[str]) -> list[str]:
    """The studio locales to refresh.

    'project' is the honest default: the studio only renders the locales its JSON
    declares, so seeding folders it never reads is noise. 'all' derives a short
    locale from every captured language, for when you are about to add them.
    """
    if requested == "project":
        return list(project.get("locales") or [project.get("locale", "en")])
    if requested == "all":
        # `en-US` -> `en`, but `zh-Hans` keeps its script tag: the part before the
        # hyphen is a region only when it is uppercase.
        return sorted({lang.split("-")[0] if lang.split("-")[-1].isupper() else lang for lang in languages})
    return [item.strip() for item in requested.split(",") if item.strip()]


def match_language(locale: str, languages: list[str]) -> str | None:
    """The capture folder for a studio locale.

    The two vocabularies differ on purpose - the capture uses App Store Connect
    codes (`en-US`, `pt-BR`, `zh-Hant`) because that is what makes the deck
    uploadable without renaming, while the studio uses short ones. An exact match
    wins, then a regioned one.
    """
    if locale in languages:
        return locale
    regioned = [lang for lang in languages if lang.startswith(f"{locale}-")]
    return regioned[0] if len(regioned) == 1 else None


def match_device_dir(language_dir: Path, deck: str) -> Path | None:
    """The capture's device folder for a studio deck key, matched case-insensitively."""
    if not language_dir.is_dir():
        return None
    for entry in sorted(language_dir.iterdir()):
        if entry.is_dir() and entry.name.lower() == deck:
            return entry
    return None


def unorganized_hint(language_dir: Path) -> str:
    """The one wrong-state worth naming rather than leaving the caller to guess.

    snapshot writes flat and device-prefixed (`iPhone 16 Pro Max-01_Hero.png`);
    the lane's `organize_screenshots!` is what files that into per-device folders.
    A run that died between the two leaves exactly this, and "no 'iphone' folder"
    on its own reads as a missing capture rather than an unfinished one.
    """
    if language_dir.is_dir() and any(re.search(r"-\d{2}_.+\.png$", p.name) for p in language_dir.glob("*.png")):
        return " (the capture is still flat and device-prefixed - `fastlane screenshots` files it)"
    return ""


def collect_frames(source_dir: Path) -> dict[str, Path]:
    """`{'01': .../01_Hero.png}` - the deck drops the frame name and keeps the number."""
    frames: dict[str, Path] = {}
    for path in sorted(source_dir.glob("*.png")):
        match = FRAME_RE.match(path.name)
        if match:
            frames[match.group(1)] = path
    return frames


# --- image ------------------------------------------------------------------


def has_alpha(path: Path) -> bool:
    out = run(["sips", "-g", "hasAlpha", str(path)])
    return "hasAlpha: yes" in out


def png_size(path: Path) -> tuple[int, int] | None:
    out = run(["sips", "-g", "pixelWidth", "-g", "pixelHeight", str(path)])
    width = re.search(r"pixelWidth:\s*(\d+)", out)
    height = re.search(r"pixelHeight:\s*(\d+)", out)
    return (int(width.group(1)), int(height.group(1))) if width and height else None


def flatten(source: Path, target: Path) -> None:
    """Drop the alpha plane, keeping RGB byte-for-byte. PNG in, PNG out, lossless."""
    result = subprocess.run(
        ["ffmpeg", "-v", "error", "-y", "-i", str(source), "-pix_fmt", "rgb24", str(target)],
        capture_output=True, text=True,
    )
    if result.returncode != 0 or not target.exists():
        raise SystemExit(
            f"Could not flatten {source.name}: {result.stderr.strip() or 'ffmpeg failed'}\n"
            "ffmpeg is only needed for frames that carry an alpha channel - `brew install ffmpeg`."
        )


def run(command: list[str]) -> str:
    return subprocess.run(command, capture_output=True, text=True).stdout


# --- reporting --------------------------------------------------------------


def report_deck(deck, locale, frames, slides, sizes, problems) -> None:
    size = "/".join(f"{w}x{h}" for w, h in sorted(sizes)) if sizes else "?"
    print(f"  {deck}/{locale}: {len(frames)} frames at {size}")

    # A deck whose frames disagree on size has a stale hand-capture mixed into it,
    # which is the failure that shows up as one soft slide after framing.
    if len(sizes) > 1:
        problems.append(f"{deck}/{locale}: frames disagree on size ({size}) - re-capture the odd one")

    wanted = {m.group(1) for m in (re.search(r"/(\d{2})\.png$", str(s.get("screenshot", ""))) for s in slides) if m}
    missing = sorted(wanted - set(frames))
    if missing:
        problems.append(f"{deck}/{locale}: slides reference {', '.join(missing)}.png with no capture behind them")
    extra = sorted(set(frames) - wanted)
    if extra:
        print(f"    (captured but unused by any slide: {', '.join(extra)})")


def report_watch(raw: Path, locales, languages) -> None:
    found = []
    for locale in locales:
        language = match_language(locale, languages)
        if language is None:
            continue
        watch_dir = raw / language / "watch"
        if watch_dir.is_dir():
            found += sorted(p.name for p in watch_dir.glob("*.png"))
    if found:
        print(f"\n  watch: {len(found)} frames left in place - already at their App Store size, upload raw")


def fail(message: str) -> int:
    print(f"error: {message}", file=sys.stderr)
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
