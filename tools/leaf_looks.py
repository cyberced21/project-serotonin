"""Candidate leaf-card textures for the tree leaf pass (plans/trees.md), one PNG per look, its
slices stacked top to bottom like art/textures/leaves.png (greyscale, alpha cut-out).

    python tools/leaf_looks.py OUT_DIR

Slices per look: 0 broadleaf (or the starter tree's), 1 pine needles, 2 oak, 3 birch.
  tidy     the cluster we have, cleaner: bigger, smooth-edged, softly shaded, a dense needle tuft
  painted  storybook clumps: a scalloped leaf mass lit from above, a drooping fir bough
  sprays   twigs of separate leaves, a shape per species: round, needles, lobed oak, small birch
"""
import os
import sys

import numpy as np
from PIL import Image

S = 256


def grid():
    ys, xs = np.mgrid[0:S, 0:S].astype(float)
    return xs, ys


def leaf_shape(xs, ys, cx, cy, angle, length, width, tip=0.8, round_=0.0):
    """A leaf from (cx, cy) along `angle`: (inside, along 0..1, across -1..1). round_ > 0 widens it
    toward the tip (a rounder, egg-shaped leaf)."""
    c, s = np.cos(angle), np.sin(angle)
    dx, dy = xs - cx, ys - cy
    u = (dx * c + dy * s) / length
    v = (-dx * s + dy * c) / width
    uc = np.clip(u, 0, 1)
    half = np.sin(uc * np.pi) ** tip * (1 - round_) + round_ * np.sqrt(np.clip(np.sin(uc * np.pi * 0.95 + 0.1), 0, 1))
    inside = (u > 0) & (u < 1) & (np.abs(v) < half)
    return inside, u, v / np.maximum(half, 1e-6)


def stem(xs, ys, x0, y0, x1, y1, w):
    """A twig from (x0, y0) to (x1, y1), w px wide: (inside, along 0..1)."""
    d = np.array([x1 - x0, y1 - y0])
    ln = np.hypot(*d)
    t = np.clip(((xs - x0) * d[0] + (ys - y0) * d[1]) / (ln * ln), 0, 1)
    dist = np.hypot(xs - (x0 + d[0] * t), ys - (y0 + d[1] * t))
    return dist < w * (1 - 0.5 * t), t


def smooth_alpha(mask, soft=1.2):
    """A hard mask with a little anti-aliasing (a box blur of its edge), so linear filtering and the
    0.5 cut give a smooth outline instead of stair steps."""
    m = mask.astype(float)
    k = max(1, int(soft))
    acc = np.zeros_like(m)
    n = 0
    for dy in range(-k, k + 1):
        for dx in range(-k, k + 1):
            acc += np.roll(np.roll(m, dy, 0), dx, 1)
            n += 1
    return acc / n


def put(grey, alpha, inside, shade):
    grey[inside] = shade[inside] if np.ndim(shade) else shade
    alpha[inside] = 1.0


# --- tidy ------------------------------------------------------------------------------------------

def tidy_broadleaf(rng, n=48, ln=(30, 46), width=(0.3, 0.42), spread=0.36, tip=0.8, round_=0.0):
    xs, ys = grid()
    grey, alpha = np.zeros((S, S)), np.zeros((S, S))
    c = S / 2
    for _ in range(n):
        r = np.sqrt(rng.uniform(0, 1)) * S * spread
        a = rng.uniform(0, 2 * np.pi)
        cx, cy = c + np.cos(a) * r, c + np.sin(a) * r
        ang = a + rng.uniform(-0.7, 0.7)
        L = rng.uniform(*ln)
        inside, u, v = leaf_shape(xs, ys, cx - np.cos(ang) * L * 0.3, cy - np.sin(ang) * L * 0.3, ang, L,
                                  L * rng.uniform(*width), tip, round_)
        # outer leaves lighter, inner darker; lit half and shade half meet softly; faint midrib
        depth = 0.62 + 0.38 * (r / (S * spread))
        tone = depth * rng.uniform(0.82, 1.0)
        shade = tone * (0.86 + 0.14 * u) * (0.93 + 0.07 * np.tanh(v * 3))
        shade = np.where(np.abs(v) < 0.07, shade * 0.9, shade)
        put(grey, alpha, inside, shade)
    return grey, smooth_alpha(alpha > 0)


