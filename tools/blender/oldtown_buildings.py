"""The old town's eight upgradable buildings (plans/old-town.md, phase 6): the house kit's walls, roofs
and flowers (oldtown_kit.py) round rooms you can walk into, furnished from kit_buildings.py.

    blender -b -P tools/blender/oldtown_buildings.py -- [name ...]      writes models/village/town_<name>.gltf
    blender -b -P tools/blender/oldtown_buildings.py -- --preview OUT.png W H SAMPLES NAME TIER [CAMERA]

Every building stands from the start: its walls, stair and floors are the same in every tier. Tier 1
is faded and hardly furnished, 2 mended, 3 loved, 4 (home, smithy, tavern) that and more. Building
swaps the standing pieces in the dust and pops the rest up (OldTownLook.STANDING).

Frames are kit_buildings': the front (door) faces -Y, the room is hw x hd metres either side of its
middle, which stands `cy` back from the building's own. Walls are T thick, outside the room.
"""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from mathutils import Matrix, Vector
import oldtown_kit as ok
from oldtown_kit import (win, door, CORAL, CREAM, ROSE, OCHRE, SAND, SIENNA, STRAW, GREEN, BLUE, BROWN, RED, PINK, IVY, DRY, IRON, RUST, PITCH, WEAR)

T = ok.REVEAL
LIME = (.74, .68, .56)  # the rooms' own paint
kb = mv = None  # (kit_buildings and make_village: they read the command line, so __main__ loads them)


def leaf(x, w=1.2, h=2.35, **k):
    """A door that opens: flush with the floor, its leaf a piece of its own."""
    return dict(x=x, z=.02, w=w, h=h, arch=True, door=True, leaf=True, **k)


class Shell(ok.House):
    """A kit house with a room in it. Its spec has besides: hw, hd (the room), left / right [(y, z, h)]
    windows down the sides, storeys (1 or 2 walk-in ones, 3 m each), hole (x0, y0, x1, y1) for the
    stair, stone (a flagged floor), room (a one-storey room's height, 3 m else), arched and sw (the side
    windows' shape and width), extra(shell): anything more."""
    beam = ok.Hall.beam

    def __init__(s, name, spec, tier, tag=None):
        s.tag, s.tier = tag or "T%d" % tier, tier
        super().__init__(name, spec, min(tier, 3))

    def side(s, i):
        d = s.o["d"]
        k = dict(arch=True, shut=False) if s.o.get("arched") else {}  # (a chapel's)
        return [{**win(d / 2 - y if i == 0 else y + d / 2, z, s.o.get("sw", .95), h), **k} for y, z, h in s.o["left" if i == 0 else "right"]]

    def build(s):
        super().build()
        o = s.o
        if o.get("closed"):
            return s.more()
        w, d = o["w"], o["d"]
        s.inner(w, o["front"], lambda x, y, z: (x, y, z), 40)
        s.inner(w, o.get("back", []), lambda x, y, z: (w - x, d - y, z), 50)
        s.inner(d, s.side(0), lambda x, y, z: (y, d - x, z), 60)
        s.inner(d, s.side(1), lambda x, y, z: (w - y, x, z), 70)
        for p in o["front"]:
            if p.get("door"):  # its threshold
                s.stone(p["x"] - p["w"] / 2 + .002, -.03, -.05, p["x"] + p["w"] / 2 - .002, T + .03, .03, (.95, .92, .86), skip="d")
        n = o.get("storeys", 1)
        hole = o.get("hole")
        s.floor(.012, None, o.get("stone"))
        for i in range(1, n + 1):
            h = hole if i < n else None
            if i < n:
                s.floor(3.0 * i + .012, h)
            s.ceiling(3.0 * i - .13 if i < n else o.get("room", 3.0 * i), h)
        if hole and n > 1:  # a rail round the stairwell, open at the stair's head
            x0, y0, x1, y1 = [v + q for v, q in zip(hole, (w / 2, d / 2) * 2)]
            for a, b in (((x1, y0), (x1, y1)), ((x0, y0), (x1, y0))):
                L = math.dist(a, b)
                k = max(1, round(L / .9))
                for j in range(k + 1):
                    q = [u + (v - u) * j / k for u, v in zip(a, b)]
                    s.m("Rail", "ot_wood").box(q[0] - .035, q[1] - .035, 3.0, q[0] + .035, q[1] + .035, 3.92, (.40, .26, .16))
                for z in (3.45, 3.92):
                    s.m("Rail", "ot_wood").box(min(a[0], b[0]) - .03, min(a[1], b[1]) - .03, z, max(a[0], b[0]) + .03, max(a[1], b[1]) + .03, z + .06, (.42, .28, .17))
        s.more()

    def more(s):
        if s.o.get("extra"):
            s.o["extra"](s)

    def inner(s, w, holes, at, uo):
        """The wall's inside: the same openings, limewashed."""
        P, top = s.m("Inner", "ot_plaster"), s.o.get("room", 3.0 * s.o.get("storeys", 1)) + .02
        k = dict(col=(*LIME, {1: .55, 2: .15, 3: .0}[s.t]), uv2=(top + 3, s.seed + .3))
        put = lambda q: P.poly([at(v[0], T, v[1]) for v in q][::-1], uv=[(v[0] + uo, v[1]) for v in q][::-1], **k)
        holes = [h for h in holes if h["z"] < top]
        xs = sorted({0, w, *[v for o in holes for v in (o["x"] - o["w"] / 2, o["x"] + o["w"] / 2)]})
        zs = sorted({0, top, *[v for o in holes for v in (o["z"], min(top, o["z"] + o["h"]))]})
        hit = lambda x, z: any(abs(x - o["x"]) < o["w"] / 2 and o["z"] < z < o["z"] + o["h"] for o in holes)
        for z0, z1 in zip(zs, zs[1:]):
            i = 0
            while i < len(xs) - 1:
                n = i
                while n < len(xs) - 1 and not hit((xs[n] + xs[n + 1]) / 2, (z0 + z1) / 2):
                    n += 1
                if n > i:
                    put([(xs[i], z0), (xs[n], z0), (xs[n], z1), (xs[i], z1)])
                i = max(n, i + 1)
        for o in holes:
            if o.get("arch"):
                l, r, t = o["x"] - o["w"] / 2, o["x"] + o["w"] / 2, o["z"] + o["h"]
                a = ok.arch(o["x"], o["z"], o["w"], o["h"], rise=o.get("rise"))
                for part, cor in ((a[:5], (r, t)), (a[4:], (l, t))):
                    for p, q in zip(part, part[1:]):
                        put([p, cor, q])

    def floor(s, z, hole, stone=False):
        w, d, e = s.o["w"], s.o["d"], T - .1
        F = s.m("Floor", "ot_stone" if stone else "ot_wood")
        c = (.62, .59, .54) if stone else {1: (.52, .44, .37), 2: (.62, .43, .29), 3: (.66, .44, .28)}[s.t]
        for x0, y0, x1, y1 in s.around(e, e, w - e, d - e, hole):
            F.poly([(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)], c, [(p, q) for p, q in ((y0, x0), (y0, x1), (y1, x1), (y1, x0))])
        if hole:
            x0, y0, x1, y1 = [v + q for v, q in zip(hole, (w / 2, d / 2) * 2)]
            for a, b in (((x0, y0), (x1, y0)), ((x1, y0), (x1, y1)), ((x1, y1), (x0, y1))):  # its cut edge
                F.poly([(*a, z), (*b, z), (*b, z - .15), (*a, z - .15)], c)
                F.poly([(*b, z), (*a, z), (*a, z - .15), (*b, z - .15)], c)

    def around(s, x0, y0, x1, y1, hole):
        if not hole:
            return [(x0, y0, x1, y1)]
        a, b, c, d = [v + q for v, q in zip(hole, (s.o["w"] / 2, s.o["d"] / 2) * 2)]
        return [r for r in ((x0, y0, x1, b), (x0, d, x1, y1), (x0, b, a, d), (c, b, x1, d)) if r[2] - r[0] > .02 and r[3] - r[1] > .02]

    def ceiling(s, z, hole):
        w, d, e = s.o["w"], s.o["d"], T - .1
        C = s.m("Ceiling", "ot_wood")
        for x0, y0, x1, y1 in s.around(e, e, w - e, d - e, hole):
            C.poly([(x0, y1, z), (x1, y1, z), (x1, y0, z), (x0, y0, z)], (.50, .38, .28), [(y1, x0), (y1, x1), (y0, x1), (y0, x0)])
        n = round((d - 2 * T) / 1.0)
        for i in range(n):  # joists
            y = T + (d - 2 * T) * (i + .5) / n
            x0, x1 = T - .05, w - T + .05
            if hole and hole[1] - .1 < y - d / 2 < hole[3] + .1:
                x0 = hole[2] + w / 2 if hole[0] < 0 else x0
            C.box(x0, y - .06, z - .13, x1, y + .06, z, (.36, .23, .14), skip="ulr")

    def opening(s, o, back=False):
        if o.get("open"):
            return
        if not o.get("leaf") or s.o.get("closed"):
            super().opening(o, back)
            if o.get("door"):
                return
            l, r, b, t = o["x"] - o["w"] / 2, o["x"] + o["w"] / 2, o["z"], o["z"] + o["h"]
            s.m("Daylight", "WindowGlass").poly([(r, .153, b), (l, .153, b), (l, .153, t), (r, .153, t)])
            W, f, c = s.m("Wood", "ot_wood"), .055, (.42, .24, .14)
            for q in ((l, b, l + f, t), (r - f, b, r, t), (l, b, r, b + f), (l, t - f, r, t), (o["x"] - .025, b, o["x"] + .025, t)):
                W.box(q[0], .154, q[1], q[2], .185, q[3], c, skip="f")
            return
        X, Z, w, h = o["x"], o["z"], o["w"], o["h"]
        D, n, spring = s.m("Door", "ot_wood"), 6, Z + h - o.get("rise", w / 2)
        top = lambda x: spring + o.get("rise", w / 2) * math.sqrt(max(0, 1 - ((x - X) / (w / 2)) ** 2)) + .01
        for i in range(n):
            a, b = X - w / 2 + w * i / n + .003, X - w / 2 + w * (i + 1) / n - .003
            c = tuple(q * k for q, k in zip((.52, .43, .37) if s.t == 1 else (.40, .17, .085), s.tone(.16)))
            m = (a + b) / 2
            P = [(a, Z), (b, Z), (b, top(b)), (m, top(m)), (a, top(a))]
            for y, q in ((.13, P), (.185, P[::-1])):
                D.poly([(u, y, v) for u, v in q], c)
            for p, q in ((P[1], P[2]), (P[4], P[0])):
                D.poly([(p[0], .13, p[1]), (p[0], .185, p[1]), (q[0], .185, q[1]), (q[0], .13, q[1])], c)
        ic = (.10, .055, .035) if s.t == 1 else (.035, .03, .03)
        for z in (.35, 1.45):  # the straps and the ring, on both faces
            for y0, y1 in ((.115, .13), (.185, .20)):
                D.box(X - w / 2 + .1, y0, Z + z, X + w / 2 - .02, y1, Z + z + .05, ic)
        for y0, y1 in ((.09, .13), (.185, .225)):
            D.box(X - w * .37, y0, Z + 1.0, X - w * .33, y1, Z + 1.13, ic)
        s.hinge = (X + w / 2 - s.o["w"] / 2, .185 - s.o["d"] / 2, 0)

    def objects(s, cy=0.):
        out = super().objects()
        for o in out:
            piece = o.name.split("_Kit", 1)[1]
            at = Vector((0, 0, 0))
            if piece.startswith("Door"):
                at = Vector(s.hinge)
            elif any(piece.startswith(p) for p in ("Shutter", "Plants", "Iron", "Curtain", "Pot", "Cloth")):  # (they pop up from their own middle)
                at = sum((Vector(c) for c in o.bound_box), Vector()) / 8
            o.data.transform(Matrix.Translation(-at))
            o.location = at + Vector((0, cy, 0))
        return out


