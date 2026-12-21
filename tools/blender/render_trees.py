"""Renders the choppable trees side by side, to check the leaf look without the game (plans/trees.md): Eevee, a warm
sun, the palette on every face and leaf cards cut out of a leaf texture the way node_foliage does.

    blender -b -P tools/blender/render_trees.py -- MODELS_DIR art/palette.png LEAVES_PNG OUT_PREFIX [slices]

MODELS_DIR holds tree.glb, birch.glb, oak.glb, pine.glb (make_models.py output, e.g. models). LEAVES_PNG is
the leaf texture, its slices stacked top to bottom (`slices` of them, default 2). Writes
OUT_PREFIX_row.png (all four, mid distance), OUT_PREFIX_close.png (the oak's crown up close) and
OUT_PREFIX_under.png (looking up into the starter tree's crown) and OUT_PREFIX_birch.png.
"""
import math
import os
import sys

import bpy
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
MODELS, PALETTE, LEAVES, OUT = argv[0], argv[1], argv[2], argv[3]
SLICES = int(argv[4]) if len(argv) > 4 else 2
TREES = [("pine", -12.0), ("tree", -5.0), ("oak", 3.6), ("birch", 12.0)]


def scene_setup():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 1600
    scene.render.resolution_y = 900
    scene.view_settings.view_transform = "AgX"
    scene.eevee.taa_render_samples = 32
    world = bpy.data.worlds.new("Sky")
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.42, 0.56, 0.72, 1.0)
    bg.inputs["Strength"].default_value = 0.9
    scene.world = world
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    sun.data.energy = 4.0
    sun.data.color = (1.0, 0.93, 0.82)
    sun.data.angle = math.radians(4)
    sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(-35))
    scene.collection.objects.link(sun)
    bpy.ops.mesh.primitive_plane_add(size=120)
    g = bpy.data.materials.new("Ground")
    g.use_nodes = True
    g.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.13, 0.22, 0.06, 1)
    g.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 1.0
    bpy.context.object.data.materials.append(g)
    return scene


