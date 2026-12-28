"""The Lantern Festival's lanterns (plans/ending.md): each look hung on a string (hung_<look>) and floating
on the river (river_<look>).

    blender -b -P tools/blender/fest_lanterns.py                     models/festival/*.glb
    blender -b -P tools/blender/fest_lanterns.py -- --shot OUT LOOK W H SPP

Looks (a is the one picked, on https://claude.ai/artifact/91N9nM4KJgdSodX9pdWNQ1): a round paper, b drum painted with wheat, c wood frame with paper panes, d pierced tin.
A hung one's origin is its hook (it hangs down -z); a floating one's is on the waterline. Two materials:
Paper (what glows; its vertex colour is how much of the light gets through) and Frame.
"""
import math, os, random, sys
import bpy, bmesh
from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "models", "festival")
LOOKS = "abcd"
CREAM, OAK, BAMBOO, IRON, INK = (.86, .74, .52), (.17, .085, .04), (.42, .27, .12), (.055, .05, .048), (.16, .07, .03)
rnd = random.Random(4)


class Piece:
    def __init__(s, name):
        s.bm, s.name = bmesh.new(), name
        s.col = s.bm.loops.layers.color.new("Color")

    def face(s, pts, c, mat, smooth=False):
        f = s.bm.faces.new([s.bm.verts.new(p) for p in pts])
        f.material_index, f.smooth = mat, smooth
        for i, l in enumerate(f.loops):
            q = c[i] if isinstance(c, list) else c
            l[s.col] = (*q, 1)

    def lathe(s, prof, c, mat, n=24, at=(0, 0, 0), rough=0.):
        """prof [(r, z)] foot up; c a colour, or a function of (angle, z)."""
        x, y, z = at
        jit = [[1 + rnd.uniform(-rough, rough) for _ in range(n)] for _ in prof]
        for k, ((r0, z0), (r1, z1)) in enumerate(zip(prof, prof[1:])):
            for i in range(n):
                j = (i + 1) % n
                a, b = math.tau * i / n, math.tau * (i + 1) / n
                q = [(r0 * jit[k][i], a, z0), (r0 * jit[k][j], b, z0), (r1 * jit[k + 1][j], b, z1), (r1 * jit[k + 1][i], a, z1)]
                q = [p for m, p in enumerate(q) if not (p[0] < 1e-5 and m in (1, 2))]
                if len(q) > 2:
                    s.face([(x + r * math.cos(t), y + r * math.sin(t), z + h) for r, t, h in q], [c(t, h) for _, t, h in q] if callable(c) else c, mat, True)

    def rod(s, a, b, r, c, n=6, mat=1):
        a, b = Vector(a), Vector(b)
        d = (b - a).normalized()
        u = d.cross(Vector((0, 0, 1)) if abs(d.z) < .9 else Vector((1, 0, 0))).normalized()
        v = d.cross(u)
        P = [[p + (u * math.cos(math.tau * i / n) + v * math.sin(math.tau * i / n)) * r for i in range(n)] for p in (a, b)]
        for i in range(n):
            j = (i + 1) % n
            s.face([P[0][i], P[0][j], P[1][j], P[1][i]], c, mat, True)
        s.face(P[0][::-1], c, mat), s.face(P[1], c, mat)

    def box(s, lo, hi, c, mat=1, m=Matrix()):
        (x0, y0, z0), (x1, y1, z1) = lo, hi
        v = [m @ Vector(p) for p in ((x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0), (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1))]
        for q in ((3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)):
            s.face([v[i] for i in q], c, mat)

    def done(s, mats):
        bmesh.ops.remove_doubles(s.bm, verts=s.bm.verts, dist=1e-5)
        bmesh.ops.recalc_face_normals(s.bm, faces=s.bm.faces)
        me = bpy.data.meshes.new(s.name)
        s.bm.to_mesh(me)
        for m in mats:
            me.materials.append(m)
        me.color_attributes.active_color = me.color_attributes["Color"]
        o = bpy.data.objects.new(s.name, me)
        bpy.context.scene.collection.objects.link(o)
        return o


def glow(z, z0, z1, k=1.):
    """How much light shows at height z: most a third of the way up, by the flame."""
    t = (z - z0) / (z1 - z0)
    return tuple(q * k * (1.0 - .62 * min(1, abs(t - .36) / .64) ** 1.3) for q in CREAM)