# --- the eight ------------------------------------------------------------------------------------

def spec(hw, hd, front, back=(), **k):
    """A shell's spec from the room's size; openings' x in the room's own frame (0 its middle)."""
    w = 2 * (hw + T)
    mid = lambda ops, f=1: [{**o, "x": f * o["x"] + w / 2} for o in ops]
    k = {**k}
    for key in ("lamp", "sign"):
        if key in k:
            k[key] += w / 2
    for key in ("balcony", "awning"):
        if key in k:
            k[key] = (k[key][0] + w / 2, k[key][1] + w / 2, *k[key][2:])
    if "vine" in k:
        k["vine"] = (k["vine"][0] + w / 2, k["vine"][1])
    k["pots"] = [(x + w / 2, c) for x, c in k.get("pots", [])]
    if k.get("chimney"):
        k["chimney"] = (k["chimney"][0] + w / 2, k["chimney"][1] + hd + T)
    return dict(w=w, d=2 * (hd + T), front=mid(front), back=mid(back, -1), **{"left": [], "right": [], **k})


def smoke(k, t, sp, cy):
    if sp.get("chimney"):
        x, y = sp["chimney"]
        k.empty("Smoke", (x - sp["w"] / 2, y - sp["d"] / 2 + cy, sum(sp["floors"]) + min(y, sp["d"] - y) * PITCH + 1.6))


def doorway(k, x, hd):
    kb.marker(k, "Doorway", x, -hd + .9, 0, (0, 1))


STAIR = (-3.0, -2.0, -1.0, 2.0)
S2, W2 = 3.95, 1.3  # the upper windows' sill and height


def stair(k):
    """The kit's stair up the left wall of a 6 x 8 m house."""
    kb.place(k, "Stair_Interior_Solid", (-2.1, -2.35, 0), 0)
    kb.marker(k, "Stair0", -2.1, -3.0, 0, (0, 1))
    kb.marker(k, "Stair1", -2.1, 2.3, 3.0, (0, 1))


# --- furniture in the kit's own wood and stone (in place of make_village's painted boxes) -----------

def piece(k, base, mat, draw):
    """A loose piece of kit wood, stone or plaster: draw(mesh) fills it, in the building's frame."""
    m = ok.Mesh(k.rng)
    draw(m)
    lo = [min(v[i] for v in m.v) for i in range(3)]
    hi = [max(v[i] for v in m.v) for i in range(3)]
    at = Vector(((lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, lo[2]))
    name = k.name("Kit" + base)
    me = bpy.data.meshes.new(name)
    me.from_pydata([Vector(v) - at for v in m.v], [], m.f)
    uv, uv2 = me.uv_layers.new(name="UVMap"), me.uv_layers.new(name="UV2") if mat == "ot_plaster" else None
    ca = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    for p, c, u, u2 in zip(me.polygons, m.c, m.uv, m.uv2):
        for li, q in zip(p.loop_indices, u):
            uv.data[li].uv, ca.data[li].color = q, c
            if uv2:
                uv2.data[li].uv = u2
    me.materials.append(ok.material(mat))
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    ob.location = at
    return ob


def shade(m, k=.12):
    v = m.rnd.uniform(1 - k, 1 + k)
    return (v, v * .98, v * .94)


def courses(m, x0, y0, z0, x1, y1, z1, along="x"):
    """A block of masonry, laid in courses of stones running `along` it."""
    z, i = z0, 0
    while z < z1 - .04:
        h = m.rnd.uniform(.17, .25)
        h = z1 - z if z1 - z - h < .1 else h
        a, end = (x0, x1) if along == "x" else (y0, y1)
        while a < end - .03:
            b = m.rnd.uniform(.24, .46)
            b = end - a if end - a - b < .14 else b
            j = m.rnd.uniform(0, .018)
            q = (a + .004, y0 + j, a + b - .004, y1 - j) if along == "x" else (x0 + j, a + .004, x1 - j, a + b - .004)
            m.box(q[0], q[1], z + .004, q[2], q[3], z + h - .004, shade(m), jit=.006)
            a += b
        z, i = z + h, i + 1


def chimneypiece(k, x, y, facing, width=1.7, depth=.62, z=0., top=2.99, base="Hearth"):
    """A stone fireplace, its back at depth/2 behind (x, y), opening toward `facing`."""
    f = kb.VEC[facing]
    turn = lambda ob: ob
    M = Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.atan2(f[0], -f[1]), 4, "Z")  # (drawn facing -y)

    def draw(m):
        w, d, o = width / 2, depth / 2, width / 2 - .34
        for e in (-1, 1):
            a, b = sorted((e * o, e * w))
            courses(m, a, -d, 0, b, d, 1.12)
        courses(m, -w, -d - .03, 1.12, w, d, 1.36)
        for e in (-1, 1):  # the mortar behind the stones' joints
            a, b = sorted((e * (o + .02), e * (w - .02)))
            m.box(a, -d + .03, 0, b, d, 1.12, (.62, .57, .50))
        m.box(-w + .02, -d + .02, 1.13, w - .02, d, 1.35, (.62, .57, .50))
        m.box(-o, d - .12, 0, o, d - .02, 1.12, (.16, .13, .11))
        m.box(-w - .1, -d - .42, 0, w + .1, -d + .02, .07, (.80, .77, .72), jit=.006)
        zz = 1.36
        while zz < top - .02:  # the breast, drawing in to the flue
            h = min(.3, top - zz)
            q = min(1, (zz - 1.36) / 1.1)
            ww, dd = w * (1 - .38 * q), d * (1 - .1 * q)
            m.box(-ww + .02, d - 2 * dd + .03, zz, ww - .02, d, zz + h, (.62, .57, .50))
            courses(m, -ww, d - 2 * dd, zz, ww, d, zz + h)
            zz += h
        m.v = [tuple(M @ Vector(v)) for v in m.v]
    return piece(k, base, "ot_stone", draw)