def foliage_material():
    """node_foliage, near enough: palette colour at UV 1; faces whose UV 2 u >= 1 are cards, cut out
    of slice floor(u - 1) of the leaf texture, darkened by its grey and lit through from behind."""
    mat = bpy.data.materials.new("Foliage")
    mat.use_nodes = True
    nt = mat.node_tree
    N, L = nt.nodes, nt.links
    bsdf = N["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 1.0
    bsdf.inputs["Specular IOR Level"].default_value = 0.0
    out = N["Material Output"]

    def math_node(op, a, b=None):
        m = N.new("ShaderNodeMath")
        m.operation = op
        for i, x in enumerate((a, b)):
            if x is None:
                continue
            if isinstance(x, (int, float)):
                m.inputs[i].default_value = x
            else:
                L.new(x, m.inputs[i])
        return m.outputs[0]

    uv1 = N.new("ShaderNodeUVMap")
    uv1.uv_map = "UVMap"
    pal = N.new("ShaderNodeTexImage")
    pal.image = bpy.data.images.load(os.path.abspath(PALETTE), check_existing=True)
    pal.interpolation = "Closest"
    L.new(uv1.outputs["UV"], pal.inputs["Vector"])

    uv2 = N.new("ShaderNodeUVMap")
    uv2.uv_map = "UVMap.001"
    sep = N.new("ShaderNodeSeparateXYZ")
    L.new(uv2.outputs["UV"], sep.inputs[0])
    u, v = sep.outputs[0], sep.outputs[1]
    card = math_node("GREATER_THAN", u, 0.999)
    rel = math_node("SUBTRACT", u, 1.0)
    sl = math_node("FLOOR", rel)
    cu = math_node("DIVIDE", math_node("SUBTRACT", rel, sl), 0.998)
    # slice k sits k-th from the top: image v from (SLICES-1-k)/SLICES up by v/SLICES
    cv = math_node("ADD", math_node("DIVIDE", v, SLICES),
                   math_node("DIVIDE", math_node("SUBTRACT", SLICES - 1, sl), SLICES))
    comb = N.new("ShaderNodeCombineXYZ")
    L.new(cu, comb.inputs[0])
    L.new(cv, comb.inputs[1])
    leaf = N.new("ShaderNodeTexImage")
    leaf.image = bpy.data.images.load(os.path.abspath(LEAVES), check_existing=True)
    leaf.interpolation = "Linear"
    leaf.extension = "CLIP"
    L.new(comb.outputs[0], leaf.inputs["Vector"])
    # base *= card ? 0.45 + 0.75 * leaf.rgb : 1 (a grey texture tints evenly; a coloured one shifts hue)
    ma = N.new("ShaderNodeVectorMath")
    ma.operation = "MULTIPLY_ADD"
    L.new(leaf.outputs["Color"], ma.inputs[0])
    ma.inputs[1].default_value = (0.75, 0.75, 0.75)
    ma.inputs[2].default_value = (0.45, 0.45, 0.45)
    kmix = N.new("ShaderNodeMix")
    kmix.data_type = "RGBA"
    L.new(card, kmix.inputs[0])
    kmix.inputs[6].default_value = (1, 1, 1, 1)
    L.new(ma.outputs[0], kmix.inputs[7])
    tint = N.new("ShaderNodeMix")
    tint.data_type = "RGBA"
    tint.blend_type = "MULTIPLY"
    tint.inputs[0].default_value = 1.0
    L.new(pal.outputs["Color"], tint.inputs[6])
    L.new(kmix.outputs[2], tint.inputs[7])
    base = tint.outputs[2]
    L.new(base, bsdf.inputs["Base Color"])
    # alpha: 1 on solid faces, the leaf's cut-out on cards, clipped at 0.5
    a = math_node("ADD", math_node("MULTIPLY", math_node("SUBTRACT", leaf.outputs["Alpha"], 1.0), card), 1.0)
    clip = math_node("GREATER_THAN", a, 0.5)
    trans = N.new("ShaderNodeBsdfTranslucent")
    back = N.new("ShaderNodeMix")
    back.data_type = "RGBA"
    back.blend_type = "MULTIPLY"
    back.inputs[0].default_value = 1.0
    L.new(base, back.inputs[6])
    back.inputs[7].default_value = (0.35, 0.35, 0.35, 1)
    L.new(back.outputs[2], trans.inputs["Color"])
    add = N.new("ShaderNodeAddShader")
    L.new(bsdf.outputs[0], add.inputs[0])
    L.new(trans.outputs[0], add.inputs[1])
    transparent = N.new("ShaderNodeBsdfTransparent")
    mix = N.new("ShaderNodeMixShader")
    L.new(clip, mix.inputs[0])
    L.new(transparent.outputs[0], mix.inputs[1])
    L.new(add.outputs[0], mix.inputs[2])
    L.new(mix.outputs[0], out.inputs["Surface"])
    mat.surface_render_method = "DITHERED"
    mat.use_backface_culling = False
    return mat


def load_tree(name, x, mat):
    path = os.path.join(MODELS, name + ".glb")
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    for o in set(bpy.data.objects) - before:
        if o.type != "MESH":
            continue
        if o.name.startswith("Rubble_"):
            o.hide_render = True
            continue
        o.data.materials.clear()
        o.data.materials.append(mat)
        if o.parent is None:
            o.location.x += x


def camera(scene, loc, target, lens=35):
    cam = bpy.data.objects.get("Cam")
    if cam is None:
        cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
        scene.collection.objects.link(cam)
        scene.camera = cam
    cam.data.lens = lens
    cam.location = loc
    cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()


def shoot(scene, suffix):
    scene.render.filepath = os.path.abspath(f"{OUT}_{suffix}.png")
    bpy.ops.render.render(write_still=True)


scene = scene_setup()
mat = foliage_material()
for name, x in TREES:
    load_tree(name, x, mat)
os.makedirs(os.path.dirname(os.path.abspath(OUT)), exist_ok=True)
camera(scene, (0.0, -34.0, 4.5), (0.0, 0.0, 5.2), lens=36)
shoot(scene, "row")
camera(scene, (6.5, -9.0, 5.5), (3.6, 0.0, 7.0), lens=35)
shoot(scene, "close")
camera(scene, (-3.6, -2.6, 1.7), (-5.0, 0.0, 7.0), lens=22)
shoot(scene, "under")
camera(scene, (15.5, -8.5, 3.2), (12.0, 0.0, 5.4), lens=40)
shoot(scene, "birch")