def tidy_needles(rng):
    """A bottle-brush tuft: twigs crowded with thin needles, darker toward the middle."""
    xs, ys = grid()
    grey, alpha = np.zeros((S, S)), np.zeros((S, S))
    c = S / 2
    for k in range(9):
        a = k * 2 * np.pi / 9 + rng.uniform(-0.25, 0.25)
        x0, y0 = c + rng.uniform(-8, 8), c + rng.uniform(-8, 8)
        length = rng.uniform(80, 110)
        for t in np.linspace(0.05, 1.0, 34):
            px, py = x0 + np.cos(a) * length * t, y0 + np.sin(a) * length * t
            for side in (-1, 1):
                na = a + side * rng.uniform(0.5, 0.9)
                nl = rng.uniform(16, 24) * (1.1 - 0.45 * t)
                inside, u, v = leaf_shape(xs, ys, px, py, na, nl, 2.4, 0.5)
                tone = (0.6 + 0.4 * t) * rng.uniform(0.85, 1.0) * (0.85 + 0.15 * u)
                put(grey, alpha, inside, tone)
        inside, _ = stem(xs, ys, x0, y0, x0 + np.cos(a) * length, y0 + np.sin(a) * length, 2.2)
        put(grey, alpha, inside, 0.45)
    return grey, smooth_alpha(alpha > 0)


# --- painted ---------------------------------------------------------------------------------------

def painted_clump(rng):
    """A storybook leaf mass: overlapping round puffs (scalloped outline), each lit from the top
    left with a soft terminator, a few leaf-tip nicks along the rim."""
    xs, ys = grid()
    grey, alpha = np.zeros((S, S)), np.zeros((S, S))
    c = S / 2
    puffs = []
    for _ in range(16):
        r = np.sqrt(rng.uniform(0, 1)) * S * 0.24
        a = rng.uniform(0, 2 * np.pi)
        puffs.append((c + np.cos(a) * r, c + np.sin(a) * r * 0.9, rng.uniform(26, 40)))
    puffs.sort(key=lambda p: p[1])  # back (top of the image) first, so lower puffs overlap
    for cx, cy, rad in puffs:
        d = np.hypot(xs - cx, ys - cy)
        ang = np.arctan2(ys - cy, xs - cx)
        edge = rad * (1 + 0.07 * np.sin(ang * 9 + rng.uniform(0, 6)))  # leaf-tip scallops
        inside = d < edge
        lx, ly = (xs - cx) / rad, (ys - cy) / rad
        light = np.clip(0.5 - 0.5 * (lx * 0.55 + ly * 0.8), 0, 1)  # lit from the top
        tone = rng.uniform(0.75, 0.95)
        shade = tone * np.where(light > 0.42, 1.0, 0.62 + 0.3 * light / 0.42)  # two soft bands
        shade *= 1.0 - 0.18 * np.clip(d / edge - 0.82, 0, 1) / 0.18  # a darker rim, overlapping reads
        put(grey, alpha, inside, np.clip(shade, 0, 1))
    return grey, smooth_alpha(alpha > 0, 1.5)


def painted_bough(rng):
    """A fir bough from above: a central twig with layered, drooping zigzag sprays both sides."""
    xs, ys = grid()
    grey, alpha = np.zeros((S, S)), np.zeros((S, S))
    c = S / 2
    for k in range(5):
        a = -np.pi / 2 + (k - 2) * 0.55 + rng.uniform(-0.1, 0.1)
        x0, y0 = c, c + 70
        L = rng.uniform(110, 130) * (1 - abs(k - 2) * 0.12)
        dx, dy = np.cos(a), np.sin(a)
        px, py = xs - x0, ys - y0
        u = (px * dx + py * dy) / L
        v = (-px * dy + py * dx)
        half = 26 * np.sin(np.clip(u, 0, 1) * np.pi) ** 0.6 * (1 - 0.35 * np.clip(u, 0, 1))
        teeth = 1 - 0.28 * np.abs(((u * L) / 9) % 2 - 1)  # zigzag needle tips along the edge
        inside = (u > 0) & (u < 1) & (np.abs(v) < half * teeth)
        shade = (0.62 + 0.38 * np.clip(u, 0, 1)) * np.where(v * np.sign(dx + 1e-6) < 0, 1.0, 0.82)
        shade = np.where(np.abs(v) < 2.0, 0.5, shade)
        put(grey, alpha, inside, shade)
    return grey, smooth_alpha(alpha > 0)


