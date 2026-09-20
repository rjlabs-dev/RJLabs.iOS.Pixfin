#!/usr/bin/env python3
"""Bake a generated SFX clip into a shippable one-shot reaction cue.

One-shots are NOT loops, so none of bake_music_loop.py's crossfade machinery
applies -- a cue is a single event with a clean start and a clean stop.

Level: one-shots sit at roughly -20 LUFS, about 9 dB hotter than the -29.3 LUFS
ambient bed, so that a tap cuts through the journey loop playing underneath it
rather than disappearing into it. Both are capped at -1 dBTP.

Peaky material can land a couple of dB under target: a sharp transient reaches
the true-peak ceiling before the integrated loudness gets to -20, so the gain
gets clamped. That is correct behaviour, not a bug -- better a quiet cue than a
clipped one.

Trimming matters more than it sounds. A generated clip usually opens with a beat
of near-silence and trails off into room tone; left in, the cue fires late
relative to the animation it is scoring. So leading and trailing silence are cut
at a threshold, with a short guard so the very start of the first transient is
not clipped off, and 5 ms fades top and tail kill any edge click.
"""

import argparse
import re
import subprocess
from pathlib import Path


def run(cmd: list[str]) -> str:
    p = subprocess.run(cmd, capture_output=True, text=True)
    if p.returncode != 0:
        raise RuntimeError(f"{' '.join(cmd[:5])}...\n{p.stderr[-1500:]}")
    return p.stdout + p.stderr


def measure(path: Path) -> tuple[float, float]:
    out = run(["ffmpeg", "-hide_banner", "-nostats", "-i", str(path),
               "-af", "ebur128=peak=true", "-f", "null", "-"])
    tail = out[out.rfind("Integrated loudness"):]
    return (float(re.search(r"I:\s+(-?[\d.]+)\s+LUFS", tail).group(1)),
            float(re.search(r"Peak:\s+(-?[\d.]+)\s+dBFS", tail).group(1)))


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--src", required=True, type=Path)
    p.add_argument("--out", required=True, type=Path)
    p.add_argument("--m4a", type=Path)
    p.add_argument("--lufs", type=float, default=-20.0)
    p.add_argument("--tp", type=float, default=-1.0)
    p.add_argument("--trim-db", type=float, default=-50.0)
    p.add_argument("--guard-ms", type=int, default=10)
    a = p.parse_args()

    g = a.guard_ms / 1000.0
    trimmed = a.out.with_suffix(".trim.wav")
    run(["ffmpeg", "-y", "-hide_banner", "-nostats", "-i", str(a.src), "-af",
         (f"silenceremove=start_periods=1:start_threshold={a.trim_db}dB:"
          f"start_silence={g}:detection=peak,areverse,"
          f"silenceremove=start_periods=1:start_threshold={a.trim_db}dB:"
          f"start_silence={g}:detection=peak,areverse,"
          "afade=t=in:st=0:d=0.005"),
         "-c:a", "pcm_s16le", "-ar", "48000", str(trimmed)])

    dur = float(run(["ffprobe", "-v", "error", "-show_entries",
                     "format=duration", "-of", "csv=p=0", str(trimmed)]).strip().splitlines()[0])
    lufs, peak = measure(trimmed)
    gain = a.lufs - lufs
    clamped = peak + gain > a.tp
    if clamped:
        gain = a.tp - peak

    run(["ffmpeg", "-y", "-hide_banner", "-nostats", "-i", str(trimmed), "-af",
         f"volume={gain:.3f}dB,afade=t=out:st={max(dur - 0.005, 0):.4f}:d=0.005",
         "-c:a", "pcm_s16le", "-ar", "48000", str(a.out)])
    trimmed.unlink()

    fl, fp = measure(a.out)
    if a.m4a:
        run(["afconvert", "-f", "m4af", "-d", "aac", "-b", "256000",
             str(a.out), str(a.m4a)])
    note = "  (TP-clamped)" if clamped else ""
    print(f"  {a.src.stem:<18} {dur:.3f}s  I={fl} LUFS  TP={fp} dBFS{note}")


if __name__ == "__main__":
    main()
