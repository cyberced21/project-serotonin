"""Copies the props' photo materials (plans/world-refine.md) into art/materials/ and writes their
Godot materials (materials/refine/<name>.tres).

  python tools/make_prop_materials.py <source dir>

<source dir> holds one folder per Poly Haven texture (diff.jpg, nor.jpg (OpenGL), rough.jpg at 1k):
E:/Godot/downloads/refine-pick/tex on the dev box; https://polyhaven.com/a/<name>, all CC0.
Meshes that use them are UV-mapped in metres (tools/blender/make_road_edging.py and the props),
so each material's uv1_scale is 1 / the texture's size on the object (TILE, m).
"""
import os
import sys

from PIL import Image

# material name: (Poly Haven id, size of one tile (m), size (px), albedo tint as a multiplier)
MATERIALS = {
    "stone": ("rock_surface", 1.2, 1024, (1.3, 1.3, 1.32)),
    "wood": ("rough_wood", 1.0, 1024, (1.0, 1.0, 1.0)),
    "planks": ("weathered_planks", 1.6, 1024, (1.0, 1.0, 1.0)),
    "barrel": ("wooden_barrel", 1.0, 1024, (1.0, 1.0, 1.0)),
    "grey_planks": ("wood_planks_grey", 1.6, 1024, (1.0, 1.0, 1.0)),
}
# The props' copies (tools/blender/make_village.py PHOTO_SWATCH): [material, its shade over the photo].
PROP_VARIANTS = {"wood": [("prop_wood", 1.0), ("prop_wood_dark", 0.75)], "stone": [("prop_stone", 0.95)]}
ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), ".."))
TEX = os.path.join(ROOT, "art", "materials")
MAT = os.path.join(ROOT, "materials", "refine")

TRES = """[gd_resource type="StandardMaterial3D" load_steps=4 format=3]

[ext_resource type="Texture2D" path="res://art/materials/{name}_albedo.jpg" id="1"]
[ext_resource type="Texture2D" path="res://art/materials/{name}_normal.jpg" id="2"]
[ext_resource type="Texture2D" path="res://art/materials/{name}_rough.jpg" id="3"]

[resource]
resource_name = "{name}"
albedo_color = Color({r}, {g}, {b}, 1)
albedo_texture = ExtResource("1")
roughness_texture = ExtResource("3")
roughness_texture_channel = 0
normal_enabled = true
normal_texture = ExtResource("2")
uv1_scale = Vector3({s}, {s}, {s})
texture_filter = 5
"""


def find(d, kind):
    for f in os.listdir(d):
        if f.startswith(kind + "."):
            return os.path.join(d, f)
    raise SystemExit(f"missing {kind} in {d}")


def main():
    if len(sys.argv) < 2:
        raise SystemExit(__doc__)
    os.makedirs(TEX, exist_ok=True)
    os.makedirs(MAT, exist_ok=True)
    for name, (src, tile, size, tint) in MATERIALS.items():
        d = os.path.join(sys.argv[1], src)
        for kind, out, mode in [("diff", "albedo", "RGB"), ("nor", "normal", "RGB"), ("rough", "rough", "L")]:
            im = Image.open(find(d, kind)).convert(mode).resize((size, size), Image.LANCZOS)
            im.save(os.path.join(TEX, f"{name}_{out}.jpg"), quality=88)
        with open(os.path.join(MAT, name + ".tres"), "w", encoding="utf-8", newline="\n") as f:
            f.write(TRES.format(name=name, r=tint[0], g=tint[1], b=tint[2], s=round(1.0 / tile, 4)))
        for prop_name, shade in PROP_VARIANTS.get(name, []):
            with open(os.path.join(MAT, prop_name + ".tres"), "w", encoding="utf-8", newline="\n") as f:
                f.write(TRES.format(name=name, r=tint[0] * shade, g=tint[1] * shade, b=tint[2] * shade, s=round(1.0 / tile, 4))
                        .replace('resource_name = "%s"' % name, 'resource_name = "%s"' % prop_name))
        print("wrote", name)


if __name__ == "__main__":
    main()
