"""The clock tower on the green (plans/valley.md: the landmark seen from the pass, the canyon and the
ridges). Its own building, standing from day one, in four looks to pick from on a page:

    blender -b -P tools/blender/clock_tower.py -- models art/palette.json render OUT_DIR [look ...]
    blender -b -P tools/blender/clock_tower.py -- models art/palette.json export stone

`render` writes OUT_DIR/<look>_close.png (three-quarter view, the tier-2 village round it, a person for
scale) and <look>_pass.png (from the pass, 230 m off and 25 m up, at the game's 75 degree field of
view, 1920 x 1080: crop its middle to see the pixels the tower really gets). The look `today` is
the Grand Hall's bell tower as it is (tier 3 only).
`export` writes models/village/fx_clock_tower.gltf (pieces T1_*: a Fixture, data/layout/catalog.json
"clock_tower"). Picked 2026-12-19: stone.

The tower is centred on the origin, door at -Y, like every building. Kit walls are 2 m wide, 3 m tall.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bmesh  # noqa: E402
import bpy  # noqa: E402
from mathutils import Vector  # noqa: E402
import kit_buildings as kb  # noqa: E402
import make_village as mv  # noqa: E402
from make_models import OUT_DIR, prism  # noqa: E402

PALETTE_PNG = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "art", "palette.png")
TILE = ("accent.0", "accent.0", "wood.1", "accent.1")  # red roof tiles, like the kit's
SLATE = ("metal.2", "metal.2", "metal.1", "metal.3")
STONE = ("stone.4", "stone.3", "stone.2", "stone.5")
BEAM = ("wood.1", "wood.1", "wood.0")
BRASS = ("accent.3", "accent.3", "ore.copper_dark")


# --- pieces ---------------------------------------------------------------------------------------

def _side(a, lx, out, z):
    """A point on the side of the tower turned `a` radians from the front (-Y): `lx` along it,
    `out` metres out from the middle, at height z."""
    return (lx * math.cos(a) + out * math.sin(a), lx * math.sin(a) - out * math.cos(a), z)


def clocks(k, half, z, r, rim=True):
    """A clock face on each side of a tower `half` metres from its middle, centred at height z."""
    for i in range(4):
        a = i * math.pi / 2
        k.add("ClockFace", prism(20, r, r, 0.1), "neutral.6", _side(a, 0, half + 0.06, z), (math.pi / 2, 0, a))
        if rim:
            k.add("ClockRim", prism(20, r * 1.12, r * 1.12, 0.06), BRASS, _side(a, 0, half + 0.02, z), (math.pi / 2, 0, a))
        for j in range(12):  # the hour marks
            t = j * math.pi / 6
            k.box("ClockMark", (0.07 if j % 3 else 0.11, 0.03, r * 0.16),
                  _side(a, math.sin(t) * r * 0.82, half + 0.12, z + math.cos(t) * r * 0.82), "neutral.1", (0, -t, a))
        # ten past ten: hands up and out, the friendly face of a clock
        for t, length, w in ((-math.radians(60), r * 0.55, 0.11), (math.radians(60), r * 0.8, 0.08)):
            c = (math.sin(t) * length / 2, math.cos(t) * length / 2)
            k.box("ClockHand", (w, 0.04, length), _side(a, c[0], half + 0.16, z + c[1]), "neutral.1", (0, -t, a))
        k.add("ClockPin", prism(8, 0.08, 0.08, 0.06), BRASS, _side(a, 0, half + 0.18, z), (math.pi / 2, 0, a))


def ledge(k, w, z, colors=STONE, h=0.3):
    k.box("Ledge", (w, w, h), (0, 0, z + h / 2), colors)


def belfry(k, half, z0, z1, n=4, bell=0.6):
    """Open posts round a bell: `n` posts (4 at the corners, 8 round), a floor and a beam."""
    for i in range(n):
        a = i * 2 * math.pi / n + (math.pi / 4 if n == 4 else 0)
        r = half * (math.sqrt(2) if n == 4 else 1.0)
        k.post("BelfryPost", 0.16, z0, z1, math.cos(a) * r, math.sin(a) * r, BEAM)
    k.box("BellBeam", (2 * half, 0.18, 0.18), (0, 0, z1 - 0.3), BEAM)
    k.box("BellStrap", (0.08, 0.08, 0.4), (0, 0, z1 - 0.6), "metal.1")
    k.add("Bell", prism(10, bell, bell * 0.45, bell * 1.3), ("ore.gold", "ore.gold", "ore.copper_dark"),
          (0, 0, z1 - 0.8 - bell * 0.65))
    for i in range(4):  # a low rail between the posts
        a = i * math.pi / 2
        k.box("BelfryRail", (2 * half, 0.12, 0.12), _side(a, 0, half, z0 + 0.9), BEAM, (0, 0, a))


def pyramid(k, half, z0, h, colors=TILE, sides=4, lean=(0.0, 0.0)):
    """A pointed roof over a square (or `sides`-gon) of half width `half`, its tip moved by `lean`."""
    r = half * (math.sqrt(2) if sides == 4 else 1.0 / math.cos(math.pi / sides))
    bm = prism(sides, r, 0.03, h)
    for v in bm.verts:
        if v.co.z > 0:
            v.co.x += lean[0]
            v.co.y += lean[1]
    rot = (0, 0, math.pi / 4) if sides == 4 else (0, 0, math.pi / sides)
    k.add("Spire", bm, colors, (0, 0, z0 + h / 2), rot)
    return z0 + h


def finial(k, z, ball=0.3, x=0.0, y=0.0):
    k.add("Finial", prism(8, ball, ball, ball * 1.6), BRASS, (x, y, z + ball * 0.6))
    k.add("Vane", prism(4, 0.04, 0.01, 1.4), "metal.2", (x, y, z + ball * 1.2 + 0.7))
    k.box("VaneArrow", (1.1, 0.04, 0.2), (x + 0.1, y, z + ball * 1.2 + 1.1), "metal.1")
    k.box("VaneCock", (0.25, 0.03, 0.4), (x - 0.35, y, z + ball * 1.2 + 1.3), "metal.1")


def jetty_storey(k, w, z0, h, yaw, offset=(0.0, 0.0)):
    """Storybook: a timbered box `w` wide, plaster between dark beams, turned a little (crooked)."""
    ox, oy = offset
    k.box("Plaster", (w, w, h), (ox, oy, z0 + h / 2), ("neutral.5", "neutral.5", "neutral.5", "stone.6"),
          (0, 0, math.radians(yaw)))
    a = math.radians(yaw)
    for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
        px, py = sx * w / 2, sy * w / 2
        k.post("Beam", 0.13, z0, z0 + h, ox + px * math.cos(a) - py * math.sin(a), oy + px * math.sin(a) + py * math.cos(a), BEAM)
    for i in range(4):
        s = i * math.pi / 2 + a
        for z in (z0 + 0.12, z0 + h - 0.12):
            k.box("Rail", (w + 0.1, 0.16, 0.2), (ox + math.sin(s) * w / 2, oy - math.cos(s) * w / 2, z), BEAM, (0, 0, s))
        k.box("Brace", (0.14, 0.12, h * 1.05), (ox + math.sin(s) * (w / 2 + 0.02) - math.cos(s) * w * 0.25,
                                                 oy - math.cos(s) * (w / 2 + 0.02) - math.sin(s) * w * 0.25, z0 + h / 2),
              BEAM, (0, math.radians(32), s))
        # a little window in the middle of each side, shutters open
        nx, ny = math.sin(s), -math.cos(s)
        k.box("WindowFrame", (0.9, 0.1, 1.15), (ox + nx * (w / 2 + 0.02), oy + ny * (w / 2 + 0.02), z0 + h * 0.5), BEAM, (0, 0, s))
        k.box("WindowGlass", (0.7, 0.12, 0.95), (ox + nx * (w / 2 + 0.03), oy + ny * (w / 2 + 0.03), z0 + h * 0.5),
              ("accent.5", "accent.5", "accent.5"), (0, 0, s))
        for side in (-1, 1):
            k.box("Shutter", (0.42, 0.06, 1.0), (ox + nx * (w / 2 + 0.05) + math.cos(s) * side * 0.68,
                                                  oy + ny * (w / 2 + 0.05) + math.sin(s) * side * 0.68, z0 + h * 0.5),
                  ("accent.4", "accent.4", "accent.6"), (0, 0, s))


# --- the looks ------------------------------------------------------------------------------------

def timber(k):
    """A: the timber belfry. Two storeys of stone, a timbered clock storey, an open belfry, a steep
    red pyramid. The village's own walls (the kit), just stacked tall. About 21 m."""
    kb.storey(k, 3, 3, "brick", front="wdw", back="wnw", left="wnw", right="wnw")
    ledge(k, 6.5, 3.0)
    kb.storey(k, 3, 3, "plaster", front="tnt", back="tnt", left="tnt", right="tnt", z0=3.3, floor=None)
    ledge(k, 6.5, 6.3)
    kb.storey(k, 2, 2, "plaster", front="tt", back="tt", left="tt", right="tt", z0=6.6, floor=None)
    kb.storey(k, 2, 2, "plaster", front="ww", back="ww", left="ww", right="ww", z0=9.6, floor=None)
    clocks(k, 2.1, 11.1, 1.15)
    ledge(k, 4.8, 12.6, BEAM, 0.25)
    belfry(k, 2.2, 12.85, 15.3)
    z = pyramid(k, 3.0, 15.2, 5.4)
    finial(k, z - 0.2)


