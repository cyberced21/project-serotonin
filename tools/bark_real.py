"""Realistic bark for the trees: one tileable tile a species, grown from noise (no photos).

    python tools/bark_real.py OUT_DIR [species ...]
    python tools/bark_real.py --pack OUT_DIR   (then: stacks them into art/textures/bark_*.jpg)

Species: tree (the starter: fine, shallow, criss-cross furrows), oak (deep furrows between long
flat-topped ridges), pine (thick flaking plates, red-brown under grey), birch (white paper bark:
thin lenticels, peeling edges, black diamond scars). Writes <species>_albedo.png, _height.png
(16 bit) and _normal.png (OpenGL) each. A tile is TILE metres (across the trunk, up it).
"""
import os
import sys

import numpy as np
from PIL import Image

W, H = 1024, 2048
TILE = (1.0, 2.0)  # metres: about 1 mm a pixel
# how far the bark stands out between its deepest furrow and its highest ridge (m)
RELIEF = {"tree": 0.014, "oak": 0.034, "pine": 0.026, "birch": 0.006}


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def field(rng, across, up, rough=0.0):
    """Smooth periodic noise, about 0 mean and 1 spread; its blobs `across` by `up` metres.
    rough: how much finer detail rides on it (0: none; 1: a lot)."""
    spec = np.fft.rfft2(rng.standard_normal((H, W)))
    fy = np.fft.fftfreq(H, TILE[1] / H)[:, None] * up
    fx = np.fft.rfftfreq(W, TILE[0] / W)[None, :] * across
    k2 = fx * fx + fy * fy
    gain = np.exp(-k2 * 2.0)
    if rough:
        gain = gain + rough * 0.25 / (1.0 + k2) ** 1.1
    gain[0, 0] = 0.0
    out = np.fft.irfft2(spec * gain, s=(H, W))
    return out / out.std()


def cells(rng, nx, ny, wx, wy, jitter=0.85):
    """Periodic Voronoi cells, nx across and ny up the tile, the lookup shifted by wx, wy (in
    cells). Returns (distance to the nearest edge, in metres; the cell's own random 0..1; how upright that edge
    runs, 0 level .. 1 plumb)."""
    px = rng.uniform(0.5 - jitter / 2, 0.5 + jitter / 2, (ny, nx))
    py = rng.uniform(0.5 - jitter / 2, 0.5 + jitter / 2, (ny, nx))
    tone = rng.uniform(0, 1, (ny, nx))
    stagger = 0.5  # (every other row shifted half a cell, as bricks: long furrows weave, not run)
    y, x = np.mgrid[0:H, 0:W]
    gx = x / W * nx + wx
    gy = y / H * ny + wy
    d1 = np.full((H, W), 9.0)
    d2 = np.full((H, W), 9.0)
    ax, ay, bx, by = (np.zeros((H, W)) for _ in range(4))
    own = np.zeros((H, W))
    row = np.floor(gy).astype(int)
    for dy in (-1, 0, 1):
        r = row + dy
        off = stagger * (r % 2)
        col = np.floor(gx - off).astype(int)
        for dx in (-1, 0, 1):
            c = col + dx
            cx = px[r % ny, c % nx] + c + off - gx
            cy = py[r % ny, c % nx] + r - gy
            d = cx * cx + cy * cy
            near = d < d1
            second = ~near & (d < d2)
            d2 = np.where(near, d1, np.where(second, d, d2))
            bx, by = np.where(near, ax, np.where(second, cx, bx)), np.where(near, ay, np.where(second, cy, by))
            ax, ay = np.where(near, cx, ax), np.where(near, cy, ay)
            own = np.where(near, tone[r % ny, c % nx], own)
            d1 = np.where(near, d, d1)
    # (distance to the line halfway between the two nearest points, in metres: cells are stretched)
    span = np.sqrt(((bx - ax) * nx / TILE[0]) ** 2 + ((by - ay) * ny / TILE[1]) ** 2) + 1e-6
    return (d2 - d1) / (2.0 * span), own, np.abs(bx - ax) * nx / TILE[0] / span


def blur(a, px):
    fy = np.fft.fftfreq(H)[:, None]
    fx = np.fft.rfftfreq(W)[None, :]
    return np.fft.irfft2(np.fft.rfft2(a) * np.exp(-2.0 * (np.pi * px) ** 2 * (fx * fx + fy * fy)), s=(H, W))