def drop(names, since):
    for o in set(bpy.data.objects) - since:
        if any(n in o.name for n in names):
            bpy.data.objects.remove(o, do_unlink=True)


def hearth(k, x, y, z=0., facing="-y"):
    d = kb.VEC[facing]
    chimneypiece(k, x, y, facing, z=z)
    k.fire((x + d[0] * .02, y + d[1] * .02, z + .02))
    k.empty("Hearthfire", (x, y, z + .4))


def tavern_fireplace(k):
    since = set(bpy.data.objects)
    TAVERN_FIRE(k)
    drop(("Hearth", "Jamb", "Mantel", "Breast", "FireBack", "Chimney", "Smoke"), since)
    chimneypiece(k, mv.TAVERN_W - .33, .6, "-x", width=1.9)


def forge(k, y, top, wide=1.0):
    """The forge: a stone hearth at waist height, a tiled hood on corbels, coals."""
    since = set(bpy.data.objects)
    FORGE(k, y, top, wide)
    drop(("_Forge", "_Hood", "_Chimney"), since)
    w = .85 * wide

    def draw(m):
        m.box(-w + .02, y - .48, 0, w - .02, y + .5, .77, (.62, .57, .50))
        courses(m, -w, y - .5, 0, w, y + .5, .78)
        m.box(-w - .05, y - .55, .78, w + .05, y + .5, .9, (.86, .83, .77), jit=.004)
        courses(m, -w, y + .3, .9, w, y + .5, 1.75)
        for e in (-1, 1):
            m.box(e * w - .12, y - .42, 1.62, e * w + .12, y + .5, 1.8, shade(m))
    piece(k, "Forge", "ot_stone", draw)

    def hood(m):
        z0, z1 = 1.8, 2.99
        a = [(-w - .1, y - .48), (w + .1, y - .48), (w + .1, y + .5), (-w - .1, y + .5)]
        b = [(-.32, y - .05), (.32, y - .05), (.32, y + .5), (-.32, y + .5)]
        for i in range(4):
            j = (i + 1) % 4
            q = [(*a[i], z0), (*a[j], z0), (*b[j], z1), (*b[i], z1)]
            m.poly(q, (.66, .56, .44, .3), [(v[0] + v[1], v[2]) for v in q], (4.5, .4))
        m.poly([(*p, z0) for p in a[::-1]], (.10, .085, .07, 0), None, (4.5, .4))
    piece(k, "Hood", "ot_plaster", hood)
    return top


WOODS = [(1.0, .70, .46), (.88, .60, .38), (1.1, .78, .52)]


def plank_table(k, x, y, w, d, h=.80):
    def draw(m):
        n = max(3, round(d / .2))
        for i in range(n):
            a = y - d / 2 + d * i / n
            m.box(x - w / 2, a + .004, h - .05, x + w / 2, a + d / n - .004, h, m.rnd.choice(WOODS), jit=.003)
        for sx in (-1, 1):
            for sy in (-1, 1):
                px, py = x + sx * (w / 2 - .1), y + sy * (d / 2 - .1)
                m.box(px - .04, py - .04, 0, px + .04, py + .04, h - .05, WOODS[1])
            m.box(x + sx * (w / 2 - .1) - .025, y - d / 2 + .1, h - .17, x + sx * (w / 2 - .1) + .025, y + d / 2 - .1, h - .05, WOODS[1])
        m.box(x - w / 2 + .1, y - .03, h - .15, x + w / 2 - .1, y + .03, h - .05, WOODS[1])
    piece(k, "Table", "ot_wood", draw)


def stool_at(k, x, y, high=.48):
    for o in kb.prop(k, "Stool", x, y):
        o.scale = (.9, .9, high / .58)


def tavern_table(k, x, y, seats, prefix, w=1.1, d=.8):
    plank_table(k, x, y, w, d)
    kb.prop(k, "Mug", x - .2, y + .1, .80)
    kb.prop(k, "Mug", x + .25, y - .12, .80, facing="+x")
    kb.prop(k, "Candle_1", x, y, .80)
    for i, side in enumerate(seats):
        e = -1 if side[1] == "-" else 1
        at, face = ((x + e * (w / 2 + .28), y), (-e, 0)) if side[0] == "x" else ((x, y + e * (d / 2 + .28)), (0, -e))
        stool_at(k, *at)
        mv.mark("%s_%s%d" % (k.prefix, prefix, i + 1), (*at, mv.TAVERN_FLOOR), face)


def tavern_bar(k, tier):
    """make_village's bar, its marks and measures, in planks, with real barrels and bottles."""
    x0, x1, y = -3.6, -.6, 2.0

    def draw(m):
        n = 14
        for i in range(n):
            a = x0 + (x1 - x0) * i / n
            m.box(a + .003, y - .28, .02, a + (x1 - x0) / n - .003, y - .22, 1.02, m.rnd.choice(WOODS[:2]))
        m.box(x1 - .06, y - .28, .02, x1, y + .3, 1.02, WOODS[1])
        for i in range(3):
            m.box(x0 - .02, y - .34 + i * .225, 1.02, x1 + .06, y - .34 + (i + 1) * .225 - .004, 1.09, WOODS[2])
        m.box(x0, y - .32, .10, x1, y - .27, .18, (.36, .23, .14))
        for z in (1.4, 2.0):
            m.box(-3.5, 3.12, z - .02, -.7, 3.42, z + .025, WOODS[1])
            for x in (-3.3, -2.1, -.9):
                m.box(x - .03, 3.16, z - .2, x + .03, 3.42, z - .02, (.36, .23, .14))
    piece(k, "Bar", "ot_wood", draw)
    for z in (1.4, 2.0):
        for i in range(7):
            kb.prop(k, ("Bottle_1", "SmallBottles_1", "Bottle_1", "Chalice")[(i + int(z * 10)) % 4] if tier > 2 or i % 2 else "Mug", -3.3 + i * .4, 3.27, z + .025)
    for o in kb.prop(k, "Barrel_Holder", .15, 3.0):
        o.scale = (.8, .8, .8)
    if tier > 2:
        kb.prop(k, "Barrel", -.15 - .1, 2.45)
    for i in range(4):
        kb.prop(k, "Mug", -3.3 + i * .25, y + .1, 1.09)
    for n, x in enumerate((-3.0, -2.1, -1.2)):
        stool_at(k, x, y - .75, .72)
        mv.mark("%s_SeatBar%d" % (k.prefix, n + 1), (x, y - .75, mv.TAVERN_FLOOR + .24), (0, 1))
    mv.mark("%s_Stand1" % k.prefix, (-.25, 1.35, mv.TAVERN_FLOOR), (-1, .4))


def tavern_dice(k, tier):
    since = set(bpy.data.objects)
    DICE(k, tier)
    drop(("Table", "Stool"), since)
    plank_table(k, 2.6, -2.0, .8, .8, .815)
    stool_at(k, 1.95, -2.0), stool_at(k, 3.25, -2.0)


def cafe_table(k, x, y):
    plank_table(k, x, y, .62, .62, .74)
    kb.prop(k, "Mug", x + .1, y, .74)


def cafe_stool(k, x, y, seat_name, facing):
    stool_at(k, x, y)
    mv.mark(seat_name, (x, y, 0), facing)


def baker(t):
    k = bakery(t)
    doorway(k, 0, 4)
    stair(k)
    kb.prop(k, "Bag", -2.4, 3.3)
    kb.look(k, "Flour", -2.4, 3.3, .5)
    z = 3.0
    kb.bed(k, 1.9, 2.55, z)
    kb.chair(k, "Seat1", .6, -2.3, z)
    kb.prop(k, "Table_Large", 1.4, -1.6, z, facing="+x")
    if t > 1:
        kb.prop(k, "Nightstand_Shelf", .55, 3.65, z)
        kb.prop(k, "Bookcase_2", -.5, 3.65, z)
        kb.look(k, "Recipes", -.5, 3.5, z + 1.4)
        kb.chair(k, "Seat2", .6, -.9, z)
        kb.chandelier(k, .6, 0, z, 3)
    return k


BREAD = ("ore.copper_dark", "ore.copper_dark", "ore.copper_dark")  # a crust (the wood swatches turn to planks in the game)


