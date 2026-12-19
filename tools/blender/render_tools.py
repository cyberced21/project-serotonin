"""Renders tool models for the look pages (plans/tool-models.md), with Blender's Workbench engine.

    blender -b -P tools/blender/render_tools.py -- <glb dir> art/palette.png <out dir> <spec> ...

Each spec is name[:view[:scale[:hand]]]: <glb dir>/<name>.glb -> <out dir>/<name>_<view>.png.
view: side (the head in profile), three (three-quarter), long (a spear / rod, along the picture).
scale: metres across the picture (so every tier is drawn at the same size); hand: 1 keeps the hand.
"""
import math
import os
import sys

import bpy
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
MODELS, PALETTE, OUT = argv[0], argv[1], argv[2]
VIEWS = {"side": (1.0, -0.12, 0.1), "three": (0.75, -0.75, 0.35), "long": (1.0, 0.0, 0.25),
         "back": (-0.8, -0.6, 0.3)}
W, H = 700, 700
# How the viewmodel holds each kind of tool at rest: (position, rotation) steps, Godot space.
HOLDS = {
    "hand": [((0.4, -0.5, -0.78), (0, 1.0, 0.22)), ((0, 0, 0), (-0.3, 0, 0))],  # player.tscn Grip, ToolPivot rest
    "spearhand": [((0.24, -0.3, -0.2), (0.2, 0.17, 0))],  # player.tscn SpearGrip
    "rodhand": [((0.27, -0.36, -0.34), (0, 0.1, -0.06)), ((0, 0, 0), (0.5, 0, 0))],  # RodFishing grip, ROD_REST
}


def render(name, view="side", scale=0.0, hand=False, w=W, h=H):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.render.resolution_x, scene.render.resolution_y = w, h
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    sh = scene.display.shading
    sh.light = "STUDIO"
    sh.color_type = "TEXTURE"
    sh.show_object_outline = True
    sh.object_outline_color = (0.12, 0.09, 0.08)
    sh.show_specular_highlight = False
    sh.show_cavity = True
    sh.cavity_type = "WORLD"
    sh.show_shadows = True
    sh.shadow_intensity = 0.25
    scene.display.render_aa = "32"
    scene.view_settings.view_transform = "Standard"
    bpy.ops.import_scene.gltf(filepath=os.path.join(MODELS, name + ".glb"))
    mat = bpy.data.materials.new("Palette")
    mat.use_nodes = True
    tex = mat.node_tree.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(os.path.abspath(PALETTE))
    tex.interpolation = "Closest"
    mat.node_tree.links.new(tex.outputs["Color"], mat.node_tree.nodes.get("Principled BSDF").inputs["Base Color"])
    mat.node_tree.nodes.active = tex
    if not hand:
        for o in [o for o in scene.objects if o.name.startswith("Hand") and not o.name.startswith("Handle")]:
            bpy.data.objects.remove(o)
    meshes = [o for o in scene.objects if o.type == "MESH"]
    for o in meshes:
        o.data.materials.clear()
        o.data.materials.append(mat)
    if view in HOLDS:  # as the game's viewmodel camera holds it at rest (Godot space, Euler YXZ)
        from mathutils import Matrix
        to_blender = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
        grip = Matrix.Identity(4)
        for pos, rot in HOLDS[view]:
            grip = (grip @ Matrix.Translation(pos) @ Matrix.Rotation(rot[1], 4, "Y") @ Matrix.Rotation(rot[0], 4, "X")
                    @ Matrix.Rotation(rot[2], 4, "Z"))
        held = to_blender @ grip @ to_blender.inverted()
        for o in scene.objects:
            if o.parent is None:
                o.matrix_world = held @ o.matrix_world
        cam_data = bpy.data.cameras.new("Cam")
        cam_data.sensor_fit = "VERTICAL"
        cam_data.angle_y = math.radians(55)
        cam_data.clip_start = 0.02
        cam = bpy.data.objects.new("Cam", cam_data)
        scene.collection.objects.link(cam)
        cam.rotation_euler = (math.pi / 2, 0, 0)
        scene.camera = cam
        scene.render.filepath = os.path.abspath(os.path.join(OUT, f"{name.replace('/', '_')}_{view}.png"))
        bpy.ops.render.render(write_still=True)
        return
    bpy.context.view_layer.update()
    corners = [o.matrix_world @ Vector(c) for o in meshes for c in o.bound_box]
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.type = "ORTHO"
    cam = bpy.data.objects.new("Cam", cam_data)
    scene.collection.objects.link(cam)
    direction = Vector(VIEWS[view]).normalized()
    rot = (-direction).to_track_quat("-Z", "Y")
    if view == "long":  # lay the tool across the picture
        from mathutils import Quaternion
        rot = rot @ Quaternion((0, 0, 1), math.radians(0))
    cam.rotation_euler = rot.to_euler()
    right, up = rot @ Vector((1, 0, 0)), rot @ Vector((0, 1, 0))
    lo_r, hi_r = min(c.dot(right) for c in corners), max(c.dot(right) for c in corners)
    lo_u, hi_u = min(c.dot(up) for c in corners), max(c.dot(up) for c in corners)
    cam_data.ortho_scale = scale or max(hi_r - lo_r, (hi_u - lo_u) * w / h) * 1.1
    mid = right * (lo_r + hi_r) / 2 + up * (lo_u + hi_u) / 2
    cam.location = mid + direction * 5
    scene.camera = cam
    scene.render.filepath = os.path.abspath(os.path.join(OUT, f"{name.replace('/', '_')}_{view}.png"))
    bpy.ops.render.render(write_still=True)


os.makedirs(OUT, exist_ok=True)
for spec in argv[3:]:
    p = spec.split(":")
    size = p[4].split("x") if len(p) > 4 else (W, H)
    render(p[0], p[1] if len(p) > 1 and p[1] else "side", float(p[2]) if len(p) > 2 and p[2] else 0.0,
           len(p) > 3 and p[3] == "1", int(size[0]), int(size[1]))