def stone(k):
    """B: the stone keep. Stone all the way up, five storeys, big brass-rimmed clocks under a
    battlemented top and a slate cap with a gold ball. Solid, old, about 21 m."""
    kb.storey(k, 3, 3, "brick", front="wdw", back="www", left="wnw", right="wnw")
    kb.storey(k, 3, 3, "brick", front="wnw", back="wnw", left="www", right="www", z0=3.0, floor=None)
    ledge(k, 6.5, 6.0)
    for z in (6.3, 9.3):
        kb.storey(k, 2, 2, "brick", front="nn" if z > 7 else "ww", back="ww", left="ww", right="ww", z0=z, floor=None)
    kb.storey(k, 2, 2, "brick", front="ww", back="ww", left="ww", right="ww", z0=12.3, floor=None)
    clocks(k, 2.1, 13.8, 1.3)
    ledge(k, 5.0, 15.3)
    for i in range(4):  # the battlements
        a = i * math.pi / 2
        for lx in (-2.1, -0.7, 0.7, 2.1):
            k.stone("Merlon", (0.75, 0.5, 0.8), _side(a, lx, 2.25, 16.0))
    z = pyramid(k, 1.9, 15.6, 4.2, SLATE)
    finial(k, z - 0.15, 0.4)


def spire(k):
    """C: the needle spire. A short tower with the clock low and an eight-sided belfry, then a very
    tall thin red spire: the tip is what you see from far off. About 24 m."""
    kb.storey(k, 3, 3, "brick", front="wdw", back="wnw", left="wnw", right="wnw")
    ledge(k, 6.5, 3.0)
    kb.storey(k, 2, 2, "plaster", front="tt", back="tt", left="tt", right="tt", z0=3.3, floor=None)
    kb.storey(k, 2, 2, "plaster", front="ww", back="ww", left="ww", right="ww", z0=6.3, floor=None)
    clocks(k, 2.1, 7.8, 1.15)
    ledge(k, 4.9, 9.3, BEAM, 0.25)
    belfry(k, 2.1, 9.55, 12.0, n=8)
    k.add("SpireBase", prism(8, 2.6, 2.6, 0.3), BEAM, (0, 0, 12.1), (0, 0, math.pi / 8))
    z = pyramid(k, 2.4, 12.25, 10.5, TILE, sides=8)
    finial(k, z - 0.3, 0.25)


