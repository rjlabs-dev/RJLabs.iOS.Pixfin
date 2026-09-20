#!/usr/bin/env python3
"""Report how CONTINUOUS a bed is -- the diagnostic that predicts a loop seam.

A loop seams when the source has quiet gaps: the ear hears the wrap because the
level jumps across it. The metric that caught this before is the share of
100 ms frames sitting within 12 dB of the loudest frame. Reference points from
the shipped marine journeys: an accepted bed measured 100%, a rejected one 29%,
and anything under about 50% seamed audibly.

That test was originally aimed at water SFX. It matters MORE for a music-only
journey, because the music is now the only layer -- there is no water bed
underneath to paper over a gap in it.
"""

import subprocess
import sys
from pathlib import Path

FRAME_SAMPLES = 4800  # 100 ms at 48 kHz


def frame_levels(path: Path) -> list[float]:
    cmd = [
        "ffmpeg", "-hide_banner", "-nostats", "-i", str(path),
        "-af", (f"aresample=48000,asetnsamples={FRAME_SAMPLES},"
                "astats=metadata=1:reset=1,"
                "ametadata=print:key=lavfi.astats.Overall.RMS_level:file=-"),
        "-f", "null", "-",
    ]
    out = subprocess.run(cmd, capture_output=True, text=True).stdout
    levels = []
    for line in out.splitlines():
        if "RMS_level=" in line:
            raw = line.split("=", 1)[1].strip()
            try:
                val = float(raw)
            except ValueError:
                continue  # '-inf' on a fully silent frame
            levels.append(val)
    return levels


def main() -> None:
    for arg in sys.argv[1:]:
        path = Path(arg)
        levels = frame_levels(path)
        if not levels:
            print(f"{path.name}: no frames measured")
            continue
        peak = max(levels)
        within12 = sum(1 for v in levels if v > peak - 12) / len(levels)
        within20 = sum(1 for v in levels if v > peak - 20) / len(levels)
        floor = min(levels)
        verdict = "DENSE" if within12 >= 0.80 else ("OK" if within12 >= 0.50 else "SPARSE - will seam")
        print(f"{path.name:<44} within12={within12:5.0%}  within20={within20:5.0%}  "
              f"range={peak - floor:5.1f}dB  {verdict}")


if __name__ == "__main__":
    main()
