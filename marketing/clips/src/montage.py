#!/usr/bin/env python3
"""Join the numbered journey beats into the single promoter video.

The deliverable is ONE continuous walk through the app, sent to every promoter. It has to work
whether they narrate over it or just lay music on top, so each beat holds long enough to speak a
sentence over while still containing visible motion.

**This script does not cut.** It concatenates `1.mov`, `2.mov`, … in numeric order and nothing
else, so the numbered clips it consumes must ALREADY be trimmed to the target lengths in
`VideoUITests`' beat table (which sum to ~35s) — that trim is a manual edit step, not something
this does. The only thing that happens here is normalising every segment to the same frame size
and rate so ffmpeg can join clips that came from different sources (a real device and a
simulator record at different resolutions).

That matters because the intended workflow is to record on a **real device**: the simulator
drops frames on exactly the animation-heavy moments this video is made of. Record each beat by
hand following the scheme arguments in `VideoUITests`, keep the generous untrimmed take as
`<locale>/raw/<n>.MP4`, trim it to its target length as `<locale>/<n>.mov`, and run this. Only
`<int>.<mov|mp4>` at a locale folder's ROOT is picked up, so `raw/` is ignored by construction
and the originals can stay next to the cuts. Every locale folder present is assembled — English
included, so there is no special case — into `pixfin-journey-<locale>.mp4` (1080×1920, 30fps,
silent, ~35s).

Dependency-free: stdlib + ffmpeg, same constraint as the pilot's beatgrid.py.

    python3 marketing/clips/src/montage.py            # join every locale folder present
    python3 marketing/clips/src/montage.py --probe    # what's here, and how long each beat runs
"""

from __future__ import annotations

import argparse
import json
import re
import shutil
import subprocess
import sys
from pathlib import Path

CLIPS = Path(__file__).resolve().parent.parent

# Recordings live one folder per locale — marketing/clips/en_US/1.mov, .../ja_JP/1.mov — including
# English, so there is no special case. Each folder assembles to pixfin-journey-<locale>.mp4.
def output_for(locale: str) -> Path:
    return CLIPS / f"pixfin-journey-{locale}.mp4"

# 9:16 delivery. Sources are taller than 9:16 (both the simulator and a real device record the
# full screen), so segments are scaled to width and cropped rather than letterboxed — that fills
# the frame and throws away the status bar and the home indicator, which we want gone anyway.
WIDTH, HEIGHT = 1080, 1920
FPS = 30

# How much of the scaled frame comes off the TOP, as a fraction of its height.
#
# The crop has to lose ~420 rows somewhere, and taking them evenly off both ends is what a
# centred crop does — which cost the top row everything that matters. It removed the
# "Day N · Stage" caption outright and cut the quick-stat pills through the middle, so the
# assembled video lost the one on-screen label naming the growth stage the whole thing is
# demonstrating, and the pills read as a rendering bug. Biasing the cut upward keeps that row
# whole and takes the excess off the bottom instead, where the tab bar sits and is unwanted
# anyway.
#
# A fraction rather than a pixel count so it tracks the recording's own scale: it needs to clear
# the status bar and the Dynamic Island, both of which are sized relative to the screen.
#
# The value is what centres the chrome rather than a preference. Measured on a 1290x2796
# recording, scaled to 1080 wide: the status bar ends by row 122, the quick-stat pills begin
# around 158, and the progress-bar card ends at 2058. So everything that matters spans 1900 rows
# inside a 1920-row frame - 20 rows of slack, total. Splitting that evenly puts the cut at 148,
# which leaves about ten rows above the pills and ten below the card.
#
# Erring either way costs something real and the margins are too thin to guess at: a smaller
# inset clips the bottom of the steps card (131 cut it by seven rows), and a larger one crowds
# the day-counter line against the top edge. Re-measure before changing it.
TOP_INSET_FRACTION = 0.0633

# What each beat is, purely so --probe can name them. The order is the video. Beats 2-6 are all
# the same `water-morph` shot with a different species, which is why this maps beats, not shots.
BEATS = {
    1: "goldfish, full ladder (hatchling → mature)",
    2: "octopus morph",
    3: "jellyfish morph",
    4: "seahorse morph",
    5: "giant squid morph",
    6: "blue tang morph",
    7: "clownfish completion — the payoff",
    8: "every creature you raise (gallery)",
    9: "real species, real facts (encyclopedia)",
    10: "and it tracks all of it (stats) — the closing beat",
}


def require_ffmpeg() -> None:
    for tool in ("ffmpeg", "ffprobe"):
        if shutil.which(tool) is None:
            sys.exit(f"{tool} not found on PATH. Install it (brew install ffmpeg) and re-run.")


