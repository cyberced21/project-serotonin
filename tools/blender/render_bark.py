"""Close renders of the trees' trunks, to compare barks without the game (plans/bark.md).

    blender -b -P tools/blender/render_bark.py -- MODELS_DIR BARK_DIR OUT_DIR LOOK [species ...]

LOOK "now" draws the palette (for models from before the bark); any other name draws BARK_DIR's
textures (tools/bark_real.py) at the models' own bark UVs, with the birch's dark foot. Writes OUT_DIR/<species>_<LOOK>.jpg.
"""
import math
import os
import sys

import bpy
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
MODELS, BARK, OUT, LOOK = argv[:4]
argv_out = OUT
SPECIES = argv[4:] or ["tree", "oak", "pine", "birch"]
ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.argv = ["x", "--", MODELS, os.path.join(ROOT, "art", "palette.png"),
            os.path.join(ROOT, "art", "textures", "leaves.png"), os.path.join(OUT, "_"), "4"]
src = open(os.path.join(ROOT, "tools", "blender", "render_trees.py"), encoding="utf-8").read()
exec(src[:src.index("\nscene = scene_setup()")])  # its scene, foliage material and camera
OUT = argv_out  # (that set its own)

RELIEF = {"tree": 0.014, "oak": 0.034, "pine": 0.026, "birch": 0.006}
GIRTH = {"tree": 0.24 * 1.25, "oak": 0.36 * 1.5, "pine": 0.3 * 1.35, "birch": 0.17 * 1.15}


BARK_OF = [None]


def bark_material(species):
    mat = bpy.data.materials.new("Bark_" + species)
    mat.use_nodes = True
    N, L = mat.node_tree.nodes, mat.node_tree.links
    bsdf = N["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.75 if species == "birch" else 0.95
    bsdf.inputs["Specular IOR Level"].default_value = 0.2
    raw = N.new("ShaderNodeUVMap")  # (make_models.py bark_uv: u = 2.5 + 8 * slice + tiles)
    raw.uv_map = "UVMap"
    uv = N.new("ShaderNodeVectorMath")
    uv.operation = "SUBTRACT"
    L.new(raw.outputs[0], uv.inputs[0])
    uv.inputs[1].default_value = (2.5 + 8 * ("tree", "oak", "pine", "birch").index(species), 0, 0)

    def tex(kind, data):
        t = N.new("ShaderNodeTexImage")
        t.image = bpy.data.images.load(os.path.abspath(os.path.join(BARK, f"{BARK_OF[0] or species}_{kind}.png")))
        if data:
            t.image.colorspace_settings.name = "Non-Color"
        L.new(uv.outputs[0], t.inputs[0])
        return t.outputs["Color"]

    color = tex("albedo", False)
    height = tex("height", True)
    if species == "birch":
        # an old birch's foot: the paper split by dark cracked bark (the oak's), thinning out by 1 m
        BARK_OF[0] = "oak"
        dark, rough = tex("albedo", False), tex("height", True)
        BARK_OF[0] = None
        geo = N.new("ShaderNodeNewGeometry")
        sep = N.new("ShaderNodeSeparateXYZ")
        L.new(geo.outputs["Position"], sep.inputs[0])
        nz = N.new("ShaderNodeTexNoise")
        nz.inputs["Scale"].default_value = 4.0
        nz.inputs["Detail"].default_value = 4.0
        L.new(geo.outputs["Position"], nz.inputs["Vector"])
        m = N.new("ShaderNodeMath")  # height + ragged noise
        m.operation = "MULTIPLY_ADD"
        L.new(nz.outputs[0], m.inputs[0])
        m.inputs[1].default_value = 1.7
        L.new(sep.outputs[2], m.inputs[2])
        mr = N.new("ShaderNodeMapRange")
        L.new(m.outputs[0], mr.inputs[0])
        mr.inputs[1].default_value, mr.inputs[2].default_value = 1.0, 1.22
        mr.inputs[3].default_value, mr.inputs[4].default_value = 1.0, 0.0
        shade = N.new("ShaderNodeMix")
        shade.data_type, shade.blend_type = "RGBA", "MULTIPLY"
        shade.inputs[0].default_value = 1.0
        L.new(dark, shade.inputs[6])
        shade.inputs[7].default_value = (0.4, 0.38, 0.37, 1)
        for a, b, set_ in ((color, shade.outputs[2], "c"), (height, rough, "h")):
            mix = N.new("ShaderNodeMix")
            mix.data_type = "RGBA"
            L.new(mr.outputs[0], mix.inputs[0])
            L.new(a, mix.inputs[6])
            L.new(b, mix.inputs[7])
            if set_ == "c":
                color = mix.outputs[2]
            else:
                height = mix.outputs[2]
    L.new(color, bsdf.inputs["Base Color"])
    bump = N.new("ShaderNodeBump")
    bump.inputs["Distance"].default_value = RELIEF[species]
    L.new(height, bump.inputs["Height"])
    L.new(bump.outputs[0], bsdf.inputs["Normal"])
    return mat


scene = scene_setup()
for o in bpy.data.objects:
    if o.type == "MESH":
        o.scale = (20, 20, 1)  # the ground, under every tree
scene.render.resolution_x, scene.render.resolution_y = 720, 1080
scene.render.image_settings.file_format = "JPEG"
scene.render.image_settings.quality = 90
scene.eevee.use_shadows = True
foliage = foliage_material()
os.makedirs(OUT, exist_ok=True)
for k, name in enumerate(SPECIES):
    x = k * 60.0
    load_tree(name, x, foliage)
    bpy.context.view_layer.update()
    for o in [o for o in bpy.data.objects if o.type == "MESH" and "species" not in o]:
        base = o.name.split(".")[0]
        if LOOK == "now" or not (base.startswith("Body_Trunk") or (base.startswith("Body_Limb") and name != "birch")):
            o["species"] = ""
            continue
        o["species"], o["x"] = name, x
        o.data.materials.clear()
        o.data.materials.append(bark_material(name))
    r = GIRTH[name]
    if name == "pine":  # its lowest boughs hang in front of the trunk from here: look past them
        for o in bpy.data.objects:
            if o.name.startswith("Body_Canopy") and abs(o.matrix_world.translation.x - x) < 10:
                o.location.z += 1.3
    # stood where you'd stand to chop it, the crown overhead
    camera(scene, (x + 0.9, -(1.9 + 3.4 * r), 1.65), (x, 0.0, 1.45), lens=28)
    scene.render.filepath = os.path.abspath(os.path.join(OUT, f"{name}_{LOOK}.jpg"))
    bpy.ops.render.render(write_still=True)