def round_loaves(k, x, y, z, n, spread=.3):
    """Loaves in a row, round and slashed (in place of make_village's faceted ones)."""
    import bmesh
    for i in range(n):
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=3, radius=1)
        for v in bm.verts:
            cut = max(0, 1 - abs((v.co.x * 2.2 + 3.5) % .9 - .45) / .12) if v.co.z > .55 else 0
            v.co = (v.co.x * .17, v.co.y * .10, max(-.35, v.co.z) * .085 - cut * .010)
        k.add("Bread", bm, BREAD, (x + (i - (n - 1) / 2) * spread, y, z + .035), (0, 0, k.rng.uniform(-.5, .5)))


def oven(s, big):
    """Her oven: a stone hearth, a limewashed dome over it, its flue up to the ceiling."""
    x, y, r = 1.6 + s.o["w"] / 2, 2.95 + s.o["d"] / 2, .95 if big else .72
    x0, x1, y0, y1 = x - r - .1, x + r + .1, y - r, s.o["d"] - T
    z = 0
    while z < .8:
        a = x0
        while a < x1 - .05:
            b = min(s.rnd.uniform(.3, .55), x1 - a)
            s.stone(a + .006, y0, z + .006, a + b - .006, y0 + .2, z + .264, s.tone(), jit=.01)
            a += b
        z += .27
    s.stone(x0 + .01, y0 + .06, 0, x1 - .01, y1, .81, (.8, .78, .74))
    s.stone(x0 - .05, y0 - .08, .81, x1 + .05, y1, .90, (1, .97, .9))
    P, n, m = s.m("Inner", "ot_plaster"), 20, 7
    at = lambda i, j: (x + r * math.cos(2 * math.pi * i / n) * math.cos(math.pi / 2 * j / m), y + .1 + r * .95 * math.sin(2 * math.pi * i / n) * math.cos(math.pi / 2 * j / m), .9 + .8 * r * math.sin(math.pi / 2 * j / m))
    for j in range(m):
        for i in range(n):
            q = [at(i, j), at(i + 1, j), at(i + 1, j + 1), at(i, j + 1)]
            P.poly(q if j < m - 1 else q[:3], (.70, .52, .38, .12), [(v[0] + v[1], v[2]) for v in (q if j < m - 1 else q[:3])], (8, s.seed))
    fy = y + .1 - r * .95 - .06  # its mouth: a stone arch, dark within, embers when it's lit
    f = {"x": x, "z": .9, "w": .62, "h": .46}
    a = ok.arch(f["x"], f["z"], f["w"], f["h"])
    s.m("Mouth", "ot_paint").poly([(p, fy - .012, q) for p, q in a[::-1]] , (.012, .010, .009))
    for i in range(9):
        t0, t1 = math.pi * i / 9 + .02, math.pi * (i + 1) / 9 - .02
        p = lambda q, v, t: (x + q * math.cos(t), v, .9 + .15 + q * math.sin(t))
        c, S_ = s.tone(), s.m("Stone", "ot_stone")
        S_.poly([p(.31, fy - .06, t1), p(.31, fy - .06, t0), p(.46, fy - .06, t0), p(.46, fy - .06, t1)], c)
        S_.poly([p(.46, fy - .06, t0), p(.46, fy + .45, t0), p(.46, fy + .45, t1), p(.46, fy - .06, t1)], c)
        S_.poly([p(.31, fy - .06, t0), p(.31, fy - .06, t1), p(.31, fy, t1), p(.31, fy, t0)], c)
    for e in (-1, 1):
        u, v = sorted((x + e * .31, x + e * .46))
        s.stone(u, fy - .06, .9, v, fy + .4, 1.05, s.tone())
    k = mv.Kit(s.tag, 645)
    if s.t > 1:
        for i in range(7):
            k.add("LanternEmber", mv.blob(.045, k.rng, jitter_amount=.3), "accent.2" if i % 2 else "accent.1", (1.6 - .2 + i * .066, fy - s.o["d"] / 2 + 1.0 - .02, .93))
    q = [(x - .2, y + .15), (x + .2, y + .15), (x + .2, y + .55), (x - .2, y + .55)]
    for a, b in zip(q, q[1:] + q[:1]):
        v = [(*a, 1.3), (*b, 1.3), (*b, 3.0), (*a, 3.0)]
        P.poly(v, (.70, .52, .38, .12), [(p[0] + p[1], p[2]) for p in v], (8, s.seed))


def bakery(t):
    k = mv.Kit("T%d" % t, 600 + t)
    kb.prop(k, "Table_Large", .9, -1.4)
    kb.prop(k, "FarmCrate_Empty", 2.3, -3.4)
    kb.look(k, "Oven", 1.6, 2.0, 1.0)
    if t > 1:
        kb.prop(k, "Shelf_Simple", 2.73, -.6, 1.6, facing="-x")
        for y in (-.95, -.6, -.25):
            round_loaves(k, 2.72, y, 1.76, 1)
        round_loaves(k, .9, -1.4, .85, 4 if t == 2 else 5, .34)
    return k


def baker_sign(s):
    oven(s, s.t > 1)
    if s.t > 1:
        k = mv.Kit(s.tag, 640)
        mv.hanging_sign(k, -2.35, -3.24, 2.75, lambda k, x, y, z: mv.loaves(k, x, y, z - .08, 3, .16))


def prospector(t):
    k = mv.Kit("T%d" % t, 610 + t)
    doorway(k, 0, 4)
    stair(k)
    if t > 1:
        kb.assay_things(k)
    else:
        kb.prop(k, "Table_Large", 1.6, -1.3, facing="+x")
        kb.prop(k, "Crate_Wooden", 2.3, .8)
    kb.chair(k, "Seat1", .7, -1.3, facing="+x")
    kb.prop(k, "Bookcase_2", 1.9, 3.65)
    kb.look(k, "Maps", 1.9, 3.5, 1.4)
    z = 3.0
    kb.bed(k, 1.9, 2.55, z)
    if t > 1:
        kb.prop(k, "Nightstand_Shelf", .55, 3.65, z)
        kb.prop(k, "Table_Large", 1.4, -1.6, z, facing="+x")
        kb.chair(k, "Seat2", .6, -2.3, z)
    if t > 2:
        kb.chair(k, "Seat3", .6, -.9, z)
        kb.chandelier(k, .6, 0, z, 3)
    return k


def woodcutter(t):
    k = mv.Kit("T%d" % t, 620 + t)
    doorway(k, 0, 3)
    kb.bed(k, -1.9, 1.55)
    kb.prop(k, "WeaponStand", -.2, 2.65)
    kb.prop(k, "Axe_Bronze", -.2, 2.6, .6)
    kb.look(k, "Axe", -.2, 2.5, 1.0)
    kb.chair(k, "Seat1", .8, -1.1)
    if t > 1:
        kb.prop(k, "Table_Large", 1.6, -.4, facing="+x")
        kb.chair(k, "Seat2", .8, .3)
        kb.chandelier(k, 0, 0, 0, 3, beam=False)
    if t > 2:
        kb.prop(k, "Workbench", 1.6, 2.4)
        kb.look(k, "Bench", 1.6, 2.2, 1.1)
    return k


def woodcutter_yard(s):
    k = mv.Kit(s.tag, 650 + s.tier)
    k.chopping_block((-2.0, -4.2, -.05))
    if s.t > 1:  # his woodpile against the house's side, under a little roof
        for row, (n, z) in enumerate(((4, .14), (3, .4), (2, .66))[:s.t]):
            for i in range(n):
                k.log("Woodpile", 1.6, .14, (-3.45 - (i + row * .5) * .28, .6, z - .12), "y")
        k.box("WoodpileRoof", (1.4, 2.0, .08), (-3.66, .6, 1.25), ("wood.4", "wood.2", "wood.1"), rot=(0, -.25, 0))


def fisher(t):
    k = mv.Kit("T%d" % t, 630 + t)
    doorway(k, .9, 2.4)
    kb.bed(k, -1.35, 1.0, piece="Bed_Twin2")
    kb.prop(k, "Peg_Rack", -1.1, -2.3, 1.6)
    kb.look(k, "Rod", -1.1, -2.15, 1.5)
    kb.chair(k, "Seat1", 1.3, 1.6, facing="-y")
    if t > 1:
        kb.prop(k, "Stool", 1.4, .2)
        kb.marker(k, "Seat2", 1.4, .2, 0, (-1, 0))
        kb.prop(k, "Lantern_Wall", 2.2, .6, 1.0, facing="-x")
    return k