def duration_of(path: Path) -> float:
    out = subprocess.run(
        ["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "json", str(path)],
        capture_output=True, text=True, check=True,
    ).stdout
    return float(json.loads(out)["format"]["duration"])


def dimensions_of(path: Path) -> tuple[int, int]:
    out = subprocess.run(
        ["ffprobe", "-v", "error", "-select_streams", "v:0",
         "-show_entries", "stream=width,height", "-of", "json", str(path)],
        capture_output=True, text=True, check=True,
    ).stdout
    stream = json.loads(out)["streams"][0]
    return int(stream["width"]), int(stream["height"])


def crop_offset(path: Path) -> int:
    """Rows to take off the top of this clip once it is scaled to `WIDTH`.

    Mirrors what `scale={WIDTH}:-2` produces — width-locked, height rounded to the nearest even
    number — then applies `TOP_INSET_FRACTION`, clamped so a source that is barely taller than
    9:16 cannot ask for more rows than there are to spare.
    """
    width, height = dimensions_of(path)
    scaled_height = round(height * WIDTH / width / 2) * 2
    spare = max(0, scaled_height - HEIGHT)
    return min(int(scaled_height * TOP_INSET_FRACTION), spare)


def locale_folders() -> list[Path]:
    """Every locale folder holding at least one numbered beat, in stable order."""
    folders = [d for d in sorted(CLIPS.iterdir())
               if d.is_dir() and d.name != "src" and any(_numbered(d))]
    if not folders:
        sys.exit(
            f"No locale folders with recordings in {CLIPS}.\n"
            "Record the beats by hand on device (see the scheme arguments in VideoUITests) and "
            "save them as <locale>/1.mov, <locale>/2.mov, … (.mp4 works too) — e.g. en_US/1.mov."
        )
    return folders


# Both containers: the simulator writes .mov, an iPhone screen recording exports .mp4, and beats
# get re-recorded on whichever was handier. Mixing them in one folder is fine — every segment is
# normalised before the concat anyway.
CLIP_SUFFIXES = (".mov", ".mp4")


def _numbered(folder: Path):
    """Every `<int>.<mov|mp4>` in `folder`."""
    return [p for p in folder.iterdir()
            if p.suffix.lower() in CLIP_SUFFIXES and re.fullmatch(r"\d+", p.stem)]


def numbered_clips(folder: Path) -> list[Path]:
    """`1`, `2`, … in numeric order — not lexicographic, which would put 10 before 2."""
    found: dict[int, Path] = {}
    for path in _numbered(folder):
        n = int(path.stem)
        if n in found:
            sys.exit(f"{folder.name} — beat {n} exists twice: "
                     f"{found[n].name} and {path.name}. Delete one.")
        found[n] = path
    if not found:
        sys.exit(f"No numbered beats in {folder}.")
    # A gap means a beat is missing, which would silently ship a video with a hole in the story.
    missing = [n for n in range(1, max(found) + 1) if n not in found]
    if missing:
        sys.exit(f"{folder.name} — missing beats: "
                 + ", ".join(f"{n} ({BEATS.get(n, '?')})" for n in missing))
    return [found[n] for n in sorted(found)]


def probe() -> None:
    for folder in locale_folders():
        clips = numbered_clips(folder)
        total = 0.0
        print(f"\n{folder.name}")
        for path in clips:
            seconds = duration_of(path)
            total += seconds
            print(f"  {path.name:>7}  {seconds:5.1f}s  {BEATS.get(int(path.stem), '')}")
        print(f"  {len(clips)} beats, {total:.1f}s total")


def assemble(clips: list[Path], output: Path) -> None:
    """One ffmpeg pass. Every segment is normalised before the concat because sources differ:
    a device recording and a simulator recording have different dimensions, and concat demands
    identical streams."""
    inputs: list[str] = []
    filters: list[str] = []
    for index, path in enumerate(clips):
        inputs += ["-i", str(path)]
        # Per clip rather than one shared value: the beats can come from different sources, and
        # the offset only means the same thing once it is derived from that clip's own scale.
        filters.append(
            f"[{index}:v]"
            f"scale={WIDTH}:-2,"
            f"crop={WIDTH}:{HEIGHT}:0:{crop_offset(path)},"
            f"setsar=1,fps={FPS},"
            f"setpts=PTS-STARTPTS"
            f"[v{index}]"
        )
    chain = "".join(f"[v{i}]" for i in range(len(clips)))
    filters.append(f"{chain}concat=n={len(clips)}:v=1:a=0[out]")

    subprocess.run(
        ["ffmpeg", "-y", *inputs,
         "-filter_complex", ";".join(filters),
         "-map", "[out]",
         "-c:v", "libx264", "-preset", "slow", "-crf", "18",
         "-pix_fmt", "yuv420p", "-an", str(output)],
        check=True,
    )


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--probe", action="store_true",
                        help="list the beats that are present, with durations")
    args = parser.parse_args()

    require_ffmpeg()

    if args.probe:
        probe()
        return

    for folder in locale_folders():
        clips = numbered_clips(folder)
        output = output_for(folder.name)
        assemble(clips, output)
        total = sum(duration_of(p) for p in clips)
        print(f"✓ {output.name}  ({len(clips)} beats, {total:.1f}s, silent by design)")


if __name__ == "__main__":
    main()