def norm(a):
    lo, hi = np.percentile(a, (0.3, 99.7))
    return np.clip((a - lo) / (hi - lo), 0.0, 1.0)


def ramp(t, stops):
    """Colour along `stops`: (at, "rrggbb") each, sRGB 0..1."""
    at = [s[0] for s in stops]
    rgb = np.array([[int(s[1][i:i + 2], 16) / 255.0 for i in (0, 2, 4)] for s in stops])
    return np.stack([np.interp(t, at, rgb[:, k]) for k in range(3)], axis=-1)


def tint(col, amount, hexed):
    c = np.array([int(hexed[i:i + 2], 16) / 255.0 for i in (0, 2, 4)])
    return col * (1.0 - amount[..., None]) + c * amount[..., None]


def finish(h, col, shade=0.38, px=14):
    """The furrows' own shade baked in a little (they're finer than the game's shadows reach)."""
    hollow = np.clip((blur(h, px) - h) * 2.2, 0.0, 1.0)
    return np.clip(col * (1.0 - shade * hollow)[..., None], 0.0, 1.0)


def lichen(rng, col, h, amount, colour="8f9a80"):
    """Grey-green crusts in patches, on the ridges."""
    patch = smooth(1.25 - amount, 2.1 - amount, field(rng, 0.13, 0.2, 0.9))
    speck = smooth(-0.3, 0.9, field(rng, 0.008, 0.008, 0.4))
    return tint(col, patch * speck * smooth(0.35, 0.7, h) * 0.6, colour)


def furrowed(rng, nx, ny, width, sway, split):
    """Long ridges between weaving furrows: (height 0..1, each ridge's own random)."""
    cell = nx / TILE[0]  # (metres to cells)
    wx = (field(rng, 0.3, 0.45) * sway + field(rng, 0.05, 0.09) * 0.0045 + field(rng, 0.012, 0.022) * 0.0016) * cell
    wy = field(rng, 0.1, 0.4) * 0.12
    edge, own, plumb = cells(rng, nx, ny, wx, wy)
    w = width * np.clip(1.0 + 0.4 * field(rng, 0.12, 0.3), 0.45, 1.9)
    # sloped sides, not a cut line; furrows deep in places and nearly closed in others, and the ones
    # running across the trunk hardly there
    deep = np.clip(0.72 + 0.3 * field(rng, 0.05, 0.16), 0.2, 1.0) * (0.25 + 0.75 * smooth(0.35, 0.95, plumb))
    ragged = edge * (1.0 + 0.22 * field(rng, 0.006, 0.014, 0.5))
    ridge = 1.0 - deep * (1.0 - 0.55 * smooth(0.0, 1.0, ragged / w) - 0.45 * smooth(0.0, 1.0, ragged / (w * 2.2)))
    # the ridges' tops: fibres running up them, and cracks across that break them into blocks
    grain = field(rng, 0.005, 0.09, 0.3)
    cedge, _, _ = cells(rng, nx, int(ny * split), wx + 0.31, wy * split + field(rng, 0.03, 0.02) * 0.12)
    crack = (1.0 - smooth(0.0, 0.004, cedge)) * smooth(-0.2, 0.9, field(rng, 0.08, 0.1))
    h = ridge * (0.72 + 0.16 * own + 0.07 * field(rng, 0.05, 0.12)) + 0.045 * grain * (0.35 + 0.65 * ridge)
    h += 0.035 * field(rng, 0.006, 0.009, 0.8) - 0.16 * crack * ridge
    return norm(h), own, grain


def oak(rng):
    h, own, grain = furrowed(rng, 14, 6, 0.021, 0.016, 3.5)
    col = ramp(h, [(0.0, "2a2119"), (0.25, "43362b"), (0.5, "5f5144"), (0.75, "7d7063"), (1.0, "9a9083")])
    col *= (0.88 + 0.2 * own + 0.045 * grain)[..., None]
    col = tint(col, 0.22 * smooth(0.2, 1.6, field(rng, 0.2, 0.4, 0.4)), "6e5138")
    return h, finish(h, lichen(rng, col, h, 0.35))


def tree(rng):
    h, own, grain = furrowed(rng, 26, 10, 0.012, 0.014, 2.0)
    col = ramp(h, [(0.0, "33281e"), (0.3, "4e3e30"), (0.6, "6b5744"), (1.0, "907c66")])
    col *= (0.9 + 0.16 * own + 0.045 * grain)[..., None]
    col = tint(col, 0.25 * smooth(0.0, 1.6, field(rng, 0.2, 0.3, 0.4)), "7a6f62")
    return h, finish(h, lichen(rng, col, h, 0.15), px=9)


