"""The tree canopies' leaf cards, art/textures/leaves.png (make_textures.py writes it; plans/trees.md): twigs of separate, veined, serrated leaves at a
believable size, each leaf its own shade and a little yellower or bluer, casting a soft shadow on
the leaves behind it. RGB around grey (the palette's green multiplies it), alpha cut-out.

    python tools/leaf_real.py OUT.png    (a preview copy; make_textures.py writes the real one)

Slices top to bottom, as make_models.py's CARD_* name them: 0 broadleaf (the starter tree, bushes),
1 pine needles, 2 oak, 3 birch (hanging from the card's top edge). The other three grow from the
bottom middle of the card.
"""
import sys

import numpy as np
from PIL import Image

S = 512
ys, xs = np.mgrid[0:S, 0:S].astype(float)


class Card:
    def __init__(self):
        self.rgb = np.zeros((S, S, 3))
        self.a = np.zeros((S, S))

    def shadow(self, mask, dx=4, dy=5, k=0.72):
        """Darkens what's already drawn under a leaf's shadow (offset down and right)."""
        sh = np.roll(np.roll(mask, dy, 0), dx, 1) & (self.a > 0)
        self.rgb[sh] *= k

    def paint(self, mask, rgb):
        self.shadow(mask)
        self.rgb[mask] = rgb[mask]
        self.a[mask] = 1.0

    def twig(self, pts, w0, w1, tone=0.42):
        """A twig along the points (x, y), tapering from w0 to w1 px."""
        n = len(pts) - 1
        for i in range(n):
            (x0, y0), (x1, y1) = pts[i], pts[i + 1]
            d = np.array([x1 - x0, y1 - y0])
            ln2 = max(d @ d, 1e-6)
            t = np.clip(((xs - x0) * d[0] + (ys - y0) * d[1]) / ln2, 0, 1)
            dist = np.hypot(xs - (x0 + d[0] * t), ys - (y0 + d[1] * t))
            w = w0 + (w1 - w0) * (i + t) / n
            m = dist < w
            c = np.dstack([np.full((S, S), tone * 1.1), np.full((S, S), tone), np.full((S, S), tone * 0.9)])
            self.rgb[m] = c[m]
            self.a[m] = 1.0


def leaf(card, rng, cx, cy, ang, length, width, kind="ovate", serrate=0.0, lobes=0, light=(-0.5, -0.8)):
    """One leaf from its stalk at (cx, cy), pointing along `ang`."""
    c, s = np.cos(ang), np.sin(ang)
    dx, dy = xs - cx, ys - cy
    u = (dx * c + dy * s) / length
    v = (-dx * s + dy * c) / width
    uc = np.clip(u, 0, 1)
    if kind == "birch":  # a broad triangle with a drawn-out tip
        w = np.where(uc < 0.3, (uc / 0.3) ** 0.6, ((1 - uc) / 0.7) ** 1.15)
    elif kind == "oak":  # narrow at the stalk, wider out, lobed both sides
        w = np.sin(uc * np.pi) ** 0.6 * (0.55 + 0.45 * uc) * (0.62 + 0.38 * np.abs(np.cos(uc * np.pi * lobes)))
    else:  # egg-shaped, widest below the middle
        w = np.sin(uc * np.pi) ** 0.75 * (1.15 - 0.35 * uc)
    if serrate:
        w = w * (1 - serrate * np.abs(((u * length) / 5.0) % 2 - 1))
    stalk = (u > -0.12) & (u <= 0) & (np.abs(v * width) < 1.3)
    inside = ((u > 0) & (u < 1) & (np.abs(v) < w)) | stalk
    vv = v / np.maximum(w, 1e-3)
    # its own shade and hue: fresh ones lighter and yellower, older ones darker and bluer
    tone = rng.uniform(0.66, 1.0)
    hue = rng.uniform(-1, 1)
    col = np.array([1 + 0.06 * hue, 1.0, 1 - 0.07 * hue]) * tone
    # lit from the top left, folded along the midrib, darker toward the stalk
    nx = -vv * 0.5 * np.sign(width)
    lit = 0.82 + 0.18 * np.clip(nx * (light[0] * -s + light[1] * c) + 0.5, 0, 1)
    shade = lit * (0.82 + 0.18 * uc)
    # veins, a touch lighter: the midrib and side veins running up toward the edge
    vein = (np.abs(vv) < 0.06) | ((np.abs(((uc - np.abs(vv) * 0.32) * 7.0) % 1 - 0.5) < 0.06) & (np.abs(vv) < 0.85))
    shade = np.where(vein, shade * 1.08, shade)
    rgb = shade[..., None] * col[None, None, :]
    rgb[stalk] = 0.45
    card.paint(inside, np.clip(rgb, 0, 1))


def bezier(p0, p1, p2, n=12):
    t = np.linspace(0, 1, n)[:, None]
    return list(map(tuple, (1 - t) ** 2 * np.array(p0) + 2 * (1 - t) * t * np.array(p1) + t ** 2 * np.array(p2)))


