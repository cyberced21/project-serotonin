"""The old town's other buildings and its props (plans/old-town.md, phase 7), in the house kit's
plaster, stone, tiles and flowers (oldtown_kit.py, oldtown_buildings.py).

    blender -b -P tools/blender/oldtown_fixtures.py -- [name ...]
    blender -b -P tools/blender/oldtown_fixtures.py -- --preview OUT.png W H SAMPLES NAME STATE [CAMERA]

Fixtures (models/village/town_fx_<name>.gltf) stand where kit_fixtures.py's do, the same rooms, doors
and seats. T1_* is it faded, T2_* mended, T3_* loved, going by the upgradable building nearest it; one
with a noticeboard project has T1_* before and T2_* (loved) after (Fixture).
Props (models/village/town_prop_<name>.gltf) take the place of models/village/props/<name>.glb, the
same size and markers (OldTownLook.town_model). Stalls (town_stall_<name>.gltf) are the market's (MarketRows): _in under its hall, else with an awning.
Everything faces -Y, drawn round the origin.
"""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from mathutils import Matrix, Vector
import oldtown_kit as ok
import oldtown_buildings as ob
from oldtown_kit import win, CREAM, ROSE, OCHRE, SAND, SIENNA, STRAW, GREEN, BLUE, BROWN, RED, PINK, IVY, DRY, IRON, RUST, PITCH, WEAR

kb = mv = None
OAK, DARK, GREY = (.62, .42, .28), (.40, .26, .17), (.56, .49, .42)
STRAWS = [(1.25, .98, .50), (1.1, .84, .42), (1.35, 1.08, .58)]
MORTAR = (.60, .55, .48)
WATER = (.030, .085, .095)
GOLD = (.62, .40, .09)