def wheat(s, r, z0, h, a0, out=.002):
    """An ear of wheat brushed on the paper of a drum."""
    at = lambda a, z, k=out: ((r + k) * math.cos(a0 + a / r), (r + k) * math.sin(a0 + a / r), z)
    s.rod(at(0, z0), at(.004, z0 + h * .5), .0022, INK, 4, 0)
    for i in range(5):
        for e in (-1, 1):
            z = z0 + h * (.46 + i * .10)
            q = [(0, z), (e * .012, z + h * .05), (e * .013, z + h * .11), (e * .001, z + h * .085)]
            s.face([at(a, b, .003) for a, b in q], INK, 0)
    for e in (-1, 1):
        s.face([at(a, b, .003) for a, b in ((0, z0 + h * .12), (e * .02, z0 + h * .26), (e * .034, z0 + h * .24), (e * .014, z0 + h * .13))], INK, 0)


def hook(s, z, spread):
    for e in (-1, 1):
        s.rod((e * spread, 0, z), (0, 0, -.012), .0022, IRON, 4)


def hung(look, s):
    if look == "a":
        R, n, prof = .155, 11, []
        for i in range(n * 2 + 1):  # ribbed: it bulges between its hoops
            t = -1.22 + 2.44 * i / (n * 2)
            r = R * math.cos(t) * (1.022 if i % 2 else .99)
            prof.append((r, -.25 + R * .92 * math.sin(t)))
        z0, z1 = prof[0][1], prof[-1][1]
        s.lathe(prof, lambda a, z: glow(z, z0, z1), 0, 20)
        for i in range(0, n * 2 + 1, 2):
            r, z = prof[i]
            s.lathe([(r + .002, z - .0016), (r + .002, z + .0016)], BAMBOO, 1, 20)
        for r, z in (prof[0], prof[-1]):
            s.lathe([(r - .004, z - .008), (r + .003, z - .008), (r + .003, z + .008), (r - .004, z + .008)], OAK, 1, 20)
        hook(s, prof[-1][1], prof[-1][0])
        s.rod((0, 0, z0 - .06), (0, 0, z0), .0025, (.35, .04, .03)), s.lathe([(.0, -.13), (.010, -.12), (.006, -.065), (0, -.06)], (.35, .04, .03), 1, 8, (0, 0, z0))
    elif look == "b":
        r, z0, z1 = .105, -.44, -.12
        prof = [(r * (1.0 + .012 * math.sin(i * 2.1)), z0 + (z1 - z0) * i / 8) for i in range(9)]
        s.lathe(prof, lambda a, z: glow(z, z0, z1), 0, 28)
        for z in (z0, z1):
            s.lathe([(r - .010, z - .011), (r + .006, z - .011), (r + .006, z + .011), (r - .010, z + .011), (r - .010, z - .011)], OAK, 1, 28)
        s.lathe([(0, z0), (r - .01, z0)], OAK, 1, 28)
        for i in range(3):
            wheat(s, r, z0 + .045, .23, math.tau * i / 3 - math.pi / 2)
        hook(s, z1, r)
    elif look == "c":
        w, z0, z1 = .085, -.43, -.15
        for i in range(4):
            M = Matrix.Rotation(math.pi / 2 * i, 4, "Z")
            for k in range(6):
                a, b = z0 + (z1 - z0) * k / 6, z0 + (z1 - z0) * (k + 1) / 6
                s.face([M @ Vector(p) for p in ((-w, -w, a), (w, -w, a), (w, -w, b), (-w, -w, b))], [glow(a, z0, z1), glow(a, z0, z1), glow(b, z0, z1), glow(b, z0, z1)], 0)
            s.box((-w - .009, -w - .009, z0 - .022), (-w + .007, -w + .007, z1 + .012), OAK, m=M)
            for z in (z0, z1 - .012):
                s.box((-w, -w - .006, z), (w, -w + .004, z + .012), OAK, m=M)
            s.box((-.003, -w - .004, z0), (.003, -w + .001, z1), OAK, m=M), s.box((-w, -w - .004, z0 + (z1 - z0) * .64), (w, -w + .001, z0 + (z1 - z0) * .64 + .006), OAK, m=M)
            e, t = w + .035, .028
            s.face([M @ Vector(p) for p in ((-e, -e, z1 + .010), (e, -e, z1 + .010), (t, -t, z1 + .085), (-t, -t, z1 + .085))], OAK, 1)
            s.face([M @ Vector(p) for p in ((-e, -e, z1 + .002), (e, -e, z1 + .002), (e, -e, z1 + .010), (-e, -e, z1 + .010))], OAK, 1)
        s.box((-w, -w, z0 - .008), (w, w, z0), OAK), s.box((-.032, -.032, z1 + .083), (.032, .032, z1 + .095), OAK)
        s.face([(-w - .035, -w - .035, z1 + .003), (w + .035, -w - .035, z1 + .003), (w + .035, w + .035, z1 + .003), (-w - .035, w + .035, z1 + .003)], OAK, 1)
        s.rod((0, 0, z1 + .09), (0, 0, -.012), .004, IRON)
    else:
        r, z0, z1, n, m = .085, -.40, -.18, 30, 12
        for i in range(n):  # tin, a pattern of holes let through it
            for k in range(m):
                a, b, u, v = math.tau * i / n, math.tau * (i + 1) / n, z0 + (z1 - z0) * k / m, z0 + (z1 - z0) * (k + 1) / m
                q = lambda t, z, o=0.: ((r + o) * math.cos(t), (r + o) * math.sin(t), z)
                s.face([q(a, u), q(b, u), q(b, v), q(a, v)], IRON, 1, True)
                if 0 < k < m - 1 and abs((i % 6) - 2.5) + abs(k - 5.5) * .55 < 2.9 and (i + k) % 2 == 0:
                    mid, cz, w, h = (a + b) / 2, (u + v) / 2, math.tau / n * .31, (v - u) * .34
                    s.face([q(mid - w, cz, .0015), q(mid, cz - h, .0015), q(mid + w, cz, .0015), q(mid, cz + h, .0015)], tuple(c * 1.25 for c in CREAM), 0)
        s.lathe([(0, z0 - .012), (r + .006, z0 - .012), (r + .006, z0), (r, z0)], IRON, 1, n)
        s.lathe([(r + .008, z1 - .004), (r + .010, z1 + .004), (r * .52, z1 + .065), (r * .30, z1 + .072), (r * .30, z1 + .092), (0, z1 + .10)], IRON, 1, n)
        s.lathe([(.024, 0), (.027, .003), (.024, .006), (.021, .003), (.024, 0)], IRON, 1, 14)
        for i in range(12):
            a, b = math.pi * i / 11, math.pi * (i + 1) / 11
            if i < 11:
                s.rod((.055 * math.cos(a), 0, z1 + .055 + .11 * math.sin(a)), (.055 * math.cos(b), 0, z1 + .055 + .11 * math.sin(b)), .0028, IRON, 5)


