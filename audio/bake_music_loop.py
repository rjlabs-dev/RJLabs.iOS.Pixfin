#!/usr/bin/env python3
"""Bake a single-layer music bed into a seamless, loudness-matched journey loop.

This is the music-only successor to the old two-layer bake_loop.py (SFX bed +
pad). Satoyama journeys ship music with no SFX layer, so there is nothing to
balance -- the whole job is: cut a window, make it loop, match the level.

Depends on ffmpeg only. The previous pipeline's numpy/scipy DSP is gone from
this machine's python; ffmpeg does the crossfade (acrossfade) and the ITU-R
BS.1770 measurement (ebur128) natively, which is both fewer moving parts and a
more standard meter.

THE LOOP. Given a source longer than the target, take the body A =
src[start, start+L] and the tail B = src[start+L, start+L+C], then crossfade
B into the FRONT of A. The result is exactly L long, and it loops because the
wrap point (A's last sample -> B's first sample) is source-consecutive: those
two samples were neighbours in the original generation. Equal-power (quarter
sine) curves keep the level constant through the fade, where a linear
crossfade would dip.

THE LEVEL. Gain is applied as a single static `volume` factor, never
loudnorm's dynamic mode -- a time-varying gain would move the seam's two sides
by different amounts and undo the crossfade. The target is the -29.3 LUFS that
all eight shipped marine loops measure, so a Satoyama tank is no louder than a
reef one.
"""

import argparse
import json
import re
import shutil
import subprocess
import sys
from pathlib import Path

FFMPEG = shutil.which("ffmpeg")
FFPROBE = shutil.which("ffprobe")


def run(cmd: list[str]) -> str:
    """Run a command, returning combined output; raise with context on failure."""
    proc = subprocess.run(cmd, capture_output=True, text=True)
    if proc.returncode != 0:
        raise RuntimeError(
            f"command failed ({proc.returncode}): {' '.join(cmd[:6])}...\n"
            f"{proc.stderr[-2000:]}"
        )
    return proc.stdout + proc.stderr


def duration_of(path: Path) -> float:
    out = run([FFPROBE, "-v", "error", "-show_entries", "format=duration",
               "-of", "csv=p=0", str(path)])
    return float(out.strip().splitlines()[0])


def measure(path: Path) -> tuple[float, float]:
    """Return (integrated LUFS, true peak dBFS) via ffmpeg's EBU R128 meter."""
    out = run([FFMPEG, "-hide_banner", "-nostats", "-i", str(path),
               "-af", "ebur128=peak=true", "-f", "null", "-"])
    # The summary block at the end is the one that matters; earlier lines are
    # the per-frame running meter and would parse to the wrong number.
    tail = out[out.rfind("Integrated loudness"):]
    lufs = float(re.search(r"I:\s+(-?[\d.]+)\s+LUFS", tail).group(1))
    peak = float(re.search(r"Peak:\s+(-?[\d.]+)\s+dBFS", tail).group(1))
    return lufs, peak


def _crossfade(src: Path, dst: Path, seconds: float, xfade: float,
               start: float) -> None:
    """Cut the window and wrap it into a seamless loop of exactly `seconds`."""
    a0, a1 = start, start + seconds
    b0, b1 = start + seconds, start + seconds + xfade
    filt = (
        f"[0:a]asplit=2[s1][s2];"
        f"[s1]atrim=start={a0:.6f}:end={a1:.6f},asetpts=PTS-STARTPTS[a];"
        f"[s2]atrim=start={b0:.6f}:end={b1:.6f},asetpts=PTS-STARTPTS[b];"
        f"[b][a]acrossfade=d={xfade}:c1=qsin:c2=qsin[out]"
    )
    run([FFMPEG, "-y", "-hide_banner", "-nostats", "-i", str(src),
         "-filter_complex", filt, "-map", "[out]",
         "-c:a", "pcm_s16le", "-ar", "48000", str(dst)])


def seam_delta(loop: Path, window: float = 0.25) -> float:
    """|RMS(first 250 ms) - RMS(last 250 ms)| in dB -- the audible join size."""
    head = run([FFMPEG, "-hide_banner", "-nostats", "-i", str(loop),
                "-t", f"{window}", "-af", "astats", "-f", "null", "-"])
    tail = run([FFMPEG, "-hide_banner", "-nostats", "-sseof", f"-{window}",
                "-i", str(loop), "-af", "astats", "-f", "null", "-"])
    def rms(t):
        m = re.search(r"RMS level dB:\s*(-?[\d.]+)", t)
        return float(m.group(1)) if m else -120.0
    return abs(rms(head) - rms(tail))


def channel_rms(path: Path, ch: int) -> float:
    out = run([FFMPEG, "-hide_banner", "-nostats", "-i", str(path),
               "-af", f"pan=mono|c0=c{ch},astats", "-f", "null", "-"])
    m = re.search(r"RMS level dB:\s*(-?[\d.]+)", out)
    return float(m.group(1)) if m else 0.0


