#!/usr/bin/env python3
"""Score how JAPANESE-MODAL a take is, from its pitch-class distribution.

Derived from the locked dragon-gate loop -- the take the user approved for
"a japanese music touch". Its top five pitch classes are A, D, G, C, E, which
is the yo scale on D (D-E-G-A-C); the two notes D major would need, F# and B,
sit in its bottom tier. So the thing that reads as Japanese is not the timbre
alone, it is that the music is PENTATONIC with the excluded semitones actually
suppressed. A take that spreads energy evenly over all twelve pitch classes is
tonally Western however many kotos are playing.

Two numbers per take:

  gap    mean(top 5) / mean(bottom 7). How decisively the music commits to five
         notes. dragon-gate scores 2.74. Below ~1.8 the take is not really
         pentatonic.

  scale  best-fitting Japanese pentatonic template and how much of the total
         chroma energy its five notes capture, over every root.

         KNOWN LIMITATION, learned the hard way: yo, the Western major
         pentatonic and the minor pentatonic are the SAME five-note set at
         different tonics, so a best-fit of "yo" does NOT mean the take is
         bright -- this scorer sees note sets, not tonics, and cannot tell them
         apart. Four deliberately-dark takes all reported as yo while their
         detected keys had moved major -> minor. Read `gap` as "is this
         pentatonic at all", and judge BRIGHT vs DARK from the two signals
         below instead.

  Bright vs dark, the signals that actually work:
    - SEMITONE COUNT in the top-5 note set. yo has none; hirajoshi and in have
      two; insen has one. A semitone is the ache, so this is the most direct
      measure of darkness available.
    - DETECTED KEY (major vs minor) from harmonic_analysis, and its confidence.
           yo         0,2,5,7,10  - the bright folk pentatonic (dragon-gate)
           hirajoshi  0,2,3,7,8   - the dark koto tuning
           in         0,1,5,7,8   - darker still, the semitone is the signature
           insen      0,1,5,7,10
         Ritsu is deliberately absent: it is a rotation of yo and would only
         ever tie it.
"""

import sys

NAMES = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
TEMPLATES = {
    "yo":        [0, 2, 5, 7, 10],
    "hirajoshi": [0, 2, 3, 7, 8],
    "in":        [0, 1, 5, 7, 8],
    "insen":     [0, 1, 5, 7, 10],
}


def score(chroma: dict[str, float]) -> dict:
    vals = [chroma[n] for n in NAMES]
    ordered = sorted(vals, reverse=True)
    gap = (sum(ordered[:5]) / 5) / max(sum(ordered[5:]) / 7, 1e-9)

    total = sum(vals) or 1e-9
    best = None
    for name, offsets in TEMPLATES.items():
        for root in range(12):
            picked = [(root + o) % 12 for o in offsets]
            captured = sum(vals[i] for i in picked) / total
            if best is None or captured > best[0]:
                best = (captured, name, NAMES[root], picked)

    captured, tname, troot, picked = best
    return {
        "gap": gap,
        "scale": f"{troot} {tname}",
        "captured": captured,
        "notes": " ".join(NAMES[i] for i in sorted(picked)),
        "top5": " ".join(n for n, _ in
                         sorted(chroma.items(), key=lambda kv: -kv[1])[:5]),
    }


def main() -> None:
    # Each arg: "label:C=0.1,C#=0.2,..."
    rows = []
    for arg in sys.argv[1:]:
        label, body = arg.split(":", 1)
        chroma = {}
        for pair in body.split(","):
            k, v = pair.split("=")
            chroma[k.strip()] = float(v)
        rows.append((label, score(chroma)))

    print(f"{'take':<26} {'gap':>5}  {'scale':<14} {'fit':>5}  top-5 pitch classes")
    print("-" * 86)
    for label, s in sorted(rows, key=lambda r: -r[1]["gap"]):
        flag = "  <- reference" if "dragon-gate" in label else ""
        print(f"{label:<26} {s['gap']:5.2f}  {s['scale']:<14} "
              f"{s['captured']:5.0%}  {s['top5']}{flag}")


if __name__ == "__main__":
    main()
