"""Draws art/textures/waterweed.png: the lake bed's plants (plans/world-flow.md phase 6), four columns:
an eelgrass blade, a pondweed leaf, a milfoil spray, a tuft of short turf. Tips at the top.

    python tools/waterweed_textures.py [out.png]
"""
import math
import random
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

W, H, SS = 256, 1024, 2  # one column, and how much bigger it's drawn
w, h = W * SS, H * SS


def noise(size, cell, seed, lo, hi):
    """Soft blotches lo..hi, as an L image."""
    rng = random.Random(seed)
    n = Image.new("L", (max(2, size[0] // cell[0]), max(2, size[1] // cell[1])))
    n.putdata([rng.randint(lo, hi) for _ in range(n.width * n.height)])
    return n.resize(size, Image.BICUBIC)


def finish(colour, mask, seed):
    """Blotched, its colour bled past its edge (mipmaps would pull in black), cut by mask."""
    blot = noise(colour.size, (60, 90), seed, 185, 255)
    fine = noise(colour.size, (8, 30), seed + 1, 215, 255)
    colour = ImageChops.multiply(ImageChops.multiply(colour, Image.merge("RGB", [blot] * 3)), Image.merge("RGB", [fine] * 3))
    colour, mask = colour.resize((W, H), Image.LANCZOS), mask.resize((W, H), Image.LANCZOS)
    out = colour.copy()
    for r in (24, 12, 6, 3):
        near = mask.filter(ImageFilter.GaussianBlur(r))
        wide = Image.composite(colour, Image.new("RGB", colour.size), mask).filter(ImageFilter.GaussianBlur(r))
        px, a, o = wide.load(), near.load(), out.load()
        for y in range(H):
            for x in range(W):
                if a[x, y] > 2:
                    k = 255 / a[x, y]
                    o[x, y] = tuple(min(255, int(c * k)) for c in px[x, y])
    out.paste(colour, (0, 0), mask)
    out.putalpha(mask)
    return out


def leaf_shape(half, steps=160):
    """Outline from half(t) -> half width, t 0 at the foot."""
    left, right = [], []
    for i in range(steps + 1):
        t = i / steps
        y = h * (0.995 - 0.985 * t)
        left.append((w / 2 - half(t, -1), y))
        right.append((w / 2 + half(t, 1), y))
    return left + right[::-1]


def eelgrass():
    c, m = Image.new("RGB", (w, h), (86, 122, 44)), Image.new("L", (w, h), 0)
    def half(t, side):
        end = min(1.0, (1.0 - t) / 0.12) ** 0.6
        return w * 0.4 * end * (0.8 + 0.2 * min(1, t * 5)) + 1
    ImageDraw.Draw(m).polygon(leaf_shape(half), fill=255)
    d = ImageDraw.Draw(c)
    for y in range(h):  # yellowed foot, browned tip
        t = 1 - y / h
        a = (118, 132, 62) if t < 0.25 else (88, 126, 46)
        b = (88, 126, 46) if t < 0.75 else (124, 104, 50)
        k = t / 0.25 if t < 0.25 else 0 if t < 0.75 else (t - 0.75) / 0.25
        d.line([(0, y), (w, y)], fill=tuple(int(p + (q - p) * k) for p, q in zip(a, b)))
    for i in range(-6, 7):
        x = w / 2 + i * w * 0.062
        d.line([(x, 0), (x, h)], fill=(112, 150, 64) if i else (140, 172, 84), width=3 if i else 9)
    return finish(c, m, 1)


def pondweed():
    c, m = Image.new("RGB", (w, h), (92, 118, 40)), Image.new("L", (w, h), 0)
    def half(t, side):
        body = math.sin(math.pi * min(1, t * 0.96 + 0.03) ** 0.8) ** 0.75
        return max(3, w * 0.42 * body * (1 + 0.07 * math.sin(t * 44 + side)))
    ImageDraw.Draw(m).polygon(leaf_shape(half), fill=255)
    d = ImageDraw.Draw(c)
    for k in (-0.7, -0.42, -0.2, 0.2, 0.42, 0.7):  # veins running foot to tip
        d.line([(w / 2 + k * half(i / 60, 1), h * (0.995 - 0.985 * i / 60)) for i in range(61)], fill=(126, 148, 66), width=4)
    for i in range(26):  # and across
        y = h * (0.95 - i * 0.035)
        d.line([(w * 0.08, y - 26), (w / 2, y), (w * 0.92, y - 26)], fill=(110, 134, 54), width=2)
    d.line([(w / 2, 0), (w / 2, h)], fill=(158, 158, 88), width=12)
    return finish(c, m, 11)


def milfoil():
    rng = random.Random(5)
    c, m = Image.new("RGB", (w, h), (70, 104, 44)), Image.new("L", (w, h), 0)
    dc, dm = ImageDraw.Draw(c), ImageDraw.Draw(m)
    def stroke(pts, colour, width):
        dc.line(pts, fill=colour, width=width + 4, joint="curve")
        dm.line(pts, fill=255, width=width, joint="curve")
    stroke([(w / 2, h), (w / 2, h * 0.03)], (128, 92, 56), 12)
    y, i = h * 0.985, 0
    while y > h * 0.03:
        t = 1 - y / h
        reach = w * 0.47 * min(1, 0.55 + t * 2) * min(1, (1 - t) / 0.22 + 0.12)
        for side in (-1, 1):
            for lift in (0.3, 1.0):  # (a whorl: two feathers a side)
                k = rng.uniform(0.85, 1.08)
                spine = []
                for s in range(13):
                    u = s / 12
                    spine.append((w / 2 + side * reach * k * u * (1 - 0.12 * lift), y - reach * k * lift * (u ** 1.5) - 6 * u))
                green = (74 + rng.randint(-8, 14), 112 + rng.randint(-10, 16), 46)
                stroke(spine, green, 4)
                for s in range(2, 13, 2):  # its threads
                    u = s / 12
                    n = reach * 0.24 * math.sin(math.pi * min(1, u * 0.85 + 0.12))
                    x0, y0 = spine[s]
                    for v in (-1, 1):
                        stroke([(x0, y0), (x0 + side * n * 0.65, y0 + v * n * 0.75)], green, 3)
        y -= h * (0.052 - 0.026 * t)
        i += 1
    return finish(c, m, 21)


def turf():
    rng = random.Random(9)
    c, m = Image.new("RGB", (w, h), (84, 122, 48)), Image.new("L", (w, h), 0)
    dc, dm = ImageDraw.Draw(c), ImageDraw.Draw(m)
    for _ in range(46):
        x, lean, tall = w * rng.uniform(0.3, 0.7), rng.uniform(-1, 1), rng.uniform(0.35, 0.97)
        g = rng.randint(-14, 20)
        for wide, dr, fill in ((26, dc, (84 + g, 124 + g, 48 + g // 2)), (18, dm, 255)):
            pts = [(x + lean * w * 0.42 * (s / 14) ** 1.7 * tall, h - h * tall * s / 14) for s in range(15)]
            pts = [(min(w - 14, max(14, px)), py) for px, py in pts]
            for s in range(14):
                dr.line([pts[s], pts[s + 1]], fill=fill, width=max(4, int(wide * (1 - s / 14) ** 0.6)))
    return finish(c, m, 31)


if __name__ == "__main__":
    sheet = Image.new("RGBA", (W * 4, H))
    for i, draw in enumerate((eelgrass, pondweed, milfoil, turf)):
        sheet.paste(draw(), (i * W, 0))
    out = sys.argv[1] if len(sys.argv) > 1 else "art/textures/waterweed.png"
    sheet.save(out)
    print("wrote", out)
