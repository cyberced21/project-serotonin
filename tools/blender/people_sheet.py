"""A contact sheet of a person in each clip, to check by eye (after people_kit.py and people_clips.py).

  blender -b -P tools/blender/people_sheet.py -- NAME OUTDIR clip:at[:side] ...    (at: 0..1 through it)
"""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
args = sys.argv[sys.argv.index("--") + 1:]
SRC = os.environ.get("OLDTOWN_SRC", "E:/Godot/downloads/oldtown-pick") + "/work"
HELD = {"hammer": ["hammer", "tongs"], "chop": ["axe"], "stoke": ["poker"], "fish": ["rod"], "saw": ["saw"], "sweep": ["broom"], "wipe": ["cloth"],
        "staff_idle": ["staff"], "staff_walk": ["staff"], "staff_brisk": ["staff"], "drink": ["mug"], "sit_drink": ["mug"], "fiddle": ["fiddle", "bow"]}
import bpy
from mathutils import Vector
bpy.ops.wm.open_mainfile(filepath=f"{SRC}/kit_{args[0]}.blend")
for o in list(bpy.data.objects):
    if o.type in ("LIGHT", "CAMERA"):
        bpy.data.objects.remove(o, do_unlink=True)
rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
with bpy.data.libraries.load(f"{SRC}/kit_clips.blend") as (a, b):
    b.actions = list(a.actions)
    b.objects = [n for n in a.objects if n.startswith("Tool_")]
tools = {o.name[5:]: o for o in b.objects}
for o in tools.values():
    bpy.context.scene.collection.objects.link(o)
    o.parent = rig
rig.animation_data_create()
sc = bpy.context.scene
sc.render.engine, sc.cycles.samples, sc.cycles.use_denoising = "CYCLES", 10, True
sc.render.resolution_x, sc.render.resolution_y = 330, 420
sc.view_settings.view_transform = "AgX"
sc.world = sc.world or bpy.data.worlds.new("w")
sc.world.use_nodes = True
sc.world.node_tree.nodes["Background"].inputs[0].default_value = (.6, .68, .8, 1)
l = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
l.data.energy, l.rotation_euler = 4, (.9, 0, -.7)
sc.collection.objects.link(l)
bpy.ops.mesh.primitive_plane_add(size=30)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
sc.collection.objects.link(cam)
sc.camera, cam.data.lens = cam, 50
scale = rig.data.bones["pelvis"].head_local.z / .885
for i, spec in enumerate(args[2:]):
    name, at, *side = spec.split(":")
    act = bpy.data.actions[name]
    rig.animation_data.action = act
    rig.animation_data.action_slot = act.slots[0]
    f = act.frame_range[0] + (act.frame_range[1] - act.frame_range[0]) * float(at)
    sc.frame_set(int(f), subframe=f % 1)
    for n, o in tools.items():
        o.hide_render = n not in HELD.get(name, [])
    c = Vector((3.4, -.9, 1.35)) if side else Vector((1.9, -3.0, 1.45))
    cam.location = c
    cam.rotation_euler = (Vector((0, -.15, .92)) - c).to_track_quat("-Z", "Y").to_euler()
    sc.render.filepath = f"{args[1]}/{i:02d}.png"
    bpy.ops.render.render(write_still=True)
