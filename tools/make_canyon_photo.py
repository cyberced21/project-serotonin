"""Builds the canyon's photo textures (plans/canyon-look.md) from Poly Haven CC0 maps.

  python tools/make_canyon_photo.py <source dir>

<source dir> holds one folder per texture (named as in SLICES) with diff.jpg, nor_gl.jpg and
disp.jpg at 1k: E:/Godot/downloads/canyon-pick on the dev box. Get them from
https://polyhaven.com/a/<name> (1K, JPG): all CC0.

Writes, one 1024 px slice per rock, stacked top to bottom (imported as Texture2DArrays, the globals
canyon_albedo and canyon_normal that shaders/voxel_hill.gdshader reads):
  art/textures/canyon_albedo.png  RGB = colour, A = height (the displacement map)
  art/textures/canyon_normal.png  RG = the OpenGL normal's right and up, B = 0.5
and prints each slice's mean colour (linear), for the shader's ROCK_MEAN.
"""
import os
import sys

from PIL import Image, ImageOps

SLICES = [
    "cliff_side",            # 0 sandstone A: red layered cliff
    "marble_cliff_03",       # 1 sandstone B: golden slabs
    "worn_rock_natural_01",  # 2 sandstone C: buff rock, under painted bands
    "rock_boulder_dry",      # 3 limestone
    "marble_cliff_05",       # 4 granite
    "dark_rock",             # 5 the veins' host rock
    "rocky_trail",           # 6 the floor and ledges: sand and stones
]
SIZE = 1024
OUT = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", "art", "textures"))


def main():
    if len(sys.argv) < 2:
        raise SystemExit(__doc__)
    albedo = Image.new("RGBA", (SIZE, SIZE * len(SLICES)))
    normal = Image.new("RGB", (SIZE, SIZE * len(SLICES)))
    for i, name in enumerate(SLICES):
        def load(kind, mode):
            f = os.path.join(sys.argv[1], name, kind + ".jpg")
            return Image.open(f).convert(mode).resize((SIZE, SIZE), Image.LANCZOS)
        col = load("diff", "RGB")
        mean = col.resize((1, 1), Image.BOX).getpixel((0, 0))
        col.putalpha(ImageOps.autocontrast(load("disp", "L"), cutoff=0.5))
        albedo.paste(col, (0, i * SIZE))
        r, g, _ = load("nor_gl", "RGB").split()
        normal.paste(Image.merge("RGB", (r, g, Image.new("L", (SIZE, SIZE), 128))), (0, i * SIZE))
        print(f"{i} {name:22s} linear mean {tuple(round((c / 255) ** 2.2, 3) for c in mean)}")
    albedo.save(os.path.join(OUT, "canyon_albedo.png"), optimize=True)
    normal.save(os.path.join(OUT, "canyon_normal.png"), optimize=True)


if __name__ == "__main__":
    main()