def storybook(k):
    """D: the crooked storybook tower. Jettied timber storeys, each a little wider and turned,
    leaning gently; big clocks and a witch's-hat roof with its tip bent over. About 20 m."""
    k.stone("Base", (5.2, 5.2, 3.0), (0, 0, 1.5), STONE)
    k.box("Door", (1.3, 0.1, 2.3), (0, -2.63, 1.15), ("wood.2", "wood.2", "wood.2"))
    k.box("DoorArch", (1.6, 0.14, 0.3), (0, -2.65, 2.4), "stone.2")
    jetty_storey(k, 5.6, 3.0, 3.0, 3, (0.0, 0.0))
    jetty_storey(k, 5.2, 6.0, 2.8, -2, (0.15, 0.05))
    jetty_storey(k, 4.8, 8.8, 3.0, 4, (0.3, 0.1))
    for i in range(4):  # the clocks sit proud of the turned clock storey
        a = i * math.pi / 2 + math.radians(4)
        cx, cy, cz = _side(a, 0, 2.46, 10.3)
        k.add("ClockFace", prism(20, 1.05, 1.05, 0.1), "neutral.6", (cx + 0.3, cy + 0.1, cz), (math.pi / 2, 0, a))
        k.add("ClockRim", prism(20, 1.18, 1.18, 0.06), BRASS, (cx + 0.3 - 0.04 * math.sin(a), cy + 0.1 + 0.04 * math.cos(a), cz),
              (math.pi / 2, 0, a))
        for t, length, w in ((-math.radians(60), 0.58, 0.11), (math.radians(60), 0.84, 0.08)):
            c = (math.sin(t) * length / 2, math.cos(t) * length / 2)
            hx, hy, hz = _side(a, c[0], 2.62, 10.3 + c[1])
            k.box("ClockHand", (w, 0.04, length), (hx + 0.3, hy + 0.1, hz), "neutral.1", (0, -t, a))
    k.box("Eave", (5.8, 5.8, 0.25), (0.3, 0.1, 11.9), BEAM, (0, 0, math.radians(4)))
    z = pyramid(k, 3.2, 12.0, 7.2, TILE, sides=8, lean=(1.4, 0.6))
    k.add("Pennant", prism(3, 0.5, 0.02, 0.05), "accent.4", (1.4 + 0.45, 0.6, z + 0.35), (0, math.pi / 2, 0))
    k.post("FlagPole", 0.04, z - 0.3, z + 0.9, 1.4, 0.6, ("metal.2", "metal.2", "metal.2"))