class Loose(ob.Shell):
    """Pieces drawn round the origin, with no house to them."""
    def build(s):
        s.o["extra"](s)

    # --- shapes ---
    def lathe(s, piece, mat, x, y, z, prof, col, n=12, phase=0.):
        """A turned shape: prof [(radius, height)] from its foot up."""
        M, run = s.m(piece, mat), 0.
        flat = [Vector((z1 - z0, r0 - r1)).normalized() for (r0, z0), (r1, z1) in zip(prof, prof[1:])]
        round_ = lambda k, j: (flat[k] + flat[j]).normalized() if 0 <= j < len(flat) and flat[k].dot(flat[j]) > .5 else flat[k]
        for k, ((r0, z0), (r1, z1)) in enumerate(zip(prof, prof[1:])):
            n0, n1 = round_(k, k - 1), round_(k, k + 1)  # (round but for its edges)
            L = math.hypot(r1 - r0, z1 - z0)
            for i in range(n):
                a, b = math.tau * i / n + phase, math.tau * (i + 1) / n + phase
                q = [(r0, z0, a, run, n0), (r0, z0, b, run, n0), (r1, z1, b, run + L, n1), (r1, z1, a, run + L, n1)]
                q = [p for j, p in enumerate(q) if not (p[0] < 1e-4 and j in (1, 2))]
                rr = max(r0, r1)
                M.poly([(x + r * math.cos(t), y + r * math.sin(t), z + h) for r, h, t, _, _ in q], col, [(t * rr, u) for _, _, t, u, _ in q],
                       n=[(m[0] * math.cos(t), m[0] * math.sin(t), m[1]) for _, _, t, _, m in q])
            run += L

    def log(s, a, b, r, col=DARK, end=(.95, .74, .52), n=9, piece="Wood"):
        W, a, b = s.m(piece, "ot_wood"), Vector(a), Vector(b)
        d = (b - a).normalized()
        u = d.cross(Vector((0, 0, 1)) if abs(d.z) < .9 else Vector((1, 0, 0))).normalized()
        v, L, off = d.cross(u), (b - a).length, s.rnd.uniform(0, 4)
        ring = [[p + (u * math.cos(math.tau * i / n) + v * math.sin(math.tau * i / n)) * r * s.rnd.uniform(.95, 1.05) for i in range(n)] for p in (a, b)]
        for i in range(n):
            j = (i + 1) % n
            W.poly([ring[0][i], ring[0][j], ring[1][j], ring[1][i]], col, [(off, .1 * i), (off, .1 * i + .1), (off + L, .1 * i + .1), (off + L, .1 * i)])
        W.poly(ring[0][::-1], end), W.poly(ring[1], end)

    def post(s, x, y, z0, z1, r=.08, col=DARK):
        s.m("Wood", "ot_wood").box(x - r, y - r, z0, x + r, y + r, z1, col, jit=.006)

    def pier(s, x, y, z1, r=.24, z0=0.):
        """A stone pier in courses, with a foot and a cap."""
        s.stone(x - r - .08, y - r - .08, z0 - .1, x + r + .08, y + r + .08, z0 + .28, s.tone(), jit=.01)
        s.m("Stone", "ot_stone").box(x - r + .02, y - r + .02, z0 + .28, x + r - .02, y + r - .02, z1 - .16, MORTAR)
        z = z0 + .28
        while z < z1 - .3:
            h = min(s.rnd.uniform(.28, .4), z1 - .16 - z)
            s.stone(x - r, y - r, z + .006, x + r, y + r, z + h, s.tone(), jit=.01)
            z += h
        s.stone(x - r - .07, y - r - .07, z1 - .16, x + r + .07, y + r + .07, z1, s.tone(), jit=.006)

    def masonry(s, x0, y0, z0, x1, y1, z1, along="x", mortar=True):
        S = s.m("Stone", "ot_stone")
        if mortar:
            S.box(x0 + .02, y0 + .02, z0, x1 - .02, y1 - .02, z1 - .02, MORTAR)
        ob.courses(S, x0, y0, z0, x1, y1, z1, along)

    def lean(s, x0, x1, lo, hi, over=.35, tiles=True):
        """A lean-to roof from its low edge (y, z) up to its high one, tiled, on rafters."""
        (yl, zl), (yh, zh) = lo, hi
        e = 1 if yh > yl else -1
        run = abs(yh - yl)
        slope = (zh - zl) / run
        ln = math.sqrt(1 + slope ** 2)
        R, W, o = s.m("Roof", "ot_roof"), s.m("Wood", "ot_wood"), .15
        base = {1: (.52, .55, .47), 2: (.95, .92, .88), 3: (1, 1, 1)}[s.t]
        at = lambda x, t, z=0.: (x, yl + e * t, zl + slope * t + z)
        f = lambda q: q if e > 0 else q[::-1]
        a, b, t0, t1 = x0 - o, x1 + o, -over, run + .12
        L = (t1 - t0) * ln
        R.poly(f([at(a, t0, .05), at(b, t0, .05), at(b, t1, .05), at(a, t1, .05)]), base, uv=f([(a, 0), (b, 0), (b, L), (a, L)]))
        W.poly(f([at(a, t1, -.03), at(b, t1, -.03), at(b, t0, -.03), at(a, t0, -.03)]), (.36, .25, .17))
        for p, q in (((a, t0), (b, t0)), ((b, t1), (a, t1)), ((a, t1), (a, t0)), ((b, t0), (b, t1))):
            W.poly(f([at(*p, -.03), at(*q, -.03), at(*q, .05), at(*p, .05)]), (.36, .25, .17))
        n = max(2, round((x1 - x0) / .6))
        for i in range(n + 1):
            x = x0 + (x1 - x0) * i / n
            s.beam(at(x, t0 + .1, -.09), at(x, run, -.09), .08, .11, (.40, .27, .18))
        tw = (b - a) / round((b - a) / .205)
        for i in range(round((b - a) / tw)):
            if s.t == 1 and s.wear_rnd.random() < .10:
                continue
            c = tuple(v * k for v, k in zip(base, s.tone(.2)))
            slip = s.rnd.uniform(-.012, .012) - (s.wear_rnd.uniform(0, .12) if s.t == 1 and s.wear_rnd.random() < .25 else 0)
            s.barrel(R, lambda x, y, z: at(a + tw * (i + .5) + x, t0 - .03 + slip + y / ln, .045 + z), .42, f, c, uo=(s.rnd.uniform(0, 2), s.rnd.uniform(0, 2)), n=4)

    def tilted(s, y0, z0, y1, z1, x0, x1, th=.05):
        """A roof's flat slope of tiles, both faces, for little roofs."""
        base = {1: (.52, .55, .47), 2: (.95, .92, .88), 3: (1, 1, 1)}[s.t]
        R, W, L = s.m("Roof", "ot_roof"), s.m("Wood", "ot_wood"), math.hypot(y1 - y0, z1 - z0)
        f = lambda q: q if y1 > y0 else q[::-1]
        R.poly(f([(x0, y0, z0 + th), (x1, y0, z0 + th), (x1, y1, z1 + th), (x0, y1, z1 + th)]), base, uv=f([(x0, 0), (x1, 0), (x1, L), (x0, L)]))
        W.poly(f([(x0, y1, z1), (x1, y1, z1), (x1, y0, z0), (x0, y0, z0)]), (.36, .25, .17))
        for p, q in (((x0, y0, z0), (x1, y0, z0)), ((x0, y1, z1), (x0, y0, z0)), ((x1, y0, z0), (x1, y1, z1))):
            W.poly(f([p, q, (q[0], q[1], q[2] + th), (p[0], p[1], p[2] + th)]), (.30, .20, .13))
        n = round((x1 - x0) / .2)
        for i in range(n):
            a = x0 + (x1 - x0) * (i + .5) / n
            at = lambda x, y, z: (a + x, y0 + (y1 - y0) * (y - .03) / L, z0 + (z1 - z0) * (y - .03) / L + th + z)
            s.barrel(R, at, min(.42, L * .9), f, tuple(v * k for v, k in zip(base, s.tone(.2))), uo=(s.rnd.uniform(0, 2), s.rnd.uniform(0, 2)), n=4)

    def ridge(s, x0, x1, y, z):
        s.log((x0, y, z), (x1, y, z), .085, (1, 1, 1), (.5, .3, .2), 8, "Wood")

    def canopy(s, x0, x1, front, back, col, posts=True):
        """A striped awning from its back (y, z) down to its front, with a scalloped edge."""
        (yf, zf), (yb, zb) = front, back
        C, n = s.m("Cloth", "ot_paint"), max(6, round((x1 - x0) / .26) // 2 * 2 + 1)
        for i in range(n):
            a, b, c = x0 + (x1 - x0) * i / n, x0 + (x1 - x0) * (i + 1) / n, col if i % 2 == 0 else (.78, .73, .62)
            row = [(yb + (yf - yb) * k / 3, zb + (zf - zb) * k / 3 - (.05 if k in (1, 2) else 0)) for k in range(4)]
            for (y0, z0), (y1, z1) in zip(row, row[1:]):
                q = [(a, y1, z1), (b, y1, z1), (b, y0, z0), (a, y0, z0)]
                C.poly(q, c), C.poly([(p[0], p[1], p[2] - .008) for p in q[::-1]], tuple(k * .8 for k in c))
            v = [(a, yf, zf), (a, yf - .01, zf - .17), ((a + b) / 2, yf - .01, zf - .23), (b, yf - .01, zf - .17), (b, yf, zf)]
            C.poly(v, c), C.poly([(p[0], p[1] + .008, p[2]) for p in v[::-1]], tuple(k * .8 for k in c))
        for x in (x0 + .04, x1 - .04) if posts else ():
            for y, z in ((yf + .04, zf), (yb - .04, zb)):
                s.post(x, y, 0, z - .01, .035, OAK)

    def sheet(s, C, q, c):
        """A fold of hanging cloth, both faces bent the same way (else one shows through the other)."""
        b, d = [(p[0], p[1] + .008, p[2]) for p in q], tuple(k * .82 for k in c)
        for i, j, k in ((0, 1, 2), (0, 2, 3)):
            C.poly([q[i], q[j], q[k]], c), C.poly([b[k], b[j], b[i]], d)

    def bale(s, x, y, z, along="x"):
        W = s.m("Hay", "ot_wood")
        a, b = (.55, .27) if along == "x" else (.27, .55)
        W.box(x - a, y - b, z, x + a, y + b, z + .44, s.rnd.choice(STRAWS), jit=.025)
        for k in (-.28, .28):
            q = (x + k - .012, y - b - .012, x + k + .012, y + b + .012) if along == "x" else (x - a - .012, y + k - .012, x + a + .012, y + k + .012)
            W.box(q[0], q[1], z + .01, q[2], q[3], z + .455, (.45, .30, .18))

    def weeds(s, x0, x1, y, n):
        if s.t == 1:
            for i in range(n):
                s.plant(Vector((x0 + (x1 - x0) * (i + s.wear_rnd.uniform(.2, .8)) / n, y, .2)), s.wear_rnd.uniform(.18, .30), DRY, 2)

    def tub(s, x, y, r=.42, h=.5, col=OAK):
        s.lathe("Wood", "ot_wood", x, y, 0, [(r * .88, 0), (r, h), (r - .05, h), (r - .06, h - .12)], col, 14)
        s.lathe("Paint", "ot_paint", x, y, h - .12, [(r - .05, 0), (0, 0)], WATER, 14)
        for z in (.1, h - .12):
            s.lathe("Iron", "ot_paint", x, y, z, [(r * (.885 + .12 * z / h) + .01, 0), (r * (.885 + .12 * z / h) + .012, .04)], IRON, 14)


def loose(tag, t, draw, name="loose"):
    sp = dict(w=2, d=2, floors=[3], col=CREAM, trim=GREEN, front=[], extra=draw)
    out = Loose(name, sp, t, tag).objects()
    for o in out:
        o.location += Vector((1, 1, 0))
    return out


def shell(tag, t, name, sp, up=0., cy=0.):
    for o in ob.Shell("fx_" + name, sp, t, tag).objects(cy):
        o.location.z += up


def gate(x, w, h, rise, **k):
    """An open archway."""
    return dict(x=x, z=.02, w=w, h=h, rise=rise, arch=True, door=True, open=True, **k)


def planks(s, x0, z0, x1, z1, y, col, m=None, th=.06):
    """A plank door's leaf with its cross pieces, facing -y."""
    W, n = s.m("Wood", "ot_wood"), max(3, round((x1 - x0) / .2))
    for i in range(n):
        a = x0 + (x1 - x0) * i / n
        W.box(a + .003, y, z0, a + (x1 - x0) / n - .003, y + th, z1, tuple(c * k for c, k in zip(col, s.tone(.14))), m=m)
    for z in (z0 + .2, z1 - .35):
        W.box(x0 + .03, y - .035, z, x1 - .03, y, z + .14, tuple(c * .8 for c in col), m=m)


# --- the fixtures: f(tag, tier drawn) ---------------------------------------------------------------

FARM = {1: 1.0, 2: .62, 3: .42}  # (farm walls: more bare stone than the houses')


def farm(t):
    """Plaster worn as a farm's, for a while."""
    ok.WEAR, keep = FARM, ok.WEAR
    return keep


def barn(tag, t):
    sp = ob.spec(4, 7, [gate(0, 2.8, 3.0, .75), win(-2.9, 1.5, .6, .8, shut=False), win(2.9, 1.5, .6, .8, shut=False)], [win(0, 1.5, .8, .9)],
                 left=[(-3.5, 1.6, .8), (0, 1.6, .8), (3.5, 1.6, .8)], right=[(-3.5, 1.6, .8), (0, 1.6, .8), (3.5, 1.6, .8)], sw=.7,
                 gable=True, room=3.55, col=SAND, trim=BROWN, floors=[3.7], chimney=None, stone=True, vine=(-3.8, 3.4))
    shell(tag, t, "barn", sp)

    def more(s):
        y, col = -7.22, OAK if t > 1 else GREY
        planks(s, -.6, 3.95, .6, 4.6, y - .07, col)  # the loft's hatch and its hoist
        s.stone(-.75, y - .12, 3.81, .75, y + .02, 3.95, s.tone()), s.stone(-.75, y - .1, 4.6, .75, y + .02, 4.73, s.tone())
        s.beam((0, y + .3, 4.84), (0, y - .9, 4.84), .13, .15, DARK)
        if t == 1:
            planks(s, -1.4, .05, -.42, 2.6, y - .12, GREY)  # one leaf shut, the other fallen
            planks(s, 0, 0, 1.0, 2.5, 0, GREY, Matrix.Translation((1.7, y - .55, .03)) @ Matrix.Rotation(.35, 4, "Z") @ Matrix.Rotation(1.52, 4, "X"))
            for x, yy, a in ((-2.6, 5.5, .2), (2.4, 4.8, .6), (-2.2, 1.0, 1.1)):
                s.m("Wood", "ot_wood").box(-.4, -.4, 0, .4, .4, .5, GREY, jit=.03, m=Matrix.Translation((x, yy, .02)) @ Matrix.Rotation(a, 4, "Z"))
            s.weeds(-4, -1.6, y - .3, 5), s.weeds(1.6, 4, y - .3, 5)
            return
        for e in (-1, 1):  # the leaves swung back against the front
            M = Matrix.Translation((e * 1.45, y - .07, .05)) @ Matrix.Rotation(-e * .12, 4, "Z")
            planks(s, 0 if e > 0 else -1.4, 0, 1.4 if e > 0 else 0, 2.6, -.05, OAK, M)
        for row in range(4):
            for i in range(6 - row // 2):
                s.bale(-2.95 + i * 1.15 + (row % 2) * .2, 6.55, row * .445 + .02)
        for i in range(4):
            for row in range(2 if i < 3 else 1):
                s.bale(-3.6, 2.0 - i * 1.15, row * .445 + .02, "y")
        s.pot(-1.75, y - .9, .26, RED), s.pot(1.75, y - .9, .26, PINK)
    loose(tag, t, more, "barn")
    k = mv.Kit(tag, 501)
    kb.marker(k, "Doorway", 0, -6.0, 0, (0, 1))
    if t > 1:
        kb.prop(k, "Barrel", 3.3, 5.8), kb.prop(k, "FarmCrate_Apple", 3.2, 4.6), kb.prop(k, "Bag", 3.3, 3.5), kb.prop(k, "Bag", 3.2, 2.7)


def stable(tag, t):
    side = [(-3.2, 1.5, .8), (0, 1.5, .8), (3.2, 1.5, .8)]
    shell(tag, t, "stable", ob.spec(3, 5, [gate(0, 2.0, 2.65, .8), win(-2.05, 1.3, .7, .9), win(2.05, 1.3, .7, .9)], [win(0, 1.4, .8, .9)], left=side, right=side, sw=.7,
                                    gable=True, room=3.1, col=STRAW, trim=BROWN, floors=[3.25], chimney=None, stone=True, pots=[(-1.45, RED), (1.45, PINK)]))

    def more(s):
        c = OAK if t > 1 else GREY
        for y in (-1.6, 1.6):
            for e in (-1, 1):
                for i in range(6):
                    a, b = sorted((e * (.85 + .355 * i), e * (.85 + .355 * (i + 1) - .008)))
                    s.m("Wood", "ot_wood").box(a, y - .03, .02, b, y + .03, 1.35, tuple(q * k for q, k in zip(c, s.tone(.14))))
                s.post(e * .85, y, 0, 1.65, .07, DARK), s.beam((e * .8, y, 1.4), (e * 2.95, y, 1.4), .1, .09, DARK)
        for e in (-1, 1):
            for y in (-3.2, 0, 3.2):  # hay racks on the walls, a trough under each
                for i in range(8):
                    s.beam((e * 2.95, y - .55 + i * .157, 1.15), (e * 2.6, y - .55 + i * .157, 1.75), .035, .035, DARK)
                if t > 1 or y == 0:
                    s.m("Hay", "ot_wood").box(e * 2.8 - .11, y - .5, 1.3, e * 2.8 + .11, y + .5, 1.72, s.rnd.choice(STRAWS), jit=.05)
                s.m("Wood", "ot_wood").box(e * 2.72 - .2, y - .6, .3, e * 2.72 + .2, y + .6, .62, c, jit=.01)
        for i in range(5):
            s.m("Hay", "ot_wood").box(-2.4 + i * 1.05, 3.4, .02, -1.7 + i * 1.05, 4.7, .05, s.rnd.choice(STRAWS), jit=.02)
    loose(tag, t, more, "stable")
    kb.marker(mv.Kit(tag, 531), "Doorway", 0, -4.1, 0, (0, 1))


def storehouse(tag, t):
    up = [win(x, 3.75, h=1.1) for x in (-2.7, 0, 2.7)]
    shell(tag, t, "storehouse", ob.spec(4, 5, [ob.leaf(-1.0, 1.4, 2.5), win(1.2, 1.0, 1.1, 1.4, box=RED), win(3.0, 1.0, 1.1, 1.4), win(-3.0, 1.0, 1.0, 1.4)] + up, [win(-1.6, 1.2), win(1.6, 1.2)] + up,
                                        left=[(-2.6, 1.3, 1.1), (2.0, 1.3, 1.1), (0, 3.75, 1.1)], right=[(-2.6, 1.3, 1.1), (2.0, 1.3, 1.1), (0, 3.75, 1.1)],
                                        col=ROSE, trim=BROWN, floors=[3.05, 2.2], lamp=.0, chimney=None, stone=True, pots=[(-2.05, RED), (.1, PINK)], vine=(3.8, 4.6)))
    k = mv.Kit(tag, 541)
    for i, y in enumerate((-2.5, -.5, 1.5, 3.5)):
        kb.prop(k, "Crate_Wooden", -3.1, y), kb.prop(k, "Barrel", 3.2, y)
        if i % 2 and t > 1:
            kb.prop(k, "Crate_Wooden", -3.1, y, .8)
    for x in (-1.2, 0, 1.2)[:t]:
        kb.prop(k, "Bag", x, 4.2)
    kb.prop(k, "Shelf_Simple", 0, 4.87, 1.0), kb.prop(k, "Table_Large", 1.5, -2.6, facing="+x")
    if t > 1:
        kb.chandelier(k, 0, .5, 0, 4)
        kb.prop(k, "Shelf_Small_Bottles", 2.4, 4.87, 1.4), kb.prop(k, "FarmCrate_Apple", 1.5, -2.2, .82), kb.prop(k, "Rope_1", 1.5, -3.1, .82)
    kb.marker(k, "Doorway", -1.0, -4.1, 0, (0, 1))


def granary(tag, t):
    sp = ob.spec(1.88, 1.88, [ok.door(0, 1.0, 1.85, arch=False)], [win(0, .9, .5, .5, shut=False)], left=[(0, 1.2, .45)], right=[(0, 1.2, .45)], sw=.45, closed=True,
                 col=OCHRE, trim=BROWN, floors=[2.35], chimney=None)
    shell(tag, t, "granary", sp, .74)

    def more(s):
        for i in (-1, 0, 1):  # staddle stones: a stem and a cap no rat climbs past
            for j in (-1, 0, 1):
                s.lathe("Stone", "ot_stone", i * 1.6, j * 1.6, 0, [(.2, -.1), (.13, .48)], s.tone(), 8)
                s.lathe("Stone", "ot_stone", i * 1.6, j * 1.6, .48, [(.13, 0), (.34, .02), (.32, .1), (0, .14)], s.tone(), 10)
        s.m("Wood", "ot_wood").box(-2.2, -2.2, .60, 2.2, 2.2, .75, DARK)
        for x in (-1.6, 0, 1.6):
            s.beam((x, -2.35, .66), (x, 2.35, .66), .16, .14, DARK)
        for i in range(3):
            top = .84 - (i + 1) * .21
            s.masonry(-.62, -2.75 - i * .32, -.05, .62, -2.42 - i * .32, top, mortar=False)
        if t == 1:
            s.beam((2.95, .4, 0), (2.12, .4, 2.6), .13, .13, GREY), s.beam((-2.9, -.5, 0), (-2.12, -.5, 2.4), .13, .13, GREY)
            s.weeds(-2.1, 2.1, -2.35, 5)
        else:
            s.pot(-.95, -2.75, .24, RED), s.pot(.95, -2.75, .24, PINK)
    loose(tag, t, more, "granary")
    if t > 1:
        k = mv.Kit(tag, 512)
        kb.prop(k, "Bag", -1.6, -2.75), kb.prop(k, "Bag", 1.65, -2.7)


def cart_shed(tag, t):
    shell(tag, t, "cart_shed", ob.spec(3, 2, [gate(0, 4.7, 2.55, .9)], [win(0, 1.4, .7, .7, shut=False)], left=[(0, 1.4, .7)], right=[(0, 1.4, .7)], sw=.6,
                                       room=2.9, col=SAND, trim=BROWN, floors=[3.0], chimney=None, stone=True, vine=(6.2 - 3.22, 2.8)))

    def more(s):
        c = Vector((2.45, 1.62, .5))  # a spare wheel against the back
        for i in range(12):
            a, b = math.tau * i / 12, math.tau * (i + 1) / 12
            p = [c + Vector((math.cos(q) * .45, 0, math.sin(q) * .45)) for q in (a, b)]
            s.beam(p[0], p[1], .07, .08, OAK)
            if i % 2 == 0:
                s.beam(c, p[0], .04, .045, DARK)
        for i in range(4):
            s.log((-2.7, 1.75, .12 + i * .16), (-.7, 1.75, .12 + i * .16), .08, OAK)
    loose(tag, t, more, "cart_shed")


def chapel(tag, t):
    tall = lambda x: dict(x=x, z=1.3, w=.7, h=2.2, arch=True, shut=False, box=None, closed=False)
    side = [(y, 1.4, 2.2) for y in (-3.6, -1.0, 1.6, 4.2)]
    shell(tag, t, "chapel", ob.spec(3, 6, [ob.leaf(0, 1.5, 2.8), tall(-2.0), tall(2.0)], [], left=side, right=side, arched=True, sw=.8, gable=True, room=4.3,
                                    col=CREAM, trim=BROWN, floors=[4.45], chimney=None, stone=True, lamp=1.15, pots=[(-1.15, RED), (1.2, RED), (-2.8, PINK), (2.8, PINK)], vine=(2.95, 4.0)))

    def more(s):
        y, z = -6.22, 5.0  # a round window over the door
        s.lathe("Stone", "ot_stone", 0, 0, 0, [(.60, 0), (.60, .10), (.42, .10), (.42, .04)], (1, 1, 1), 20)
        S = s.m("Stone", "ot_stone")
        S.v = [(v[0], y - v[2], z + v[1] - .55) if abs(v[0]) < .7 and abs(v[1]) < .7 and v[2] < .2 else v for v in S.v]
        G = s.m("Glass", "WindowGlass")
        G.poly([(.42 * math.cos(math.tau * i / 20), y - .03, z - .55 + .42 * math.sin(math.tau * i / 20)) for i in range(20)])
        for a in range(3):
            q = Matrix.Translation((0, y - .045, z - .55)) @ Matrix.Rotation(math.pi * a / 3, 4, "Y")
            s.m("Iron", "ot_paint").box(-.42, -.012, -.015, .42, .012, .015, IRON, m=q)
        top = 4.45 + 3.22 * PITCH - .12  # the bell in its little gable
        for e in (-1, 1):
            s.masonry(e * .72 - .22, y - .04, top - .55, e * .72 + .22, y + .5, top + 1.25)
        s.stone(-1.05, y - .1, top + 1.25, 1.05, y + .56, top + 1.42, s.tone())
        s.stone(-.6, y - .06, top - .2, .6, y + .52, top - .02, s.tone())
        s.beam((-.55, y + .23, top + 1.05), (.55, y + .23, top + 1.05), .1, .12, DARK)
        s.lathe("Bell", "ot_paint", 0, y + .23, top + .42, [(.31, 0), (.27, .1), (.2, .3), (.15, .46), (0, .52)], GOLD if t == 3 else (.20, .17, .10) if t == 1 else (.45, .29, .08), 14)
        s.lathe("Bell", "ot_paint", 0, y + .23, top + .42, [(0, .3), (.29, 0)], (.08, .06, .03), 14)
        for e in (-1, 1):  # its roof
            q = [(e * 1.2, y - .16, top + 1.40), (e * 1.2, y + .62, top + 1.40), (0, y + .62, top + 1.95), (0, y - .16, top + 1.95)]
            base = {1: (.52, .55, .47), 2: (.95, .92, .88), 3: (1, 1, 1)}[s.t]
            s.m("Roof", "ot_roof").poly(q if e > 0 else q[::-1], base, uv=[(0, 0), (.8, 0), (.8, 1.3), (0, 1.3)][::e])
            s.m("Wood", "ot_wood").poly([(v[0], v[1], v[2] - .04) for v in (q[::-1] if e > 0 else q)], (.36, .25, .17))
        P = s.m("Wall", "ot_plaster")
        for yy, f in ((y - .05, 1), (y + .51, -1)):
            P.poly([(-1.05, yy, top + 1.42), (1.05, yy, top + 1.42), (0, yy, top + 1.90)][::f], (*CREAM, WEAR[s.t]), uv2=(9, .4))
        s.lathe("Stone", "ot_stone", 0, y + .23, top + 1.9, [(.09, 0), (.07, .12), (.15, .24), (.13, .36), (0, .46)], s.tone(), 10)
    loose(tag, t, more, "chapel")
    k = mv.Kit(tag, 591)
    for row in range(4):
        for e in (-1, 1):
            y = -2.6 + row * 1.6
            if t > 1 or (row, e) != (3, 1):
                kb.prop(k, "Bench", e * 1.6, y, facing="+y")
                kb.marker(k, "Seat%d" % (row * 2 + (e + 1) // 2 + 1), e * 1.6, y, 0, (0, 1))
    kb.prop(k, "Table_Large", 0, 4.6, facing="-y"), kb.prop(k, "CandleStick_Triple", -.6, 4.6, .82)
    if t > 1:
        kb.prop(k, "CandleStick_Triple", .6, 4.6, .82), kb.prop(k, "Banner_1", 0, 5.95, 1.8)
        for e in (-1, 1):
            kb.prop(k, "CandleStick_Stand", e * 1.7, 5.0)
    kb.marker(k, "Doorway", 0, -5.1, 0, (0, 1))


def clock_tower(tag, t):
    def more(s):
        S = s.m("Stone", "ot_stone")
        side = lambda i, h: Matrix.Rotation(i * math.pi / 2, 4, "Z") @ Matrix.Translation((0, -h, 0))

        def walls(h, z0, z1, holes={}, big=1.):
            for i in range(4):
                M, z, n = side(i, h), z0, 0
                cut = holes.get(i, [])
                zs = sorted({z0, z1, *[v for o in cut for v in (o[2], o[3]) if z0 < v < z1]})
                xs = sorted({-h, h, *[v for o in cut for v in o[:2]]})
                for za, zb in zip(zs, zs[1:]):  # the mortar behind, open where the holes are
                    for xa, xb in zip(xs, xs[1:]):
                        if not any(o[0] < (xa + xb) / 2 < o[1] and o[2] < (za + zb) / 2 < o[3] for o in cut):
                            S.poly([M @ Vector(v) for v in ((xa, .05, za), (xb, .05, za), (xb, .05, zb), (xa, .05, zb))], MORTAR)
                while z < z1 - .02:
                    hh = s.rnd.uniform(.34, .48) * big
                    hh = z1 - z if z1 - z - hh < .2 else hh
                    x = -h
                    while x < h - .02:
                        L = (.34 if n % 2 else .62) if x == -h else s.rnd.uniform(.5, .95) * big
                        L = h - x if h - x - L < .3 else L
                        runs = [(x, x + L)]
                        for o in cut:
                            if z + hh > o[2] + .02 and z < o[3] - .02:
                                runs = [r for a, b in runs for r in ((a, min(b, o[0])), (max(a, o[1]), b)) if r[1] - r[0] > .03]
                        for a, b in runs:
                            j = s.rnd.uniform(0, .025)
                            S.box(a + (0 if a == -h else .006), -.02 - j, z + .006, b - (0 if b == h else .006), .30, z + hh - .006, s.tone(.16), m=M, jit=.006, skip="b")
                        x += L
                    z, n = z + hh, n + 1

        slit = lambda z: (-.22, .22, z, z + 1.1)
        walls(2.9, -.2, 5.2, {0: [(-.7, .7, -.2, 2.6), slit(3.5)], 1: [slit(3.2)], 2: [slit(3.5)], 3: [slit(3.2)]}, 1.1)
        walls(2.5, 5.4, 14.6, {i: [slit(6.6), slit(9.4)] for i in range(4)})
        for z, h, th in ((5.2, 3.02, .22), (11.6, 2.62, .16), (14.6, 2.72, .20), (14.8, 2.86, .18)):
            for i in range(4):
                M, x = side(i, h), -h
                while x < h - .02:
                    L = min(s.rnd.uniform(.7, 1.2), h - x)
                    L = h - x if h - x - L < .4 else L
                    S.box(x + .004, 0, z, x + L - .004, .7, z + th, s.tone(.07), m=M, jit=.004)
                    x += L
        S.poly([(-2.4, -2.4, 14.99), (2.4, -2.4, 14.99), (2.4, 2.4, 14.99), (-2.4, 2.4, 14.99)], (.6, .57, .52))
        keep = s.parts
        for i, h, op in [(0, 2.9, dict(ok.door(0, 1.4, 2.6, arch=False), z=.02))] + [(i, h, dict(win(0, z, .44, 1.1, shut=False), box=None)) for i in range(4)
                          for h, z in ((2.9, 3.5 if i % 2 == 0 else 3.2), (2.5, 6.6), (2.5, 9.4))]:
            M = side(i, h)
            s.turned([op], lambda x, y, z, M=M: tuple(M @ Vector((x, y - .14, z))))
        # the clocks
        for i in range(4):
            M, z, r = side(i, 2.5), 13.1, 1.28
            C = lambda q, y: M @ Vector((q[0], y, z + q[1]))
            n = 32
            ring = lambda rr: [(rr * math.sin(math.tau * j / n), rr * math.cos(math.tau * j / n)) for j in range(n)]
            a, b, c = ring(r * 1.16), ring(r), ring(r * .97)
            D, B = s.m("Dial", "ot_paint"), s.m("Stone", "ot_stone")
            face = (.80, .74, .60) if t > 1 else (.50, .47, .39)
            D.poly([C(p, -.10) for p in ring(r)][::-1], face)
            for j in range(n):
                q = (j + 1) % n
                B.poly([C(b[j], -.17), C(b[q], -.17), C(a[q], -.17), C(a[j], -.17)][::-1], (.95, .93, .88)) if False else None
                D.poly([C(a[j], -.17), C(a[q], -.17), C(b[q], -.17), C(b[j], -.17)][::-1], GOLD if t > 1 else RUST)
                D.poly([C(a[j], .06), C(a[q], .06), C(a[q], -.17), C(a[j], -.17)][::-1], tuple(k * .7 for k in (GOLD if t > 1 else RUST)))
                D.poly([C(b[j], -.17), C(b[q], -.17), C(b[q], -.09), C(b[j], -.09)][::-1], tuple(k * .5 for k in GOLD))
            for j in range(12):
                Q = M @ Matrix.Translation((0, 0, z)) @ Matrix.Rotation(math.tau * j / 12, 4, "Y")
                w = .035 if j % 3 else .06
                D.box(-w, -.115, r * .74, w, -.10, r * .92, IRON, m=Q)
            for ang, L, w in ((-math.pi / 3, r * .52, .065), (math.pi / 3, r * .82, .045)):  # ten past ten
                Q = M @ Matrix.Translation((0, 0, z)) @ Matrix.Rotation(ang, 4, "Y")
                D.box(-w, -.15, -.18, w, -.13, L, IRON, m=Q)
        # the open belfry: a parapet with battlements, four piers, the bell, the roof
        for i in range(4):
            M = side(i, 2.62)
            for j in range(4):
                x = -2.62 + 5.24 * j / 3.55
                S.box(x, 0, 14.98, x + .8, .42, 15.85, s.tone(), m=M, jit=.012)
            S.box(-2.6, .04, 14.98, 2.6, .38, 15.35, s.tone(.05), m=M)
        for x in (-1.45, 1.45):
            for y in (-1.45, 1.45):
                s.pier(x, y, 17.4, .30, 14.98)
        for i in range(4):  # beams over the piers
            M = side(i, 1.45)
            s.beam(tuple(M @ Vector((-1.75, 0, 17.5))), tuple(M @ Vector((1.75, 0, 17.5))), .26, .24, DARK)
        s.beam((-1.45, 0, 17.35), (1.45, 0, 17.35), .16, .2, DARK)
        s.lathe("Bell", "ot_paint", 0, 0, 15.95, [(.62, 0), (.55, .16), (.42, .55), (.33, .95), (.2, 1.12), (0, 1.16)], GOLD if t == 3 else (.45, .29, .08) if t == 2 else (.20, .17, .10), 18)
        s.lathe("Bell", "ot_paint", 0, 0, 15.95, [(0, .5), (.58, 0)], (.08, .06, .03), 18)
        R, W, e, z0, zt = s.m("Roof", "ot_roof"), s.m("Wood", "ot_wood"), 2.15, 17.62, 20.3
        base = {1: (.52, .55, .47), 2: (.95, .92, .88), 3: (1, 1, 1)}[t]
        for i in range(4):
            M = side(i, 0)
            v = lambda x, k, dz=0.: tuple(M @ Vector((x, -e * (1 - k), z0 + (zt - z0) * k + dz)))
            L = math.hypot(e, zt - z0)
            R.poly([v(-e, 0), v(e, 0), v(0, 1)], base, uv=[(0, 0), (2 * e, 0), (e, L)])
            n = 21
            for j in range(n):  # real tiles along the eaves
                cx = -e + 2 * e * (j + .5) / n
                if t == 1 and s.wear_rnd.random() < .12:
                    continue
                s.barrel(R, lambda x, y, zz, cx=cx: v(cx + x, (y - .06) / L, zz), .36, lambda q: q, tuple(b * k for b, k in zip(base, s.tone(.2))), uo=(s.rnd.uniform(0, 2), s.rnd.uniform(0, 2)), n=4)
        W.poly([(-e, e, z0 - .02), (e, e, z0 - .02), (e, -e, z0 - .02), (-e, -e, z0 - .02)], (.36, .25, .17))
        s.lathe("Knob", "ot_paint", 0, 0, zt - .15, [(.10, 0), (.12, .2), (.30, .38), (.36, .6), (.28, .84), (.1, .98), (0, 1.0)], GOLD if t > 1 else RUST, 16)
        I = s.m("Iron", "ot_paint")
        I.box(-.025, -.025, zt + .8, .025, .025, zt + 2.0, IRON), I.box(-.5, -.012, zt + 1.4, .55, .012, zt + 1.46, IRON)
        I.poly([(.5, -.01, zt + 1.28), (.85, -.01, zt + 1.43), (.5, -.01, zt + 1.58)], IRON), I.poly([(.5, .01, zt + 1.58), (.85, .01, zt + 1.43), (.5, .01, zt + 1.28)], IRON)
        s.weeds(-2.8, -.9, -3.1, 4), s.weeds(.9, 2.8, -3.1, 4)
        if t > 1:
            s.pot(-1.35, -3.35, .28, RED), s.pot(1.35, -3.35, .28, RED)
        if t == 3:
            s.pot(-2.4, -3.3, .24, PINK), s.pot(2.4, -3.3, .24, PINK)
    loose(tag, t, more, "clock_tower")


def washhouse(tag, t):
    """An open lavatory: arches round a stone basin fed by a spout, a copper on the fire, lines outside."""
    arch = lambda x: dict(x=x, z=.95, w=1.35, h=1.75, arch=True, open=True, shut=False)
    shell(tag, t, "washhouse", ob.spec(3, 3, [gate(0, 1.9, 2.7, .95), arch(-2.1), arch(2.1)], [win(0, 1.5, .8, .9, shut=False)], left=[(-1.2, 1.3, 1.2), (1.4, 1.3, 1.2)], right=[(-1.2, 1.3, 1.2), (1.4, 1.3, 1.2)],
                                       room=3.1, col=(.50, .55, .50), trim=BLUE, floors=[3.25], chimney=(1.9, 1.7) if t > 1 else None, stone=True, vine=(-2.95, 3.0), pots=[(-1.25, RED), (1.25, PINK)]))

    def more(s):
        x0, x1, y0, y1 = -2.5, .9, .6, 2.1  # the basin
        for a in ((x0, y0, x1, y0 + .22, "x"), (x0, y1 - .22, x1, y1, "x"), (x0, y0 + .22, x0 + .22, y1 - .22, "y"), (x1 - .22, y0 + .22, x1, y1 - .22, "y")):
            s.masonry(a[0], a[1], 0, a[2], a[3], .62, a[4])
        s.stone(x0 - .05, y0 - .08, .62, x1 + .05, y0 + .30, .70, s.tone(.05)), s.stone(x0 - .05, y1 - .28, .62, x1 + .05, y1 + .04, .70, s.tone(.05))
        s.m("Paint", "ot_paint").poly([(x0 + .1, y0 + .1, .5), (x1 - .1, y0 + .1, .5), (x1 - .1, y1 - .1, .5), (x0 + .1, y1 - .1, .5)], WATER)
        s.stone(-1.0, y1 - .06, .6, -.6, y1 + .16, 1.35, s.tone())
        s.m("Iron", "ot_paint").box(-.83, y1 - .3, 1.05, -.77, y1, 1.11, IRON)
        if t > 1:
            s.m("Paint", "ot_paint").box(-.815, y1 - .3, .5, -.785, y1 - .27, 1.05, (.35, .45, .47))
        for x in (-1.9, -.1):  # washboards
            planks(s, -.2, 0, .2, .62, 0, OAK, Matrix.Translation((x, y0 - .12, .5)) @ Matrix.Rotation(-.55, 4, "X"), .03)
        s.tub(-2.35, -.6), s.tub(1.9, -.9, .36, .42)
        for y in (-1.5, 1.5):  # the lines
            for x in (4.2, 9.8):
                s.post(x, y, -.1, 2.15, .055, OAK)
            s.beam((4.2, y, 2.03), (9.8, y, 2.03), .018, .018, (.9, .85, .7))
            if t == 1:
                continue
            C = s.m("Cloth", "ot_paint")
            for i, c in enumerate(((.74, .71, .64), (.52, .10, .07), (.70, .68, .62), (.14, .25, .34), (.72, .55, .28))):
                if t == 2 and i % 2:
                    continue
                w, h, x = (.95, .95) if i % 2 == 0 else (.55, .62), 0, 4.65 + i * 1.05
                w, h = w
                n = 5
                for j in range(n):
                    a, b = x + w * j / n, x + w * (j + 1) / n
                    fa, fb = (.05 if j % 2 else -.03), (.05 if (j + 1) % 2 else -.03)
                    q = [(a, y + fa, 2.02 - h), (b, y + fb, 2.02 - h), (b, y, 2.04), (a, y, 2.04)]
                    s.sheet(C, q, c)
    loose(tag, t, more, "washhouse")
    k = mv.Kit(tag, 581)
    kb.prop(k, "Cauldron", 1.8, 1.7), kb.prop(k, "Bucket_Wooden_1", -1.4, -.5)
    k.fire((1.8, 1.7, .02), r=.45, stones=7)
    if t > 1:
        k.empty("Smoke", (1.9, 1.7, 3.25 + 1.5 * PITCH + 1.6))
    kb.marker(k, "Doorway", 0, -2.1, 0, (0, 1))


def ore_store(tag, t):
    def more(s):
        s.masonry(-3.2, 1.4, 0, 3.2, 1.8, 2.05)
        for x in (-3.0, -1.0, 1.0, 3.0):
            s.masonry(x - .18, -1.0, 0, x + .18, 1.4, 1.05, "y")
            s.pier(x, -1.2, 2.55, .19)
        s.beam((-3.25, -1.2, 2.62), (3.25, -1.2, 2.62), .18, .18, DARK)
        s.lean(-3.2, 3.2, (1.65, 2.12), (-1.3, 2.82), .25)
        for x, cs in ((-2.0, ((.10, .10, .11), (.16, .15, .15))), (0, ((.50, .26, .15), (.42, .30, .24))), (2.0, ((.95, .92, .86), (.8, .77, .72)))):
            for i in range(26 if t > 1 else 13):
                r, a = s.rnd.uniform(0, .72), s.rnd.uniform(0, math.tau)
                q, z = s.rnd.uniform(.13, .23), max(.04, .62 - r * .75) * s.rnd.uniform(.5, 1)
                M = Matrix.Translation((x + r * math.cos(a), .75 + r * .7 * math.sin(a), z)) @ Matrix.Rotation(s.rnd.uniform(0, 6), 4, "Z") @ Matrix.Rotation(s.rnd.uniform(-.7, .7), 4, "X")
                s.stone(-q, -q * .8, -q * .7, q, q * .8, q * .7, tuple(v * s.rnd.uniform(.8, 1.2) for v in s.rnd.choice(cs)), m=M, jit=.05)
        s.weeds(-3, 3, -1.5, 5)
    loose(tag, t, more, "ore_store")


def woodshed(tag, t):
    def more(s):
        c = DARK if t > 1 else GREY
        for x in (-2.0, 2.0):
            s.post(x, -1.3, -.1, 2.45, .09, c), s.post(x, 1.3, -.1, 2.0, .09, c)
        s.beam((-2.15, -1.3, 2.45), (2.15, -1.3, 2.45), .15, .15, c), s.beam((-2.15, 1.3, 2.0), (2.15, 1.3, 2.0), .15, .15, c)
        s.masonry(-2.15, 1.05, 0, 2.15, 1.35, .7)
        s.lean(-2.05, 2.05, (1.3, 2.12), (-1.3, 2.58))
        for row in range(6 if t > 1 else 3):
            for i in range(13):
                x, r = -1.78 + i * .29 + (row % 2) * .14, s.rnd.uniform(.115, .145)
                y = s.rnd.uniform(-.05, .05)
                s.log((x, -.25 + y, .14 + row * .245), (x, .95, .14 + row * .245), r, (.46, .33, .24), n=7)
    loose(tag, t, more, "woodshed")


def timber_yard(tag, t):
    def more(s):
        for x0 in (-2.5, 2.5):
            for row, n in enumerate((4, 3, 2) if t > 1 else (3, 2)):
                for i in range(n):
                    e = s.rnd.uniform(-.15, .15)
                    s.log((x0 + (i - (n - 1) / 2) * .54, -1.0 + e, .26 + row * .46), (x0 + (i - (n - 1) / 2) * .54, 4.0 + e, .26 + row * .46), .255, (.42, .32, .25), n=11)
            for sx in (-1, 1):
                for sy in (-1, 1):
                    s.post(x0 + sx * 1.3, 1.5 + sy * 2.0, -.1, 1.45, .06, OAK)
            for y in (-.4, 1.5, 3.4):  # (sleepers, down to the ground on the low side)
                s.m("Wood", "ot_wood").box(x0 - 1.1, y - .11, -.12, x0 + 1.1, y + .11, .03, OAK, jit=.01)
        for x in (-.8, .8):
            for e in (-1, 1):
                s.beam((x, -2.5 + e * .38, 0), (x, -2.5 - e * .16, 1.12), .08, .09, OAK)
        for x in (-1.2, 1.2):
            s.m("Wood", "ot_wood").box(x - .1, -3.97, -.12, x + .1, -3.63, .025, OAK, jit=.01)
        s.log((-1.3, -2.5, .98), (1.3, -2.5, .98), .17, (.46, .34, .26), n=11)
        for i in range(6 if t > 1 else 2):
            s.m("Wood", "ot_wood").box(-1.6, -3.95, .02 + i * .07, 1.6, -3.65, .075 + i * .07, tuple(q * 1.35 for q in OAK), jit=.012)
        s.weeds(-3.7, 3.7, -1.4, 6)
    loose(tag, t, more, "timber_yard")


def empty_cottage(tag, t):
    sp = ob.spec(3, 3, [ok.door(0), win(-1.9, 1.0, box=RED), win(1.9, 1.0, box=PINK), win(-1.9, 3.95, h=1.2, box=PINK), win(0, 3.95, h=1.2, box=RED), win(1.9, 3.95, h=1.2, box=RED)], [win(0, 1.0), win(-1.4, 3.95, h=1.2), win(1.4, 3.95, h=1.2)],
                 left=[(0, 1.0, 1.4), (0, 3.95, 1.2)], right=[(0, 1.0, 1.4), (0, 3.95, 1.2)], closed=True, col=STRAW, trim=GREEN, floors=[3.05, 2.6], lamp=.95, vine=(2.85, 4.6), pots=[(-.95, RED), (2.8, PINK)], chimney=(1.6, 1.0))
    shell(tag, t, "empty_cottage", sp)
    if t > 1:
        ob.smoke(mv.Kit(tag, 622), t, sp, 0)
        return

    def more(s):  # its board: to let
        s.post(2.2, -4.2, -.1, 1.6, .05, GREY)
        s.m("Wood", "ot_wood").box(1.72, -4.29, .95, 2.68, -4.25, 1.5, (.95, .85, .70))
        for z, w in ((1.32, .30), (1.16, .36), (1.05, .2)):
            s.m("Paint", "ot_paint").box(2.2 - w, -4.295, z, 2.2 + w, -4.29, z + .05, (.06, .04, .03))
    loose(tag, t, more, "empty_cottage")


def pump(tag, t):
    def more(s):
        s.masonry(-.26, .14, 0, .26, .56, 1.35), s.stone(-.34, .06, 1.35, .34, .64, 1.5, s.tone())
        s.lathe("Stone", "ot_stone", 0, .35, 1.5, [(.16, 0), (.2, .12), (.14, .3), (0, .36)], s.tone(), 10)
        ic = IRON if t > 1 else RUST
        s.m("Iron", "ot_paint").box(-.035, -.12, 1.0, .035, .16, 1.07, ic), s.m("Iron", "ot_paint").box(-.035, -.12, .92, .035, -.05, 1.03, ic)
        s.m("Iron", "ot_paint").box(-.025, -.03, -.05, .025, .03, .62, ic, m=Matrix.Translation((.32, .35, 1.15)) @ Matrix.Rotation(-.55, 4, "X"))
        for a in ((-.68, -.6, .68, -.46, "x"), (-.68, .02, .68, .14, "x"), (-.68, -.46, -.54, .02, "y"), (.54, -.46, .68, .02, "y")):
            s.masonry(a[0], a[1], 0, a[2], a[3], .46, a[4])
        s.m("Paint", "ot_paint").poly([(-.6, -.52, .37), (.6, -.52, .37), (.6, .08, .37), (-.6, .08, .37)], WATER)
        if t > 1:
            s.pot(-.95, .2, .2, RED), s.pot(.98, .25, .18, PINK)
        s.weeds(-.8, .8, -.7, 3)
    loose(tag, t, more, "pump")


# --- Old Rowan's hut on the hill (plans/ending.md, phase 7): three to pick from, the pick exported as rowans_hut.
# They stand with their front on the origin and go back from it, into the bank: T1 as he left it, T2 lived in.

def back_from_front(tag, t, name, sp, hd, more):
    shell(tag, t, name, sp, cy=hd + ok.REVEAL)
    loose(tag, t, more, name)
    if t > 1 and sp.get("chimney"):
        ob.smoke(mv.Kit(tag, 640), t, sp, hd + ok.REVEAL)


def seat_by_door(s, x0, x1, y=-.62):
    """A plank on two stones against the wall."""
    for x in (x0 + .18, x1 - .18):
        s.stone(x - .13, y + .06, -.1, x + .13, y + .36, .40, s.tone(), jit=.02)
    s.m("Wood", "ot_wood").box(x0, y, .40, x1, y + .4, .47, OAK if s.t > 1 else GREY, jit=.008)


def woodpile(s, x, y0, y1, rows, r=.09):
    """Split logs stacked along a side wall, their ends out."""
    for row in range(rows if s.t > 1 else 1):
        n = int((y1 - y0) / (r * 2.05))
        for i in range(n):
            y = y0 + r + i * r * 2.05 + (row % 2) * r
            q = s.rnd.uniform(r * .82, r)
            s.log((x + s.rnd.uniform(-.03, .03), y, r + row * r * 1.8), (x + .42, y, r + row * r * 1.8), q, (.46, .33, .24), n=7)


def hut_stone(tag, t):
    hd = 1.6
    sp = ob.spec(2.0, hd, [ok.door(-.55, .95, 2.0, arch=False), win(1.0, .85, .7, .85, box=RED)], [], left=[], right=[(0, .95, .7)], sw=.6, closed=True,
                 col=SAND, trim=GREEN, floors=[2.35], band=False, chimney=(1.35, .6), pots=[(-1.45, PINK)])

    def more(s):
        seat_by_door(s, .45, 1.75)
        woodpile(s, -2.8, .55, 2.7, 6)
        s.weeds(-2, 2, -.5, 5)
    back_from_front(tag, t, "hut_stone", sp, hd, more)


def hut_plaster(tag, t):
    hd = 1.6
    sp = ob.spec(2.1, hd, [ok.door(.75, .95, 2.05), win(-.95, .85, .8, 1.0, box=PINK)], [], left=[(0, .9, .8)], right=[], sw=.6, closed=True,
                 col=CREAM, trim=BLUE, floors=[2.45], band=False, chimney=(-1.3, .5), pots=[(1.65, RED)], vine=(-1.95, 2.3))

    def more(s):
        c = DARK if s.t > 1 else GREY  # a porch on two posts, the length of the front
        for x in (-2.25, 2.25):
            s.post(x, -1.65, -.1, 2.0, .07, c)
        s.beam((-2.4, -1.65, 2.05), (2.4, -1.65, 2.05), .13, .14, c)
        s.lean(-2.3, 2.3, (-1.65, 2.12), (-.02, 2.46), .25)
        seat_by_door(s, -1.6, -.3)
        woodpile(s, 2.45, .5, 2.6, 6)
        s.weeds(-2, 2, -.5, 5)
    back_from_front(tag, t, "hut_plaster", sp, hd, more)


def hut_wagon(tag, t):
    """A shepherd's wagon: planks on a bed with four iron-shod wheels, a round tin roof, a stove."""
    def more(s):
        W, P, I = s.m("Wood", "ot_wood"), s.m("Paint", "ot_paint"), s.m("Iron", "ot_paint")
        old = s.t == 1
        side = (.46, .44, .40) if old else (.20, .30, .22)
        trim = (.40, .38, .34) if old else (.72, .66, .52)
        iron = RUST if old else IRON
        w, y0, y1, z0, z1 = 1.12, .35, 4.05, .82, 2.55
        n = 20
        for e in (-1, 1):  # the long sides, board by board
            for i in range(n):
                a, b = y0 + (y1 - y0) * i / n, y0 + (y1 - y0) * (i + 1) / n
                hole = not old and e > 0 and .38 < (a + b) / 2 / y1 < .62
                c = tuple(q * k for q, k in zip(side, s.tone(.12)))
                if hole or (e > 0 and .38 < (a + b) / 2 / y1 < .62):
                    W.box(e * w - .025, a + .004, z0, e * w + .025, b - .004, 1.45, c), W.box(e * w - .025, a + .004, 2.12, e * w + .025, b - .004, z1, c)
                else:
                    W.box(e * w - .025, a + .004, z0, e * w + .025, b - .004, z1, c)
        g0, g1 = .38 * y1, .62 * y1
        s.m("Glass", "WindowGlass").box(w - .01, g0, 1.45, w + .005, g1, 2.12)
        for q in ((g0 - .05, 1.40, g1 + .05, 1.47), (g0 - .05, 2.09, g1 + .05, 2.16), (g0 - .05, 1.40, g0 + .03, 2.16), (g1 - .03, 1.40, g1 + .05, 2.16), ((g0 + g1) / 2 - .025, 1.40, (g0 + g1) / 2 + .025, 2.16)):
            W.box(w - .02, q[0], q[1], w + .055, q[2], q[3], trim)
        rise = lambda x: z1 + .42 * (1 - (x / (w + .02)) ** 2)
        k = 11
        for y, out in ((y0, -1), (y1, 1)):  # the ends, up to the round roof
            for i in range(k):
                a, b = -w + 2 * w * i / k, -w + 2 * w * (i + 1) / k
                c = tuple(q * v for q, v in zip(side, s.tone(.12)))
                if out < 0 and abs((a + b) / 2) < .42:
                    W.box(a + .004, y - .025, 2.62, b - .004, y + .025, min(rise(a), rise(b)), c)
                    continue
                W.box(a + .004, y - .025, z0, b - .004, y + .025, min(rise(a), rise(b)), c)
        planks(s, -.44, z0, .44, 2.62, y0 + .01, (.42, .40, .36) if old else (.55, .24, .13))
        for x in (-.47, .47):
            W.box(x - .04, y0 - .05, z0, x + .04, y0 + .03, 2.68, trim)
        W.box(-.55, y0 - .05, 2.62, .55, y0 + .03, 2.71, trim)
        I.box(.29, y0 - .06, 1.62, .35, y0, 1.76, iron)
        for e in (-1, 1):
            for y in (y0, y1):
                W.box(e * w - .05, y - .05, z0 - .05, e * w + .05, y + .05, z1 + .02, trim, jit=.005)
            W.box(e * w - .06, y0 - .1, z0 - .14, e * w + .06, y1 + .1, z0, DARK, jit=.005)
        W.box(-w, y0, z0 - .06, w, y1, z0, DARK)
        m = 14  # the roof: tin over hoops, its seams standing
        tin = (.30, .22, .16) if old else (.16, .20, .19)
        ring = [(-w - .16 + (2 * w + .32) * i / m) for i in range(m + 1)]
        up = lambda x, h=0.: z1 + .06 + .46 * (1 - (x / (w + .16)) ** 2) + h
        R = s.m("Paint", "ot_paint")
        for i in range(m):
            a, b = ring[i], ring[i + 1]
            c = tuple(v * s.rnd.uniform(.9, 1.1) for v in tin)
            nrm = lambda x: Vector((.92 * x / (w + .16) ** 2, 0, 1)).normalized()
            R.poly([(a, y0 - .3, up(a)), (b, y0 - .3, up(b)), (b, y1 + .25, up(b)), (a, y1 + .25, up(a))], c, n=[nrm(a), nrm(b), nrm(b), nrm(a)])
            R.poly([(a, y1 + .25, up(a, -.04)), (b, y1 + .25, up(b, -.04)), (b, y0 - .3, up(b, -.04)), (a, y0 - .3, up(a, -.04))], tuple(v * .6 for v in c))
            R.poly([(a, y0 - .3, up(a, -.04)), (b, y0 - .3, up(b, -.04)), (b, y0 - .3, up(b)), (a, y0 - .3, up(a))], c)
            R.poly([(b, y1 + .25, up(b, -.04)), (a, y1 + .25, up(a, -.04)), (a, y1 + .25, up(a)), (b, y1 + .25, up(b))], c)
        for j in range(6):
            y = y0 - .28 + (y1 - y0 + .5) * j / 5
            for i in range(m):
                a, b = ring[i], ring[i + 1]
                s.beam((a, y, up(a, .012)), (b, y, up(b, .012)), .035, .03, tuple(v * .8 for v in tin))
        for y, r in ((.95, .46), (3.4, .52)):  # the wheels and their axles
            s.log((-w - .02, y, r), (w + .02, y, r), .05, DARK, n=8)
            W.box(-.5, y - .08, r, .5, y + .08, z0 - .1, DARK)
            for e in (-1, 1):
                x = e * (w + .08)
                q = lambda a, d: (x, y + math.cos(a) * d, r + math.sin(a) * d)
                for i in range(16):
                    a, b = math.tau * i / 16, math.tau * (i + 1) / 16
                    s.beam(q(a, r - .05), q(b, r - .05), .08, .08, OAK if not old else GREY)
                    s.beam(q(a, r - .008), q(b, r - .008), .09, .02, iron)
                    if i % 2 == 0:
                        s.beam(q(a, .05), q(a, r - .07), .05, .045, (.46, .31, .21) if not old else GREY)
                s.log((x - e * .06, y, r), (x + e * .07, y, r), .085, DARK, n=10)
        for i in range(3):  # steps up to the door
            W.box(-.42, y0 - .28 - .24 * (2 - i) - .02, .19 + .2 * i, .42, y0 - .04 - .24 * (2 - i), .235 + .2 * i, OAK if not old else GREY, jit=.006)
        for e in (-1, 1):
            s.beam((e * .38, y0 - .8, -.05), (e * .38, y0 - .02, .72), .05, .12, DARK)
        if not old or True:
            x, y = -.62, 3.35
            s.lathe("Iron", "ot_paint", x, y, up(x, -.05), [(.075, 0), (.075, .72), (.12, .72), (.12, .75), (.02, .88)], iron, 10)
            if not old:
                mv.Kit(tag, 641).empty("Smoke", (x, y, up(x, .95)))
        if not old:
            s.tub(-1.75, .6, .32, .5)
            woodpile(s, 1.45, 1.55, 2.9, 4)
        s.weeds(-1.5, 1.5, -.1, 5)
    loose(tag, t, more, "hut_wagon")


FIXTURES = {f.__name__: f for f in (hut_stone, hut_plaster, hut_wagon, barn, stable, storehouse, granary, cart_shed, chapel, clock_tower, washhouse, ore_store, woodshed, timber_yard, empty_cottage, pump)}
PROJECT = ("barn", "granary", "empty_cottage", "hut_stone", "hut_plaster", "hut_wagon", "rowans_hut")  # (two states: before the noticeboard's project, and after)
ROWANS = "hut_stone"  # (the hut picked for him)
FIXTURES["rowans_hut"] = FIXTURES[ROWANS]
WEARS = {"hut_stone": {1: 1.0, 2: 1.0, 3: 1.0}, "hut_plaster": {1: .9, 2: .4, 3: .22}}  # (how bare a fixture's own walls are)
WEARS["rowans_hut"] = WEARS.get(ROWANS, ok.WEAR)
FARMS = ("barn", "stable", "granary", "cart_shed", "clock_tower")


# --- props ------------------------------------------------------------------------------------------

def bench(s, k):
    for x in (-.68, .68):
        s.masonry(x - .11, -.2, 0, x + .11, .2, .42, mortar=False)
    for i in range(3):
        s.m("Wood", "ot_wood").box(-.9, -.23 + i * .15, .42, .9, -.09 + i * .15, .47, tuple(q * v for q, v in zip(OAK, s.tone())), jit=.004)
    for x in (-.7, .7):
        s.beam((x, .17, .44), (x, .29, .92), .05, .06, IRON)
    for i in range(2):
        s.beam((-.9, .21 + i * .045, .64 + i * .18), (.9, .21 + i * .045, .64 + i * .18), .035, .13, OAK)


def planter(s, k):
    s.masonry(-.56, -.22, 0, .56, .22, .36), s.stone(-.6, -.26, .36, .6, .26, .43, s.tone(.05))
    s.m("Paint", "ot_paint").box(-.52, -.18, .42, .52, .18, .445, (.05, .035, .02))
    for i in range(5):
        s.plant(Vector((-.42 + i * .21, s.rnd.uniform(-.05, .05), .58)), .26, (RED, PINK, RED, IVY, PINK)[i], 3, drop=.14 if i % 2 == 0 else 0)


def well(s, k):
    n = 14
    for row in range(4):
        for i in range(n):
            a = math.tau * (i + .5 * (row % 2)) / n
            M = Matrix.Rotation(a, 4, "Z") @ Matrix.Translation((0, -.62, 0))
            s.stone(-.145, -.12, row * .17 + .003, .145, .12, row * .17 + .165, s.tone(), m=M, jit=.008)
    for i in range(9):
        M = Matrix.Rotation(math.tau * i / 9, 4, "Z") @ Matrix.Translation((0, -.62, 0))
        s.stone(-.265, -.17, .68, .265, .15, .77, s.tone(.07), m=M, jit=.006)
    s.lathe("Paint", "ot_paint", 0, 0, .42, [(.55, 0), (0, 0)], WATER, 16)
    for x in (-.74, .74):
        s.post(x, 0, .3, 2.1, .06, DARK)
    s.log((-.86, 0, 1.55), (.86, 0, 1.55), .06, OAK)
    s.beam((.84, 0, 1.55), (.84, -.26, 1.55), .035, .035, IRON), s.beam((.84, -.26, 1.55), (1.0, -.26, 1.55), .035, .035, DARK)
    s.beam((0, 0, .95), (0, 0, 1.52), .022, .022, (.9, .75, .5))
    s.lathe("Wood", "ot_wood", 0, 0, .74, [(0, 0), (.11, 0), (.14, .22), (.12, .22), (.1, .1), (0, .1)], OAK, 10)
    s.tilted(-.62, 1.98, 0, 2.28, -.95, .95), s.tilted(.62, 1.98, 0, 2.28, -.95, .95)
    s.m("Roof", "ot_roof").box(-.97, -.07, 2.3, .97, .07, 2.38, (.9, .85, .8), jit=.01)
    s.plant(Vector((-.3, -.62, .9)), .22, RED, 3), s.plant(Vector((.15, .62, .9)), .2, PINK, 3)


def fountain(s, k):
    n, S = 8, s.m("Stone", "ot_stone")
    for i in range(n):
        M = Matrix.Rotation(math.tau * i / n, 4, "Z") @ Matrix.Translation((0, -1.32, 0))
        S.box(-.60, -.10, -.1, .60, .14, .10, s.tone(.06), m=M), S.box(-.545, 0, .10, .545, .16, .44, s.tone(.06), m=M), S.box(-.60, -.10, .44, .60, .2, .54, (1.05, 1.03, .98), m=M)
        S.box(-.30, -.02, .16, .30, .02, .38, (.8, .77, .7), m=M)
    s.lathe("Paint", "ot_paint", 0, 0, .43, [(1.28, 0), (0, 0)], WATER, 24)
    s.lathe("Stone", "ot_stone", 0, 0, 0, [(.38, 0), (.38, .46), (.24, .52), (.16, .62), (.15, .80), (.22, .92), (.15, 1.02), (.2, 1.1), (.50, 1.24), (.68, 1.36), (.68, 1.42), (.6, 1.40), (.5, 1.34)], (1, .98, .93), 20)
    s.lathe("Paint", "ot_paint", 0, 0, 1.37, [(.58, 0), (0, 0)], WATER, 20)
    s.lathe("Stone", "ot_stone", 0, 0, 1.33, [(.12, 0), (.07, .14), (.13, .24), (.1, .36), (0, .46)], (1, .98, .93), 14)
    for i in range(8):  # falling water
        M = Matrix.Rotation(math.tau * (i + .5) / 8, 4, "Z") @ Matrix.Translation((0, -.70, 0))
        s.m("Paint", "ot_paint").box(-.022, -.012, .43, .022, .012, 1.40, (.36, .46, .48), m=M)


def lamp_post(s, k):
    I = s.m("Iron", "ot_paint")
    s.stone(-.17, -.17, -.05, .17, .17, .16, s.tone())
    s.lathe("Iron", "ot_paint", 0, 0, .16, [(.12, 0), (.12, .06), (.07, .14), (.055, .5), (.075, .54), (.045, .6), (.04, 2.2), (.06, 2.24), (.035, 2.3), (.03, 2.42), (0, 2.46)], IRON, 10)
    I.box(0, -.014, 2.47, .5, .014, 2.50, IRON)
    p = [(.03 + .30 * math.sin(a), 2.2 + .26 * (1 - math.cos(a))) for a in [math.pi / 2 * i / 5 for i in range(6)]]
    for (x0, z0), (x1, z1) in zip(p, p[1:]):
        s.beam((x0, 0, z0), (x1, 0, z1), .022, .022, IRON)
    x, z = .42, 2.17
    I.box(x - .008, -.008, z + .27, x + .008, .008, 2.48, IRON)
    s.lathe("Iron", "ot_paint", x, 0, z + .24, [(.16, 0), (.05, .09), (.03, .12), (0, .12)], IRON, 4, math.pi / 4)
    I.box(x - .085, -.085, z - .02, x + .085, .085, z, IRON)
    for a in (-1, 1):
        for b in (-1, 1):
            I.box(x + a * .085 - .008, b * .085 - .008, z, x + a * .085 + .008, b * .085 + .008, z + .25, IRON, skip="du")
    k.box("Lamp", (.14, .14, .22), (x, 0, z + .12), ("neutral.1", "accent.3", "neutral.1"))


def noticeboard(s, k):
    for x in (-.92, .92):
        s.pier(x, 0, .62, .13), s.post(x, 0, .55, 2.25, .065, DARK)
    for i in range(6):
        s.m("Wood", "ot_wood").box(-.86, -.035, .90 + i * .185, .86, .035, .90 + (i + 1) * .185 - .005, tuple(q * v for q, v in zip(OAK, s.tone())))
    for z in (.84, 2.0):
        s.beam((-.98, 0, z), (.98, 0, z), .11, .08, DARK)
    s.tilted(-.42, 2.18, 0, 2.42, -1.12, 1.12, .04), s.tilted(.42, 2.18, 0, 2.42, -1.12, 1.12, .04)
    s.m("Roof", "ot_roof").box(-1.13, -.06, 2.44, 1.13, .06, 2.51, (.9, .85, .8), jit=.01)
    notes = ((-.55, 1.68, .36, .28, .05), (-.05, 1.62, .3, .38, -.08), (.48, 1.7, .34, .26, .1), (-.42, 1.18, .32, .3, -.06), (.22, 1.2, .4, .3, .04), (.66, 1.14, .22, .28, -.12))
    for i, (x, z, w, h, a) in enumerate(notes):
        M = Matrix.Translation((x, -.05, z)) @ Matrix.Rotation(a, 4, "Y")
        P = s.m("Paper", "ot_paint")
        P.box(-w / 2, -.004, -h / 2, w / 2, .004, h / 2, ((.80, .73, .56), (.74, .66, .50))[i % 2], m=M)
        for j in range(4):
            q = w * s.rnd.uniform(.28, .4)
            P.box(-w * .4, -.006, h * .28 - j * h * .17, -w * .4 + q * 2, -.004, h * .28 - j * h * .17 + .012, (.16, .11, .08), m=M, skip="blrdu")
        P.box(-.014, -.02, h * .4, .014, 0, h * .4 + .028, (.45, .05, .03), m=M)
    s.plant(Vector((-.92, -.3, .25)), .26, RED, 3), s.plant(Vector((.92, -.3, .25)), .24, PINK, 3)


def flower_basket(s, k):
    s.m("Iron", "ot_paint").box(-.012, -.55, 2.09, .012, -.05, 2.112, IRON)
    for e in (-1, 1):
        s.beam((0, -.5, 2.1), (e * .15, -.5, 1.84), .01, .01, IRON)
    s.lathe("Wood", "ot_wood", 0, -.5, 1.66, [(0, 0), (.12, .02), (.19, .18), (.17, .18)], OAK, 12)
    for i in range(5):
        a = math.tau * i / 5
        s.plant(Vector((.11 * math.cos(a), -.5 + .11 * math.sin(a), 1.9)), .19, RED if i % 2 else PINK, 2, drop=.15 if i in (3, 4) else 0)
    s.plant(Vector((0, -.5, 1.72)), .2, IVY, 3)


def barrel(s, k):
    kb.prop(k, "Barrel", 0, 0)


def crates(s, k):
    kb.prop(k, "FarmCrate_Empty", 0, 0), kb.prop(k, "FarmCrate_Apple", .04, .03, .32)


def signpost(s, k):
    s.post(0, 0, -.1, 2.1, .06, DARK)
    s.stone(-.2, -.2, -.05, .2, .2, .14, s.tone(), jit=.02)
    for z, rot in ((1.85, .5), (1.5, -2.4)):
        M = Matrix.Translation((0, 0, z)) @ Matrix.Rotation(rot, 4, "Z")
        W, c = s.m("Wood", "ot_wood"), OAK
        q = [(-.05, -.11), (.75, -.11), (.92, 0), (.75, .11), (-.05, .11)]
        for y, f in ((-.09, 1), (-.05, -1)):
            W.poly([M @ Vector((a, y, b)) for a, b in q][::f], c)
        for (a, b), (e, g) in zip(q, q[1:] + q[:1]):
            W.poly([M @ Vector(v) for v in ((a, -.05, b), (e, -.05, g), (e, -.09, g), (a, -.09, b))], c)


def terrace(s, k):
    x, y = -2.6, -1.05  # flagstones
    s.stone(-2.62, -1.07, -.2, 2.62, 1.47, .02, MORTAR)
    while y < 1.4:
        h, x = min(.62, 1.45 - y), -2.6
        while x < 2.55:
            L = s.rnd.uniform(.5, .95)
            L = 2.6 - x if 2.6 - x - L < .3 else L
            v = s.rnd.uniform(.62, .82)
            s.stone(x + .008, y + .008, -.1, x + L - .008, y + h - .008, .055 + s.rnd.uniform(0, .006), (v, v * .95, v * .88), skip="d")
            x += L
        y += h
    s.canopy(-2.55, 2.55, (-1.0, 2.2), (1.4, 2.62), (.52, .06, .04))
    for i, tx in enumerate((-1.25, 1.25)):
        ob.cafe_table(k, tx, .1)
        ob.cafe_stool(k, tx - .72, .1, "Seat%d" % (i * 2 + 1), (1, 0)), ob.cafe_stool(k, tx + .72, .1, "Seat%d" % (i * 2 + 2), (-1, 0))
        mv.mark("Table%d" % (i + 1), (tx, -.75, 0), (0, 1))
        s.lathe("Pot", "ot_paint", tx - .12, .12, .74, [(.04, 0), (.055, .08), (.045, .08)], ok.POT, 8), s.plant(Vector((tx - .12, .12, .88)), .1, RED, 2)
    mv.mark("Serve", (0, .95, 0), (0, -1))
    s.pot(-2.35, -.75, .24, RED), s.pot(2.35, .9, .24, PINK)
    M = Matrix.Translation((1.95, -1.0, .06)) @ Matrix.Rotation(-.2, 4, "X")
    s.m("Paint", "ot_paint").box(-.25, 0, .05, .25, .03, .78, (.05, .055, .05), m=M)
    for q in ((-.29, .0, -.25, .84), (.25, .0, .29, .84), (-.29, .78, .29, .84)):
        s.m("Wood", "ot_wood").box(q[0], -.01, q[1], q[2], .04, q[3], OAK, m=M)
    for i in range(4):
        s.m("Paint", "ot_paint").box(-.18, -.004, .62 - i * .13, .02 + .05 * (i % 3), 0, .65 - i * .13, (.7, .68, .6), m=M)


def cafe(s, k):
    """Two tables out on the square under their parasols, four stools each (phase 8: StreetLife)."""
    n = 0
    for tx, col in ((-1.75, (.52, .06, .04)), (1.75, (.70, .62, .46))):
        ob.cafe_table(k, tx, 0)
        for dx, dy in ((-.74, 0), (.74, 0), (0, -.74), (0, .74)):
            n += 1
            ob.cafe_stool(k, tx + dx, dy, "Seat%d" % n, (-dx / .74, -dy / .74))
        s.log((tx + .3, .3, 0), (tx + .3, .3, 2.62), .022, OAK)
        s.lathe("Stone", "ot_stone", tx + .3, .3, 0, [(.2, 0), (.2, .07), (.05, .1)], (.7, .67, .6), 12)
        C, m = s.m("Cloth", "ot_paint"), 8
        for i in range(m):  # eight panels, a short valance
            q = [Vector((tx + .3 + 1.28 * math.cos(math.tau * j / m), .3 + 1.28 * math.sin(math.tau * j / m), 2.16)) for j in (i, i + 1)]
            top, c = Vector((tx + .3, .3, 2.62)), tuple(v * (1. if i % 2 else .86) for v in col)
            C.poly([q[0], q[1], top], c), C.poly([top, q[1], q[0]], tuple(v * .8 for v in c))
            d = [v - Vector((0, 0, .15)) for v in q]
            C.poly([d[0], d[1], q[1], q[0]], c), C.poly([q[0], q[1], d[1], d[0]], tuple(v * .8 for v in c))
        s.lathe("Pot", "ot_paint", tx - .1, .1, .74, [(.04, 0), (.055, .08), (.045, .08)], ok.POT, 8), s.plant(Vector((tx - .1, .1, .88)), .1, RED, 2)
    s.pot(0, .5, .26, PINK)


def basket(s, k):
    """A shopping basket, hanging from its handle's top (the hand): bread and apples in it."""
    W, n = "Wood", 14
    wicker, prof = (.42, .27, .11), [(0, 0), (.112, 0)]
    for i in range(7):  # (woven: a ridge to each row)
        prof += [(.118 + .0055 * i, .012 + .022 * i), (.111 + .0055 * i, .022 + .022 * i)]
    s.lathe("Wicker", "ot_paint", 0, 0, -.40, prof + [(.160, .160), (.160, .172), (.142, .172), (.12, .05), (0, .05)], wicker, n)
    arc = [Vector((.148 * math.cos(math.pi * i / 10), 0, -.235 + .235 * math.sin(math.pi * i / 10))) for i in range(11)]
    for a, b in zip(arc, arc[1:]):
        s.log(a, b, .010, (.95, .66, .36), (.8, .55, .3), 6)
    for i in range(6):
        a = math.tau * i / 6 + .3
        s.lathe("Goods", "ot_paint", .07 * math.cos(a), .07 * math.sin(a), -.30, [(0, 0), (.033, .012), (.04, .04), (.028, .066), (0, .074)], APPLE if i % 3 else LEMON, 7)
    s.lathe("Goods", "ot_paint", .02, .01, -.265, [(0, 0), (.07, .005), (.088, .03), (.078, .062), (.045, .084), (0, .092)], (.46, .24, .07), 12)


def pigeon(s, k):
    """A town pigeon, facing -Y, its feet at the origin. Its spread wings (Wings) are drawn flat from their shoulders."""
    GREY_, DARK_, PALE, PINKY = (.10, .108, .135), (.022, .024, .032), (.19, .20, .225), (.42, .12, .09)

    def tube(piece, rings, n=9):
        """Rings (y, z, half width, half height, colour) along the bird."""
        M = s.m(piece, "ot_paint")
        pt = lambda r, j: Vector((r[2] * math.cos(math.tau * j / n), r[0], r[1] + r[3] * math.sin(math.tau * j / n)))
        nm = lambda r, j: (math.cos(math.tau * j / n), 0., math.sin(math.tau * j / n))
        for a, b in zip(rings, rings[1:]):
            for j in range(n):
                q = [(a, j), (a, j + 1), (b, j + 1), (b, j)]
                M.poly([pt(r, i) for r, i in q][::-1], b[4], [(i * .02, r[0]) for r, i in q][::-1], n=[nm(r, i) for r, i in q][::-1])
    tube("Body", [(-.095, .135, .004, .004, PALE), (-.085, .135, .034, .036, GREY_), (-.05, .130, .052, .054, GREY_), (.0, .125, .057, .056, GREY_), (.05, .125, .046, .042, PALE),
                  (.09, .125, .028, .022, GREY_), (.15, .118, .032, .008, GREY_), (.185, .114, .036, .005, DARK_), (.187, .114, .002, .002, DARK_)])
    M = s.m("Body", "ot_paint")
    for e in (-1, 1):  # folded wings: pale, two dark bars, dark tips over the tail
        for y0, y1, z0, w0, w1, c in ((-.06, .02, .150, .050, .058, PALE), (.02, .035, .150, .058, .056, DARK_), (.035, .055, .149, .056, .050, PALE), (.055, .068, .147, .050, .046, DARK_), (.068, .15, .145, .046, .016, GREY_)):
            z1 = z0 - (y1 - y0) * .2
            q = [(e * (w0 + .004), y0, z0 - .035), (e * (w1 + .004), y1, z1 - .030), (e * w1 * .45, y1, z1 + .025), (e * w0 * .45, y0, z0 + .030)]
            M.poly(q if e > 0 else q[::-1], c)
        s.log((e * .02, .01, .08), (e * .022, .0, .012), .005, PINKY, PINKY, 5, "Legs"), s.log((e * .022, .015, .006), (e * .022, -.03, .004), .005, PINKY, PINKY, 4, "Legs")
    tube("Head", [(-.045, .140, .036, .040, (.045, .13, .085)), (-.072, .175, .025, .026, (.12, .055, .12)), (-.085, .205, .021, .022, (.09, .10, .13)), (-.105, .212, .018, .018, (.09, .10, .13)), (-.118, .210, .008, .008, GREY_), (-.140, .203, .002, .002, DARK_)][::-1])
    for e in (-1, 1):
        s.log((e * .016, -.103, .216), (e * .0195, -.104, .216), .0045, (.55, .16, .03), (.02, .01, .01), 6, "Head")
    for e in (-1, 1):  # spread: from the shoulder out
        W = s.m("Wings", "ot_paint")
        for x0, x1, f0, f1, b0, b1, c in ((.03, .13, -.05, -.07, .06, .055, PALE), (.13, .22, -.07, -.045, .055, .05, GREY_), (.22, .31, -.045, .02, .05, .045, DARK_)):
            q = [(e * x0, f0, .155), (e * x1, f1, .155), (e * x1, b1, .15), (e * x0, b0, .15)]
            W.poly(q if e > 0 else q[::-1], c), W.poly([(x, y, z - .004) for x, y, z in (q[::-1] if e > 0 else q)], PALE)


def counter(s, w, front=True, high=.9, y0=-.45, y1=.25):
    for i in range(4):
        a = y0 + (y1 - y0) * i / 4
        s.m("Wood", "ot_wood").box(-w / 2, a + .003, high - .05, w / 2, a + (y1 - y0) / 4 - .003, high, tuple(q * v for q, v in zip(OAK, s.tone())), jit=.003)
    for x in (-w / 2 + .15, w / 2 - .15):
        for y in (y0 + .08, y1 - .08):
            s.post(x, y, 0, high - .05, .035, DARK)


def cloth_front(s, w, col, high=.9, y=-.46):
    C, n = s.m("Cloth", "ot_paint"), 16
    for i in range(n):  # hanging over the counter's edge in folds
        a, b = -w / 2 + w * i / n, -w / 2 + w * (i + 1) / n
        fa, fb = -.02 - .045 * (i % 2), -.02 - .045 * ((i + 1) % 2)
        c = tuple(q * (1.0 if i % 2 else .82) for q in col)
        C.poly([(a, y + fa, .12), (b, y + fb, .12), (b, y - .008, high + .006), (a, y - .008, high + .006)], c)
    C.poly([(-w / 2, y - .008, high + .006), (w / 2, y - .008, high + .006), (w / 2, y + .3, high + .006), (-w / 2, y + .3, high + .006)], col)


def heap(s, x, y, z, w, d, col, r=.055, n=14, piece="Goods"):
    """A crate of round things."""
    W = s.m("Wood", "ot_wood")
    W.box(x - w / 2, y - d / 2, z, x + w / 2, y + d / 2, z + .03, OAK)
    for q in ((x - w / 2, y - d / 2, x + w / 2, y - d / 2 + .02), (x - w / 2, y + d / 2 - .02, x + w / 2, y + d / 2), (x - w / 2, y - d / 2, x - w / 2 + .02, y + d / 2), (x + w / 2 - .02, y - d / 2, x + w / 2, y + d / 2)):
        W.box(q[0], q[1], z, q[2], q[3], z + .15, tuple(k * 1.2 for k in OAK))
    nx, ny = max(1, int((w - .06) / (2 * r))), max(1, int((d - .06) / (2 * r)))
    for layer in range(2):
        for i in range(nx - layer):
            for j in range(ny - layer):
                px, py = x + (i - (nx - layer - 1) / 2) * 2 * r, y + (j - (ny - layer - 1) / 2) * 2 * r
                c = tuple(k * v for k, v in zip(col, s.tone(.2)))
                s.lathe(piece, "ot_paint", px + s.rnd.uniform(-.008, .008), py, z + .09 + layer * r * 1.5, [(0, 0), (r * .62, r * .12), (r * .95, r * .6), (r, r), (r * .84, r * 1.5), (r * .45, r * 1.82), (0, r * 1.88)] if r > .07 else
                        [(0, 0), (r * .8, r * .3), (r, r), (r * .74, r * 1.68), (0, r * 1.88)], c, 11 if r > .07 else 8, s.rnd.uniform(0, 6))


APPLE, LEMON, CABBAGE, ORANGE, AUBERGINE, ONION = (.48, .035, .025), (.72, .50, .05), (.13, .27, .06), (.68, .20, .025), (.10, .02, .07), (.55, .30, .12)


def goods_fruit(s, k, w):
    cs = [APPLE, LEMON, CABBAGE, ORANGE, AUBERGINE]
    n = max(3, round(w / .56))
    for i in range(n):
        heap(s, -w / 2 + w * (i + .5) / n, -.1, .9, w / n - .06, .5, cs[i % 5], .085 if i % 5 == 2 else .05)
    kb.prop(k, "FarmCrate_Carrot", -w / 2 + .35, -.95), kb.prop(k, "FarmCrate_Apple", w / 2 - .4, -.95), kb.prop(k, "Bag", w / 2 - .3, .55)


def goods_bread(s, k, w):
    cloth_front(s, w, (.70, .64, .52))
    for y in (-.28, .0):
        ob.round_loaves(k, -w * .2, y, .91, max(2, round(w * .5 / .36)), .36)
    for i in range(3):  # cheeses
        x = w / 2 - .3 - i * .36
        s.lathe("Goods", "ot_paint", x, -.08, .906, [(.15, 0), (.16, .05), (.15, .11), (0, .12)], (.72, .50, .16) if i % 2 else (.76, .66, .42), 14)
    s.lathe("Goods", "ot_paint", w / 2 - .3, -.08, 1.02, [(.12, 0), (.13, .04), (.12, .09), (0, .1)], (.66, .40, .10), 14)
    kb.prop(k, "Barrel", -w / 2 + .3, .75)


def goods_cloth(s, k, w):
    cs = [(.45, .05, .04), (.08, .18, .28), (.68, .45, .12), (.12, .24, .12), (.70, .64, .52), (.35, .10, .22)]
    n = int(w / .34)
    for i in range(n):  # rolls lying on the counter
        x = -w / 2 + .2 + i * (w - .4) / (n - 1)
        for j in range(2 if i % 3 else 1):
            M = s.m("Goods", "ot_paint")
            c, r, z = cs[(i + j * 2) % 6], .085, .99 + j * .15
            v = [[(x + r * math.cos(math.tau * q / 14), y, z + r * math.sin(math.tau * q / 14)) for q in range(14)] for y in (-.42, .2)]
            N = [(math.cos(math.tau * q / 14), 0, math.sin(math.tau * q / 14)) for q in range(14)]
            for q in range(14):
                p = (q + 1) % 14
                M.poly([v[0][q], v[0][p], v[1][p], v[1][q]][::-1], c, n=[N[q], N[p], N[p], N[q]][::-1])
            M.poly(v[0], tuple(b * .7 for b in c)), M.poly(v[1][::-1], tuple(b * .7 for b in c))
    cloth_front(s, w, cs[1])
    for i in range(4):  # lengths hung at the back
        x, c, C = -w / 2 + w * (i + .5) / 4, cs[(i * 2 + 1) % 6], s.m("Cloth", "ot_paint")
        for j in range(4):
            a, b = x - .25 + j * .125, x - .25 + (j + 1) * .125
            fa, fb = .03 * (j % 2), .03 * ((j + 1) % 2)
            q = [(a, .62 + fa, .75), (b, .62 + fb, .75), (b, .62, 1.95), (a, .62, 1.95)]
            s.sheet(C, q, c)
    s.beam((-w / 2, .62, 1.96), (w / 2, .62, 1.96), .03, .03, DARK)
    for x in (-w / 2, w / 2):
        s.post(x, .62, 0, 2.0, .03, DARK)


def goods_pots(s, k, w):
    shapes = [[(.08, 0), (.15, .12), (.14, .22), (.08, .30), (.10, .34), (.085, .34)], [(.10, 0), (.17, .10), (.18, .13), (.16, .13)], [(.06, 0), (.11, .10), (.12, .20), (.05, .33), (.065, .38), (.05, .38)]]
    cs = [ok.POT, (.52, .24, .12), (.10, .20, .26), (.62, .54, .40), (.30, .13, .07)]
    n = int(w / .36)
    for i in range(n):
        for y in (-.28, .06):
            s.lathe("Goods", "ot_paint", -w / 2 + .2 + i * (w - .4) / (n - 1), y, .9, shapes[(i + (y > 0)) % 3], cs[(i * 2 + (y > 0)) % 5], 16)
    for i, (x, r) in enumerate(((-w / 2 + .3, .24), (-w / 2 + .85, .18), (w / 2 - .35, .22))):
        s.lathe("Goods", "ot_paint", x, -.92, 0, [(r * .6, 0), (r, r * 1.1), (r * .95, r * 1.9), (r * .55, r * 2.6), (r * .7, r * 2.8), (r * .55, r * 2.8)], cs[i % 2], 20)


def goods_flowers(s, k, w):
    for row, (y, z) in enumerate(((-.95, 0), (-.62, .30), (-.1, .9))):
        if row == 1:
            s.m("Wood", "ot_wood").box(-w / 2, -.80, .24, w / 2, -.46, .30, OAK)
        n = round(w / .42)
        for i in range(n):
            x = -w / 2 + w * (i + .5) / n
            s.lathe("Pot", "ot_paint", x, y, z, [(.10, 0), (.14, .2), (.125, .2)], ok.POT if (i + row) % 3 else (.32, .33, .33), 10)
            s.plant(Vector((x, y, z + .32)), .21, RED if (i + row) % 3 == 0 else PINK if (i + row) % 3 == 1 else IVY, 3)


def goods_fish(s, k, w):
    cloth_front(s, w, (.10, .22, .30))
    for x in (-w / 4, w / 4):
        s.m("Wood", "ot_wood").box(x - w / 4 + .05, -.42, .9, x + w / 4 - .05, .2, .95, OAK)
        for i in range(max(3, int(w / 2 / .2))):
            cx, c = x - w / 4 + .16 + i * .19, s.rnd.choice(((.34, .38, .40), (.42, .40, .34), (.40, .22, .17)))
            M, n = s.m("Goods", "ot_paint"), 8
            pr = [(-.24, .012, .0), (-.19, .05, .0), (-.05, .062, .0), (.08, .04, .0), (.17, .012, .0), (.25, .055, .0)]
            for (y0, r0, _), (y1, r1, _) in zip(pr, pr[1:]):
                for j in range(n):
                    a, b = math.tau * j / n, math.tau * (j + 1) / n
                    f = lambda y, r, q: (cx + r * math.cos(q), -.11 + y, .985 + r * .55 * math.sin(q))
                    M.poly([f(y0, r0, a), f(y1, r1, a), f(y1, r1, b), f(y0, r0, b)], tuple(v * (1.25 if math.sin(a) < 0 else .8) for v in c),
                           n=[Vector((math.cos(q), 0, math.sin(q) * 1.6)).normalized()[:] for q in (a, a, b, b)])
    kb.prop(k, "Barrel", w / 2 - .3, .75), kb.prop(k, "Bucket_Wooden_1", -w / 2 + .3, -.85)


STALLS = {"fruit": (goods_fruit, (.10, .26, .10)), "bread": (goods_bread, (.60, .33, .07)), "cloth": (goods_cloth, (.08, .19, .30)), "pots": (goods_pots, (.55, .15, .05)),
          "flowers": (goods_flowers, (.52, .06, .04)), "fish": (goods_fish, (.08, .19, .30))}


def stall(name, open_air):
    def draw(s, k):
        w = 2.5
        counter(s, w)
        STALLS[name][0](s, k, w)
        if open_air:
            s.canopy(-w / 2 - .15, w / 2 + .15, (-.95, 2.12), (.72, 2.52), STALLS[name][1])
    return draw


def market_stall(s, k):
    """The one you trade at (MarketStall): a bit of everything under a red awning."""
    w = 3.0
    counter(s, w), cloth_front(s, w, (.45, .06, .04))
    for i, c in enumerate((APPLE, LEMON, CABBAGE)):
        heap(s, -1.2 + i * .52, -.08, .9, .46, .44, c, .085 if i == 2 else .05)
    ob.round_loaves(k, .75, -.2, .91, 2, .38), ob.round_loaves(k, .75, .08, .91, 2, .38)
    kb.prop(k, "FarmCrate_Carrot", 1.25, -.95), kb.prop(k, "Barrel", 1.95, .3), kb.prop(k, "Crate_Wooden", -2.0, .15), kb.prop(k, "Bag", -1.3, -.95)
    s.canopy(-w / 2 - .12, w / 2 + .12, (-1.0, 2.16), (.78, 2.6), (.52, .06, .04))
    s.pot(1.75, -.85, .2, RED)


# --- the Lantern Festival's pieces (plans/ending.md, phase 4: FestivalSquare) ------------------------
# Pieces ending in a number come in one by one as you bring the goods (Fish1.., Bread1.., Logs1..).

WINE, LINEN = (.34, .035, .04), (.70, .64, .52)


def fest_stage(s, k):
    """A little stage, a step up at its front corner, a cloth hung behind."""
    w, d, h, n = 1.8, 1.3, .46, 18
    for i in range(n):
        a = -w + 2 * w * i / n
        s.m("Stage", "ot_wood").box(a + .003, -d, h - .05, a + 2 * w / n - .003, d, h + s.rnd.uniform(-.002, .002), tuple(q * v for q, v in zip(OAK, s.tone(.16))), jit=.002)
    for x in (-w + .1, 0, w - .1):
        for y in (-d + .1, 0, d - .1):
            s.post(x, y, 0, h - .05, .055, DARK)
    for y in (-d + .06, d - .06):
        s.beam((-w, y, h - .11), (w, y, h - .11), .06, .12, DARK)
    for i in range(24):  # a skirt of cloth along the front
        a, b = -w + 2 * w * i / 24, -w + 2 * w * (i + 1) / 24
        fa, fb, c = -.02 - .035 * (i % 2), -.02 - .035 * ((i + 1) % 2), tuple(q * (1. if i % 2 else .8) for q in WINE)
        s.m("Cloth", "ot_paint").poly([(a, -d + fa, .05), (b, -d + fb, .05), (b, -d - .006, h - .04), (a, -d - .006, h - .04)], c)
    s.m("Stage", "ot_wood").box(w - .95, -d - .36, .17, w - .15, -d - .06, .22, OAK)
    for x in (w - .9, w - .2):
        s.m("Stage", "ot_wood").box(x - .03, -d - .33, 0, x + .03, -d - .09, .17, DARK)
    for x in (-w + .07, w - .07):
        s.post(x, d - .07, 0, 2.95, .05, DARK), s.post(x, -d + .07, 0, 2.75, .045, DARK)
        s.beam((x, d - .07, 2.55), (x, d - .55, 2.86), .045, .045, DARK), s.beam((x, -d, 2.72), (x, d, 2.92), .05, .06, DARK)
    s.beam((-w - .12, d - .07, 2.95), (w + .12, d - .07, 2.95), .07, .09, DARK)
    s.beam((-w - .12, -d + .07, 2.78), (w + .12, -d + .07, 2.78), .06, .07, DARK)
    m, C = 26, s.m("Cloth", "ot_paint")
    for i in range(m):  # the hanging: wine red, a linen band down each side
        a, b = -w + .14 + (2 * w - .28) * i / m, -w + .14 + (2 * w - .28) * (i + 1) / m
        fa, fb, c = .045 * math.sin(i * 1.7), .045 * math.sin((i + 1) * 1.7), LINEN if i in (2, 3, m - 4, m - 3) else WINE
        s.sheet(C, [(a, d - .14 + fa, h + .06), (b, d - .14 + fb, h + .06), (b, d - .12, 2.9), (a, d - .12, 2.9)], tuple(q * (1. if i % 2 else .86) for q in c))
    for x in (-.55, .5):  # two stools for the players
        s.lathe("Wood", "ot_wood", x, .35, h + .40, [(.0, 0), (.17, 0), (.17, .04), (0, .04)], OAK, 12)
        for q in range(3):
            t = math.tau * q / 3 + x
            s.log((x + .08 * math.cos(t), .35 + .08 * math.sin(t), h + .41), (x + .15 * math.cos(t), .35 + .15 * math.sin(t), h), .018, DARK, OAK, 6)
    s.pot(-w + .3, -d + .28, .2, RED)


def fest_table(s, k):
    """A long table on trestles, a bench each side: six seats."""
    for i in range(4):
        s.m("Table", "ot_wood").box(-1.2, -.36 + i * .18 + .002, .70, 1.2, -.18 + i * .18 - .002, .74, tuple(q * v for q, v in zip(OAK, s.tone())), jit=.003)
    for x in (-.85, .85):
        for e in (-1, 1):
            s.beam((x, e * .30, 0), (x, e * .06, .70), .06, .06, DARK)
        s.beam((x, -.30, .66), (x, .30, .66), .06, .07, DARK), s.beam((x, -.22, .22), (x, .22, .22), .035, .06, DARK)
    s.beam((-.85, 0, .40), (.85, 0, .40), .035, .07, DARK)
    n = 0
    for e in (-1, 1):
        s.m("Wood", "ot_wood").box(-1.15, e * .74 - .13, .41, 1.15, e * .74 + .13, .455, tuple(q * v for q, v in zip(OAK, s.tone())), jit=.003)
        for x in (-.9, .9):
            s.beam((x, e * .74 - .10, 0), (x, e * .74 - .04, .41), .05, .05, DARK), s.beam((x, e * .74 + .10, 0), (x, e * .74 + .04, .41), .05, .05, DARK)
        for x in (-.75, 0, .75):
            n += 1
            mv.mark("Seat%d" % n, (x, e * .74, 0), (0, -e))
    C = s.m("Cloth", "ot_paint")
    C.poly([(-1.215, -.17, .746), (1.215, -.17, .746), (1.215, .17, .746), (-1.215, .17, .746)], LINEN)  # a runner
    for e in (-1, 1):
        q = [(e * 1.215, -.17, .746), (e * 1.215, .17, .746), (e * 1.225, .17, .50), (e * 1.225, -.17, .50)]
        C.poly(q[::-1] if e > 0 else q, LINEN), C.poly([(p[0] - e * .006, p[1], p[2]) for p in (q if e > 0 else q[::-1])], tuple(v * .8 for v in LINEN))
    for x, y in ((-.78, -.235), (-.05, -.24), (.72, -.235), (-.72, .235), (.03, .24), (.78, .23)):
        s.lathe("Pot", "ot_paint", x, y, .742, [(0, .004), (.07, .004), (.105, .018), (.10, .020), (0, .010)], (.58, .50, .40), 14)
        s.lathe("Pot", "ot_paint", x + .15, y * .92, .742, [(.034, 0), (.038, .09), (.032, .09), (.03, .02), (0, .02)], (.34, .17, .09), 10)
    for x in (-.4, .42):
        s.lathe("Pot", "ot_paint", x, 0, .748, [(.05, 0), (.085, .08), (.08, .15), (.045, .20), (.055, .24), (.045, .24)], (.10, .20, .26), 12)
    s.lathe("Pot", "ot_paint", 0, 0, .748, [(.05, 0), (.07, .09), (.06, .09)], ok.POT, 10), s.plant(Vector((0, 0, .90)), .13, RED, 3)


def a_fish(s, piece, x, y, z, L, col):
    """A grilled fish lying on its side, L long, its head to -y: a dark back, a pale belly, the grate's bars across it."""
    M, n, e = s.m(piece, "ot_paint"), 12, L / .5
    prof = [(-.250, .004, .0), (-.235, .020, .0), (-.205, .036, .0), (-.165, .050, .0), (-.10, .060, .0), (-.02, .058, .0), (.05, .046, .0), (.11, .030, .0), (.155, .016, .0), (.175, .014, .0)]
    rows = []
    for (y0, r0, _), (y1, r1, _) in zip(prof, prof[1:]):  # (finer along it, for the bars)
        k = max(1, round((y1 - y0) / .013))
        rows += [(y0 + (y1 - y0) * q / k, r0 + (r1 - r0) * q / k) for q in range(k)]
    rows.append(prof[-1][:2])
    f = lambda q, r, t: (x + r * e * math.cos(t), y + q * e, z + r * e * .46 * math.sin(t))
    N = lambda t: Vector((math.cos(t) * .46, 0, math.sin(t))).normalized()[:]
    for (y0, r0), (y1, r1) in zip(rows, rows[1:]):
        bar = -.17 < y0 < .12 and round((y0 + .17) / .013) % 4 == 0
        for i in range(n):
            a, b = math.tau * i / n, math.tau * (i + 1) / n
            c = math.cos((a + b) / 2)  # (1 at its back, -1 at its belly)
            tone = tuple(v * (.45 if c > .55 else 1. if c > -.45 else 1.7) for v in col)
            if y0 < -.19:
                tone = tuple(v * .6 for v in col)
            if bar and c > -.8:
                tone = (.035, .020, .012)
            M.poly([f(y0, r0, a), f(y1, r1, a), f(y1, r1, b), f(y0, r0, b)], tone, n=[N(a), N(a), N(b), N(b)])
    flat = lambda pts, c: (M.poly([(x + a * e, y + b * e, z + .004) for a, b in pts], c, n=[(0, 0, 1)] * len(pts)), M.poly([(x + a * e, y + b * e, z - .004) for a, b in pts[::-1]], c, n=[(0, 0, -1)] * len(pts)))
    dark = tuple(v * .5 for v in col)
    flat([(-.013, .172), (.013, .172), (.0, .215)], dark), flat([(.013, .172), (.062, .262), (.0, .215)], dark), flat([(-.013, .172), (.0, .215), (-.062, .262)], dark)
    flat([(.050, -.07), (.085, -.0), (.050, .04)], dark), flat([(-.052, -.02), (-.036, .05), (-.072, .045)], dark)
    s.lathe(piece, "ot_paint", x + .008 * e, y - .212 * e, z + .0115 * e, [(.0075 * e, 0), (.005 * e, .005 * e), (0, .006 * e)], (.62, .58, .48), 7)


def fest_grill(s, k):
    """Ollie's grill: a stone hearth, a grate over the coals, a side table for the fish."""
    s.masonry(-.95, -.34, 0, .55, .34, .62)
    S = s.m("Stone", "ot_stone")
    for q in ((-.95, -.34, .55, -.22), (-.95, .22, .55, .34), (-.95, -.22, -.83, .22), (.43, -.22, .55, .22)):
        S.box(q[0], q[1], .60, q[2], q[3], .76, tuple(.95 * v for v in s.tone()), jit=.006)
    for i in range(70):  # coals
        r = s.rnd.uniform(.022, .04)
        s.lathe("Coals", "ot_paint", s.rnd.uniform(-.79, .39), s.rnd.uniform(-.19, .19), .60 + s.rnd.uniform(0, .02), [(0, 0), (r, r * .6), (r * .7, r * 1.4), (0, r * 1.6)], s.rnd.choice(((.02, .018, .017), (.05, .045, .042), (.55, .09, .012))), 6, s.rnd.uniform(0, 6))
    for i in range(15):
        x = -.80 + i * .0857
        s.log((x, -.30, .785), (x, .30, .785), .007, IRON, IRON, 5, "Iron")
    for y in (-.27, .27):
        s.log((-.88, y, .775), (.48, y, .775), .011, IRON, IRON, 6, "Iron")
    cs = ((.30, .24, .17), (.24, .22, .19), (.34, .23, .13))
    for i in range(9):
        a_fish(s, "Fish%d" % (i // 3 + 1), -.72 + i * .138, .02 * (i % 2) - .01, .815, .47, cs[i % 3])
    for i in range(3):  # the side table, with a tub under it
        s.m("Table", "ot_wood").box(.72, -.30 + i * .2 + .002, .74, 1.42, -.10 + i * .2 - .002, .78, tuple(q * v for q, v in zip(OAK, s.tone())), jit=.003)
    for x in (.78, 1.36):
        for y in (-.25, .25):
            s.post(x, y, 0, .74, .03, DARK)
    s.lathe("Pot", "ot_paint", 1.25, .12, .78, [(.05, 0), (.08, .07), (.05, .16), (.06, .19), (.05, .19)], ok.POT, 12)
    s.lathe("Pot", "ot_paint", 1.0, -.02, .78, [(0, .004), (.15, .004), (.19, .03), (.18, .03), (0, .012)], (.58, .50, .40), 16)
    s.log((.80, -.24, .80), (1.15, -.27, .80), .012, OAK, OAK, 6)
    s.tub(1.07, -.02, .23, .34)


def loaf(s, piece, x, y, z, r):
    c = tuple(v * k for v, k in zip((.46, .24, .07), s.tone(.2)))
    s.lathe(piece, "ot_paint", x, y, z, [(0, 0), (r * .85, r * .04), (r, r * .32), (r * .88, r * .68), (r * .52, r * .94), (0, r * 1.02)], c, 13, s.rnd.uniform(0, 6))
    prof = [(0, 1.02), (.52, .94), (.88, .68), (1, .32)]  # (its crust, from the top out)
    top = lambda d: next(h0 + (h1 - h0) * (d - r0) / (r1 - r0) for (r0, h0), (r1, h1) in zip(prof, prof[1:]) if d <= r1)
    P = s.m(piece, "ot_paint")
    for e in (-.34, 0, .34):  # three pale cuts across it, following the crust
        w, xs = .060, [-.62 + 1.24 * i / 6 for i in range(7)]
        for a, b in zip(xs, xs[1:]):
            v = [(x + r * q, y + r * (e + o * w * (1 - abs(q) * 1.2)), z + r * (top(math.hypot(q, e)) + .025)) for q, o in ((a, -1), (b, -1), (b, 1), (a, 1))]
            P.poly(v, (.70, .50, .24), n=[(0, 0, 1)] * 4)


def fest_bread(s, k):
    """Rosa's festival table: boards for the loaves on a linen cloth, flour and a sheaf by it."""
    w = 1.9
    counter(s, w, high=.82, y0=-.38, y1=.38), cloth_front(s, w, LINEN, high=.82, y=-.39)
    s.m("Cloth", "ot_paint").poly([(-w / 2, -.12, .828), (w / 2, -.12, .828), (w / 2, .39, .828), (-w / 2, .39, .828)], LINEN)
    for i, x in enumerate((-.62, 0, .62)):
        s.m("Wood", "ot_wood").box(x - .27, -.27, .83, x + .27, .27, .85, tuple(q * v for q, v in zip(OAK, s.tone())), jit=.002)
        for px, py, z in ((-.13, -.12, 0), (.13, -.12, 0), (-.13, .13, 0), (.13, .13, 0), (0, 0, .10)):
            loaf(s, "Bread%d" % (i + 1), x + px, py, .85 + z, .115)
    kb.prop(k, "Bag", w / 2 + .35, .1)
    for i in range(26):  # the sheaf
        a, r = s.rnd.uniform(0, math.tau), s.rnd.uniform(.0, .06)
        q = Vector((-w / 2 - .32, .05, 0))
        lo, tie, hi = q + Vector((r * 1.9 * math.cos(a), r * 1.9 * math.sin(a), 0)), q + Vector((r * .6 * math.cos(a), r * .6 * math.sin(a), .42)), q + Vector((r * 2.8 * math.cos(a), r * 2.8 * math.sin(a), .80))
        s.log(lo, tie, .006, STRAWS[i % 3], STRAWS[0], 4, "Hay"), s.log(tie, hi, .005, STRAWS[i % 3], STRAWS[0], 4, "Hay"), s.log(hi, hi + (hi - tie) * .22, .013, (1.2, .85, .38), STRAWS[0], 5, "Hay")
    s.lathe("Cloth", "ot_paint", -w / 2 - .32, .05, .39, [(.045, 0), (.045, .06)], WINE, 10)


def fest_bonfire(s, k):
    """The bonfire: a ring of stones and kindling, then the logs you bring, crossed and narrowing."""
    for i in range(15):
        a = math.tau * i / 15 + s.rnd.uniform(-.05, .05)
        M = Matrix.Translation((1.22 * math.cos(a), 1.22 * math.sin(a), 0)) @ Matrix.Rotation(a, 4, "Z")
        r, v = s.rnd.uniform(.13, .18), s.rnd.uniform(.55, .8)
        s.m("Stone", "ot_stone").box(-r * .8, -r * 1.25, -.06, r * .8, r * 1.25, r * 1.25, (v, v * .96, v * .9), jit=.035, m=M)
    s.lathe("Paint", "ot_paint", 0, 0, .0, [(1.1, 0), (.8, .025), (0, .04)], (.05, .042, .036), 20)
    for i in range(34):  # kindling
        a, b = s.rnd.uniform(0, math.tau), s.rnd.uniform(.05, .45)
        p = Vector((b * math.cos(a), b * math.sin(a), s.rnd.uniform(.03, .10)))
        t = s.rnd.uniform(0, math.tau)
        s.log(p, p + Vector((.42 * math.cos(t), .42 * math.sin(t), s.rnd.uniform(-.0, .09))), s.rnd.uniform(.008, .018), DARK, (.8, .6, .4), 5)
    z = .10
    for i in range(9):
        L, r = .82 - .035 * i, .088 - .002 * i
        z += r
        for e in ((-1, 1) if i > 1 else (-1, 0, 1)):
            o, j = e * (L - .20), s.rnd.uniform(-.05, .05)
            a, b = ((-L, o + j, z), (L, o - j, z)) if i % 2 == 0 else ((o + j, -L, z), (o - j, L, z))
            s.log(a, b, r * s.rnd.uniform(.92, 1.06), tuple(q * v for q, v in zip(DARK, s.tone(.25))), n=10, piece="Logs%d" % (i // 3 + 1))
        z += r * .86
    for i in range(9):  # and split ones leaning up round it
        a = math.tau * i / 9 + .2
        s.log((.98 * math.cos(a), .98 * math.sin(a), .02), (.17 * math.cos(a + .3), .17 * math.sin(a + .3), 2.12 + s.rnd.uniform(-.1, .12)), .058, tuple(q * v for q, v in zip(OAK, s.tone(.25))), n=7, piece="Logs4")


FEST = (fest_stage, fest_table, fest_grill, fest_bread, fest_bonfire)


PROPS = {f.__name__: f for f in (bench, planter, well, fountain, lamp_post, noticeboard, flower_basket, barrel, crates, signpost, terrace, market_stall, cafe, basket, pigeon) + FEST}


# --- out --------------------------------------------------------------------------------------------

def states(name):
    return ((1, 1), (2, 3)) if name in PROJECT else ((1, 1), (2, 2), (3, 3))


def fixture(name, only=None):
    kb.reset()
    for n, t in states(name):
        if only in (None, n):
            keep, ok.WEAR = ok.WEAR, FARM if name in FARMS else WEARS.get(name, ok.WEAR)
            FIXTURES[name]("T%d" % n, t)
            ok.WEAR = keep


def prop(name):
    kb.reset()
    if name.startswith("stall_"):
        bits = name.split("_")
        draw = stall(bits[1], len(bits) < 3)
    else:
        draw = PROPS[name]
    k = mv.Kit("T3", 700)
    loose("T3", 3, lambda s: draw(s, k), name)
    for o in bpy.data.objects:  # (a lamp's glow goes by its name)
        if o.name.startswith("T3_Lamp"):
            o.name = "Lamp"


FOOTING = .5  # how far a fixture's walls, posts and heaps go into the ground (it's never quite level)


def dig_in(deep=FOOTING):
    """Lengthens whatever stands on the ground down into it, so no corner hovers on a slope."""
    bpy.context.view_layer.update()
    for o in [o for o in bpy.data.objects if o.type == "MESH"]:
        up = o.matrix_world.to_3x3().inverted() @ Vector((0, 0, 1))
        z = [(o.matrix_world @ v.co).z for v in o.data.vertices]
        up_to, seen = list(range(len(z))), {}

        def root(i):
            while up_to[i] != i:
                up_to[i] = up_to[up_to[i]]
                i = up_to[i]
            return i
        for v in o.data.vertices:  # (vertices split for their normals are one corner still)
            k = tuple(round(c, 4) for c in v.co)
            up_to[root(v.index)] = root(seen.setdefault(k, v.index))
        for e in o.data.edges:
            up_to[root(e.vertices[0])] = root(e.vertices[1])
        lo, hi = {}, {}
        for i, h in enumerate(z):
            r = root(i)
            lo[r], hi[r] = min(lo.get(r, h), h), max(hi.get(r, h), h)
        for i, h in enumerate(z):
            r = root(i)
            if -deep < lo[r] < .03 and hi[r] - lo[r] > .1 and h < lo[r] + .01:
                o.data.vertices[i].co += up * (-deep - h)


def export(name):
    if name in FIXTURES:
        fixture(name)
        dig_in(.9 if name == "timber_yard" else FOOTING)  # (that one's on the slope)
        path = "town_fx_" + name
    else:
        prop(name)
        path = "town_" + name if name.startswith("stall_") else "town_prop_" + name
    n = sum(len(p.vertices) - 2 for o in bpy.data.objects if o.type == "MESH" for p in o.data.polygons)
    bpy.ops.export_scene.gltf(filepath=os.path.join(ok.ROOT, "models", "village", path + ".gltf"), export_format="GLTF_SEPARATE", export_texture_dir="textures", export_yup=True, export_apply=True,
                              export_materials="EXPORT", export_image_format="AUTO", export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_animations=False)
    print("KIT", path, "triangles", n)


def everything():
    return list(FIXTURES) + list(PROPS) + ["stall_" + n + e for n in STALLS for e in (("", "_in") if n in ("flowers", "fruit") else ("_in",))]


VIEWS = {"front": ((-.62, -1.0, .30), 34), "side": ((.95, -.75, .25), 34), "high": ((-.6, -.85, .8), 34), "near": ((-.35, -1.0, .1), 30)}


def preview(out, W, H, spp, names, state, cam):
    import oldtown_preview as op
    x = 0
    keep = []
    kb.reset()
    kb.reset = lambda: None  # (it'd take the ones already drawn with it)
    for name in names.split(","):
        if name in FIXTURES:
            fixture(name, state)
        else:
            prop(name)
        bpy.context.view_layer.update()
        obs = [o for o in bpy.data.objects if o.type == "MESH"]
        cs = [o.matrix_world @ Vector(c) for o in obs for c in o.bound_box]
        lo, hi = [min(c[i] for c in cs) for i in range(3)], [max(c[i] for c in cs) for i in range(3)]
        for o in obs:
            keep.append((o.data, o.matrix_world.copy(), x - lo[0], o.name))
        x += hi[0] - lo[0] + .8
        for o in list(bpy.data.objects):
            bpy.data.objects.remove(o)
    pal = bpy.data.materials.new("palette")
    n, l, b = op.tree(pal)
    l.new(op.tex(n, l, ok.ROOT + "/art/palette.png", n.new("ShaderNodeUVMap").outputs[0]).outputs[0], b.inputs["Base Color"])
    cs = []
    for me, m, dx, nm in keep:
        o = bpy.data.objects.new(nm, me)
        bpy.context.scene.collection.objects.link(o)
        o.matrix_world = Matrix.Translation((dx, 0, 0)) @ m
        if not me.materials:
            me.materials.append(pal)
        cs += [o.matrix_world @ Vector(c) for c in o.bound_box]
    lo, hi = Vector([min(c[i] for c in cs) for i in range(3)]), Vector([max(c[i] for c in cs) for i in range(3)])
    mid = (lo + hi) / 2
    if cam in ("in", "back"):
        at, to, lens = (Vector((mid.x + .3, lo.y + 1.6, 1.65)), Vector((mid.x - .3, hi.y, 1.4)), 17) if cam == "in" else (Vector((mid.x + 1, hi.y - 1.6, 1.65)), Vector((mid.x - .5, lo.y, 1.2)), 17)
        for f in (.3, .7):
            p = bpy.data.objects.new("lamp", bpy.data.lights.new("lamp", "POINT"))
            p.data.energy, p.data.shadow_soft_size, p.location = 160, .4, (mid.x, lo.y + (hi.y - lo.y) * f, 2.6)
            bpy.context.scene.collection.objects.link(p)
    else:
        d, lens = VIEWS[cam]
        r = max((hi - lo).x * .55, (hi - lo).z * .75, (hi - lo).y * .5) * 2.1 * lens / 34
        at, to = mid + Vector(d) * r, mid
    op.shoot(ok.ROOT + "/art", out, W, H, spp, (at, to, lens))


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:]
    sys.argv = sys.argv[:sys.argv.index("--") + 1] + [os.path.join(ok.ROOT, "models"), os.path.join(ok.ROOT, "art", "palette.json")]
    import make_village as mv
    import kit_buildings as kb
    from make_models import swatch_uv
    ob.kb, ob.mv = kb, mv
    ok.GLASS_UV = swatch_uv("neutral.2")
    if args[:1] == ["--preview"]:
        ok.PREVIEW = True
        preview(args[1], *(int(v) for v in args[2:5]), args[5], int(args[6]), args[7] if len(args) > 7 else "front")
    else:
        for n in args or everything():
            export(n)