def river(look, s):
    raft = lambda w, d: [s.box((-w, -d + 2 * d * i / 4 + .002, -.012), (w, -d + 2 * d * (i + 1) / 4 - .002, .012), tuple(q * rnd.uniform(.85, 1.2) * 1.8 for q in OAK)) for i in range(4)]
    if look == "a":  # a paper cup, open, on a wooden disc
        s.lathe([(0, -.012), (.115, -.012), (.12, .0), (.115, .012), (0, .012)], tuple(q * 2 for q in OAK), 1, 20)
        prof = [(.07, .012), (.093, .05), (.103, .10), (.102, .15), (.094, .19)]
        s.lathe(prof, lambda a, z: glow(z, 0, .19), 0, 24, rough=.008)
        s.lathe([(r - .003, z) for r, z in prof][::-1], lambda a, z: glow(z, 0, .19, 1.1), 0, 24)
        s.lathe([(.0925, .188), (.0965, .188), (.0965, .194), (.0925, .194)], BAMBOO, 1, 24)
    elif look == "b":
        raft(.125, .125)
        s.lathe([(.082 * (1 + .01 * math.sin(i * 2.1)), .014 + .20 * i / 6) for i in range(7)], lambda a, z: glow(z, 0, .22), 0, 24)
        s.lathe([(.075, .208), (.086, .208), (.086, .222), (.075, .222), (.075, .208)], OAK, 1, 24), s.lathe([(.075, .012), (.086, .012), (.086, .024), (.075, .024)], OAK, 1, 24)
        for i in range(3):
            wheat(s, .082, .035, .155, math.tau * i / 3 - math.pi / 2)
    elif look == "c":
        raft(.12, .12)
        w, h = .078, .19
        for i in range(4):
            M = Matrix.Rotation(math.pi / 2 * i, 4, "Z")
            for k in range(5):
                a, b = .012 + h * k / 5, .012 + h * (k + 1) / 5
                s.face([M @ Vector(p) for p in ((-w, -w, a), (w, -w, a), (w, -w, b), (-w, -w, b))], [glow(a, 0, .2), glow(a, 0, .2), glow(b, 0, .2), glow(b, 0, .2)], 0)
            s.box((-w - .006, -w - .006, .012), (-w + .005, -w + .005, h + .02), OAK, m=M), s.box((-w, -w - .004, h), (w, -w + .003, h + .012), OAK, m=M)
    else:  # a clay saucer with a tin shade
        clay = (.34, .13, .06)
        s.lathe([(0, -.03), (.06, -.03), (.115, .0), (.13, .03), (.122, .03), (.10, .006), (0, -.01)], clay, 1, 24)
        n = 24
        for i in range(n):
            for k in range(7):
                a, b, u, v, r = math.tau * i / n, math.tau * (i + 1) / n, .01 + .02 * k, .03 + .02 * k, .078
                q = lambda t, z, o=0.: ((r + o) * math.cos(t), (r + o) * math.sin(t), z)
                s.face([q(a, u), q(b, u), q(b, v), q(a, v)], IRON, 1, True)
                if 0 < k < 6 and (i + k) % 2 == 0:
                    mid, cz, w, h = (a + b) / 2, (u + v) / 2, math.tau / n * .3, .0068
                    s.face([q(mid - w, cz, .0015), q(mid, cz - h, .0015), q(mid + w, cz, .0015), q(mid, cz + h, .0015)], tuple(c * 1.25 for c in CREAM), 0)
        s.lathe([(.0, .03), (.012, .03), (.012, .075), (0, .075)], CREAM, 0, 8)