def fisher_yard(s):
    k = mv.Kit(s.tag, 660 + s.tier)
    mv.drying_rack(k, 3.0, 4.2, -1.0)
    kb.marker(k, "Work3", 3.6, -2.0, 0, (0, 1))
    k.barrel((-3.0, -1.7, 0), .28, .7)
    if s.t > 1:
        k.barrel((-3.1, -1.05, 0), .25, .6)
    if s.t > 2:  # nets drying along the side
        for y in (-.5, 1.4):
            k.post("NetPost", .06, 0, 1.9, -3.0, y)
        k.box("NetBar", (.06, 2.1, .06), (-3.0, .45, 1.85), "wood.4")
        k.box("Net", (.04, 1.8, 1.25), (-3.0, .45, 1.15), ("neutral.3", "neutral.3", "neutral.2"), jit=.03)


def hall(t):
    k = mv.Kit("T%d" % t, 640 + t)
    doorway(k, .5, 5)
    kb.place(k, "Stair_Interior_Solid", (-3.1, -3.5, 0), 0)
    kb.marker(k, "Stair0", -3.1, -4.1, 0, (0, 1))
    kb.marker(k, "Stair1", -3.1, 1.1, 3.0, (0, 1))
    if t > 1:
        kb.hall_inside(k, 4, 5, upstairs=True)
    else:
        kb.prop(k, "Table_Large", .5, 0, facing="+x")
        kb.prop(k, "Bench", -.35, 0, facing="-x")
        kb.marker(k, "Seat1", -.35, -.6, 0, (1, 0))
        kb.marker(k, "Seat3", -.35, .6, 0, (1, 0))
        kb.prop(k, "BookStand", 3.0, -3.8, facing="-x")
        kb.look(k, "Charter", 3.0, -3.8, 1.1)
    z = 3.0
    kb.bed(k, 2.7, 3.4, z)
    if t > 1:
        kb.prop(k, "Nightstand_Shelf", 1.4, 4.65, z)
        kb.prop(k, "Table_Large", 2.4, -1.6, z, facing="+x")
        kb.chair(k, "Seat5", 1.6, -1.6, z)
    if t > 2:
        kb.prop(k, "Bookcase_2", 0, 4.65, z)
        kb.chandelier(k, .5, 0, z, 4)
    return k


def hall_front(s):
    """The bell tower over the door, the flag, and the hall's own board and lamps."""
    w, H = s.o["w"], s.H
    P, k = s.m("Wall", "ot_plaster"), dict(col=(*s.o["col"], WEAR[s.t]), uv2=(H + 3.2, s.seed + .1))
    x0, x1, y0, y1, z1 = w / 2 - 1.15, w / 2 + 1.15, 0., 2.3, H + 2.6
    ring = [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]
    for a, b in zip(ring, ring[1:] + ring[:1]):
        q = [(*a, H - .1), (*b, H - .1), (*b, z1), (*a, z1)]
        P.poly(q, uv=[(v[0] + v[1], v[2]) for v in q], **k)
    for z in (H + .55, z1):
        s.stone(x0 - .1, y0 - .1, z, x1 + .1, y1 + .1, z + .14, (1, 1, 1))
    for x in (x0, x1):  # stone corners
        z, i = H + .7, 0
        while z < z1 - .3:
            L, e = .4 if i % 2 else .25, 1 if x == x0 else -1
            a, b = sorted((x - e * .03, x + e * L))
            s.stone(a, -.04, z, b, .05, z + .3, s.tone(), jit=.006, skip="b")
            z, i = z + .32, i + 1
    top = z1 + 1.25
    for x in (x0 + .22, x1 - .22):  # the open belfry
        for y in (y0 + .22, y1 - .22):
            s.stone(x - .22, y - .22, z1 + .14, x + .22, y + .22, top, s.tone(.06))
    s.stone(x0 - .12, y0 - .12, top, x1 + .12, y1 + .12, top + .16, (1, 1, 1))
    R, c, e = s.m("Roof", "ot_roof"), ((x0 + x1) / 2, (y0 + y1) / 2, top + .92), .28
    base = {1: (.52, .55, .47), 2: (.95, .92, .88), 3: (1, 1, 1)}[s.t]
    q = [(x0 - e, y0 - e, top + .16), (x1 + e, y0 - e, top + .16), (x1 + e, y1 + e, top + .16), (x0 - e, y1 + e, top + .16)]
    for a, b in zip(q, q[1:] + q[:1]):
        R.poly([a, b, c], base, uv=[(0, 0), (2.9, 0), (1.45, 1.8)])
    s.m("Wood", "ot_wood").poly(q[::-1], (.36, .25, .17))
    s.beam((x0 + .2, c[1], top - .2), (x1 - .2, c[1], top - .2), .14, .16)
    kk, cy = mv.Kit(s.tag, 670 + s.tier), 2.0 - s.o["d"] / 2
    kk.add("Bell", mv.prism(8, .40, .18, .6), ("ore.gold", "ore.gold", "ore.copper_dark") if s.t == 3 else ("ore.copper", "ore.copper", "ore.copper_dark"), (0, c[1] + cy, top - .62))
    mv.notice_board(kk, -5.2, -3.4, 1.0, roofed=True)
    if s.t > 1:
        kk.post("FlagPole", .05, 0, 5.2, 4.9, -3.6, ("metal.4", "metal.3", "metal.2"))
        kk.box("Flag", (1.0, .04, .6), (5.42, -3.6, 4.85), "accent.4")
    if s.t > 2:
        for sx in (-1, 1):
            kk.post("LampPost", .06, 0, 2.5, sx * 3.0, -5.2, ("metal.1", "metal.1", "metal.0"))
            kk.box("Lamp", (.26, .26, .32), (sx * 3.0, -5.2, 2.65), ("neutral.1", "accent.3", "neutral.1"))


def smithy(t):
    """Open to the lane under a wide arch; the forge at the back, the anvil where it always was."""
    k = mv.Kit("T%d" % t, 203)
    room = kb.built(k)
    kb.bed(k, -1.9, 1.2)
    if t > 1:
        kb.chair(k, "Seat1", 2.1, 2.2, facing="-y")
    room.back(.5)
    mv.forge(k, 2.2, 2.75, wide=1.2 if t > 1 else 1.0)
    k.anvil((.5, -.7, 0), 1.15 if t > 1 else 1.0)
    kb.look(k, "Hammer", .5, -.7, 1.1)
    if t == 1:
        k.barrel((-1.9, -.9, 0), .3, .7)
        k.add("Water", mv.prism(10, .27, .27, .03), "accent.4", (-1.9, -.9, .69))
        k.crate((2.3, -1.2, 0), .55)
        return back(k, -.5)
    k.box("Trough", (.6, 1.4, .5), (-1.9, -.9, .25), ("wood.3", "wood.3", "wood.2", "wood.4"))
    k.box("TroughWater", (.48, 1.28, .04), (-1.9, -.9, .48), "accent.4")
    k.box("ToolRack", (.08, .9, .6), (2.92, .3, 1.5), "wood.4")
    for i in range(3):
        k.box("Tool", (.04, .05, .45), (2.86, i * .3, 1.35), "metal.2")
    if t > 2:
        k.box("BellowsLow", (.55, .95, .06), (1.35, 1.8, .55), "wood.3", rot=(.1, 0, 0))
        k.box("BellowsLeather", (.5, .8, .22), (1.35, 1.85, .68), ("wood.1", "wood.1", "wood.0"), rot=(.1, 0, 0))
        k.box("BellowsTop", (.55, .95, .06), (1.35, 1.8, .84), "wood.3", rot=(.25, 0, 0))
        k.box("BellowsHandle", (.06, .55, .06), (1.35, 1.12, .74), "wood.5")
        k.add("BellowsNozzle", mv.prism(6, .06, .03, .4), "metal.2", (.9, 1.95, .6), (0, math.pi / 2, 0))
        for y in (-1.55, -.95):
            k.post("GrindFrame", .05, 0, .75, 2.3, y)
        k.add("Grindstone", mv.prism(12, .36, .36, .12), ("stone.5", "stone.4", "stone.3"), (2.3, -1.25, .6), (math.pi / 2, 0, 0))
        k.log("GrindAxle", .66, .03, (2.3, -1.25, .6), "y", sides=("metal.1", "metal.1", "metal.2"), ends="metal.2")
    if t > 3:
        crystal = ("ore.amethyst", "accent.6", "accent.6")
        for x, h, tilt in ((-.5, .5, .3), (0, .7, 0), (.5, .45, -.35)):
            k.add("ForgeCrystal", mv.prism(6, .09, .012, h), crystal, (x * 1.2, 2.15, 1.0 + h / 2), (0, tilt, 0))
        k.box("CrystalRack", (.1, 1.0, .7), (-2.9, -.2, 1.5), "wood.3")
        for i in range(4):
            k.add("RackCrystal", mv.prism(6, .06, .01, .3), crystal, (-2.8, -.55 + i * .24, 1.4), (0, math.pi / 2, 0))
        for x in (-2.75, 2.75):
            k.add("CrystalLantern", mv.prism(6, .1, .02, .35), crystal, (x, -2.59, 2.3))
    return back(k, -.5)


