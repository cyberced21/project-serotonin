"""Builds the terrain's photo textures (plans/world-refine.md) from Poly Haven CC0 maps.

  python tools/make_ground_photo.py <source dir>

<source dir> holds one folder per Poly Haven texture (named as in SLICES), each with diff.jpg,
nor.jpg (OpenGL normal) and disp.jpg at 1k: E:/Godot/downloads/refine-pick/tex on the dev box.
Get them from https://polyhaven.com/a/<name> (1K, JPG): all CC0.

Writes, one 1024 px slice per surface, stacked top to bottom (imported as Texture2DArrays):
  art/textures/ground_albedo.png  RGB = colour, A = height (the displacement map)
  art/textures/ground_normal.png  RG = the normal's tilt along the slice's columns and rows
                                  (0.5 = flat, G already flipped to point down the image), B = 0.5
and prints each slice's mean colour, for terrain.gdshader's LAYER_REF (the palette tints the
growing surfaces relative to it).
"""
import os
import sys

from PIL import Image, ImageOps

# Slice order = the LAYER_* constants in shaders/terrain.gdshader.
SLICES = [
    "leafy_grass",       # 0 grass
    "brown_mud_dry",     # 1 dirt
    "rock_face",         # 2 rock
    "coast_sand_01",     # 3 sand
    "snow_02",           # 4 snow
    "forest_leaves_02",  # 5 forest floor
    "grass_path_3",      # 6 dirt path / field track
    "farm_soil",         # 7 field (crops)
    "park_dirt",         # 8 packed earth road (level 1)
    "cobblestone_floor_01",  # 9 cobbled road (level 2)
    "gravel_floor_02",   # 10 gravel road (as laid)
]
SIZE = 1024
ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), ".."))
OUT = os.path.join(ROOT, "art", "textures")


def load(src, name, kind, mode):
    d = os.path.join(src, name)
    for f in os.listdir(d):
        if f.startswith(kind + "."):
            return Image.open(os.path.join(d, f)).convert(mode).resize((SIZE, SIZE), Image.LANCZOS)
    raise SystemExit(f"missing {kind} for {name} in {d}")


def main():
    if len(sys.argv) < 2:
        raise SystemExit(__doc__)
    src = sys.argv[1]
    albedo = Image.new("RGBA", (SIZE, SIZE * len(SLICES)))
    normal = Image.new("RGB", (SIZE, SIZE * len(SLICES)))
    for i, name in enumerate(SLICES):
        col = load(src, name, "diff", "RGB")
        h = ImageOps.autocontrast(load(src, name, "disp", "L"), cutoff=0.5)
        a = col.copy()
        a.putalpha(h)
        albedo.paste(a, (0, i * SIZE))
        r, g, _ = load(src, name, "nor", "RGB").split()
        g = ImageOps.invert(g)  # OpenGL green points up the image; the shader wants down (+Z)
        normal.paste(Image.merge("RGB", (r, g, Image.new("L", (SIZE, SIZE), 128))), (0, i * SIZE))
        m = col.resize((1, 1), Image.BOX).getpixel((0, 0))
        lin = tuple(round(((c / 255) ** 2.2), 3) for c in m)
        print(f"{i:2d} {name:22s} mean sRGB {m} linear {lin}")
    albedo.save(os.path.join(OUT, "ground_albedo.png"), optimize=True)
    normal.save(os.path.join(OUT, "ground_normal.png"), optimize=True)
    print("wrote ground_albedo.png, ground_normal.png", albedo.size)


if __name__ == "__main__":
    main()