def material(name, lit=0.):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    n, l = m.node_tree.nodes, m.node_tree.links
    b = n["Principled BSDF"]
    c = n.new("ShaderNodeVertexColor")
    c.layer_name = "Color"
    l.new(c.outputs[0], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = .85 if name.startswith("Paper") else .65
    if name.startswith("Paper") and lit > 0:
        g = n.new("ShaderNodeMix")
        g.data_type, g.blend_type = "RGBA", "MULTIPLY"
        g.inputs[0].default_value = 1
        g.inputs[7].default_value = (1.0, .52, .17, 1)
        l.new(c.outputs[0], g.inputs[6]), l.new(g.outputs[2], b.inputs["Emission Color"])
        b.inputs["Emission Strength"].default_value = lit
    return m


def export():
    os.makedirs(OUT, exist_ok=True)
    for look in "a":  # (the others only for the page)
        for kind, draw in (("hung", hung), ("river", river)):
            bpy.ops.wm.read_factory_settings(use_empty=True)
            s = Piece("Lantern")
            draw(look, s)
            o = s.done([material("Paper"), material("Frame")])
            path = os.path.join(OUT, f"{kind}_{look}.glb")
            bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, export_apply=True, export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_animations=False)
            print("LANTERN", path, sum(len(p.vertices) - 2 for p in o.data.polygons))