# --- sprays ----------------------------------------------------------------------------------------

def spray(rng, twigs, leaves_per, leaf_len, leaf_w, tip=0.8, round_=0.0, lobes=0, serrate=0.0, wide=1.0):
    """Twigs fanning from the middle, leaves alternating along each, a shade each (some much lighter,
    as fresh growth): lobes > 0 waves the outline (oak), serrate nicks it (birch)."""
    xs, ys = grid()
    grey, alpha = np.zeros((S, S)), np.zeros((S, S))
    c = S / 2
    for k in range(twigs):
        a = k * 2 * np.pi / twigs + rng.uniform(-0.3, 0.3)
        L = rng.uniform(70, 100) * wide
        x1, y1 = c + np.cos(a) * L, c + np.sin(a) * L
        for j in range(leaves_per):
            t = (j + 1) / (leaves_per + 0.3)
            px, py = c + (x1 - c) * t, c + (y1 - c) * t
            side = 1 if j % 2 else -1
            na = a + side * rng.uniform(0.5, 0.9) * (1 - 0.5 * t)
            ln = leaf_len * rng.uniform(0.8, 1.15) * (1.05 - 0.25 * t)
            inside, u, v = leaf_shape(xs, ys, px, py, na, ln, ln * leaf_w, tip, round_)
            if lobes:
                wob = 1 - 0.22 * np.abs(np.sin(u * np.pi * lobes))
                inside &= np.abs(v) < wob
            if serrate:
                inside &= np.abs(v) < 1 - serrate * np.abs(((u * ln) / 3.5) % 2 - 1)
            tone = rng.uniform(0.7, 1.0) if rng.random() > 0.12 else 1.0
            shade = tone * (0.84 + 0.16 * u) * np.where(v > 0, 1.0, 0.88)
            shade = np.where(np.abs(v) < 0.08, shade * 0.85, shade)
            put(grey, alpha, inside, np.clip(shade, 0, 1))
        inside, _ = stem(xs, ys, c, c, x1, y1, 2.0)
        alpha[inside & (alpha == 0)] = 1.0
        grey[inside & (grey == 0)] = 0.4
    return grey, smooth_alpha(alpha > 0)


def bleed(grey, alpha, steps=6):
    """Spreads the leaves' grey out into the gaps round them, so filtering and mipmaps blend an
    edge with leaf, not with black (dark outlines)."""
    g, known = grey.copy(), alpha > 0.01
    for _ in range(steps):
        acc, n = np.zeros_like(g), np.zeros_like(g)
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            acc += np.roll(np.roll(np.where(known, g, 0), dy, 0), dx, 1)
            n += np.roll(np.roll(known, dy, 0), dx, 1)
        grow = ~known & (n > 0)
        g[grow] = acc[grow] / n[grow]
        known |= grow
    g[~known] = g[known].mean() if known.any() else 0.5
    return g


def save(slices, path):
    slices = [(bleed(g, a), a) for g, a in slices]
    grey = np.vstack([g for g, _ in slices])
    alpha = np.vstack([a for _, a in slices])
    g8 = (np.clip(grey, 0, 1) * 255).astype(np.uint8)
    Image.fromarray(np.dstack([g8, g8, g8, (np.clip(alpha, 0, 1) * 255).astype(np.uint8)]), "RGBA").save(path)
    print("wrote", path)


if __name__ == "__main__":
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    R = np.random.default_rng
    save([tidy_broadleaf(R(1), round_=0.25), tidy_needles(R(2)), tidy_broadleaf(R(3), n=40, ln=(36, 52)),
          tidy_broadleaf(R(4), n=60, ln=(22, 32), spread=0.38)], os.path.join(out, "tidy.png"))
    save([painted_clump(R(11)), painted_bough(R(12)), painted_clump(R(13)), painted_clump(R(14))],
         os.path.join(out, "painted.png"))
    save([spray(R(21), 6, 7, 30, 0.6, round_=0.35),
          tidy_needles(R(22)),
          spray(R(23), 5, 6, 40, 0.55, lobes=3.5, round_=0.3),
          spray(R(24), 7, 8, 22, 0.62, tip=0.6, serrate=0.12)], os.path.join(out, "sprays.png"))
