"""Rowan's drawings of the town as it was (plans/ending.md, phase 6), from pictures of the faded town in
the game (tools/rowan_shots.gd --then).

    python tools/then_drawings.py <picture> <out.jpg> pencil|wash|charcoal [seed]

  pencil    soft graphite, hatched
  wash      brown ink lines under a thin wash of colour
  charcoal  broad charcoal with a little white chalk, on tan paper
"""
import sys

import cv2
import numpy as np

SIZE = (1200, 860)


def blur(a, s):
    return cv2.GaussianBlur(a, (0, 0), s)


def smooth(a, lo, hi):
    t = np.clip((a - lo) / (hi - lo), 0, 1)
    return t * t * (3 - 2 * t)


def streaks(rng, shape, angle, length, fine):
    """Noise drawn out along one direction: pencil strokes, 0..1."""
    h, w = shape
    n = blur(rng.random((h, w)).astype(np.float32), fine)
    k = np.zeros((length, length), np.float32)
    c = length // 2
    dx, dy = np.cos(angle) * c, np.sin(angle) * c
    cv2.line(k, (int(c - dx), int(c - dy)), (int(c + dx), int(c + dy)), 1.0, 1, cv2.LINE_AA)
    n = cv2.filter2D(n, -1, k / k.sum(), borderType=cv2.BORDER_REFLECT)
    return np.clip((n - n.mean()) / (n.std() * 4) + 0.5, 0, 1)


def paper(rng, shape, colour, grain):
    h, w = shape
    n = blur(rng.standard_normal((h, w)).astype(np.float32), 1.0) * 0.6 + blur(rng.standard_normal((h, w)).astype(np.float32), 25) * 14
    return np.clip(np.array(colour, np.float32)[None, None] + n[..., None] * grain, 0, 1), n


def lines(gray, sigma, k=1.6, gain=18.0):
    """Edges as a pen would find them (a difference of two blurs), 0..1."""
    d = blur(gray, sigma) - blur(gray, sigma * k)
    return np.clip(-d * gain - 0.06, 0, 1)


def edge_mask(rng, shape):
    """The drawing thins out towards the sheet's edges, unevenly."""
    h, w = shape
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    d = np.minimum(np.minimum(x, w - x) / w, np.minimum(y, h - y) / h * 0.8)
    n = blur(rng.standard_normal((h, w)).astype(np.float32), 28)
    return smooth(d + n / n.std() * 0.014, 0.025, 0.12)


def draw(src, style, seed=7):
    rng = np.random.default_rng(seed)
    img = cv2.imread(src)
    h, w = img.shape[:2]
    want = SIZE[0] / SIZE[1]  # (cut to the sheet's shape, about the middle)
    cw = min(w, int(h * want))
    ch = min(h, int(cw / want))
    img = img[(h - ch) // 2:(h + ch) // 2, (w - cw) // 2:(w + cw) // 2]
    img = cv2.resize(img, SIZE, interpolation=cv2.INTER_AREA).astype(np.float32) / 255
    for _ in range(3):  # (fine texture goes, shapes stay: he drew walls, not stones)
        img = cv2.bilateralFilter(img, 9, 0.12, 7)
    gray = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY)
    lo, hi = np.percentile(gray, [2, 97])
    gray = np.clip((gray - lo) / (hi - lo), 0, 1)
    shape = gray.shape
    mask = edge_mask(rng, shape)
    dark = 1 - gray
    if style == "pencil":
        sheet, n = paper(rng, shape, (0.80, 0.90, 0.94), 0.10)
        tone = np.zeros(shape, np.float32)
        for angle, lo_, hi_, much in ((-0.9, 0.25, 0.75, 0.42), (-0.65, 0.5, 0.95, 0.38), (0.75, 0.72, 1.0, 0.34)):
            s = streaks(rng, shape, angle, 31, 0.9)
            tone += smooth(blur(dark, 1.5), lo_, hi_) * smooth(s, 0.30, 0.72) * much
        line = np.maximum(lines(gray, 1.1), lines(gray, 2.2) * 0.7) * (0.75 + 0.25 * streaks(rng, shape, 0.4, 15, 1.0))
        ink = np.clip(tone * 0.9 + line * 0.85, 0, 0.92) * mask * np.clip(1 - n * 0.25, 0.75, 1.15)
        out = sheet * (1 - ink[..., None]) + np.array((0.20, 0.19, 0.19), np.float32) * ink[..., None]
    elif style == "wash":
        sheet, n = paper(rng, shape, (0.78, 0.89, 0.94), 0.09)
        flow = blur(rng.standard_normal(shape).astype(np.float32), 9)
        flow /= flow.std()
        soft = cv2.bilateralFilter(img, 15, 0.2, 12)
        grey = cv2.cvtColor(soft, cv2.COLOR_BGR2GRAY)[..., None]
        colour = np.clip(grey + (soft - grey) * 0.75, 0.02, 1)
        steps = np.round(np.clip(blur(dark, 2.0) + flow * 0.02, 0, 1) * 5) / 5  # (laid on in a few layers)
        layer = 0.35 * steps + 0.65 * blur(steps.astype(np.float32), 2.5)
        thick = np.clip(layer * 0.85 + flow * 0.03, 0, 0.85) * mask
        tint = colour / np.maximum(colour.max(axis=2, keepdims=True), 1e-3)
        out = sheet * (1 - thick[..., None] * (1 - tint * np.array((0.42, 0.52, 0.62), np.float32)))
        line = np.maximum(lines(gray, 1.2, gain=24), lines(gray, 2.6, gain=16) * 0.6)
        line = np.clip(line * (0.7 + 0.4 * flow * 0.3 + 0.2), 0, 0.92) * smooth(mask, 0.1, 0.6)
        out = out * (1 - line[..., None]) + np.array((0.09, 0.15, 0.24), np.float32) * line[..., None]
    else:
        sheet, n = paper(rng, shape, (0.52, 0.66, 0.74), 0.13)
        grain = blur(rng.standard_normal(shape).astype(np.float32), 1.5) + blur(rng.standard_normal(shape).astype(np.float32), 5) * 2.0
        grain /= grain.std()
        tone = smooth(blur(dark, 3.0), 0.35, 1.0) * 0.85 + smooth(blur(dark, 9.0), 0.4, 1.0) * 0.15
        line = np.maximum(lines(gray, 2.0, gain=20), lines(gray, 4.0, gain=14))
        coal = np.clip(tone * (0.82 + 0.13 * grain) + line * (0.85 + 0.15 * grain), 0, 0.95) * mask
        chalk = smooth(blur(gray, 2.5), 0.78, 1.0) * smooth(grain, -0.8, 0.9) * 0.6 * mask
        out = sheet * (1 - coal[..., None]) + np.array((0.11, 0.12, 0.13), np.float32) * coal[..., None]
        out = out * (1 - chalk[..., None]) + np.array((0.93, 0.97, 0.98), np.float32) * chalk[..., None]
    return np.clip(out * 255, 0, 255).astype(np.uint8)


if __name__ == "__main__":
    picture, out_file, look = sys.argv[1:4]
    cv2.imwrite(out_file, draw(picture, look, int(sys.argv[4]) if len(sys.argv) > 4 else 7), [cv2.IMWRITE_JPEG_QUALITY, 90])
