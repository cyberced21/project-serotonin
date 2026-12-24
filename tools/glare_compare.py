"""Compares two runs of tools/glare_probe.gd (one effect on, then off), frame by frame.

  python tools/glare_compare.py <run with the effect> <run without it> [sheet.jpg]

For each leg: how much brighter the effect makes the picture (mean, and the brightest 1% of
pixels), and how much that changes from one frame to the next (flicker: the camera's own movement
cancels out, being the same in both runs). The sheet shows each leg's frame with the most added
light: with the effect, without it, and the difference.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw

W, H = 320, 180


def load(folder, leg):
    d = np.fromfile(os.path.join(folder, leg + ".rgb"), np.uint8)
    return d.reshape(-1, H, W, 3).astype(np.float32) / 255.0


def main():
    a_dir, b_dir = sys.argv[1:3]
    rows = []
    for f in sorted(os.listdir(a_dir)):
        leg, ext = os.path.splitext(f)
        if ext != ".rgb" or not os.path.exists(os.path.join(b_dir, f)):
            continue
        a, b = load(a_dir, leg), load(b_dir, leg)
        n = min(len(a), len(b))
        d = (a[:n] - b[:n]).mean(axis=3)
        flick = np.abs(np.diff(d, axis=0))
        added = np.percentile(d.reshape(n, -1), 99, axis=1)
        big = (d > 0.15).mean(axis=(1, 2))
        k = int(np.argmax(big))
        print(f"{leg:16s} mean {d.mean():+.3f}  top 1% {added.mean():+.3f} (worst {added.max():+.3f})  "
              f"area >0.15 brighter: mean {big.mean():.3f} worst {big.max():.3f} at frame {k * 2}  "
              f"flicker {flick.mean():.4f} worst {flick.mean(axis=(1, 2)).max():.4f}")
        diff = np.clip(0.5 + (a[k] - b[k]), 0, 1)
        rows.append((leg, k, np.concatenate([a[k], b[k], diff], axis=1)))
    if len(sys.argv) > 3 and rows:
        sheet = Image.fromarray((np.concatenate([r[2] for r in rows]) * 255).astype(np.uint8))
        draw = ImageDraw.Draw(sheet)
        for i, (leg, k, _) in enumerate(rows):
            draw.text((4, i * H + 4), f"{leg} frame {k * 2}: with | without | difference", fill="red")
        sheet.save(sys.argv[3], quality=90)


main()
