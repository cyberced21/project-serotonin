"""Renders the kit's houses in Blender as the game will dress them: same textures, same sums as
shaders/old_plaster.gdshader (see oldtown_kit.py --preview). CPU only, no game window."""
import math, os
import bpy
from mathutils import Matrix, Vector


def run(kit, out, W, H, spp, cam):
    ART = os.path.join(kit.ROOT, "art")
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    names = [n for n in kit.HOUSES if "kind" not in kit.HOUSES[n]]
    rows = [(1, 0), (2, 0), (3, 0)] if cam != "row" else [(3, 0)]
    if cam == "row":
        x = 0
        for n in names:
            w = kit.HOUSES[n]["w"]
            for o in kit.House(n, kit.HOUSES[n], 3).objects():
                o.location.x = x + w / 2
            x += w
        look = ((x * .16, -13, 1.7), (x * .5, 0, 3.6), 24)
    elif cam.startswith("states"):
        pick = cam[6:] or "ab"
        x = 0
        for t in (1, 2, 3):
            for k in pick:
                n = "house_" + k
                w = kit.HOUSES[n]["w"]
                for o in kit.House(n, kit.HOUSES[n], t).objects():
                    o.location.x = x + w / 2
                x += w
            x += 1.2
        look = ((x / 2, -x * .62, 3.2), (x / 2, 0, 4.2), 31)
    elif cam.startswith("hall"):  # the market hall: "hall3"
        kit.Hall("market_hall", kit.HOUSES["market_hall"], int(cam[4])).objects()
        look = ((-10.5, -9.5, 2.2), (0, 3.6, 2.5), 30)
    elif cam.startswith("end"):  # a house's front and side wall: "enda1"
        kit.House("house_" + cam[3], kit.HOUSES["house_" + cam[3]], int(cam[4])).objects()
        look = ((-11, -7, 2.0), (0, 3.4, 3.4), 28)
    else:  # one house up close: "a3"
        n = "house_" + cam[0]
        for o in kit.House(n, kit.HOUSES[n], int(cam[1])).objects():
            pass
        look = ((-3.4, -6.2, 1.7), (.4, 0, 3.0), 24)
    for o in bpy.data.objects:  # (the fronts on y = 0)
        o.location.y = 4
    shoot(ART, out, W, H, spp, look)


VIEWS = {  # camera: (from, to, lens), the building's front facing -y
    "front": ((-7.5, -15, 2.2), (0, 0, 3.6), 30), "side": ((14, -11, 3.0), (0, 0, 3.2), 30), "high": ((-13, -15, 11), (0, 0, 3), 32),
    "in": ((2.4, -2.2, 1.65), (-.8, 3.5, 1.1), 17), "out": ((-2.2, 3.4, 1.65), (.8, -3, 1.2), 17), "bar": ((3.4, -4.9, 1.65), (-1.6, 1.5, 1.0), 17), "tower": ((-9, -14, 6), (0, 0, 9.5), 34), "work": ((-1.5, -6.6, 1.7), (.3, 1, 1.1), 24), "end": ((-1.2, 5.4, 1.65), (2.4, -4.0, 1.0), 17), "up": ((2.6, -2.6, 4.65), (-.8, 3.5, 4.0), 17),
}