def center_balance(src: Path, dst: Path) -> float:
    """Pull a lopsided stereo bed back to centre with a static per-channel gain.

    Generated beds are sometimes meaningfully louder on one side -- one Amazon
    take came out 3.3 dB left-heavy, well outside the +-1.3 dB the rest of the
    catalog sits in, which is plainly audible on headphones for a bed that is
    supposed to sit around you rather than beside you.

    The correction is a STATIC gain per channel, so it is loop-safe for the
    same reason the loudness match is: it does not vary over time, so it cannot
    move the two sides of the seam relative to each other. It only equalises
    level -- it does not and cannot fix phase.

    Returns the correction applied, in dB (positive = left was louder).
    """
    delta = channel_rms(src, 0) - channel_rms(src, 1)
    half = delta / 2.0
    run([FFMPEG, "-y", "-hide_banner", "-nostats", "-i", str(src),
         "-af", f"pan=stereo|c0={10 ** (-half / 20):.6f}*c0|c1={10 ** (half / 20):.6f}*c1",
         "-c:a", "pcm_s16le", "-ar", "48000", str(dst)])
    return delta


def continuity(loop: Path) -> float:
    """Share of 100 ms frames within 12 dB of the loudest -- how gap-free it is.

    The same diagnostic as audio/density.py, inlined so the window search can
    optimise against it directly.
    """
    out = subprocess.run(
        [FFMPEG, "-hide_banner", "-nostats", "-i", str(loop),
         "-af", ("aresample=48000,asetnsamples=4800,astats=metadata=1:reset=1,"
                 "ametadata=print:key=lavfi.astats.Overall.RMS_level:file=-"),
         "-f", "null", "-"], capture_output=True, text=True).stdout
    levels = []
    for line in out.splitlines():
        if "RMS_level=" in line:
            try:
                levels.append(float(line.split("=", 1)[1].strip()))
            except ValueError:
                pass
    if not levels:
        return 0.0
    peak = max(levels)
    return sum(1 for v in levels if v > peak - 12) / len(levels)


def region_level(path: Path, start: float, dur: float) -> float:
    """Mean RMS in dB over a slice of the source."""
    out = run([FFMPEG, "-hide_banner", "-nostats", "-ss", f"{start:.4f}",
               "-t", f"{dur:.4f}", "-i", str(path),
               "-af", "astats=measure_perchannel=none", "-f", "null", "-"])
    m = re.search(r"RMS level dB:\s*(-?[\d.]+|-inf)", out)
    if not m or m.group(1) == "-inf":
        return -120.0
    return float(m.group(1))


def find_window(src: Path, seconds: float, xfade: float,
                lo: float, hi: float, step: float,
                seam_ok: float = 1.0) -> tuple[float, float]:
    """Pick the start offset whose fade-OUT and fade-IN regions match in level.

    The crossfade already guarantees sample-continuity at the wrap, so a loose
    seam is never a click -- it is that the tail we fade out of sits at a
    different level from the head we fade into, heard as a swell or dip across
    the join. That is a property of WHERE the window was cut, not of the music,
    so it is fixable for free by moving the window instead of regenerating.

    EXHAUSTIVE, because a proxy shortlist is not good enough. Ranking windows
    on raw source levels is measured before the crossfade and the normalising
    gain, and it misfires badly in both directions: on one take it promised
    0.24 dB and delivered 0.71 dB, and on `dragon-gate` its top-6 shortlist
    missed the true best window completely -- an exhaustive sweep later found
    the shipped cut sitting at rank 33 of 135, with a 0.00 dB window available.

    So every candidate is BAKED and MEASURED. A probe costs roughly 0.3 s and a
    45 s master yields well under a hundred of them, which is a few seconds of
    wall time to make the search exact instead of merely lucky. Do not
    reintroduce a shortlist to save time here; the time is not worth the misses.

    THE OBJECTIVE IS NOT "SMALLEST SEAM". A level change under about 1 dB is
    below the threshold where the ear hears it as a change at all, so once a
    window is inside that band, further shrinking the seam buys nothing --
    while the window it costs can absolutely be heard. Chasing the minimum
    verbatim took one journey from a 0.31 dB seam at 82% continuity to a
    0.02 dB seam at 67%: a real loss traded for an inaudible gain.

    So the search maximises CONTINUITY subject to the seam being acceptable,
    and only falls back to minimising the seam when no window clears the bar.
    """
    cands = []
    t = lo
    while t <= hi + 1e-9:
        cands.append(t)
        t += step

    scored = []
    for cand in cands:
        probe = src.with_name(f".probe_{cand:.2f}.wav")
        try:
            _crossfade(src, probe, seconds, xfade, cand)
            scored.append((cand, seam_delta(probe), continuity(probe)))
        finally:
            probe.unlink(missing_ok=True)

    acceptable = [r for r in scored if r[1] <= seam_ok]
    if acceptable:
        # Densest window among those whose seam is already inaudible.
        winner = max(acceptable, key=lambda r: (r[2], -r[1]))
    else:
        winner = min(scored, key=lambda r: r[1])
    return winner[0], winner[1]


