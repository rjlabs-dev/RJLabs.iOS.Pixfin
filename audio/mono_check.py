#!/usr/bin/env python3
"""How much of a loop SURVIVES being summed to mono.

This matters more here than it would for most music: the ambient bed plays on
the Home tank scene, overwhelmingly through a phone's own speaker, which is a
single driver. Stereo content that is out of phase cancels when summed, so a
loop can measure fine in headphones and arrive thin, hollow or noticeably
quieter on the device almost every user will hear it on.

The test is direct rather than inferred: measure integrated loudness of the
stereo file, measure it again after an explicit 0.5L+0.5R downmix, and report
the loss.

CALIBRATE AGAINST 3 dB, NOT 0. This is the trap -- a 0.5L+0.5R sum of two
UNCORRELATED channels at equal level loses 3.0 dB by energy arithmetic alone
(0.5 x sqrt(2) = 0.707), with nothing cancelling at all. Only 0 dB means a
correlated near-mono source. So the reference points are:

    ~0.0 dB   already effectively mono
    ~3.0 dB   normal wide stereo, fully uncorrelated -- EXPECTED, not a fault
    >4.5 dB   real cancellation worth investigating
    >6.0 dB   severe; content is disappearing in mono

The eight shipped marine loops measure 3.4-4.0 dB and are approved and in
production, which is what fixes the baseline empirically. A naive 0.5 dB
threshold flags every one of them as broken.
"""

import re
import subprocess
import sys
from pathlib import Path


def lufs(path: Path, mono: bool) -> float:
    af = "ebur128"
    if mono:
        af = "pan=mono|c0=0.5*c0+0.5*c1," + af
    out = subprocess.run(
        ["ffmpeg", "-hide_banner", "-nostats", "-i", str(path),
         "-af", af, "-f", "null", "-"],
        capture_output=True, text=True).stderr
    tail = out[out.rfind("Integrated loudness"):]
    return float(re.search(r"I:\s+(-?[\d.]+)\s+LUFS", tail).group(1))


def main() -> None:
    print(f"{'loop':<24} {'stereo':>8} {'mono':>8} {'loss':>7}   verdict")
    print("-" * 62)
    for arg in sys.argv[1:]:
        p = Path(arg)
        st, mo = lufs(p, False), lufs(p, True)
        loss = st - mo
        # 3.0 dB is the uncorrelated-stereo baseline, not a defect.
        verdict = ("near-mono source" if loss < 1.5 else
                   "normal wide stereo" if loss < 4.5 else
                   "check: real cancellation" if loss < 6.0 else
                   "SEVERE mono loss")
        print(f"{p.stem:<24} {st:8.1f} {mo:8.1f} {loss:6.2f}dB   {verdict}")


if __name__ == "__main__":
    main()