def back(k, dy):
    """The things made for `k` so far, moved by dy (undoing the shell's own `cy`, for what's already placed)."""
    for o in bpy.data.objects:
        if o.name.startswith(k.prefix + "_") and o.parent is None:
            o.location.y += dy
    return k


def smithy_sign(s):
    if s.t > 1:
        k = mv.Kit(s.tag, 680)

        def anvil(k, x, y, z):
            k.box("SignAnvil", (.36, .06, .12), (x, y, z), "metal.1")
            if s.tier > 3:
                k.add("SignCrystal", mv.prism(6, .06, .01, .24), ("ore.amethyst", "accent.6", "accent.6"), (x, y - .04, z + .1), (0, .4, 0))
        mv.hanging_sign(k, 2.85, -2.74, 3.1, anvil)


HOME_STAIR = (-4.0, 1.0, -2.0, 5.0)


def home(t):
    """Home: the hearth is there from the first night, the plans on a table by the door."""
    k = mv.Kit("T%d" % t, 690 + t)
    kb.marker(k, "Doorway", 1.0, -4.1, 0, (0, 1))
    kb.hearth(k, 2.0, 4.35)
    kb.marker(k, "Visit", 1.9, -6.5, 0, (0, 1))
    kb.marker(k, "Doorstep", .1, -5.75, .07)
    kb.marker(k, "Arrive", 1.0, -8.0, 0, (0, 1))
    desk = "Workbench" if t > 2 else "Table_Large"
    kb.prop(k, desk, -3.18, -3.4, facing="+x")
    kb.marker(k, "Plans", -3.3, -3.8, 1.0 if t > 2 else .9)
    k.box("Plans", (.55, .42, .01), (-3.2, -3.8, .895 if t > 2 else .83), ("neutral.6", "neutral.6", "neutral.5"), rot=(0, 0, .2))
    if t == 1:
        kb.bedroll(k, -2.4, 2.4)
        kb.marker(k, "Wake", -1.2, 1.6, 0, (1, -1))
        k.add("FurPatch", mv.blob(.55, k.rng, jitter_amount=.25, squash=(1.3, 1.0, .12)), ("wood.6", "wood.5", "wood.4", "wood.7"), (.4, 3.2, .03))
        kb.marker(k, "DogBed", .4, 3.2, 0, (1, .2))
        k.log("SeatLog", 1.1, .2, (2.0, 2.4, .2), "x")
        kb.marker(k, "Seat1", 2.0, 2.4, 0, (0, 1))
        k.crate((3.3, -4.2, 0))
        return k
    kb.dog_basket(k, .6, 3.6)
    kb.chair(k, "Seat1", 1.2, 2.6, facing="+y")
    kb.chair(k, "Seat5", -2.4, -3.4, facing="-x")
    kb.prop(k, "Table_Large", 1.2, -.2, facing="+x")
    kb.chair(k, "Seat3", .4, -.9)
    kb.prop(k, "Cabinet", 3.65, -3.0, facing="-x")
    kb.prop(k, "Pot_1", 3.65, -3.0, 1.0)
    if t < 4:
        kb.bed(k, -2.8, 3.4)
        kb.prop(k, "Nightstand_Shelf", -1.5, 4.65)
        kb.marker(k, "Wake", -1.6, 2.2, 0, (1, -1))
        if t == 2:
            return k
    kb.chair(k, "Seat2", 2.8, 2.6, facing="+y")
    kb.chair(k, "Seat4", .4, .5)
    kb.prop(k, "Shelf_Simple", 3.73, -3.2, 1.7, facing="-x")
    kb.prop(k, "Workbench_Drawers", -3.18, -3.4, facing="+x")
    kb.marker(k, "Desk", -3.4, -2.9, .95)
    kb.trophy_wall(k, 3.94, .2, facing=(-1, 0))
    kb.marker(k, "NoteFrame", 3.97, -4.0, 1.7, (-1, 0))
    kb.chandelier(k, .5, 0, 0, 4, beam=False)
    if t == 4:
        kb.prop(k, "Barrel_Apples", 3.3, -4.3)
        kb.mantel(k, 2.0, 3.95)
        kb.place(k, "Stair_Interior_Solid", (-3.1, .5, 0), 0)
        kb.marker(k, "Stair0", -3.1, -.1, 0, (0, 1))
        kb.marker(k, "Stair1", -3.1, 4.5, 3.0, (0, 1))
        z = 3.0
        kb.bed(k, 2.6, 3.5, z)
        kb.prop(k, "Nightstand_Shelf", 1.3, 4.65, z)
        kb.prop(k, "Bookcase_2", .2, 4.65, z)
        kb.marker(k, "Wake", 1.6, 2.2, z, (-1, -1))
        kb.chandelier(k, 1.0, 1.0, z, 4)
        kb.prop(k, "Bench", -2.2, -5.75, .06)
        kb.marker(k, "PorchSeat1", -2.75, -5.75, .06, (0, -1))
        kb.marker(k, "PorchSeat2", -1.65, -5.75, .06, (0, -1))
    return k


def home_terrace(s):
    """A flagged terrace along the front; from the Cottage a vine on posts over it."""
    w = s.o["w"]
    y = -2.2
    while y < -.1:
        h, x = min(.72, -y), .1
        while x < w - .15:
            b = min(s.rnd.uniform(.6, 1.1), w - .1 - x)
            v = s.rnd.uniform(.55, .74)
            s.stone(x + .01, y + .01, -.1, x + b - .01, y + h - .01, .05 + s.rnd.uniform(0, .008), (v, v * .95, v * .88), skip="d")
            x += b
        y += h
    if s.t < 3:
        return
    c = (.42, .29, .19)
    for x in (.3, w * .36, w * .68, w - .3):
        s.stone(x - .17, -2.12, 0, x + .17, -1.78, .5, s.tone())
        s.beam((x, -1.95, .5), (x, -1.95, 2.45), .14, .14, c)
        s.beam((x, -2.15, 2.62), (x, .02, 2.72), .10, .13, c)
    s.beam((.05, -1.95, 2.5), (w - .05, -1.95, 2.5), .14, .16, c)
    n = 26 if s.tier > 3 else 14
    for i in range(n):
        x = .3 + (w - .6) * i / (n - 1)
        s.plant(Vector((x, s.rnd.uniform(-2.0, -.6), 2.80)), s.rnd.uniform(.32, .46), PINK if s.tier > 3 and i % 4 == 1 else IVY, 3, drop=.3 if i % 3 == 0 else 0)


def tavern(t):
    k = mv.Kit("T%d" % t, 820 + t)
    if t == 1:
        for i in range(4):
            k.box("Board", (1.5, .06, .18), (-1.0, -4.36, .5 + i * .5), ("wood.3", "wood.2", "wood.2"), rot=(0, k.rng.uniform(-.15, .15), 0))
        kb.marker(k, "Work3", -2.4, -5.0, 0, (0, -1))
        kb.marker(k, "Door", -1.0, -5.0, 0, (0, -1))
        room = kb.built(k)
        mv.tavern_junk(k)
        room.back(-.75)
        return k
    kb.marker(k, "Doorway", -1.0, -3.1, 0, (0, 1))
    kb.marker(k, "Door", -1.0, -4.9, 0, (0, -1))
    room = kb.built(k)
    mv.tavern_bar(k, t)
    k.n = 0
    mv.tavern_table(k, -2.4, -1.4, ("x-", "x+") if t == 2 else ("x-", "x+", "y-", "y+"), "Seat")
    k.n = 0
    mv.tavern_table(k, 1.0, .9, ("x-", "x+") if t == 2 else ("x-", "x+", "y+"), "SeatB")
    kb.tavern_dice(k, t)
    for x in (-1.6, 1.6):
        mv.tavern_lantern(k, x, -1.2)
    if t >= 3:
        mv.tavern_fireplace(k)
        def stage(m):
            for i in range(7):
                m.box(2.4, 1.95 + i * .2 + .003, .02, 3.95, 1.95 + (i + 1) * .2 - .003, .24, m.rnd.choice(WOODS))
        piece(k, "Stage", "ot_wood", stage)
        kb.marker(k, "Stage", 3.1, 2.7, .24, (-.6, -1))
        k.box("Rug", (2.0, 1.4, .02), (2.6, -.4, mv.TAVERN_FLOOR + .01), "accent.0")
        mv.tavern_lantern(k, 1.6, 1.6)
    if t == 4:
        k.n = 0
        mv.tavern_table(k, -2.2, 6.0, ("x-", "x+", "y+"), "SeatC")
        k.n = 0
        mv.tavern_table(k, 2.0, 6.4, ("x-", "x+", "y+"), "SeatD")
        for i, (x, y) in enumerate(((-.3, 3.7), (.3, 4.3), (-.4, 4.5), (.45, 3.55))):
            kb.marker(k, "Dance%d" % (i + 1), x, y, mv.TAVERN_FLOOR, (-x, 4.0 - y))
        for x in (-1.6, 1.6):
            for j in range(15):
                c = ("accent.1", "accent.3", "accent.4", "accent.7")[j % 4]
                k.box("Flag", (.02, .16, .2), (x, -3.4 + j * .72, 2.67), (c, c, c))
            for y in (4.0, 6.2):
                mv.tavern_lantern(k, x, y)
    room.back(.5)
    return k