def building(maker, kit, out, W, H, spp, name, tier, cam):
    """One of the eight (oldtown_buildings.py --preview), inside or out; its add-ons with camera "+..."."""
    maker.make(name, [tier])
    for o in list(bpy.data.objects):
        if o.name.startswith("AO-") and not cam.startswith("+"):
            bpy.data.objects.remove(o, do_unlink=True)
    pal = bpy.data.materials.new("palette")
    n, l, b = tree(pal)
    l.new(tex(n, l, kit.ROOT + "/art/palette.png", n.new("ShaderNodeUVMap").outputs[0]).outputs[0], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = .9
    for o in bpy.data.objects:
        if o.type == "MESH" and not o.data.materials:
            o.data.materials.append(pal)
    at, to, lens = VIEWS[cam.lstrip("+")]
    if cam in ("in", "out", "up", "bar", "end"):  # indoors: light the room a little
        cy = maker.ALL[name][0]
        at, to = (at[0], at[1] + cy, at[2]), (to[0], to[1] + cy, to[2])
        for z in (2.6, 5.6):
            p = bpy.data.objects.new("lamp", bpy.data.lights.new("lamp", "POINT"))
            p.data.energy, p.data.color, p.data.shadow_soft_size = 160, (1, .85, .65), .4
            p.location = (.3, cy - .5, z)
            bpy.context.scene.collection.objects.link(p)
    shoot(kit.ROOT + "/art", out, W, H, spp, (at, to, lens))


def shoot(ART, out, W, H, spp, look):
    dress(ART)
    s = bpy.context.scene
    g = bpy.data.meshes.new("g")
    g.from_pydata([(-60, -60, 0), (90, -60, 0), (90, 60, 0), (-60, 60, 0)], [], [(0, 1, 2, 3)])
    uv = g.uv_layers.new()
    for i, l in enumerate(g.loops):
        uv.data[i].uv = g.vertices[l.vertex_index].co.xy
    g.materials.append(photo("paving", ART + "/oldtown/paving", 1 / 3.2, (2.5, 2.05, 1.55), vcol=False))
    s.collection.objects.link(bpy.data.objects.new("g", g))
    s.render.engine = "CYCLES"
    s.cycles.device = "CPU"
    s.cycles.samples = spp
    s.cycles.use_denoising = True
    s.cycles.transparent_max_bounces = 24
    s.view_settings.view_transform = "AgX"
    s.view_settings.look = "AgX - Medium High Contrast"
    s.view_settings.exposure = .3
    w = bpy.data.worlds.new("w")
    s.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (.42, .60, .90, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = .7
    cull()
    l = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    l.data.energy, l.data.angle, l.data.color = 4.6, .012, (1, .86, .66)
    l.rotation_euler = (math.radians(50), 0, math.radians(-40))
    s.collection.objects.link(l)
    c = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    s.collection.objects.link(c)
    s.camera = c
    c.location, c.data.lens = look[0], look[2]
    c.rotation_euler = (Vector(look[1]) - Vector(look[0])).to_track_quat("-Z", "Y").to_euler()
    s.render.resolution_x, s.render.resolution_y, s.render.filepath = W, H, out
    bpy.ops.render.render(write_still=True)


def cull():
    """Faces seen from behind vanish, as in the game (a wrongly turned face shows here too)."""
    for m in bpy.data.materials:
        if m.name == "ot_plants" or not m.use_nodes:
            continue
        n, l = m.node_tree.nodes, m.node_tree.links
        out = next(x for x in n if x.type == "OUTPUT_MATERIAL")
        g, t, k = n.new("ShaderNodeNewGeometry"), n.new("ShaderNodeBsdfTransparent"), n.new("ShaderNodeMixShader")
        l.new(g.outputs["Backfacing"], k.inputs[0])
        l.new(out.inputs[0].links[0].from_socket, k.inputs[1])
        l.new(t.outputs[0], k.inputs[2])
        l.new(k.outputs[0], out.inputs[0])


def tree(m):
    m.use_nodes = True
    return m.node_tree.nodes, m.node_tree.links, m.node_tree.nodes["Principled BSDF"]


def tex(n, l, path, vec, data=False):
    t = n.new("ShaderNodeTexImage")
    t.image = bpy.data.images.load(path, check_existing=True)
    if data:
        t.image.colorspace_settings.name = "Non-Color"
    l.new(vec, t.inputs[0])
    return t


def scale(n, l, v, k, add=(0, 0)):
    m = n.new("ShaderNodeMapping")
    k = k if isinstance(k, tuple) else (k, k)
    m.inputs["Scale"].default_value = (*k, 1)
    m.inputs["Location"].default_value = (*add, 0)
    l.new(v, m.inputs[0])
    return m.outputs[0]


def mix(n, l, f, a, b, mode="MIX"):
    k = n.new("ShaderNodeMix")
    k.data_type, k.blend_type = "RGBA", mode
    for s, v in ((k.inputs[0], f), (k.inputs[6], a), (k.inputs[7], b)):
        if hasattr(v, "node"):
            l.new(v, s)
        else:
            s.default_value = v if isinstance(v, (int, float)) else (*v, 1)
    return k.outputs[2]


def op(n, l, kind, *a):
    k = n.new("ShaderNodeMath")
    k.operation = kind
    for s, v in zip(k.inputs, a):
        if hasattr(v, "node"):
            l.new(v, s)
        else:
            s.default_value = v
    return k.outputs[0]


def step(n, l, v, a, b):
    k = n.new("ShaderNodeMapRange")
    k.interpolation_type = "SMOOTHSTEP"
    for s, q in ((k.inputs[0], v), (k.inputs[1], a), (k.inputs[2], b)):
        if hasattr(q, "node"):
            l.new(q, s)
        else:
            s.default_value = q
    return k.outputs[0]


def photo(name, base, k, mult=(1, 1, 1), vcol=True, bump=1., rough=.9):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    n, l, b = tree(m)
    uv = scale(n, l, n.new("ShaderNodeUVMap").outputs[0], k)
    c = mix(n, l, 1., tex(n, l, base + "_albedo.jpg", uv).outputs[0], mult, "MULTIPLY")
    if vcol:
        v = n.new("ShaderNodeVertexColor")
        v.layer_name = "Col"
        c = mix(n, l, 1., c, v.outputs[0], "MULTIPLY")
    l.new(c, b.inputs["Base Color"])
    nm = n.new("ShaderNodeNormalMap")
    nm.inputs[0].default_value = bump
    l.new(tex(n, l, base + "_normal.jpg", uv, True).outputs[0], nm.inputs[1])
    l.new(nm.outputs[0], b.inputs["Normal"])
    b.inputs["Roughness"].default_value = rough
    return m


def dress(ART):
    for name in ("ot_paint", "ot_plants", "ot_plaster", "WindowGlass"):
        bpy.data.materials.get(name) or bpy.data.materials.new(name)
    photo("ot_stone", ART + "/oldtown/limestone", 1 / 1.6, (.80, .80, .80))
    photo("ot_roof", ART + "/oldtown/roof", 1 / 3.0, (.86, .78, .74))
    photo("ot_wood", ART + "/materials/wood", .9, (1.25, 1.25, 1.25))
    m = bpy.data.materials.get("ot_paint")
    n, l, b = tree(m)
    v = n.new("ShaderNodeVertexColor")
    v.layer_name = "Col"
    l.new(v.outputs[0], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = .7
    m = bpy.data.materials.get("ot_plants")
    n, l, b = tree(m)
    t = tex(n, l, ART + "/oldtown/plants.png", n.new("ShaderNodeUVMap").outputs[0])
    v = n.new("ShaderNodeVertexColor")
    v.layer_name = "Col"
    l.new(mix(n, l, 1., t.outputs[0], v.outputs[0], "MULTIPLY"), b.inputs["Base Color"])
    l.new(op(n, l, "GREATER_THAN", t.outputs[1], .4), b.inputs["Alpha"])
    b.inputs["Roughness"].default_value = .8
    # the game never darkens a card's far side (shaders/old_plants.gdshader): the same here, by facing it round
    g, vm = n.new("ShaderNodeNewGeometry"), n.new("ShaderNodeVectorMath")
    vm.operation = "SCALE"
    l.new(g.outputs["Normal"], vm.inputs[0])
    l.new(op(n, l, "SUBTRACT", 1., op(n, l, "MULTIPLY", g.outputs["Backfacing"], 2.)), vm.inputs["Scale"])
    l.new(vm.outputs[0], b.inputs["Normal"])
    b.inputs["Subsurface Weight"].default_value = .3
    m = bpy.data.materials.get("WindowGlass")
    n, l, b = tree(m)
    b.inputs["Base Color"].default_value = (.03, .04, .045, 1)
    b.inputs["Roughness"].default_value = .12
    # the plaster: keep in step with shaders/old_plaster.gdshader
    m = bpy.data.materials.get("ot_plaster")
    n, l, b = tree(m)
    uv = n.new("ShaderNodeUVMap")
    uv.uv_map = "UVMap"
    u2 = n.new("ShaderNodeUVMap")
    u2.uv_map = "UV2"
    s2 = n.new("ShaderNodeSeparateXYZ")
    l.new(u2.outputs[0], s2.inputs[0])
    sep = n.new("ShaderNodeSeparateXYZ")
    l.new(uv.outputs[0], sep.inputs[0])
    z, top, seed = sep.outputs[1], s2.outputs[0], s2.outputs[1]
    cb = n.new("ShaderNodeCombineXYZ")
    l.new(op(n, l, "MULTIPLY", seed, 7.), cb.inputs[0])
    l.new(op(n, l, "MULTIPLY", seed, 13.), cb.inputs[1])
    va = n.new("ShaderNodeVectorMath")
    l.new(uv.outputs[0], va.inputs[0])
    l.new(cb.outputs[0], va.inputs[1])
    p = va.outputs[0]
    v = n.new("ShaderNodeVertexColor")
    v.layer_name = "Col"
    paint, wear = v.outputs[0], v.outputs[1]
    def noise(k):
        t = tex(n, l, ART + "/oldtown/wear.png", scale(n, l, p, k), True)
        t.image.alpha_mode = "CHANNEL_PACKED"
        q = n.new("ShaderNodeSeparateColor")
        l.new(t.outputs[0], q.inputs[0])
        return q.outputs[0], q.outputs[1], q.outputs[2], t.outputs[1]
    a, c = noise(1 / 8.), noise(1 / 2.6)
    M = lambda *x: op(n, l, *x)
    low = M("SUBTRACT", 1., step(n, l, z, .1, 2.4))
    patch = M("ADD", M("ADD", M("MULTIPLY", a[0], .90), M("MULTIPLY", c[1], .10)), M("MULTIPLY", low, .10))
    line = M("SUBTRACT", 1.10, M("MULTIPLY", wear, .48))
    hole = step(n, l, patch, line, M("ADD", line, .012))
    rim = step(n, l, patch, M("SUBTRACT", line, .035), line)
    fade = M("MULTIPLY", wear, .45)
    col = mix(n, l, fade, paint, (.50, .44, .35))
    col = mix(n, l, 1., col, mix(n, l, a[0], (.90, .90, .90), (1.08, 1.08, 1.08)), "MULTIPLY")
    col = mix(n, l, M("MULTIPLY", step(n, l, c[2], .55, 1.), .16), col, mix(n, l, 1., col, (.6, .6, .6), "MULTIPLY"))
    under = step(n, l, M("SUBTRACT", top, z), 2.2, .1)
    foot = M("SUBTRACT", 1., step(n, l, z, .1, 1.4))
    dirt = M("MULTIPLY", M("MULTIPLY", step(n, l, a[3], .35, .95), M("MINIMUM", M("ADD", M("ADD", M("MULTIPLY", under, .8), foot), .2), 1.)), M("ADD", .10, M("MULTIPLY", wear, .74)))
    col = mix(n, l, dirt, col, (.13, .105, .075))
    col = mix(n, l, M("MULTIPLY", rim, .5), col, (.62, .56, .46))
    ru = scale(n, l, p, 1 / 2.4)
    col = mix(n, l, hole, col, mix(n, l, 1., tex(n, l, ART + "/oldtown/rubble_albedo.jpg", ru).outputs[0], (1.2, 1.08, .9), "MULTIPLY"))
    l.new(col, b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = .93
    nm = n.new("ShaderNodeNormalMap")
    nm.uv_map = "UVMap"
    l.new(hole, nm.inputs[0])
    l.new(tex(n, l, ART + "/oldtown/rubble_normal.jpg", ru, True).outputs[0], nm.inputs[1])
    bp = n.new("ShaderNodeBump")
    bp.inputs["Distance"].default_value = .03
    bp.inputs["Strength"].default_value = .8
    l.new(M("ADD", M("SUBTRACT", 1., hole), M("ADD", M("MULTIPLY", c[0], .08), M("MULTIPLY", c[2], .05))), bp.inputs["Height"])
    l.new(nm.outputs[0], bp.inputs["Normal"])
    l.new(bp.outputs[0], b.inputs["Normal"])