def shot(out, look, W, H, spp):
    """A string of them at dusk over the water, lit, some afloat; one near by, unlit, as they hang by day."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    lit, day, frame = material("Paper", 2.6), material("PaperDay"), material("Frame")
    H_, R_ = Piece("H"), Piece("R")
    hung(look, H_), river(look, R_)
    ho, ro = H_.done([lit, frame]), R_.done([lit, frame])
    dark = ho.copy()
    dark.data = ho.data.copy()
    dark.data.materials[0] = day
    sc.collection.objects.link(dark)

    def put(src, at, turn=0., tilt=0.):
        o = src.copy()
        o.location, o.rotation_euler = at, (tilt, tilt * .6, turn)
        sc.collection.objects.link(o)
        return o

    def point(at, e, r=.05):
        p = bpy.data.objects.new("p", bpy.data.lights.new("p", "POINT"))
        p.data.energy, p.data.color, p.data.shadow_soft_size, p.location = e, (1, .55, .22), r, at
        sc.collection.objects.link(p)
    cord = Piece("Cord")
    line = lambda t, x0, x1, y0, y1, z, sag: Vector((x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, z - sag * 4 * t * (1 - t)))
    for x0, x1, y0, y1, z, sag, n in ((-1.75, 1.9, .15, .7, 1.62, .20, 7), (-3.6, 3.8, 3.4, 2.9, 2.25, .38, 11)):
        P = [line(i / 40, x0, x1, y0, y1, z, sag) for i in range(41)]
        for a, b in zip(P, P[1:]):
            cord.rod(a, b, .004, (.08, .06, .04), 5)
        for i in range(n):
            p = line((i + .5) / n, x0, x1, y0, y1, z, sag)
            put(ho, p, rnd.uniform(-.5, .5) + (0 if look != "c" else .3)), point(p + Vector((0, -.22, -.3)), 1.6)
    cord.done([lit, frame])
    for x, y in ((-1.15, .15), (-.55, .75), (.15, .25), (.62, 1.15), (1.35, .55), (-1.7, 1.5), (-.2, 1.9), (1.0, 2.3), (2.2, 1.7), (-2.6, 2.7), (-1.0, 3.3), (.5, 3.9), (2.9, 3.4)):
        put(ro, (x, y, .0), rnd.uniform(0, 6), rnd.uniform(-.05, .05)), point((x, y, .32), .55)
    ho.location, ro.location, dark.location = (0, 0, -50), (0, 0, -50), (-1.02, -1.55, 1.44)
    dark.rotation_euler.z = .3
    me = bpy.data.meshes.new("water")
    me.from_pydata([(-60, -8, 0), (60, -8, 0), (60, 90, 0), (-60, 90, 0)], [], [(0, 1, 2, 3)])
    w = bpy.data.materials.new("water")
    w.use_nodes = True
    n, l = w.node_tree.nodes, w.node_tree.links
    b = n["Principled BSDF"]
    b.inputs["Base Color"].default_value, b.inputs["Roughness"].default_value = (.012, .028, .034, 1), .06
    t, bump, co = n.new("ShaderNodeTexNoise"), n.new("ShaderNodeBump"), n.new("ShaderNodeTexCoord")
    t.inputs["Scale"].default_value, t.inputs["Detail"].default_value, bump.inputs["Strength"].default_value, bump.inputs["Distance"].default_value = 3.2, 3, .22, .05
    l.new(co.outputs["Object"], t.inputs["Vector"]), l.new(t.outputs[0], bump.inputs["Height"]), l.new(bump.outputs[0], b.inputs["Normal"])
    me.materials.append(w)
    sc.collection.objects.link(bpy.data.objects.new("water", me))
    hills = Piece("Hills")
    for y, h, c in ((26, 4.6, (.020, .030, .040)), (17, 2.3, (.012, .020, .022))):
        x = [(-40 + i * 2, h * (.55 + .28 * math.sin(i * .5 + y) + .17 * math.sin(i * 1.3 + y * 2))) for i in range(41)]
        for (a, p), (b_, q) in zip(x, x[1:]):
            hills.face([(a, y, 0), (b_, y, 0), (b_, y, q), (a, y, p)], c, 1)
    hills.done([lit, frame])
    wo = bpy.data.worlds.new("w")
    sc.world = wo
    wo.use_nodes = True
    n, l = wo.node_tree.nodes, wo.node_tree.links
    co, sep, ramp = n.new("ShaderNodeTexCoord"), n.new("ShaderNodeSeparateXYZ"), n.new("ShaderNodeValToRGB")
    e = ramp.color_ramp.elements
    e[0].position, e[0].color, e[1].position, e[1].color = 0.0, (.42, .19, .13, 1), .55, (.035, .055, .14, 1)
    e.new(.16).color = (.20, .13, .20, 1)
    l.new(co.outputs["Generated"], sep.inputs[0]), l.new(sep.outputs[2], ramp.inputs[0]), l.new(ramp.outputs[0], n["Background"].inputs[0])
    n["Background"].inputs[1].default_value = .75
    key = bpy.data.objects.new("k", bpy.data.lights.new("k", "AREA"))
    key.data.energy, key.data.size, key.data.color, key.location = 9, 1.2, (.80, .86, 1), (-2.0, -3.0, 2.6)
    key.rotation_euler = (dark.location - Vector((0, 0, .3)) - key.location).to_track_quat("-Z", "Y").to_euler()
    sc.collection.objects.link(key)
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    cam.data.lens, cam.location = 34, (.05, -3.3, 1.22)
    cam.rotation_euler = (Vector((.05, .8, .82)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.collection.objects.link(cam)
    sc.camera, sc.render.engine = cam, "CYCLES"
    sc.cycles.samples, sc.cycles.use_denoising = spp, True
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.exposure = .35
    sc.render.resolution_x, sc.render.resolution_y, sc.render.filepath = W, H, out
    sc.render.image_settings.file_format, sc.render.image_settings.quality = "JPEG", 90
    bpy.ops.render.render(write_still=True)


args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
if args and args[0] == "--shot":
    shot(args[1], args[2], *map(int, args[3:6]))
else:
    export()