def tavern_front(s):
    w, hd = s.o["w"], s.o["d"] / 2
    k = mv.Kit(s.tag, 700)
    if s.tier > 1:
        mv.hanging_sign(k, -2.35, -4.24, 2.75, lambda k, x, y, z: k.add("SignMug", mv.prism(8, .1, .1, .18), ("accent.3", "wood.6", "wood.5"), (x, y, z)))
        # the wall behind the bar: right across until the long room's opened up
        P, y = s.m("Inner", "ot_plaster"), 4.0 - 2.0 + hd
        a, b = T - .02, w - T + .02 if s.tier < 4 else w / 2 - .15
        for q in ([(b, y + .06, 0), (a, y + .06, 0), (a, y + .06, 3.0), (b, y + .06, 3.0)], [(a, y - .06, 0), (b, y - .06, 0), (b, y - .06, 3.0), (a, y - .06, 3.0)], [(b, y - .06, 0), (b, y + .06, 0), (b, y + .06, 3.0), (b, y - .06, 3.0)]):
            P.poly(q, (*LIME, .1), [(v[0] + v[1], v[2]) for v in q], (6, s.seed))
        for x in (-1.6, 1.6):  # the beams the lanterns hang from
            s.beam((w / 2 + x, T, 2.9), (w / 2 + x, 2 * hd - T, 2.9), .2, .2, (.36, .23, .14))


# name -> (cy, tiers, furnish, spec(t))
def specs(name, t):
    g = dict(trim=GREEN, floors=[3.0, 3.1])
    if name == "baker_cottage":
        return spec(3, 4, [leaf(0), win(-1.8, .85, 1.55, 1.55, shut=False), win(1.9, .95, 1.1, 1.45, box=RED), win(-1.9, S2, h=W2, box=PINK), win(0, S2, h=W2, box=RED), win(1.9, S2, h=W2, box=PINK)],
                    [win(-.3, 1.0), win(-1.4, S2, h=W2)], left=[(-3.1, .95, 1.4), (3.1, S2, W2)], right=[(-2.4, .95, 1.4), (1.0, .95, 1.4), (-1.6, S2, W2)],
                    storeys=2, hole=STAIR, col=CORAL, lamp=.95, vine=(2.85, 5.0), pots=[(1.0, RED), (-.95, PINK), (2.9, RED)], chimney=(1.6, 2.6), extra=baker_sign, **g)
    if name == "prospector_cottage":
        return spec(3, 4, [leaf(0), win(-1.9, .95), win(1.9, .95, box=RED), win(-1.9, S2, h=W2, box=RED), win(0, S2, h=W2), win(1.9, S2, h=W2, box=PINK)],
                    [win(-.6, 1.0), win(-1.4, S2, h=W2)], left=[(-3.1, .95, 1.4), (3.1, S2, W2)], right=[(-2.9, .95, 1.4), (-1.6, S2, W2)],
                    storeys=2, hole=STAIR, col=SAND, trim=BLUE, floors=[3.0, 3.1], lamp=.95, vine=(-2.85, 4.4), pots=[(-.95, RED), (2.9, PINK)], chimney=(1.8, 2.6))
    if name == "woodcutter":
        return spec(3, 3, [leaf(0), win(-1.9, .95, box=RED), win(1.9, .95, box=PINK), win(-1.7, 3.7, h=1.25), win(0, 3.7, h=1.25, box=RED), win(1.7, 3.7, h=1.25)],
                    [win(1.6, 1.3, h=1.1), win(-1.0, 3.7, h=1.25)], left=[(-1.5, .95, 1.4), (0, 3.7, 1.25)], right=[(-.4, .95, 1.4), (0, 3.7, 1.25)],
                    col=STRAW, trim=BROWN, floors=[3.05, 2.45], lamp=.95, vine=(2.85, 4.4), pots=[(-.95, PINK), (2.7, RED)], chimney=(2.0, 1.0), extra=woodcutter_yard)
    if name == "fisher":
        return spec(2.3, 2.4, [leaf(.9), win(-1.1, .95, box=RED), win(-1.1, 3.7, h=1.25, box=PINK), win(.9, 3.7, h=1.25)],
                    [win(1.3, 1.0), win(0, 3.7, h=1.25)], left=[(-1.0, .95, 1.3), (.6, 3.7, 1.25)], right=[(-.4, .95, 1.3), (-.4, 3.7, 1.25)],
                    col=(.36, .47, .50), trim=(.52, .10, .06), floors=[3.05, 2.45], lamp=-.05, pots=[(0, RED), (-2.1, PINK)], vine=(2.1, 4.0), chimney=(-1.0, 1.0), extra=fisher_yard)
    if name == "town_hall":
        return spec(4, 5, [leaf(.5, 1.6, 2.6), win(-2.6, .95, 1.1, 1.5, box=RED), win(2.9, .95, 1.1, 1.5, box=RED), dict(x=.5, z=3.04, w=1.2, h=2.2, french=True), win(-2.6, S2 - .1, 1.05, 1.5), win(3.0, S2 - .1, 1.05, 1.5),
                           win(-2.6, 7.0, .9, 1.0), win(3.0, 7.0, .9, 1.0), win(.5, 7.0, .9, 1.0)],
                    [win(-1.0, 1.0), win(2.0, 1.0), win(-1.0, S2, h=W2), win(1.6, S2, h=W2)], left=[(-4.2, .95, 1.4), (3.0, .95, 1.4), (3.0, S2, W2), (0, 7.0, 1.0)], right=[(-1.5, .95, 1.4), (2.0, .95, 1.4), (-3.4, S2, W2), (.6, S2, W2), (0, 7.0, 1.0)],
                    storeys=2, hole=(-4.0, -3.0, -2.0, 1.0), col=OCHRE, trim=GREEN, floors=[3.0, 3.1, 2.4], balcony=(-.9, 1.9, 3.04), lamp=-.75, pots=[(-.75, RED), (1.75, RED), (-3.7, PINK), (3.8, PINK)], vine=(-3.75, 6.6), chimney=(3.0, 2.4), extra=hall_front)
    if name == "smithy":
        return spec(3, 3, [dict(x=0, z=.02, w=4.7, h=2.65, rise=1.0, arch=True, door=True, open=True), win(-1.9, 3.75, h=1.25), win(0, 3.75, h=1.25, box=RED), win(1.9, 3.75, h=1.25)],
                    [win(1.6, 1.3, h=1.1), win(0, 3.75, h=1.25)], left=[(-.6, .95, 1.3), (0, 3.75, 1.25)], right=[(1.6, .95, 1.3), (0, 3.75, 1.25)],
                    stone=True, col=SIENNA, trim=BROWN, floors=[3.05, 2.5], pots=[(2.85, RED)], vine=(-2.85, 5.0), chimney=(0, 1.5), extra=smithy_sign)
    if name == "home":
        return spec(4, 5, [leaf(1.0), win(-2.6, .95, 1.1, 1.4, box=RED), win(2.9, .95, 1.1, 1.4, box=PINK), dict(x=-.8, z=3.04, w=1.1, h=2.15, french=True), win(-2.9, S2, h=W2, box=PINK), win(1.2, S2, h=W2, box=RED), win(3.0, S2, h=W2, box=PINK)],
                    [win(-.6, 1.0), win(-.9, S2, h=W2)], left=[(-1.6, .95, 1.4), (-3.4, S2, W2), (0, S2, W2)], right=[(-1.75, .95, 1.4), (-2.6, S2, W2), (1.4, S2, W2)],
                    storeys=2 if t == 4 else 1, hole=HOME_STAIR if t == 4 else None, col=CREAM, trim=GREEN, floors=[3.0, 3.1], balcony=(-1.95, .35, 3.04) if t < 3 else (-1.95, .35, 3.04), lamp=1.95, vine=(3.7, 5.4), pots=[(.05, RED), (3.8, PINK), (-3.8, RED)], chimney=(2.0, 4.3), extra=home_terrace)
    if name == "tavern":
        return spec(4, 6, [leaf(-1.0, 1.35, 2.45), win(-3.0, .9, 1.2, 1.5, box=RED), win(1.0, .9, 1.2, 1.5, box=RED), win(2.9, .9, 1.2, 1.5, box=PINK), win(-3.0, 3.85, h=1.35, box=PINK), win(-1.0, 3.85, h=1.35, box=RED), win(1.0, 3.85, h=1.35, box=PINK), win(3.0, 3.85, h=1.35, box=RED)],
                    [win(-2, 1.0), win(2, 1.0), win(-2, 3.85, h=1.3), win(2, 3.85, h=1.3)], left=[(-4.4, .95, 1.4), (3.9, .95, 1.4), (-3, 3.85, 1.3), (0, 3.85, 1.3), (3, 3.85, 1.3)], right=[(-4.6, .95, 1.4), (3.9, .95, 1.4), (-3, 3.85, 1.3), (3, 3.85, 1.3)],
                    closed=t == 1, col=ROSE, trim=GREEN, floors=[3.05, 2.7], awning=(.1, 3.9), lamp=.0, vine=(-3.75, 5.2), pots=[(-2.0, RED), (.1, PINK), (3.9, RED), (-3.9, PINK)], chimney=(3.5, -.9), extra=tavern_front)


