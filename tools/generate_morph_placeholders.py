#!/usr/bin/env python3
"""Generate placeholder colour-morph sprites by recolouring a species' canonical art.

A morph ships its catalog entry, its prose and its offer long before anyone
draws it, and the offer is gated at runtime on every one of that species' stage
sprites resolving - so a placeholder is what makes the whole purchase flow
exercisable ahead of the real art. Replacing one is a pure asset commit.

Tracked, unlike the two ad-hoc rounds before it, because being re-derived from
notes each time is how the guppy's first pair shipped corrupt: both had their
caudal half replaced with magenta scanline garbage, and nothing catches that -
`Species.resolvesEveryStage` asks whether an imageset resolves, never whether
it is right.

Three things it does that a plain hue rotation cannot:

  * **Measures the caudal peduncle per sprite** rather than splitting at a fixed
    fraction. A guppy's tail fan is a quarter of the newborn and a third of the
    mature, so any hardcoded split is wrong at one end of the ladder. The
    peduncle is the narrowest column of the fish between 15% and 50% of its
    length, which is what "peduncle" means.

  * **Ramps across the stages**, 0.15 at the first to 1.0 at the terminal one. A
    morph is meant to be near-invisible on day one and unmistakable at maturity,
    and full strength on a newborn is the opposite of that.

  * **Drives tone from V = max(r,g,b)**, which is HSV's own value channel, never
    from luma. Luma weights blue at 0.114, so a luma ramp takes a saturated blue
    body near-black on flat vector art - the trap the betta round hit.

**Scope: the guppy's five.** The goldfish's and the betta's sets came out of the
two ad-hoc rounds this replaces and are not reproducible from here - their
recipes were never written down. Regenerating either means writing its morph
functions below and adding its ladder to `LADDERS`, which is a real piece of
work rather than a flag, so don't assume this script rebuilds the catalog.

Usage:
    python3 tools/generate_morph_placeholders.py guppy
    python3 tools/generate_morph_placeholders.py guppy --morph red-koi --dry-run

Needs Pillow, plus pngquant and oxipng on PATH for the compression pass the
shipped catalog uses (README Part II 5.3.2). Palettizing is the step that
matters: Xcode re-encodes every image, so a lossless-only pass leaves the
compiled Assets.car byte-identical.
"""

from __future__ import annotations

import argparse
import colorsys
import json
import shutil
import subprocess
import sys
from dataclasses import dataclass
from pathlib import Path

try:
    from PIL import Image
except ImportError:
    sys.exit("Pillow is required: python3 -m venv .venv && .venv/bin/pip install pillow")

REPO = Path(__file__).resolve().parent.parent
CATALOG = REPO / "Packages/CreatureArt/Sources/CreatureArt/Resources/Assets.xcassets"
LONG_EDGE = 512

# The ladder each species' sprites are keyed by, tail-token order. Mirrors
# `SpeciesRepository`'s growth stages; `hero` is the card and carries no stage,
# so it is always drawn at full strength.
LADDERS = {
    "guppy": ["newborn", "juvenile", "sub-adult", "mature"],
}


def clamp(v: float, lo: float = 0.0, hi: float = 1.0) -> float:
    return lo if v < lo else hi if v > hi else v


def smoothstep(edge0: float, edge1: float, x: float) -> float:
    if edge0 == edge1:
        return 0.0 if x < edge0 else 1.0
    t = clamp((x - edge0) / (edge1 - edge0))
    return t * t * (3.0 - 2.0 * t)


@dataclass
class Geometry:
    """Where the fish is, measured off its own alpha rather than assumed."""

    x0: int
    x1: int
    peduncle: float          # normalized 0 (tail tip) .. 1 (snout)
    centre: list[float]      # per-column vertical centre, smoothed
    height: list[float]      # per-column opaque extent
    depth: float             # median body depth, fins excluded

    def t(self, x: int) -> float:
        span = max(1, self.x1 - self.x0)
        return clamp((x - self.x0) / span)