def bake(src: Path, out_wav: Path, seconds: float, xfade: float,
         start: float, target_lufs: float, tp_ceiling: float,
         auto_window: bool = False) -> dict:
    src_len = duration_of(src)

    search_delta = None
    if auto_window:
        hi = src_len - seconds - xfade
        if hi > 0:
            start, search_delta = find_window(src, seconds, xfade,
                                              lo=0.0, hi=hi, step=0.25)

    needed = start + seconds + xfade
    if needed > src_len + 1e-6:
        raise SystemExit(
            f"source is {src_len:.2f}s but the window needs {needed:.2f}s "
            f"(start {start} + loop {seconds} + crossfade {xfade}). "
            f"Generate longer, or lower --start."
        )

    body_a = (start, start + seconds)
    tail_b = (start + seconds, start + seconds + xfade)

    tmp = out_wav.with_suffix(".stage1.wav")
    _crossfade(src, tmp, seconds, xfade, start)

    # Centre before matching loudness: the correction shifts overall level a
    # little, so doing it the other way round would leave the target missed.
    centered = out_wav.with_suffix(".stage2.wav")
    balance_db = center_balance(tmp, centered)
    tmp.unlink()
    tmp = centered

    lufs, peak = measure(tmp)
    gain = target_lufs - lufs
    clamped = False
    if peak + gain > tp_ceiling:
        gain = tp_ceiling - peak
        clamped = True

    run([FFMPEG, "-y", "-hide_banner", "-nostats", "-i", str(tmp),
         "-af", f"volume={gain:.3f}dB", "-c:a", "pcm_s16le", "-ar", "48000",
         str(out_wav)])
    tmp.unlink()

    final_lufs, final_peak = measure(out_wav)
    return {
        "source_seconds": round(src_len, 3),
        "auto_window": auto_window,
        "balance_corrected_db": round(balance_db, 2),
        "window_match_db": None if search_delta is None else round(search_delta, 2),
        "window": [round(start, 3), round(start + seconds + xfade, 3)],
        "gain_db": round(gain, 2),
        "tp_clamped": clamped,
        "lufs": final_lufs,
        "true_peak": final_peak,
        "seconds": round(duration_of(out_wav), 3),
    }


def make_preview(loop_wav: Path, preview: Path, tiles: int = 3) -> None:
    """Tile the loop N times so the seam is audible on audition.

    A single pass of a loop never reveals its own seam -- you have to hear the
    wrap. Three passes gives two wrap points to judge.
    """
    run([FFMPEG, "-y", "-hide_banner", "-nostats", "-stream_loop", str(tiles - 1),
         "-i", str(loop_wav), "-c:a", "pcm_s16le", str(preview)])


def encode_m4a(loop_wav: Path, m4a: Path) -> None:
    """AAC 256k -- matches the eight shipped journey loops."""
    run(["afconvert", "-f", "m4af", "-d", "aac", "-b", "256000",
         str(loop_wav), str(m4a)])


def main() -> None:
    if not FFMPEG or not FFPROBE:
        raise SystemExit("ffmpeg/ffprobe not found on PATH")

    p = argparse.ArgumentParser(description=__doc__,
                                formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--src", required=True, type=Path, help="generated master (wav)")
    p.add_argument("--out", required=True, type=Path, help="output loop wav")
    p.add_argument("--seconds", type=float, default=28.0, help="loop length")
    p.add_argument("--xfade", type=float, default=4.0, help="crossfade seconds")
    p.add_argument("--start", type=float, default=6.0,
                   help="offset into the source; skips the model's intro ramp")
    p.add_argument("--lufs", type=float, default=-29.3,
                   help="target integrated loudness (the shipped journeys' level)")
    p.add_argument("--tp", type=float, default=-1.0, help="true-peak ceiling dBFS")
    p.add_argument("--auto-window", action="store_true",
                   help="search the master for the start offset whose fade-out "
                        "and fade-in regions match in level, instead of using "
                        "--start; fixes a loose seam without regenerating")
    p.add_argument("--no-preview", action="store_true")
    p.add_argument("--m4a", type=Path, help="also encode to this .m4a path")
    args = p.parse_args()

    args.out.parent.mkdir(parents=True, exist_ok=True)
    info = bake(args.src, args.out, args.seconds, args.xfade,
                args.start, args.lufs, args.tp, auto_window=args.auto_window)

    if not args.no_preview:
        preview = args.out.with_name(args.out.stem + "_x3_preview.wav")
        make_preview(args.out, preview)
        info["preview"] = str(preview)

    if args.m4a:
        encode_m4a(args.out, args.m4a)
        info["m4a"] = str(args.m4a)
        info["m4a_seconds"] = round(duration_of(args.m4a), 3)

    print(json.dumps(info, indent=2))


if __name__ == "__main__":
    main()