def broadleaf(rng):
    """Three twigs fanning up from the bottom, alternate egg-shaped serrated leaves."""
    card = Card()
    for k in range(3):
        a = -np.pi / 2 + (k - 1) * 0.5 + rng.uniform(-0.12, 0.12)
        x0, y0 = S / 2 + (k - 1) * 20, S * 0.95
        L = rng.uniform(300, 360)
        x2, y2 = x0 + np.cos(a) * L, y0 + np.sin(a) * L
        pts = bezier((x0, y0), (x0 + np.cos(a) * L * 0.5 + rng.uniform(-30, 30), y0 + np.sin(a) * L * 0.5), (x2, y2))
        card.twig(pts, 3.2, 1.2)
        for j in range(11):
            t = 0.18 + 0.8 * j / 10
            px, py = pts[int(t * (len(pts) - 1))]
            side = 1 if j % 2 else -1
            la = a + side * rng.uniform(0.6, 1.0) * (1.1 - 0.5 * t)
            ln = rng.uniform(62, 84) * (1.1 - 0.3 * t)
            leaf(card, rng, px, py, la, ln, ln * rng.uniform(0.27, 0.33) * side, serrate=0.07)
        leaf(card, rng, x2, y2, a + rng.uniform(-0.2, 0.2), 70, 22, serrate=0.07)
    return card


def needles(rng):
    """A pine shoot: a few twigs crowded with long thin needles, in pairs, angled forward."""
    card = Card()
    for k in range(5):
        a = -np.pi / 2 + (k - 2) * 0.5 + rng.uniform(-0.1, 0.1)
        x0, y0 = S / 2, S * 0.92
        L = rng.uniform(300, 400) * (1 - abs(k - 2) * 0.12)
        pts = bezier((x0, y0), (x0 + np.cos(a) * L * 0.5, y0 + np.sin(a) * L * 0.5 + 20), (x0 + np.cos(a) * L, y0 + np.sin(a) * L))
        card.twig(pts, 3.0, 1.4, tone=0.38)
        for t in np.linspace(0.1, 1.0, 46):
            px, py = pts[int(t * (len(pts) - 1))]
            for side in (-1, 1):
                na = a + side * rng.uniform(0.35, 0.75)
                nl = rng.uniform(38, 54) * (1.05 - 0.35 * t)
                leaf(card, rng, px, py, na, nl, 1.7 * side, kind="ovate")
    return card


def oak(rng):
    """Short twigs ending in rosettes of lobed oak leaves."""
    card = Card()
    for k in range(4):
        a = -np.pi / 2 + (k - 1.5) * 0.42 + rng.uniform(-0.12, 0.12)
        x0, y0 = S / 2, S * 0.95
        L = rng.uniform(150, 230)
        x2, y2 = x0 + np.cos(a) * L, y0 + np.sin(a) * L
        card.twig(bezier((x0, y0), ((x0 + x2) / 2 + rng.uniform(-25, 25), (y0 + y2) / 2), (x2, y2)), 4.0, 2.0)
        for j in range(5):
            la = a + (j - 2) * 0.55 + rng.uniform(-0.15, 0.15)
            ln = rng.uniform(85, 110)
            leaf(card, rng, x2, y2, la, ln, ln * rng.uniform(0.3, 0.36) * (1 if j % 2 else -1), kind="oak", lobes=3.5)
    return card


def birch(rng):
    """Thin twigs hanging from the top edge, curving down, with small triangular leaves dangling
    from them (the card hangs from its top edge)."""
    card = Card()
    for k in range(4):
        x0 = S * (0.2 + 0.2 * k) + rng.uniform(-20, 20)
        out = rng.uniform(-60, 60)
        pts = bezier((x0, 4), (x0 + out, S * 0.35), (x0 + out * 0.6 + rng.uniform(-20, 20), S * rng.uniform(0.8, 0.97)), 16)
        card.twig(pts, 2.0, 0.9, tone=0.35)
        for j in range(14):
            t = 0.08 + 0.9 * j / 13
            px, py = pts[int(t * (len(pts) - 1))]
            side = 1 if j % 2 else -1
            la = np.pi / 2 + side * rng.uniform(0.35, 0.9)  # hanging down and out
            ln = rng.uniform(34, 46)
            leaf(card, rng, px, py, la, ln, ln * 0.4 * side, kind="birch", serrate=0.1, light=(-0.3, 0.9))
    return card


def bleed(rgb, a, steps=8):
    """Leaf colour spread into the gaps, so filtering doesn't draw dark rims."""
    g, known = rgb.copy(), a > 0.01
    for _ in range(steps):
        acc, n = np.zeros_like(g), np.zeros(known.shape)
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            acc += np.roll(np.roll(np.where(known[..., None], g, 0), dy, 0), dx, 1)
            n += np.roll(np.roll(known, dy, 0), dx, 1)
        grow = ~known & (n > 0)
        g[grow] = acc[grow] / n[grow][:, None]
        known |= grow
    g[~known] = g[known].mean(axis=0)
    return g


def soft(a):
    """A little anti-aliasing on the cut-out."""
    acc = sum(np.roll(np.roll(a, dy, 0), dx, 1) for dy in (-1, 0, 1) for dx in (-1, 0, 1))
    return acc / 9


def leaf_cards():
    """The four slices, stacked top to bottom, as RGBA bytes (S x 4S)."""
    R = np.random.default_rng
    cards = [broadleaf(R(41)), needles(R(42)), oak(R(43)), birch(R(44))]
    rgb = np.vstack([bleed(c.rgb, c.a) for c in cards])
    a = np.vstack([soft(c.a) for c in cards])
    return np.dstack([np.clip(rgb, 0, 1) * 255, a * 255]).astype(np.uint8)


if __name__ == "__main__":
    Image.fromarray(leaf_cards(), "RGBA").save(sys.argv[1])
    print("wrote", sys.argv[1])
