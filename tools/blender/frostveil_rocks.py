"""Frostveil's rock kit (plans/frostveil.md): Poly Haven's Namaqualand granite (CC0), cut down and
greyed for Frostpeak, exported to models/frostveil/.

  blender -b -P tools/blender/frostveil_rocks.py -- <downloads>/frostveil-pick/rocks <project>/models/frostveil

Each piece: its meshes joined, decimated to a triangle budget, its origin at the middle of its
base, and its colour texture greyed (the scans are warm desert stone): blended toward its own
brightness and cooled a little, so it sits with Frostpeak's rock. Normal and ORM maps as scanned.
Prints each piece's size (m) so the bake knows how big they are.
"""
import os
import sys

import bpy
from mathutils import Vector

PIECES = {  # asset id: (exported as, triangle budget)
    "namaqualand_cliff_01": ("cliff_a", 12000),
    "namaqualand_cliff_02": ("cliff_b", 18000),
    "namaqualand_boulders_01": ("boulders", 4000),
    "namaqualand_boulder_02": ("boulder_a", 3000),
    "namaqualand_boulder_04": ("boulder_b", 3000),
}
GREY = 0.62  # how far toward its own brightness the colour goes
COOL = (0.93, 0.98, 1.06)  # then multiplied by this


def grey_image(img):
    px = list(img.pixels)
    for i in range(0, len(px), 4):
        r, g, b = px[i], px[i + 1], px[i + 2]
        lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
        px[i] = min((r + (lum - r) * GREY) * COOL[0], 1.0)
        px[i + 1] = min((g + (lum - g) * GREY) * COOL[1], 1.0)
        px[i + 2] = min((b + (lum - b) * GREY) * COOL[2], 1.0)
    img.pixels[:] = px
    img.pack()


def build(src_dir, asset, name, budget, out_dir):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    gltf = [f for f in os.listdir(os.path.join(src_dir, asset)) if f.endswith(".gltf")][0]
    bpy.ops.import_scene.gltf(filepath=os.path.join(src_dir, asset, gltf))
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.parent = None
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    if tris > budget:
        mod = obj.modifiers.new("cut", "DECIMATE")
        mod.ratio = budget / tris
        bpy.ops.object.modifier_apply(modifier=mod.name)
    # origin at the middle of its base
    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    base = Vector(((min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2, min(zs)))
    for v in obj.data.vertices:
        v.co -= base
    obj.name = name
    obj.data.name = name
    for mat in obj.data.materials:
        if mat and mat.use_nodes:
            for node in mat.node_tree.nodes:
                if node.type == "TEX_IMAGE" and node.image and "diff" in node.image.name:
                    grey_image(node.image)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    out = os.path.join(out_dir, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=out, use_selection=True, export_format="GLB", export_image_format="JPEG")
    after = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    print("ROCK %s: %d -> %d tris, size x %.2f y %.2f z %.2f m (Blender axes; z up)" % (
        name, tris, after, max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs)))


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    src_dir, out_dir = args[0], args[1]
    os.makedirs(out_dir, exist_ok=True)
    for asset, (name, budget) in PIECES.items():
        build(src_dir, asset, name, budget, out_dir)


main()
