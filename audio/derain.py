#!/usr/bin/env python3
"""De-hiss a generated rain bed so it reads as rain rather than TV static.

Generated rain tends to come back as near-white noise: bright, spectrally flat
and with no low end. One take measured a 5522 Hz centroid against the 580-1100 Hz
every music bed in this catalog sits at, with a 0.2 LU loudness range -- which is
the literal definition of broadband hiss.

Real heavy rain is not that. Distance and air absorption roll the treble off, and
the body of a downpour is a low-mid ROAR somewhere around 200-600 Hz, with the
individual droplet impacts giving texture rather than a uniform sizzle. So the
correction is three static EQ moves, all loop-safe because none of them varies
over time:

  1. a high shelf pulling down everything above ~3.5 kHz  (kills the sizzle)
  2. a low-mid bell lifting ~300 Hz                        (restores the roar)
  3. a low shelf adding weight under ~120 Hz               (puts it in the room)

Static EQ cannot add texture that was never generated -- if a bed is perfectly
uniform it will still be uniform afterwards, just darker. Prompting for "soft,
muffled, distant, heavy droplets" is what fixes that half; this fixes the tone.
"""

import argparse
import subprocess
from pathlib import Path


def derain(src: Path, dst: Path, shelf_db: float, body_db: float,
           low_db: float, shelf_hz: int = 3500, lowpass_hz: int = 0) -> None:
    parts = []
    if lowpass_hz:
        # A shelf alone leaves a sizzle tail well above 10 kHz; a real lowpass is
        # what actually removes it. Two poles -- steeper starts sounding filtered.
        parts.append(f"lowpass=f={lowpass_hz}:p=2")
    parts += [
        f"highshelf=f={shelf_hz}:g={shelf_db}:t=q:w=0.7",
        f"equalizer=f=300:t=q:w=1.1:g={body_db}",
        f"lowshelf=f=120:g={low_db}:t=q:w=0.7",
    ]
    chain = ",".join(parts)
    subprocess.run(["ffmpeg", "-y", "-hide_banner", "-loglevel", "error",
                    "-i", str(src), "-af", chain,
                    "-c:a", "pcm_s16le", "-ar", "48000", str(dst)], check=True)


if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("--src", required=True, type=Path)
    p.add_argument("--out", required=True, type=Path)
    p.add_argument("--shelf-db", type=float, default=-10.0)
    p.add_argument("--body-db", type=float, default=5.0)
    p.add_argument("--low-db", type=float, default=4.0)
    p.add_argument("--shelf-hz", type=int, default=3500)
    p.add_argument("--lowpass-hz", type=int, default=0)
    a = p.parse_args()
    derain(a.src, a.out, a.shelf_db, a.body_db, a.low_db, a.shelf_hz, a.lowpass_hz)
    print(f"de-rained -> {a.out}")