def today(k):
    """The Grand Hall's tower as it is now (tier 3 only): a 1.8 m bell tower on the roof ridge."""
    k.box("Hall", (8.0, 10.0, 6.0), (0, 0, 3.0), ("neutral.5", "neutral.5", "neutral.5"))
    k.add("HallRoof", prism(4, 6.6, 0.05, 5.0), TILE, (0, 0, 8.5), (0, 0, math.pi / 4))
    kb.bell_tower(k, 2 * kb.WALL_TOP + 5.6)


LOOKS = {"timber": timber, "stone": stone, "spire": spire, "storybook": storybook, "today": today}


# --- making, exporting, rendering ---------------------------------------------------------------

def build(look):
    kb.reset()
    LOOKS[look](mv.Kit("T1", 451))


def export():
    kb.export_kit_building("fx_clock_tower")


def palette_material():
    mat = bpy.data.materials.new("Palette")
    mat.use_nodes = True
    tex = mat.node_tree.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(os.path.abspath(PALETTE_PNG), check_existing=True)
    tex.interpolation = "Closest"
    mat.node_tree.links.new(tex.outputs["Color"], mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    return mat


VILLAGE = [  # (model, x, y, yaw degrees): a made-up green, the hall beside the tower
    ("town_hall", 14.0, 6.0, 0), ("tavern", -17.0, 9.0, 180), ("baker_cottage", -15.0, -15.0, 0),
    ("smithy", 24.0, -14.0, 0), ("woodcutter", 32.0, 16.0, 180), ("home", -32.0, -4.0, 90),
    ("prospector_cottage", 4.0, 26.0, 180), ("fx_chapel", -6.0, 34.0, 180), ("fx_empty_cottage", 42.0, -2.0, 90),
    ("fx_storehouse", -40.0, 18.0, 90), ("fx_barn", 10.0, -34.0, 0),
]


def add_building(name, pal, x, y, yaw):
    """A village model at tier 2 (or whole, if it has no tiers), moved to x, y and turned."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(OUT_DIR, "village", name + ".gltf"))
    new = set(bpy.data.objects) - before
    tiered = any(o.name[:1] == "T" and o.name[2:3] == "_" for o in new)
    pivot = bpy.data.objects.new("Pivot_" + name, None)
    bpy.context.collection.objects.link(pivot)
    for o in new:
        if o.type == "MESH":
            if tiered and not o.name.startswith("T2_"):
                o.hide_render = True
            if not o.data.materials or not o.data.materials[0] or not o.data.materials[0].name.startswith("MI_"):
                o.data.materials.clear()
                o.data.materials.append(pal)
        if o.parent is None:
            o.parent = pivot
    pivot.location = (x, y, 0)
    pivot.rotation_euler = (0, 0, math.radians(yaw))


def stage(look):
    """Sky, sun, ground, the day-one town hall beside it and a person: the tower's surroundings."""
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.view_settings.view_transform = "AgX"
    world = bpy.data.worlds.new("Sky")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.55, 0.66, 0.78, 1.0)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.9
    scene.world = world
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    sun.data.energy = 3.5
    sun.data.color = (1.0, 0.9, 0.78)
    sun.data.angle = math.radians(6)
    sun.rotation_euler = (math.radians(48), math.radians(8), math.radians(-30))
    scene.collection.objects.link(sun)
    pal = palette_material()
    for o in scene.objects:
        if o.type == "MESH" and (not o.data.materials or not o.data.materials[0] or not o.data.materials[0].name.startswith("MI_")):
            o.data.materials.clear()
            o.data.materials.append(pal)
    bpy.ops.mesh.primitive_plane_add(size=1200)
    g = bpy.data.materials.new("Ground")
    g.use_nodes = True
    g.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.2, 0.3, 0.12, 1)
    bpy.context.object.data.materials.append(g)
    # the village round it, at tier 2: does the tower rise clear of the roofs?
    for name, x, y, yaw in VILLAGE:
        if look == "today" and name == "town_hall":
            continue  # (the look itself is the hall)
        add_building(name, pal, x, y, yaw)
    # a person, 1.75 m
    k = mv.Kit("", 1)
    k.box("Person", (0.45, 0.3, 1.45), (-3.6, -4.5, 0.725), ("accent.4", "accent.4", "accent.4"))
    k.add("PersonHead", prism(8, 0.16, 0.16, 0.3), "wood.7", (-3.6, -4.5, 1.6))
    for o in bpy.data.objects:
        if o.name.startswith("Person"):
            o.data.materials.append(pal)
    return scene


