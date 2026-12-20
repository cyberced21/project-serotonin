"""Finishes the satchel's item icons in one look (plans/satchel.md), from the renders of
tools/blender/render_icons_hd.py (<id>.beauty.png, <id>.albedo.png, 512 px):

    python tools/icon_looks.py <look> <renders dir> <out dir> [size] [id ...]

Looks:
  soft      the lit render, a warm dark outline and a soft shadow under it
  painted   storybook: flattened into brushy patches of colour, warm light, an uneven ink
            outline and a paper grain
  engraved  field guide: a watercolour wash that bleeds a little past the shape, ink lines
            and cross-hatching in the shade, sepia on cream

Output: <out dir>/<id>.png, size x size (default 256), transparent.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageChops, ImageFilter

INK = np.array([52, 34, 24], np.float32)  # warm dark brown, not black


def load(path):
    return np.asarray(Image.open(path).convert("RGBA"), np.float32) / 255.0


def to_img(a):
    return Image.fromarray(np.clip(a * 255.0, 0, 255).astype(np.uint8), "RGBA")


def grow(alpha, px):
    """The alpha mask grown by px (a max filter), as float 0..1."""
    img = Image.fromarray((alpha * 255).astype(np.uint8), "L")
    return np.asarray(img.filter(ImageFilter.MaxFilter(px * 2 + 1)), np.float32) / 255.0


def blur(a, r):
    if a.ndim == 2:
        img = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8), "L")
        return np.asarray(img.filter(ImageFilter.GaussianBlur(r)), np.float32) / 255.0
    return np.stack([blur(a[..., i], r) for i in range(a.shape[2])], -1)


def luminance(rgb):
    return rgb[..., 0] * 0.3 + rgb[..., 1] * 0.59 + rgb[..., 2] * 0.11


def edges(gray, alpha):
    """Sobel edge strength of a grey image, inside the shape."""
    g = np.pad(gray, 1, mode="edge")
    gx = (g[1:-1, 2:] - g[1:-1, :-2]) * 2 + (g[:-2, 2:] - g[:-2, :-2]) + (g[2:, 2:] - g[2:, :-2])
    gy = (g[2:, 1:-1] - g[:-2, 1:-1]) * 2 + (g[2:, :-2] - g[:-2, :-2]) + (g[2:, 2:] - g[:-2, 2:])
    return np.sqrt(gx * gx + gy * gy) * alpha


def paper_noise(shape, seed, scale=1.0):
    rng = np.random.default_rng(seed)
    n = rng.random(shape).astype(np.float32)
    return blur(n, scale)


def outline(alpha, px, wobble=0.0, seed=0):
    ring = grow(alpha, px)
    if wobble:
        n = paper_noise(alpha.shape, seed, 3.0)
        ring = np.clip(ring - (n - 0.5) * wobble, 0, 1) * ring  # never outside the grown shape
        ring = np.maximum(ring, grow(alpha, max(1, px // 2)))
    return ring


def soft(beauty, albedo, seed):
    rgb, a = beauty[..., :3], beauty[..., 3]
    line = outline(a, 6)
    shadow = blur(np.roll(np.roll(a, 14, 0), 6, 1), 10) * 0.35
    out = np.zeros_like(beauty)
    out[..., :3] = INK / 255.0 * 0.6
    out[..., 3] = np.maximum(shadow, 0)
    lined = np.dstack([np.broadcast_to(INK / 255.0, rgb.shape), line])
    out = over(lined, out)
    return over(beauty, out)


def over(top, bottom):
    ta, ba = top[..., 3:4], bottom[..., 3:4]
    a = ta + ba * (1 - ta)
    rgb = (top[..., :3] * ta + bottom[..., :3] * ba * (1 - ta)) / np.maximum(a, 1e-5)
    return np.concatenate([rgb, a], -1)


def painted(beauty, albedo, seed):
    a = beauty[..., 3]
    img = Image.fromarray((np.clip(beauty[..., :3], 0, 1) * 255).astype(np.uint8), "RGB")
    # brushy patches: a mode filter merges nearby colours into blobs, then a little smear
    img = img.filter(ImageFilter.ModeFilter(9)).filter(ImageFilter.ModeFilter(5))
    rgb = np.asarray(img, np.float32) / 255.0
    # lift the shadows warm, like paint over a cream ground
    lum = luminance(rgb)[..., None]
    rgb = rgb * 0.85 + np.array([0.2, 0.13, 0.05]) * (1 - lum) * 0.5 + 0.04
    # directional brush grain
    rng = np.random.default_rng(seed)
    streak = rng.random((a.shape[0] // 4, a.shape[1])).astype(np.float32)
    streak = np.asarray(Image.fromarray((streak * 255).astype(np.uint8)).resize(a.shape[::-1], Image.BILINEAR)
                        .rotate(35).filter(ImageFilter.GaussianBlur(1.2)), np.float32) / 255.0
    rgb = rgb * (0.93 + streak[..., None] * 0.12)
    # inner ink: only the strongest edges of the flattened colour, thin
    e = edges(luminance(rgb), grow(a, 0) * (1 - (outline(a, 3) - a).clip(0, 1)))
    inner = np.clip((e - 0.35) * 2.5, 0, 1) * 0.7
    rgb = rgb * (1 - inner[..., None]) + INK / 255.0 * inner[..., None]
    out = np.dstack([rgb, a])
    line = outline(a, 7, wobble=0.9, seed=seed)
    lined = np.dstack([np.broadcast_to(INK / 255.0, rgb.shape), line])
    return over(out, lined)


def engraved(beauty, albedo, seed):
    a = beauty[..., 3]
    size = a.shape[0]
    cream = np.array([0.96, 0.92, 0.82], np.float32)
    # the wash: the flat colour, paled and softened, bleeding a few px out, darker at its rim
    wash_a = blur(grow(a, 4), 3) * 0.92
    colour = blur(albedo[..., :3] * albedo[..., 3:4] + cream * (1 - albedo[..., 3:4]), 4)
    colour = colour * 0.75 + cream * 0.25
    rim = np.clip(wash_a - blur(wash_a, 6), 0, 1) * 2.5
    colour = colour * (1 - rim[..., None] * 0.35)
    grain = paper_noise(a.shape, seed, 1.5)
    colour = colour * (0.94 + grain[..., None] * 0.1)
    # hatching where the lit render is dark: diagonal lines, crossed in the deepest shade
    lum = blur(luminance(beauty[..., :3]), 2)
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32)
    period = size / 64.0
    h1 = (np.sin((xx + yy) / period * np.pi) > 0.55).astype(np.float32)
    h2 = (np.sin((xx - yy) / period * np.pi) > 0.6).astype(np.float32)
    hatch = h1 * (lum < 0.42) + h2 * (lum < 0.24)
    hatch = blur(np.clip(hatch, 0, 1) * a, 0.6) * 0.75
    # ink: the silhouette and the lit render's strong edges
    e = edges(lum, a)
    ink = np.clip((e - 0.12) * 3.0, 0, 1)
    sil = np.clip(outline(a, 3, wobble=0.5, seed=seed) - blur(a, 1) * 0.0 - a, 0, 1)
    ink = np.clip(np.maximum(ink, sil) + hatch, 0, 1)
    rgb = colour * (1 - ink[..., None]) + INK / 255.0 * ink[..., None]
    alpha = np.maximum(wash_a, np.maximum(sil, a * 0.0))
    return np.dstack([rgb, np.clip(alpha + ink * 0.0, 0, 1)])


LOOKS = {"soft": soft, "painted": painted, "engraved": engraved}


def main():
    look, src, dst = sys.argv[1], sys.argv[2], sys.argv[3]
    size = int(sys.argv[4]) if len(sys.argv) > 4 else 256
    only = sys.argv[5:]
    os.makedirs(dst, exist_ok=True)
    ids = sorted({f.split(".")[0] for f in os.listdir(src) if f.endswith(".beauty.png")})
    for i, item in enumerate(ids):
        if only and item not in only:
            continue
        beauty = load(os.path.join(src, item + ".beauty.png"))
        albedo = load(os.path.join(src, item + ".albedo.png"))
        out = LOOKS[look](beauty, albedo, i + 1)
        to_img(out).resize((size, size), Image.LANCZOS).save(os.path.join(dst, item + ".png"))
        print(look, item)


if __name__ == "__main__":
    main()