def measure(img: Image.Image) -> Geometry:
    w, h = img.size
    px = img.load()
    centre = [0.0] * w
    height = [0.0] * w
    profile = [0] * w
    for x in range(w):
        top, bottom, count = None, None, 0
        for y in range(h):
            if px[x, y][3] > 32:
                if top is None:
                    top = y
                bottom = y
                count += 1
        profile[x] = count
        if top is not None:
            centre[x] = (top + bottom) / 2.0
            height[x] = float(bottom - top + 1)

    xs = [x for x, c in enumerate(profile) if c > 0]
    if not xs:
        raise ValueError("sprite is fully transparent")
    x0, x1 = xs[0], xs[-1]
    span = max(1, x1 - x0)

    # Smooth before looking for the waist, or a single ragged fin ray wins it.
    k = max(3, w // 60)
    smooth = [
        sum(profile[max(0, x - k):x + k + 1]) / (2 * k + 1)
        for x in range(w)
    ]
    lo, hi = x0 + int(span * 0.15), x0 + int(span * 0.50)
    ped = min(range(lo, hi + 1), key=lambda x: smooth[x])

    # Fill the vertical measurements across transparent gaps so a band drawn
    # from them does not break where a fin ray happens to miss a column, then
    # smooth, because a raw centre line steps wherever the dorsal starts.
    last = 0.0
    for x in range(w):
        if height[x] > 0:
            last = centre[x]
        else:
            centre[x] = last
    j = max(2, w // 40)
    centre = [
        sum(centre[max(0, x - j):x + j + 1]) / len(centre[max(0, x - j):x + j + 1])
        for x in range(w)
    ]

    # One depth for the whole fish, taken as the median over the body, rather
    # than the column's own height. A per-column depth makes any band drawn from
    # it balloon wherever the dorsal or the pelvics stick out, which reads as a
    # blob stuck to the fish instead of a marking running along it.
    body_cols = sorted(height[x] for x in range(ped, x1 + 1) if height[x] > 0)
    depth = body_cols[len(body_cols) // 2] if body_cols else 1.0

    return Geometry(x0=x0, x1=x1, peduncle=(ped - x0) / span,
                    centre=centre, height=height, depth=depth)


# ---------------------------------------------------------------------------
# Morphs.
#
# Each returns a straight (r, g, b) in 0..1 for one pixel, given that pixel's
# source colour already decomposed to HSV and its position on the fish.
#
# **Authored in HSV, mixed in RGB, and both halves of that matter.** HSV is how
# a pigment is described - a hue, a saturation, and the source's own shading
# left in the value channel - so the targets below are written that way. But
# interpolating between two HSV colours takes the shortest way round the wheel,
# and the shortest way is routinely through a colour neither end contains: an
# early Japan Blue came out with a green band down it (olive to blue passes
# through green), and half-black-red grew a yellow seam at the peduncle (a
# turquoise-hued black against a red tail meets in the middle at yellow). So
# every target is converted the moment it is built and every mix after that is
# RGB, including the stage ramp back in `recolour`.
# ---------------------------------------------------------------------------

def rgb(h: float, s: float, v: float) -> tuple[float, float, float]:
    return colorsys.hsv_to_rgb(h % 1.0, clamp(s), clamp(v))


def mix(a, b, t: float):
    t = clamp(t)
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def red_koi(h, s, v, *, t, geo, x, y):
    """Saturated red over the head, clean platinum behind it.

    The mirror image of half-black-red on purpose: red at the head end against
    red at the tail end, so the two can never be confused on the selector strip
    however small it is drawn. The white is held flat deliberately - the
    canonical guppy's mosaic spotting would otherwise print straight through the
    one field whose whole claim is that it is clean.
    """
    u = smoothstep(geo.peduncle + (1 - geo.peduncle) * 0.34,
                   geo.peduncle + (1 - geo.peduncle) * 0.66, t)
    white = rgb(0.09, 0.04, v * 0.20 + 0.76)
    red = rgb(0.030, 0.90, v * 0.85 + 0.16)
    return mix(white, red, u)


def japan_blue(h, s, v, *, t, geo, x, y):
    """The back half of the body in metallic blue, cut off near the dorsal.

    Drawn as a *half body* rather than as a stripe down the flank, which is what
    an earlier cut of this had. The fact-check is what moved it: in any Japan
    Blue strain the pattern is almost exclusively half the body, with a clean
    line of demarcation at or just before the base of the dorsal, running from
    there over the whole peduncle and usually bleeding a little way into the
    caudal. A thin band centred on the midline was a different fish.

    The consequence is that it shares tuxedo's *placement* - see the catalog,
    which says so rather than claiming a shape this species did not have. What
    separates them at thumbnail size is the treatment: dense melanin against
    structural iridescence, near-black against bright metallic blue.
    """
    body = smoothstep(geo.peduncle - 0.03, geo.peduncle + 0.03, t)
    u = (t - geo.peduncle) / max(1e-6, 1 - geo.peduncle)
    # The demarcation. Deliberately short - a soft fade would read as a wash
    # over the whole fish, and the line is the thing the strain is known for.
    rear = 1.0 - smoothstep(0.44, 0.58, u)

    calm = rgb(h, s * 0.34, v * 0.92 + 0.06)
    pale = rgb(h, s * 0.12, v * 0.34 + 0.60)
    blue = rgb(0.545, 0.90, v * 0.46 + 0.44)
    # The caudal keeps a wash of it near the root, which is what "bleeding into
    # the tail" looks like, and goes pale toward the edge.
    bleed = (1.0 - smoothstep(0.0, 0.55, t / max(1e-6, geo.peduncle))) * 0.55
    front = mix(pale, blue, bleed)
    return mix(mix(front, calm, body), blue, rear * body)


def half_black_red(h, s, v, *, t, geo, x, y):
    """A body crushed to black under one solid blazing caudal fan."""
    body = smoothstep(geo.peduncle - 0.035, geo.peduncle + 0.035, t)
    black = rgb(0.010, 0.30, v * 0.20 + 0.015)
    red = rgb(0.010, 0.95, v * 0.34 + 0.52)
    return mix(red, black, body)


def tuxedo(h, s, v, *, t, geo, x, y):
    """A dark block over the rear of the body, the front left pale.

    The caudal fan is deliberately untouched: body pattern and tail colour are
    inherited separately in guppies, which is the morph's own third fact and the
    reason a tuxedo turns up with nearly every tail there is.
    """
    body = smoothstep(geo.peduncle - 0.03, geo.peduncle + 0.03, t)
    u = (t - geo.peduncle) / max(1e-6, 1 - geo.peduncle)
    block = 1.0 - smoothstep(0.34, 0.62, u)
    dark = rgb(h, 0.18, v * 0.22 + 0.02)
    pale = rgb(h, s * 0.34, v * 0.40 + 0.55)
    return mix(rgb(h, s, v), mix(pale, dark, block), body)


def albino(h, s, v, *, t, geo, x, y):
    """No melanin at all: every dark lifted away, the body left cream.

    The one morph that changes the fish by *removing* colour, which is why it is
    pushed this far - a half-hearted albino reads as a faded ordinary guppy
    rather than as a variety.
    """
    u = (t - geo.peduncle) / max(1e-6, 1 - geo.peduncle)
    out = rgb(h + (0.085 - h) * 0.72, min(s * 0.42, 0.34), v * 0.36 + 0.60)
    # Melanin is the pigment that is missing, so the black markings have to go
    # rather than merely fade - left to the wash above they came through as
    # grey-green mottling, which reads as a dirty fish instead of a pale one.
    # The orange stays, correctly: an albino loses melanin, not carotenoids.
    out = mix(out, rgb(0.085, 0.16, 0.93), smoothstep(0.55, 0.14, v))
    # The eye is the one thing albinism makes redder rather than paler, and it
    # is the darkest thing in the head.
    if u > 0.80 and v < 0.32:
        out = mix(out, rgb(0.0, 0.72, 0.56), smoothstep(0.32, 0.16, v))
    return out


MORPHS = {
    "red-koi": red_koi,
    "japan-blue": japan_blue,
    "half-black-red": half_black_red,
    "tuxedo": tuxedo,
    "albino": albino,
}


def strengths(count: int) -> list[float]:
    """0.15 at the first stage, 1.0 at the terminal one."""
    if count == 1:
        return [1.0]
    return [0.15 + (1.0 - 0.15) * i / (count - 1) for i in range(count)]


def recolour(src: Image.Image, fn, strength: float) -> Image.Image:
    geo = measure(src)
    out = src.copy()
    px, dst = src.load(), out.load()
    w, h = src.size
    for x in range(w):
        t = geo.t(x)
        for y in range(h):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            hh, ss, vv = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
            tr, tg, tb = fn(hh, ss, vv, t=t, geo=geo, x=x, y=y)
            mr, mg, mb = mix((r / 255, g / 255, b / 255), (tr, tg, tb), strength)
            dst[x, y] = (round(clamp(mr) * 255), round(clamp(mg) * 255),
                         round(clamp(mb) * 255), a)
    return out


def downscale(img: Image.Image) -> Image.Image:
    w, h = img.size
    if max(w, h) <= LONG_EDGE:
        return img
    scale = LONG_EDGE / max(w, h)
    size = (max(1, round(w * scale)), max(1, round(h * scale)))
    # Premultiply around the resize or the colour stored under transparent
    # pixels bleeds into the edges and haloes them.
    pre = Image.new("RGBA", img.size)
    sp, pp = img.load(), pre.load()
    for x in range(img.width):
        for y in range(img.height):
            r, g, b, a = sp[x, y]
            f = a / 255
            pp[x, y] = (round(r * f), round(g * f), round(b * f), a)
    pre = pre.resize(size, Image.LANCZOS)
    out = Image.new("RGBA", size)
    sp, op = pre.load(), out.load()
    for x in range(size[0]):
        for y in range(size[1]):
            r, g, b, a = sp[x, y]
            if a == 0:
                op[x, y] = (0, 0, 0, 0)
            else:
                f = 255 / a
                op[x, y] = (min(255, round(r * f)), min(255, round(g * f)),
                            min(255, round(b * f)), a)
    return out


def compress(path: Path) -> None:
    if shutil.which("pngquant"):
        subprocess.run(["pngquant", "--quality", "85-100", "--skip-if-larger",
                        "--force", "--ext", ".png", str(path)], check=False)
    if shutil.which("oxipng"):
        subprocess.run(["oxipng", "-o", "max", "--strip", "safe", str(path)],
                       check=False,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def write_imageset(folder: Path, name: str, img: Image.Image) -> None:
    imageset = folder / f"{name}.imageset"
    imageset.mkdir(parents=True, exist_ok=True)
    png = imageset / f"{name}.png"
    img.save(png)
    compress(png)
    (imageset / "Contents.json").write_text(json.dumps({
        "images": [{"filename": f"{name}.png", "idiom": "universal"}],
        "info": {"author": "xcode", "version": 1},
        "properties": {"preserves-vector-representation": True},
    }, indent=2) + "\n")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("species")
    ap.add_argument("--morph", action="append", dest="morphs")
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()

    species = args.species
    ladder = LADDERS.get(species)
    if ladder is None:
        return print(f"No ladder for '{species}' - add it to LADDERS.") or 1

    folder = CATALOG / species
    wanted = args.morphs or list(MORPHS)
    tokens = ladder + ["hero"]
    ramp = strengths(len(ladder)) + [1.0]

    for morph in wanted:
        fn = MORPHS.get(morph)
        if fn is None:
            print(f"  ! unknown morph '{morph}'")
            continue
        for token, strength in zip(tokens, ramp):
            src_name = f"{species}-{token}"
            src = folder / f"{src_name}.imageset" / f"{src_name}.png"
            if not src.exists():
                print(f"  ! missing source {src.name}")
                continue
            name = f"{species}-{morph}-{token}"
            print(f"  {name}  strength {strength:.2f}", flush=True)
            if args.dry_run:
                continue
            # Downscale first, then recolour. The output is 512 either way, so
            # working at the source's ~1500px costs ~9x the pixels for nothing,
            # and recolouring after the resize means the antialiased edge is
            # tinted rather than resampled a second time.
            img = downscale(Image.open(src).convert("RGBA"))
            write_imageset(folder, name, recolour(img, fn, strength))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