def tower_bounds():
    bpy.context.view_layer.update()  # (new objects' matrix_world is stale until then)
    cs =[o.matrix_world @ Vector(c) for o in bpy.data.objects
          if o.type == "MESH" and o.name.startswith("T1_") for c in o.bound_box]
    lo = Vector([min(c[i] for c in cs) for i in range(3)])
    hi = Vector([max(c[i] for c in cs) for i in range(3)])
    return lo, hi


def shoot(scene, loc, target, path, w, h, lens=None, vfov=None):
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    scene.collection.objects.link(cam)
    if vfov:
        cam.data.sensor_fit = "VERTICAL"
        cam.data.angle = math.radians(vfov)
    else:
        cam.data.lens = lens
    cam.data.clip_end = 2000
    cam.location = loc
    cam.rotation_euler = (target - loc).to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam
    scene.render.resolution_x, scene.render.resolution_y = w, h
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam, do_unlink=True)


def render(out, look):
    build(look)
    lo, hi = tower_bounds()  # (before the village comes in: its hidden tiers are T1_ too)
    scene = stage(look)
    mid = Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, hi.z * 0.48))
    # close: three-quarter from the front left, the whole tower and the hall beside it
    shoot(scene, mid + Vector((-17, -27, 4)) * (hi.z / 21.0), mid + Vector((2.5, 0, 0)),
          os.path.join(out, f"{look}_close.png"), 1000, 1250, lens=35)
    # from the pass: 230 m off, 25 m up, looking at the village (the tower a little off centre)
    eye = Vector((-40.0, -226.0, 27.0))
    shoot(scene, eye, Vector((0, 0, 8.0)), os.path.join(out, f"{look}_pass.png"), 1920, 1080, vfov=75)


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1:]
    mode = argv[2]
    if mode == "export":
        build(argv[3])
        export()
    else:
        out = os.path.abspath(argv[3])
        os.makedirs(out, exist_ok=True)
        for look in argv[4:] or list(LOOKS):
            render(out, look)