ALL = {"baker_cottage": (1.0, 3, baker), "town_hall": (2.0, 3, hall), "tavern": (2.0, 4, tavern), "home": (0.0, 4, home), "smithy": (.5, 4, smithy),
       "woodcutter": (1.0, 3, woodcutter), "fisher": (.4, 3, fisher), "prospector_cottage": (2.0, 3, prospector)}


# --- add-ons ----------------------------------------------------------------------------------------

def annex(name, x, y, w, d, h, front, col, **k):
    """A small built-on house for an add-on."""
    sp = dict(w=w, d=d, floors=[h], col=col, trim=GREEN, front=front, closed=True, left=[], right=[], **{"chimney": None, **k})
    for o in Shell(name, sp, 3, "AO-" + name).objects():
        o.location += Vector((x, y, 0))


def addons(name):
    if name == "baker_cottage":
        kb.street_oven(4.4, 1.0), kb.awning(1.8, -4.65), kb.pie_window(-1.8, -3.42, .88), kb.pasty_basket(-.75, -3.75)
    elif name == "woodcutter":
        kb.drying_rack_logs(4.6, 1.2), kb.whet_bench(4.6, 1.2), kb.timber_slide(-4.9, 1.2), kb.bird_feeder(-4.9, 1.2)
    elif name == "fisher":
        kb.smokehouse(-3.5, 2.9), kb.lookout(3.7, 2.7), kb.eel_traps(-3.8, -2.6), kb.jetty_lantern(-3.8, -2.6)
    elif name == "prospector_cottage":
        kb.ore_cart_stop(4.6, 1.0), kb.lamp_room(4.6, 1.0), kb.assay_table(-4.6, 1.0), kb.survey_board(-4.6, 1.0)
    elif name == "town_hall":
        kb.notice_lamp(-6.3, -3.4), kb.flagstones(0, -6.5), kb.clock_face(0, -3.28, 10.15), kb.lamplighter_post(4.45, 1.0)
    elif name == "smithy":
        kb.quench_trough(-4.2, .6), kb.big_bellows(4.2, 1.6), kb.ore_sorter(0, 6.4), kb.tool_rack(0, 6.4)
    elif name == "home":
        kb.porch_swing(2.9, -6.2, .06), kb.garden_plot(-6.2, .5), kb.reading_nook(-2.4, -6.6)
    elif name == "tavern":
        since = set(bpy.data.objects)
        kb.beer_garden(6.2, -1.0)
        drop(("_Vine",), since)
        kb.big_stage(1.9, 3.3), kb.snug(2.4, -.1)


def garden_vine(s):
    for i in range(16):
        s.plant(Vector((s.rnd.uniform(-1.2, 1.2), -2.1 + i * .28, 2.68)), s.rnd.uniform(.32, .48), IVY, 3, drop=.3 if i % 4 == 0 else 0)


class Bits(Shell):
    def build(s):
        s.o["extra"](s)


def bits(name, draw, x, y):
    """Kit pieces of an add-on's own, round (x, y)."""
    sp = dict(w=2, d=2, floors=[3], col=CREAM, trim=GREEN, front=[], extra=draw)
    for o in Bits(name, sp, 3, "AO-" + name).objects():
        o.location += Vector((x + 1, y + 1, 0))


def hang(name):
    """Onto the walls: what hung on the old houses' inner walls, which stood nearer."""
    bpy.context.view_layer.update()
    wall = {"tavern": 4, "home": 4, "prospector_cottage": 3, "baker_cottage": 3}.get(name)
    if wall is None:
        return
    for o in bpy.data.objects:
        if name == "tavern" and o.name.endswith("_Tally"):  # (the writing, on the chalkboard's face)
            o.location.x = wall - .055
        if o.type != "MESH" or not any(n in o.name for n in ("Chalkboard", "BoardFrame", "KitShelfSmallBottles", "KitShelfSimple")):
            continue
        x = max((o.matrix_world @ Vector(c)).x for c in o.bound_box)
        if wall - .5 < x < wall:
            o.location.x += wall + .005 - x


def town_addons(name):
    """The ones in the town's own stone and plaster (after the palette's stone is weathered)."""
    if name == "tavern":
        bits("beergarden", garden_vine, 6.2, -1.0)
        annex("guestroom", -5.57, 2.0, 2.7, 3.2, 2.7, [win(1.35, 1.0, box=RED)], ROSE)
    elif name == "home":
        annex("hearth", 4.62, 1.0, .8, 1.9, 6.4, [], CREAM, chimney=(.4, .95))


# --- out --------------------------------------------------------------------------------------------

def make(name, tiers):
    kb.reset()
    cy, _, furnish = ALL[name]
    for t in tiers:
        k = mv.Kit("T%d" % t, 1)
        since = kb.built(k)
        f = furnish(t)
        if name != "tavern":  # (its room was drawn in the building's own frame)
            since.back(cy)
        sp = specs(name, t)
        if t > 1 or name in ("home", "smithy"):
            smoke(f, t, sp, cy)
    addons(name)
    from make_models import weather_stonework
    ours = [o for o in bpy.context.scene.objects if o.type == "MESH" and o.data.materials and o.data.materials[0] and o.data.materials[0].name.startswith("ot_")]
    for o in ours:  # (it weathers the palette's stone, by its swatch: ours has its own wear)
        bpy.context.scene.collection.objects.unlink(o)
    hang(name)
    weather_stonework()
    for o in ours:
        bpy.context.scene.collection.objects.link(o)
    for t in tiers:
        obs = Shell("town_" + name, specs(name, t), t).objects(cy)
        print("KIT", name, "tier", t, "shell triangles", sum(len(p.vertices) - 2 for o in obs for p in o.data.polygons))
    town_addons(name)


def export(name):
    make(name, range(1, ALL[name][1] + 1))
    path = os.path.join(ok.ROOT, "models", "village", "town_%s.gltf" % name)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLTF_SEPARATE", export_texture_dir="textures", export_yup=True, export_apply=True,
                              export_materials="EXPORT", export_image_format="AUTO", export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_animations=False)
    print("exported", path)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:]
    sys.argv = sys.argv[:sys.argv.index("--") + 1] + [os.path.join(ok.ROOT, "models"), os.path.join(ok.ROOT, "art", "palette.json")]
    import make_village as mv
    import kit_buildings as kb
    TAVERN_FIRE, FORGE, DICE = mv.tavern_fireplace, mv.forge, kb.tavern_dice
    mv.loaves, kb.hearth, mv.tavern_fireplace, mv.forge, kb.tavern_dice = round_loaves, hearth, tavern_fireplace, forge, tavern_dice
    mv.tavern_table, mv.tavern_bar, mv.cafe_table, mv.stool = tavern_table, tavern_bar, cafe_table, cafe_stool
    from make_models import swatch_uv
    ok.GLASS_UV = swatch_uv("neutral.2")
    if args[:1] == ["--preview"]:
        ok.PREVIEW = True
        import oldtown_preview
        oldtown_preview.building(sys.modules["__main__"], ok, args[1], *(int(v) for v in args[2:5]), args[5], int(args[6]), args[7] if len(args) > 7 else "front")
    else:
        for n in args or ALL:
            export(n)
