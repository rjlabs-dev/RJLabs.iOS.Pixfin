"""The walkers the screenshot deck draws, made from the drawing in art/source/.

    uv run --with pillow --with numpy art/prepare.py

The source is an ink drawing on white of someone walking with a device held out, its screen keyed
in flat #00FF00. Every deck draws the same walker: the iPad's own drawing (2026-11-25) held the
device at the end of an arm far too long for the frame, so it is the phone drawing widened too. The studio draws a walker with `mix-blend-mode: multiply` over the frame's ground,
with a capture under the device's window, so white is what lets everything under it show. This:

- turns the green into white, un-mixing the green from the antialiased pixels at its edge rather
  than greying them, so the ink line round the screen keeps its own soft edge;
- rounds the window's corners: the iPhone drawing's green runs square into its two right-hand
  corners, past the rounded ink, so every corner takes the left ones' radius, and whatever green
  lay outside that rounded window goes white with the rest;
- widens the middle of the device until the window has the shape of the screen it holds - the
  iPhone's is 0.448 wide to 1 tall in the drawing where the iPhone's screen is 0.460 (1320:2868),
  and the folded iPhone Duo and the iPad are the same drawing made as wide as their 466:678 and 3:4
  screens - by stretching a band of columns across the middle of the device, clear of the hand and
  the side ink lines, so the sketchy top and bottom edges stretch rather than repeat;
- writes art/walker-<name>.png and art/walkers.json: each walker's size and its window, the box
  and corner radius a capture is laid in, in the walker's own pixels.

The window boxes and radii were measured from the sources (2026-11-25): the green's straight
edges, and the radius that matches the left corners' curve at two depths.
"""

import json
from pathlib import Path

import numpy as np
from PIL import Image

ART = Path(__file__).resolve().parent

# Each walker: its source, the window in the source's pixels (left, top, right, bottom, radius),
# the band of columns stretched to widen it (or None), and the screen shape it must hold.
WALKERS = {
    "iphone": dict(source="walker_iphone_source.png", window=(1180, 356, 1786, 1703, 76),
                   band=(1380, 1580), screen=(1320, 2868)),
    "duo": dict(source="walker_iphone_source.png", window=(1180, 356, 1786, 1703, 76),
                band=(1380, 1580), screen=(1398, 2034)),
    "ipad": dict(source="walker_iphone_source.png", window=(1180, 356, 1786, 1703, 76),
                 band=(1380, 1580), screen=(2064, 2752)),
}


def rounded_rect_mask(shape, box, radius):
    """True inside the rounded rectangle `box` (left, top, right, bottom), in pixel centres."""
    height, width = shape
    left, top, right, bottom = box
    ys, xs = np.mgrid[0:height, 0:width]
    xs = xs + 0.5
    ys = ys + 0.5
    inside = (xs >= left) & (xs <= right) & (ys >= top) & (ys <= bottom)
    cx = np.clip(xs, left + radius, right - radius)
    cy = np.clip(ys, top + radius, bottom - radius)
    return inside & ((xs - cx) ** 2 + (ys - cy) ** 2 <= radius ** 2)


def unmix_green(rgb):
    """Every pixel's share of #00FF00 replaced with white: p = a*green + (1-a)*c becomes a*white + (1-a)*c."""
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    share = np.clip((g - (r + b) / 2) / 255.0, 0, 1)
    # Only pixels that are clearly green-tinted: the drawing's own colours (the teal shirt) are not.
    greenish = (g > r + 40) & (g > b + 40)
    share = np.where(greenish, share, 0)
    out = rgb.copy()
    out[..., 0] = r + share * 255
    out[..., 2] = b + share * 255
    return np.clip(out, 0, 255)


def make(name, source, window, band, screen):
    rgb = np.asarray(Image.open(ART / "source" / source).convert("RGB")).astype(float)
    rgb = unmix_green(rgb)
    left, top, right, bottom, radius = window

    if band is not None:
        target = screen[0] / screen[1] * (bottom - top)
        extra = round(target - (right - left))
        start, end = band
        stretched = Image.fromarray(rgb[:, start:end].astype(np.uint8)).resize(
            (end - start + extra, rgb.shape[0]), Image.LANCZOS
        )
        rgb = np.concatenate([rgb[:, :start], np.asarray(stretched).astype(float), rgb[:, end:]], axis=1)
        right += extra

    # The rounded window, and everything still green-tinted outside it (the square corners the
    # source's green ran into), white; and the window itself pure white for the capture under it.
    window_mask = rounded_rect_mask(rgb.shape[:2], (left, top, right, bottom), radius)
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    leftover = (g > r + 25) & (g > b + 25)
    rgb[window_mask | leftover] = 255

    out = ART / f"walker-{name}.png"
    Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8)).save(out, optimize=True)
    return {
        "image": out.name,
        "size": [rgb.shape[1], rgb.shape[0]],
        "window": {"x": left, "y": top, "width": right - left, "height": bottom - top, "radius": radius},
    }


def main():
    table = {name: make(name, **spec) for name, spec in WALKERS.items()}
    for name, entry in table.items():
        window = entry["window"]
        screen = WALKERS[name]["screen"]
        print(f"{name}: {entry['size'][0]}x{entry['size'][1]}, window {window['width']}x{window['height']} "
              f"({window['width'] / window['height']:.4f}, the screen {screen[0] / screen[1]:.4f})")
    (ART / "walkers.json").write_text(json.dumps(table, indent=2) + "\n")


if __name__ == "__main__":
    main()
