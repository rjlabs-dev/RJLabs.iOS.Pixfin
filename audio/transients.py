#!/usr/bin/env python3
"""Measure the TEMPORAL microstructure that separates rain from static.

Spectral averages cannot tell them apart -- white noise and a rain recording can
sit on the same average spectrum, which is why two rounds of EQ and a stereo
collapse failed to fix a bed that still sounded like TV static. The difference
is in time, not frequency: rain is thousands of DISCRETE droplet impacts, each
with a sharp attack and a short decay, while static is a continuous signal with
no transient structure at all.

So this measures at 5 ms -- fine enough to see an individual droplet, where the
100 ms frames used elsewhere average them all away. Reported per file:

  jitter     mean absolute frame-to-frame level change, in dB. Static is smooth
             and scores low; a field of impacts is spiky and scores high.
  onsets/s   frames rising more than 3 dB above the local running mean, i.e.
             something struck. This is the droplet-density number.
  p99-p50    the spread between a loud frame and a typical one. Impacts create a
             long upper tail; noise does not.
"""

import subprocess
import sys
from pathlib import Path

FRAME = 240  # 5 ms at 48 kHz


def frames(path: Path) -> list[float]:
    out = subprocess.run(
        ["ffmpeg", "-hide_banner", "-nostats", "-i", str(path),
         "-af", (f"aresample=48000,asetnsamples={FRAME},"
                 "astats=metadata=1:reset=1,"
                 "ametadata=print:key=lavfi.astats.Overall.RMS_level:file=-"),
         "-f", "null", "-"], capture_output=True, text=True).stdout
    v = []
    for line in out.splitlines():
        if "RMS_level=" in line:
            try:
                v.append(float(line.split("=", 1)[1].strip()))
            except ValueError:
                pass
    return v


def stats(v: list[float]) -> tuple[float, float, float]:
    if len(v) < 50:
        return 0.0, 0.0, 0.0
    jitter = sum(abs(v[i] - v[i - 1]) for i in range(1, len(v))) / (len(v) - 1)
    win, onsets = 40, 0
    for i in range(win, len(v)):
        local = sum(v[i - win:i]) / win
        if v[i] > local + 3:
            onsets += 1
    dur = len(v) * FRAME / 48000
    s = sorted(v)
    tail = s[int(len(s) * 0.99)] - s[len(s) // 2]
    return jitter, onsets / dur, tail


def main() -> None:
    print(f"{'file':<34} {'jitter dB':>10} {'onsets/s':>9} {'p99-p50':>9}")
    print("-" * 66)
    for a in sys.argv[1:]:
        p = Path(a)
        j, o, t = stats(frames(p))
        print(f"{p.stem:<34} {j:10.2f} {o:9.1f} {t:8.1f}dB")


if __name__ == "__main__":
    main()