def pine(rng):
    wx = field(rng, 0.2, 0.3) * 0.14 + field(rng, 0.035, 0.05) * 0.055 + field(rng, 0.009, 0.012) * 0.016
    wy = field(rng, 0.2, 0.3) * 0.12 + field(rng, 0.035, 0.04) * 0.04 + field(rng, 0.009, 0.01) * 0.01
    edge, own, _ = cells(rng, 9, 9, wx, wy, jitter=0.95)
    w = 0.017 * np.clip(1.0 + 0.45 * field(rng, 0.1, 0.16), 0.45, 2.0)
    deep = np.clip(0.75 + 0.3 * field(rng, 0.06, 0.1), 0.25, 1.0)
    ragged = edge * (1.0 + 0.25 * field(rng, 0.007, 0.009, 0.5))
    plate = 1.0 - deep * (1.0 - 0.6 * smooth(0.0, 1.0, ragged / w) - 0.4 * smooth(0.0, 1.0, ragged / (w * 2.0)))
    # each plate is a stack of thin scales, worn through in steps like a contour map
    wear = 0.62 * np.clip(edge / 0.045, 0, 1) + 0.12 * field(rng, 0.05, 0.08, 0.9) + 0.3 * own
    steps = 4.0
    s = wear * steps
    scale = np.floor(s) + smooth(0.0, 0.16, s % 1.0)
    lip = 1.0 - smooth(0.0, 0.22, s % 1.0)  # (just under each scale's edge)
    h = norm(plate * (0.42 + 0.09 * scale) + 0.035 * field(rng, 0.007, 0.012, 0.8))
    col = ramp(h, [(0.0, "2a1c14"), (0.25, "4a3022"), (0.5, "6d4b38"), (0.75, "866653"), (1.0, "9b8575")])
    # old scales weather grey, fresh ones show orange
    which = np.sin(np.floor(s) * 12.9 + own * 40.0) * 0.5 + 0.5
    col = tint(col, 0.42 * plate * which, "85776c")
    col = tint(col, 0.4 * plate * smooth(0.55, 1.0, 1.0 - which) * smooth(0.0, 1.2, field(rng, 0.05, 0.07)), "94593a")
    col *= (1.0 - 0.13 * lip * plate + 0.03 * field(rng, 0.005, 0.02, 0.5))[..., None]
    return h, finish(h, lichen(rng, col, h, 0.1), px=12)


def dashes(rng, count, long, tall):
    """Lenticels: thin horizontal dashes with ragged, tapered ends (0..1 mask, tileable)."""
    out = np.zeros((H, W))
    rag = field(rng, 0.01, 0.003, 0.5) * 0.22
    for _ in range(count):
        cx, cy = rng.integers(0, W), rng.integers(0, H)
        a = rng.lognormal(np.log(long), 0.55) / TILE[0] * W / 2
        b = max(tall * rng.uniform(0.6, 1.5) / TILE[1] * H / 2, 1.0)
        a = min(a, W * 0.2)
        ys = np.arange(cy - int(b * 3) - 2, cy + int(b * 3) + 3)
        xs = np.arange(cx - int(a) - 3, cx + int(a) + 4)
        gy, gx = np.meshgrid(ys, xs, indexing="ij")
        ix = np.ix_(ys % H, xs % W)
        bow = rng.uniform(-1.5, 1.5) * ((gx - cx) / a) ** 2
        d = ((gx - cx) / a) ** 2 + ((gy - cy - bow) / b) ** 2 + rag[ix]
        out[ix] = np.maximum(out[ix], (1.0 - smooth(0.55, 1.1, d)) * rng.uniform(0.55, 1.0))
    return out


def scars(rng, count):
    """The black, rough diamonds where a birch's branches were, wide and ragged."""
    out = np.zeros((H, W))
    rag = field(rng, 0.02, 0.02, 0.9) * 0.2
    for _ in range(count):
        cx, cy = rng.integers(0, W), rng.integers(0, H)
        a = rng.uniform(0.035, 0.085) * W / TILE[0]
        b = a * rng.uniform(0.28, 0.5)
        droop = rng.uniform(0.5, 1.0)
        ys = np.arange(cy - int(b * 2.2), cy + int(b * 2.2))
        xs = np.arange(cx - int(a * 1.8), cx + int(a * 1.8))
        gy, gx = np.meshgrid(ys, xs, indexing="ij")
        ix = np.ix_(ys % H, xs % W)
        u, v = np.abs(gx - cx) / a, (gy - cy) / b
        body = u ** 1.4 + np.abs(v) + rag[ix]
        out[ix] = np.maximum(out[ix], (1.0 - smooth(0.6, 1.05, body)) * droop)
    return out


def birch(rng):
    band = field(rng, 0.7, 0.012, 0.15)  # paper wound round the trunk: faint level bands
    soft = field(rng, 0.2, 0.16, 0.4)
    lent = np.maximum(dashes(rng, 260, 0.035, 0.0035), dashes(rng, 700, 0.012, 0.002) * 0.6)
    scar = scars(rng, 11)
    # sheets of paper torn along level lines, the tan under-bark showing below each lifted edge
    level = field(rng, 0.6, 0.07, 0.05) * 0.8
    sheet = level % 1.0
    torn = smooth(0.35, 1.3, field(rng, 0.16, 0.1))
    under = (1.0 - smooth(0.0, 0.15, sheet)) * torn
    curl = smooth(0.86, 1.0, sheet) * torn
    crust = field(rng, 0.012, 0.02, 0.8)
    h = 0.62 + 0.03 * band + 0.05 * soft - 0.1 * lent - 0.16 * under + 0.2 * curl
    h = h * (1.0 - scar) + scar * (0.55 + 0.16 * crust)
    h = np.clip(h, 0, 1)
    col = ramp(norm(soft + 0.12 * band), [(0.0, "b9b1a5"), (0.35, "d3cdc2"), (0.7, "e2ded5"), (1.0, "ebe8e1")])
    col = tint(col, 0.35 * smooth(0.2, 1.8, field(rng, 0.25, 0.3, 0.3)), "c9a993")
    col = tint(col, 0.75 * under, "b98d6c")
    col = tint(col, 0.5 * curl, "f3f0ea")
    col = tint(col, 0.88 * np.clip(lent, 0, 1), "3a302a")
    col = tint(col, 0.94 * np.clip(scar, 0, 1), "231d1a")
    col = tint(col, 0.3 * scar * smooth(0.3, 1.5, crust), "6d635b")
    col = tint(col, 0.25 * smooth(1.0, 2.2, field(rng, 0.1, 0.3, 0.8)), "7f8a72")
    return h, finish(h, col, shade=0.35, px=6)


def normal_map(h, relief):
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * relief / (2 * TILE[0] / W)
    gy = (np.roll(h, 1, 0) - np.roll(h, -1, 0)) * relief / (2 * TILE[1] / H)  # (up is +)
    n = np.stack([-gx, -gy, np.ones_like(h)], axis=-1)
    return n / np.linalg.norm(n, axis=-1, keepdims=True)


def pack(src):
    """The game's texture arrays: a slice a species, top to bottom (make_models.py *_BARK's fifth)."""
    tex = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "art", "textures")
    for kind in ("albedo", "normal"):
        sheet = Image.new("RGB", (W, H * 4))
        for i, name in enumerate(("tree", "oak", "pine", "birch")):
            sheet.paste(Image.open(os.path.join(src, f"{name}_{kind}.png")), (0, i * H))
        sheet.save(os.path.join(tex, f"bark_{kind}.jpg"), quality=90, subsampling=0)


def main():
    if len(sys.argv) < 2:
        raise SystemExit(__doc__)
    if sys.argv[1] == "--pack":
        return pack(sys.argv[2])
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for i, (name, make) in enumerate((("tree", tree), ("oak", oak), ("pine", pine), ("birch", birch))):
        if sys.argv[2:] and name not in sys.argv[2:]:
            continue
        h, col = make(np.random.default_rng(100 + i))
        Image.fromarray((col * 255 + 0.5).astype(np.uint8)).save(os.path.join(out, name + "_albedo.png"))
        Image.fromarray((h * 65535).astype(np.uint16)).save(os.path.join(out, name + "_height.png"))
        n = normal_map(h, RELIEF[name])
        Image.fromarray(((n * 0.5 + 0.5) * 255 + 0.5).astype(np.uint8)).save(os.path.join(out, name + "_normal.png"))
        print("wrote", name)


if __name__ == "__main__":
    main()
