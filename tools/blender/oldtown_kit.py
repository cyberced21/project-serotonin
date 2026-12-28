"""The old town's house kit (plans/old-town.md, phase 3): plastered 2-3 storey houses that stand in
rows, each in its three states.

    blender -b -P tools/blender/oldtown_kit.py -- [name ...]        writes models/village/oldtown/<name>.glb
    blender -b -P tools/blender/oldtown_kit.py -- --preview OUT.png [W H SAMPLES CAMERA]

A house's front faces -Y (Godot's +Z) with its middle at the origin. Pieces are named T<tier>_Kit<Piece>,
so Building shows them by tier: 1 faded, 2 mended, 3 loved. Whole house in seven materials, by name,
which the game swaps for its own (scripts/old_town_look.gd):
  ot_plaster  colour: the paint; its alpha: the wear; UV metres; UV2 (the wall's height, a seed)
  ot_stone, ot_roof, ot_wood, ot_paint (shutters, iron, pots, cloth: all colour), ot_plants (cards)
  WindowGlass, palette-painted like the other buildings' so it lights up at night

A house is a dict: w, d (metres), floors (heights), col (paint), front / back (openings, see `win` and
`door`), and any of balcony (x0, x1, z), vine (x, top), awning (x0, x1), sign (x), lamp (x),
pots [(x, plant)], taper (left, right): how far each back corner comes in, for rows along a bend,
gable (the roof turned: its gable over the front).
"""
import math, os, random, sys
import bpy
from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "models", "village", "oldtown")
PITCH, EAVE = .36, .55
REVEAL = .22
WEAR = {1: .95, 2: .30, 3: .12}
OCHRE, CORAL, CREAM, ROSE, SAND, SIENNA, STRAW = (.70, .36, .085), (.64, .175, .085), (.76, .64, .42), (.66, .34, .25), (.70, .50, .28), (.55, .20, .075), (.78, .50, .15)
GREEN, BLUE, BROWN = (.03, .15, .09), (.06, .16, .24), (.16, .075, .035)
IRON, RUST, POT = (.03, .029, .028), (.13, .06, .03), (.44, .165, .08)
IVY, RED, PINK, DRY = (0, 1), (1, 1), (0, 0), (1, 0)  # the plant sheet's cells
MATS = ("ot_plaster", "ot_stone", "ot_roof", "ot_wood", "ot_paint", "ot_plants", "WindowGlass")


def win(x, z, w=.95, h=1.4, box=None, shut=True, closed=False):
    return dict(x=x, z=z, w=w, h=h, box=box, shut=shut, closed=closed)


def door(x, w=1.15, h=2.4, arch=True):
    return dict(x=x, z=.14, w=w, h=h, arch=arch, door=True)


HOUSES = {
    "house_a": dict(w=7.0, d=8, floors=[3.2, 2.9, 2.6], col=OCHRE, trim=GREEN, front=[door(1.5), win(4.7, 1.0, box=RED), dict(x=3.1, z=3.24, w=1.0, h=2.15, french=True), win(5.7, 4.1, box=PINK), win(.9, 4.1), win(1.5, 6.95, h=1.15), win(5.2, 6.95, h=1.15, box=RED)],
                    back=[win(1.6, 1.0), win(4.8, 4.0), win(1.6, 4.0)], balcony=(2.0, 4.35, 3.24), vine=(6.55, 6.2), lamp=2.55, pots=[(.4, RED), (3.3, PINK), (5.9, RED)]),
    "house_b": dict(w=6.4, d=8, floors=[3.1, 2.85], col=CORAL, trim=GREEN, front=[win(1.9, .85, 1.7, 1.55, shut=False, closed=True), door(4.75), win(1.2, 3.95, box=RED), win(3.2, 3.95), win(5.2, 3.95, box=PINK)],
                    back=[win(1.5, 1.0), win(4.6, 1.0), win(3.0, 3.95)], awning=(.7, 3.1), sign=3.55, lamp=5.65, pots=[(3.75, RED), (5.95, PINK)], vine=(6.0, 4.6)),
    "house_c": dict(w=6.6, d=8, floors=[3.1, 2.8], col=CREAM, trim=GREEN, front=[win(1.4, 1.0), door(3.35, arch=False), win(5.25, 1.0, box=PINK), win(1.4, 4.0, box=RED), win(3.35, 4.0), win(5.25, 4.0, box=RED)],
                    back=[win(1.6, 1.0), win(4.8, 3.95)], lamp=4.3, pots=[(2.4, RED)]),
    "house_d": dict(w=7.2, d=8, floors=[3.2, 2.9, 2.7], col=ROSE, trim=BLUE, front=[win(1.3, 1.0), win(3.0, 1.0), door(5.5), win(1.3, 4.1, box=PINK), win(3.4, 4.1), win(5.6, 4.1, box=PINK), win(1.3, 6.95, h=1.2), win(3.4, 6.95, h=1.2, box=RED), win(5.6, 6.95, h=1.2)],
                    back=[win(2, 1.0), win(5.2, 4.0), win(2, 4.0)], lamp=4.5, pots=[(6.6, PINK), (4.3, RED)], vine=(.5, 5.4)),
    "house_e": dict(w=6.4, d=8, floors=[3.0, 2.7], col=SIENNA, trim=BROWN, front=[door(1.4), win(3.3, 1.0), win(5.1, 1.0, box=RED), dict(x=3.2, z=3.04, w=1.0, h=2.1, french=True), win(1.2, 3.85, box=PINK), win(5.3, 3.85)],
                    back=[win(1.6, 1.0), win(4.6, 3.8)], balcony=(2.1, 4.35, 3.04), lamp=2.35, pots=[(.4, PINK), (4.2, RED)]),
    "house_f": dict(w=6.8, d=8, floors=[3.15, 2.85], col=STRAW, trim=BLUE, front=[win(1.4, .9, 1.4, 1.5, shut=False, closed=True), door(3.6, 1.3, 2.5), win(5.6, 1.0), win(1.3, 4.0, box=PINK), win(3.6, 4.0, box=RED), win(5.7, 4.0)],
                    back=[win(1.6, 1.0), win(5.0, 4.0)], awning=(.4, 2.4), lamp=4.6, pots=[(2.6, RED), (6.4, RED)], vine=(6.45, 5.0)),
}


class Mesh:
    """Faces gathered for one piece; everything is drawn in metres and mapped in metres."""
    def __init__(s, rnd):
        s.v, s.f, s.c, s.uv, s.uv2, s.n, s.rnd = [], [], [], [], [], [], rnd

    def poly(s, p, col=(1, 1, 1, 1), uv=None, uv2=(0, 0), n=None):
        i = len(s.v)
        s.v += [tuple(q) for q in p]
        s.f.append(tuple(range(i, i + len(p))))
        s.c.append(col if len(col) == 4 else (*col, 1))
        if uv is None:
            a, b, c = Vector(p[0]), Vector(p[1]), Vector(p[2])
            k = (b - a).cross(c - a)
            ax = max(range(3), key=lambda j: abs(k[j]))
            uv = [(q[1], q[2]) if ax == 0 else (q[0], q[2]) if ax == 1 else (q[0], q[1]) for q in p]
        s.uv.append(uv)
        s.uv2.append(uv2)
        s.n.append(n)

    def box(s, x0, y0, z0, x1, y1, z1, col=(1, 1, 1), jit=0., m=None, skip=""):
        r = s.rnd.uniform
        P = [Vector((x + r(-jit, jit), y + r(-jit, jit), z + r(-jit, jit))) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)]
        if m:
            P = [m @ p for p in P]
        off = r(0, 3)
        for key, q in (("l", (0, 1, 3, 2)), ("r", (4, 6, 7, 5)), ("f", (0, 4, 5, 1)), ("b", (2, 3, 7, 6)), ("d", (0, 2, 6, 4)), ("u", (1, 5, 7, 3))):
            if key in skip:
                continue
            p = [P[i] for i in q]
            ax = max(range(3), key=lambda j: abs((p[1] - p[0]).cross(p[2] - p[0])[j]))
            s.poly(p, col, [((v[1], v[2]) if ax == 0 else (v[0], v[2]) if ax == 1 else (v[0], v[1])) for v in ((q_ + Vector((off, off, off))) for q_ in p)])


def arch(x, z, w, h, n=8, rise=None):
    r, q = w / 2, w / 2 if rise is None else rise
    return [(x + r * math.cos(math.pi * i / n), z + h - q + q * math.sin(math.pi * i / n)) for i in range(n + 1)]


class House:
    def __init__(s, name, spec, tier):
        s.name, s.o, s.t = name, spec, tier
        s.rnd = random.Random(name)  # (the same stones and tiles in every state)
        s.wear_rnd = random.Random(name + str(tier))
        s.H, s.seed = sum(spec["floors"]), random.Random(name + "seed").random()
        s.parts = {}
        s.build()

    def m(s, piece, mat):
        return s.parts.setdefault((piece, mat), Mesh(s.rnd))

    def tone(s, k=.14):
        v = s.rnd.uniform(1 - k, 1 + k)
        return (v * s.rnd.uniform(.97, 1.03), v, v * s.rnd.uniform(.95, 1.03))

    # --- walls ---
    def wall(s, w, holes, at, uo=0.):
        """A plastered face `w` wide with its openings; at(x, depth, z) puts it in the house."""
        P, col = s.m("Wall", "ot_plaster"), (*s.o["col"], WEAR[s.t])
        k = dict(col=col, uv2=(s.H, s.seed))
        put = lambda q: P.poly([at(*v) for v in q], uv=[(v[0] + v[1] + uo, v[2]) for v in q], **k)
        xs = sorted({0, w, *[v for o in holes for v in (o["x"] - o["w"] / 2, o["x"] + o["w"] / 2)]})
        zs = sorted({0, s.H, *[v for o in holes for v in (o["z"], o["z"] + o["h"])]})
        hit = lambda x, z: any(abs(x - o["x"]) < o["w"] / 2 and o["z"] < z < o["z"] + o["h"] for o in holes)
        for j in range(len(zs) - 1):  # (runs of open wall as one face)
            i = 0
            while i < len(xs) - 1:
                n = i
                zc = (zs[j] + zs[j + 1]) / 2
                while n < len(xs) - 1 and not hit((xs[n] + xs[n + 1]) / 2, zc):
                    n += 1
                if n > i:
                    put([(xs[i], 0, zs[j]), (xs[n], 0, zs[j]), (xs[n], 0, zs[j + 1]), (xs[i], 0, zs[j + 1])])
                i = max(n, i + 1)
        for o in holes:
            l, r, b, t = o["x"] - o["w"] / 2, o["x"] + o["w"] / 2, o["z"], o["z"] + o["h"]
            top = t - o.get("rise", o["w"] / 2) if o.get("arch") else t
            put([(l, REVEAL, b), (l, REVEAL, top), (l, 0, top), (l, 0, b)])
            put([(r, 0, top), (r, REVEAL, top), (r, REVEAL, b), (r, 0, b)])
            put([(r, 0, b), (r, REVEAL, b), (l, REVEAL, b), (l, 0, b)])
            if o.get("arch"):
                a = arch(o["x"], b, o["w"], o["h"], rise=o.get("rise"))
                for part, cor in ((a[:5], (r, t)), (a[4:], (l, t))):
                    for p, q in zip(part, part[1:]):
                        put([(p[0], 0, p[1]), (cor[0], 0, cor[1]), (q[0], 0, q[1])])
                for p, q in zip(a, a[1:]):
                    put([(p[0], 0, p[1]), (q[0], 0, q[1]), (q[0], REVEAL, q[1]), (p[0], REVEAL, p[1])])
            else:
                put([(l, REVEAL, t), (r, REVEAL, t), (r, 0, t), (l, 0, t)])

    def stone(s, *a, **k):
        s.m("Stone", "ot_stone").box(*a, **k)

    def surround(s, o):
        X, Z, w, h = o["x"], o["z"], o["w"], o["h"]
        l, r, t = X - w / 2, X + w / 2, Z + h
        if not o.get("door") and not o.get("arch"):
            s.stone(l - .11, -.12, Z - .1, r + .11, .06, Z, s.tone(), skip="b")
            s.stone(l - .11, -.04, t, r + .11, .06, t + .16, s.tone(), skip="b")
            for q in (l - .1, r):
                s.stone(q, -.03, Z, q + .1, .06, t, s.tone(), skip="bdu")
            return
        if o.get("door"):
            s.stone(l - .3, -.4, 0, r + .3, REVEAL, Z, s.tone(), jit=.01, skip="d")
        else:  # (an arched window's sill)
            s.stone(l - .2, -.13, Z - .12, r + .2, .06, Z, s.tone(), skip="b")
        if not o.get("arch"):
            for q in (l - .18, r):
                s.stone(q, -.05, Z, q + .18, .06, t, s.tone(), skip="bd")
            s.stone(l - .24, -.07, t, r + .24, .06, t + .23, s.tone(), skip="b")
            return
        z, rise = Z, o.get("rise", w / 2)
        while z < t - rise - .02:
            hh = min(s.rnd.uniform(.28, .4), t - rise - z)
            for e in (-1, 1):
                a, b = sorted((X + e * w / 2, X + e * (w / 2 + s.rnd.uniform(.2, .27))))
                s.stone(a, -.07, z + .006, b, .06, z + hh - .006, s.tone(), skip="b")
            z += hh
        S, n = s.m("Stone", "ot_stone"), max(9, round(w * 3.2) // 2 * 2 + 1)
        for i in range(n):
            t0, t1, key = math.pi * i / n + .012, math.pi * (i + 1) / n - .012, i == n // 2
            r0, r1, y, c = w / 2, w / 2 + (.28 if key else .23), -.10 if key else -.07, s.tone()
            p = lambda q, y_, k: (X + q * math.cos(k), y_, t - rise + (q - w / 2 + rise) * math.sin(k))
            S.poly([p(r0, y, t1), p(r0, y, t0), p(r1, y, t0), p(r1, y, t1)], c)
            S.poly([p(r1, y, t0), p(r1, .02, t0), p(r1, .02, t1), p(r1, y, t1)], c)
            S.poly([p(r0, y, t0), p(r0, y, t1), p(r0, .06, t1), p(r0, .06, t0)], c)
            for k, f in ((t0, 1), (t1, -1)):
                S.poly([p(r0, y, k), p(r0, .02, k), p(r1, .02, k), p(r1, y, k)][::f], c)

    def opening(s, o, back=False):
        """What fills an opening of the front: a planked door, or panes, frame, curtains, shutters, box."""
        X, Z, w, h = o["x"], o["z"], o["w"], o["h"]
        l, r, t = X - w / 2, X + w / 2, Z + h
        wood = (.50, .42, .36) if s.t == 1 else (.42, .24, .14)
        W, G = s.m("Wood", "ot_wood"), s.m("Glass", "WindowGlass")
        paint = s.m("Shutter", "ot_paint")
        tr = s.o["trim"]
        if s.t == 1:
            tr = tuple(c * .55 + g * .45 for c, g in zip(tr, (.20, .20, .17)))
        elif s.t == 2:
            tr = tuple(c * .85 + g * .15 for c, g in zip(tr, (.20, .20, .17)))
        if o.get("door"):
            for i in range(5):
                c = tuple(q * k for q, k in zip((.52, .43, .37) if s.t == 1 else (.40, .17, .085), s.tone(.16)))
                W.box(l + w * i / 5 + .005, .15, Z, l + w * (i + 1) / 5 - .005, .2, t, c, skip="bdu")
            W.poly([(l, .185, Z), (r, .185, Z), (r, .185, t), (l, .185, t)], (.05, .03, .02))  # (no daylight between the planks)
            iron = s.m("Iron", "ot_paint")
            ic = RUST if s.t == 1 else IRON
            for z in (.35, 1.45):
                iron.box(l + .04, .135, Z + z, r - .12, .15, Z + z + .05, ic, skip="b")
            iron.box(X + w * .33, .10, Z + 1.0, X + w * .37, .15, Z + 1.13, ic)
            return
        y = .15
        G.poly([(l, y, Z), (r, y, Z), (r, y, t), (l, y, t)])
        f = .055
        frame = tuple(q * (1.0 if s.t > 1 else .9) for q in wood)
        for b in ((l, Z, l + f, t), (r - f, Z, r, t), (l, Z, r, Z + f), (l, t - f, r, t), (X - .03, Z, X + .03, t), (l, Z + h * .62, r, Z + h * .62 + .035)):
            W.box(b[0], y - .04, b[1], b[2], y, b[3], frame, skip="b")
        cloth = s.m("Curtain", "ot_paint")
        if s.t > 1:
            for e in (-1, 1):
                x0, x1 = X + e * w / 2, X + e * w / 2 - e * w * .17
                q = [(x0, y - .004, Z), (x1, y - .004, Z), (x1 + e * w * .05, y - .004, t), (x0, y - .004, t)]
                cloth.poly(q if e < 0 else q[::-1], (.62, .57, .48))
        if s.t == 1 and o["closed"] if "closed" in o else False:
            for z, a in ((.22, .1), (.55, -.08), (.86, .05)):  # boarded up
                W.box(-w / 2 - .2, -.03, -.09, w / 2 + .2, 0, .09, (.55, .47, .40), m=Matrix.Translation((X, -.05, Z + h * z)) @ Matrix.Rotation(a, 4, "Y"))
        if o.get("shut") or o.get("french"):
            for e in (-1, 1):
                wr = s.wear_rnd
                mode = "open" if s.t > 1 else wr.choice(("closed", "closed", "hang", "open", "gone" if wr.random() < .3 else "closed"))
                if mode == "gone":
                    continue
                dx = -e if mode == "closed" else e
                if mode == "closed":
                    M = Matrix.Translation((X + e * w / 2, -.03, Z)) @ Matrix.Rotation(-e * wr.uniform(0, .10), 4, "Z")
                elif mode == "hang":
                    M = Matrix.Translation((X + e * (w / 2 + .1), -.07, Z - .02)) @ Matrix.Rotation(e * .09, 4, "Y") @ Matrix.Rotation(-e * .3, 4, "Z")
                else:
                    M = Matrix.Translation((X + e * (w / 2 + .1), -.055, Z)) @ Matrix.Rotation(-e * s.rnd.uniform(.04, .2), 4, "Z")
                sw = w / 2
                bx = lambda a, z0, b, z1, y0=-.018, y1=.018, c=tr, k="": paint.box(min(dx * a, dx * b), y0, z0, max(dx * a, dx * b), y1, z1, c, m=M, skip=k)
                bx(0, 0, .055, h), bx(sw - .055, 0, sw, h)
                bx(.055, 0, sw - .055, .08, k="lr"), bx(.055, h - .07, sw - .055, h, k="lr"), bx(.055, h * .48, sw - .055, h * .48 + .06, k="lr")
                bx(.05, .05, sw - .05, h - .05, y0=.004, y1=.006, c=tuple(q * .35 for q in tr), k="lrdu")
                n = int((h - .15) / .075)
                for i in range(n):
                    if s.t == 1 and wr.random() < .16:
                        continue
                    z = .09 + i * (h - .16) / n
                    a, b = sorted((dx * .055, dx * (sw - .055)))
                    k = tuple(q * s.rnd.uniform(.88, 1.12) for q in tr)
                    paint.poly([M @ Vector(v) for v in ((a, -.016, z), (b, -.016, z), (b, .012, z + .066), (a, .012, z + .066))], k)
                    paint.poly([M @ Vector(v) for v in ((a, .012, z + .066), (b, .012, z + .066), (b, .016, z), (a, .016, z))], k)
        if o.get("box") and s.t > 1:
            W.box(l + .02, -.36, Z - .14, r - .02, -.14, Z + .06, (.36, .21, .13))
            n = max(2, round(w / (.3 if s.t == 3 else .42)))
            for i in range(n):
                x = l + .12 + (w - .24) * i / (n - 1)
                s.plant(Vector((x, -.26, Z + .13)), .30 if s.t == 3 else .2, o["box"] if s.t == 3 or i % 2 else IVY, 3 if s.t == 3 else 2, drop=.22 if s.t == 3 else 0)

    # --- plants ---
    def plant(s, c, size, cell, cards=3, drop=0.):
        """A clump of cards round `c`, lit as one round bush (normals point out from its middle)."""
        L, r = s.m("Plants", "ot_plants"), s.rnd
        for i in range(cards):
            a = math.pi * (i + r.uniform(-.25, .25)) / cards + .2
            ux = Vector((math.cos(a), math.sin(a), 0))
            tilt = Vector((0, r.uniform(-.25, .1), 1)).normalized()
            k = size * r.uniform(.88, 1.15)
            m = c + Vector((0, 0, 0))
            q = [m - ux * k - tilt * k, m + ux * k - tilt * k, m + ux * k + tilt * k, m - ux * k + tilt * k]
            s.card(L, q, cell, c - Vector((0, -.2, .35)) * size * 2)
        if drop:  # hanging down over the front
            k = size * .95
            m = c + Vector((r.uniform(-.05, .05), -size * .62, -drop * r.uniform(.6, 1.1)))
            q = [m + Vector((-k, .06, -k)), m + Vector((k, .06, -k)), m + Vector((k, -.02, k)), m + Vector((-k, -.02, k))]
            s.card(L, q, cell, c + Vector((0, size * 2, -.1)))

    def card(s, L, q, cell, mid, shade=1.):
        u, v, e = cell[0] * .5, cell[1] * .5, .012
        flip = cell != DRY and s.rnd.random() < .5
        uv = [(u + e, v + e), (u + .5 - e, v + e), (u + .5 - e, v + .5 - e), (u + e, v + .5 - e)]
        if flip:
            uv = [uv[1], uv[0], uv[3], uv[2]]
        k = shade * s.rnd.uniform(.82, 1.12)
        L.poly(q, (k, k, k), uv, n=[(Vector(p) - mid).normalized() for p in q])

    def vine(s, x, top):
        r = random.Random(s.name + "vine")
        top *= {1: .0, 2: .5, 3: 1.}[s.t]
        stem = s.m("Wood", "ot_wood")
        z, xx = 0., x
        full = s.o["vine"][1]
        while z < full * (.55 if s.t == 1 else 1) * (1 if s.t != 2 else .6):  # the bare stem is there from the start
            nx, nz = xx + r.uniform(-.13, .13), z + .45
            stem.poly([(xx - .025, -.03, z), (xx + .025, -.03, z), (nx + .02, -.03, nz), (nx - .02, -.03, nz)], (.45, .36, .28))
            z, xx = nz, nx
        L = s.m("Plants", "ot_plants")
        z = .15
        while z < top:
            k = z / top
            wide = (.85 if s.t == 3 else .45) * (1.15 - .75 * k)
            for i in range(3 if s.t == 3 else 2):
                size = r.uniform(.30, .44) * (1 - .25 * k)
                c = Vector((x + r.uniform(-wide, wide), -.10 - r.random() * .09, z + r.uniform(-.1, .1)))
                if any(abs(c.x - o["x"]) < o["w"] / 2 + .12 and o["z"] - .2 < c.z < o["z"] + o["h"] + .1 for o in s.o["front"]) or not .05 < c.x < s.o["w"] - .05:
                    continue
                a = r.uniform(-.35, .35)
                ux, up = Vector((math.cos(a), math.sin(a) * .5, 0)) * size, Vector((0, -.18, 1)).normalized() * size
                s.card(L, [c - ux - up, c + ux - up, c + ux + up, c - ux + up], IVY, c + Vector((0, .55, -.35)), .62)
            z += .19 if s.t == 3 else .3

    # --- the rest ---
    def roof(s):
        w, d, H, o = s.o["w"], s.o["d"], s.H, .02
        R, W = s.m("Roof", "ot_roof"), s.m("Wood", "ot_wood")
        ln, top = math.sqrt(1 + PITCH ** 2), H + d / 2 * PITCH
        base = {1: (.52, .55, .47), 2: (.95, .92, .88), 3: (1, 1, 1)}[s.t]
        tw = w / round(w / .205)
        for side in (1, -1):
            at = lambda x, y, z=0.: (x, y if side > 0 else d - y, H + y * PITCH + z)
            f = lambda q: q if side > 0 else q[::-1]
            L = (d / 2 + EAVE) * ln
            R.poly(f([at(-o, -EAVE, .05), at(w + o, -EAVE, .05), at(w + o, d / 2, .05), at(-o, d / 2, .05)]), base, uv=f([(-o, 0), (w + o, 0), (w + o, L), (-o, L)]))
            W.poly(f([at(-o, d / 2, -.03), at(w + o, d / 2, -.03), at(w + o, -EAVE, -.03), at(-o, -EAVE, -.03)]), (.36, .25, .17))
            edge = lambda x, y: (at(x, y, -.03), at(x, y, .05))  # the roof's thickness, along the eave and up the sides
            (a0, a1), (b0, b1), (c0, c1), (d0, d1) = edge(-o, -EAVE), edge(w + o, -EAVE), edge(-o, d / 2), edge(w + o, d / 2)
            for q in ([a0, b0, b1, a1], [c0, a0, a1, c1], [b0, d0, d1, b1]):
                W.poly(f(q), (.36, .25, .17))
            n = int(w / .55)
            for i in range(n + 1):  # rafter tails
                x = .04 + (w - .16) * i / n
                y0, y1 = (-EAVE + .1, .02)
                q = [at(x, y0, -.03), at(x, y0, -.13), at(x, y1, -.15), at(x, y1, -.03)]
                q2 = [(p[0] + .08, p[1], p[2]) for p in q]
                c = (.40, .27, .18)
                W.poly(f(q[::-1]), c), W.poly(f(q2), c), W.poly(f([q[0], q2[0], q2[1], q[1]][::-1]), c), W.poly(f([q[1], q2[1], q2[2], q[2]][::-1]), c)
            # real barrel tiles along the eave, where they're seen against the sky
            for i in range(round(w / tw)):
                if s.t == 1 and s.wear_rnd.random() < .10:
                    continue
                cx = tw * (i + .5)
                slip = -s.wear_rnd.uniform(0, .12) if s.t == 1 and s.wear_rnd.random() < .25 else s.rnd.uniform(-.012, .012)
                c = tuple(b * k for b, k in zip(base, s.tone(.2)))
                s.barrel(R, lambda x, y, z: at(cx + x, -EAVE - .03 + slip + y / ln, .045 + z), .42, f, c, uo=(s.rnd.uniform(0, 2), s.rnd.uniform(0, 2)), n=4 if side > 0 else 3)
        n = max(2, round(w / .42))
        for i in range(n):  # the ridge
            c = tuple(b * k for b, k in zip(base, s.tone(.18)))
            x0, a = w * i / n - .02, 5
            P = [[(x0 + dx, d / 2 + (.125 - .012 * (dx > .1)) * math.cos(math.pi * j / a), top + .02 + .10 * math.sin(math.pi * j / a) + (.012 if not dx else 0)) for j in range(a + 1)] for dx in (0, w / n + .04)]
            for j in range(a):
                R.poly([P[0][j + 1], P[1][j + 1], P[1][j], P[0][j]], c, uv=[(.2, .1), (.2, .35), (.1, .35), (.1, .1)])

    def roof_along(s):
        """The roof with its ridge running front to back."""
        o, keep, w = s.o, s.parts, s.o["w"]
        s.o, s.parts = {**o, "w": o["d"], "d": w}, {}
        s.roof()
        mine, s.o, s.parts = s.parts, o, keep
        for key, m in mine.items():
            t = s.m(*key)
            for f, c, uv, u2, n in zip(m.f, m.c, m.uv, m.uv2, m.n):
                t.poly([(w - m.v[i][1], m.v[i][0], m.v[i][2]) for i in f], c, uv, u2, n)

    def barrel(s, R, at, L, f, c, uo, n):
        r0, r1 = .098, .080
        P = [[at(r * math.cos(math.pi * j / n), y, r * .85 * math.sin(math.pi * j / n)) for j in range(n + 1)] for y, r in ((0, r0), (L, r1))]
        Q = [at((r0 - .018) * math.cos(math.pi * j / n), 0, (r0 - .018) * .85 * math.sin(math.pi * j / n)) for j in range(n + 1)]
        u = lambda j, y: (uo[0] + .1 * j / n, uo[1] + y)
        R.poly(f([at(r0 * .98 * math.cos(math.pi * j / n), .02, r0 * .83 * math.sin(math.pi * j / n)) for j in range(n + 1)]), (.16, .13, .11))  # (mortared shut)
        for j in range(n):
            R.poly(f([P[0][j + 1], P[0][j], P[1][j], P[1][j + 1]]), c, uv=f([u(j + 1, 0), u(j, 0), u(j, .3), u(j + 1, .3)]))
            R.poly(f([P[0][j], P[0][j + 1], Q[j + 1], Q[j]]), tuple(k * .75 for k in c), uv=f([u(j, 0), u(j + 1, 0), u(j + 1, .02), u(j, .02)]))

    def build(s):
        o, H = s.o, s.H
        w, d = o["w"], o["d"]
        s.wall(w, o["front"], lambda x, y, z: (x, y, z))
        s.wall(w, o.get("back", []), lambda x, y, z: (w - x, d - y, z))
        P, k = s.m("Wall", "ot_plaster"), dict(col=(*o["col"], WEAR[s.t]), uv2=(H, s.seed))
        # the side walls, up to the ridge: a few windows each, for the end of a row (within a row the
        # next house hides them)
        ends = [(s.side(0), lambda x, y, z: (y, d - x, z)), (s.side(1), lambda x, y, z: (w - y, x, z))]
        for i, (holes, at) in enumerate(ends):
            s.wall(d, holes, at, 20 + i * w)
            if o.get("gable"):
                continue
            p = [(0, 0, H), (d, 0, H), (d / 2, 0, H + d / 2 * PITCH)]
            P.poly([at(*v) for v in p], uv=[(v[0] + 20 + i * w, v[2]) for v in p], **k)
        for at in (lambda x, y, z: (x, y, z), lambda x, y, z: (w - x, d - y, z)) if o.get("gable") else ():
            p = [(0, 0, H), (w, 0, H), (w / 2, 0, H + w / 2 * PITCH)]
            P.poly([at(*v) for v in p], uv=[(v[0], v[2]) for v in p], **k)
        for op in o["front"]:
            s.surround(op), s.opening(op)
        s.turned(o.get("back", []), lambda x, y, z: (w - x, d - y, z))
        for x, e in ((0, 1), (w, -1)):  # stone corners
            z, i = 0, 0
            while z < H - .25:
                h, L = s.rnd.uniform(.27, .38), (.42 if i % 2 else .26) * s.rnd.uniform(.9, 1.1)
                a, b = sorted((x + e * .002, x + e * L))
                s.stone(a, -.035, z + .008, b, .03, min(H - .02, z + h - .008), s.tone(), jit=.006, skip="b")
                z, i = z + h, i + 1
        x, doors = .45, [(p["x"] - p["w"] / 2 - .28, p["x"] + p["w"] / 2 + .28) for p in o["front"] if p.get("door")]
        while x < w - .47:  # the foot course
            b = min(s.rnd.uniform(.45, .85), w - .45 - x)
            if not any(p < x + b and x < q for p, q in doors):
                s.stone(x + .006, -.05, 0, x + b - .006, .03, s.rnd.uniform(.36, .44), s.tone(), jit=.008, skip="bd")
            x += b
        if o.get("band", True):  # (none on a hut: it'd be in the roof)
            s.stone(0, -.05, o["floors"][0] - .06, w, .02, o["floors"][0] + .05, (1.05, 1.05, 1.05), skip="blr")
        s.roof_along() if o.get("gable") else s.roof()
        if o.get("chimney", 1):
            s.chimney(*o.get("chimney", (w * .74, d * .34)))
        iron, ic = s.m("Iron", "ot_paint"), RUST if s.t == 1 else IRON
        if o.get("balcony"):
            s.balcony(*o["balcony"], iron, ic)
        if o.get("vine"):
            s.vine(*o["vine"])
        if o.get("lamp") is not None:
            s.lamp(o["lamp"], iron, ic)
        if o.get("sign") is not None and s.t > 1:
            x = o["sign"]
            iron.box(x - .012, -.8, 2.86, x + .012, 0, 2.885, ic)
            s.m("Wood", "ot_wood").box(x - .025, -.74, 2.35, x + .025, -.2, 2.8, (.45, .27, .16))
        if o.get("awning") and s.t == 3:
            s.awning(*o["awning"])
        for i, (x, cell) in enumerate(o.get("pots", [])):
            if s.t == 2 and i % 2 or s.t == 1 and i > 1:
                continue
            s.pot(x, -.42, s.rnd.uniform(.21, .28), cell)
        if s.t == 1:  # weeds along the wall
            x = .3
            while x < w - .3:
                if not any(p < x < q for p, q in doors):
                    s.plant(Vector((x, -.16, .22)), s.wear_rnd.uniform(.18, .32), DRY, 2)
                x += s.wear_rnd.uniform(.35, 1.1)
        for holes, at in ends:  # (last: the rest keeps the stones and tiles it had)
            s.turned(holes, at)

    def chimney(s, cx, cy):
        P, o = s.m("Wall", "ot_plaster"), s.o
        cz = s.H + min(cy, o["d"] - cy) * PITCH
        for q in (((-.3, -.25), (.3, -.25)), ((.3, -.25), (.3, .25)), ((.3, .25), (-.3, .25)), ((-.3, .25), (-.3, -.25))):
            (a, b), (c, e) = q
            v = [(cx + a, cy + b, cz - .3), (cx + c, cy + e, cz - .3), (cx + c, cy + e, cz + 1), (cx + a, cy + b, cz + 1)]
            P.poly(v, uv=[(p[0] + p[1], p[2]) for p in v], col=(*o["col"], WEAR[s.t]), uv2=(s.H + 40, s.seed))
        s.stone(cx - .36, cy - .31, cz + 1, cx + .36, cy + .31, cz + 1.08, s.tone())
        for x in (-.24, .24):
            s.stone(cx + x - .05, cy - .2, cz + 1.08, cx + x + .05, cy + .2, cz + 1.3, s.tone(), skip="du")
        for e in (-1, 1):
            q = [(cx, cy - .36, cz + 1.5), (cx, cy + .36, cz + 1.5), (cx + e * .44, cy + .36, cz + 1.27), (cx + e * .44, cy - .36, cz + 1.27)]
            for g, v in ((q, 1.), (q[::-1], .4)) if e < 0 else ((q[::-1], 1.), (q, .4)):
                s.m("Roof", "ot_roof").poly(g, (.95 * v, .9 * v, .86 * v), uv=[(0, 0), (.7, 0), (.7, .5), (0, .5)])

    def side(s, i):
        """A side wall's windows: one a floor, two on the first."""
        out, z = [], 0
        for n, f in enumerate(s.o["floors"]):
            for x in (2.3, 5.7) if n == 1 else (5.7 if i == 0 else 2.3,):
                out.append(win(x, z + (1.0 if n == 0 else .88), h=1.4 if f > 2.65 else 1.15))
            z += f
        return out

    def turned(s, ops, at):
        """Windows drawn in the front's own space, put on another face."""
        flip, keep = {}, s.parts
        s.parts = flip
        for op in ops:
            s.surround(op), s.opening({**op, "box": None})
        s.parts = keep
        for key, m in flip.items():
            t = s.m(*key)
            for f_, c, uv, u2, n in zip(m.f, m.c, m.uv, m.uv2, m.n):
                t.poly([at(*m.v[i]) for i in f_], c, uv, u2, n)

    def balcony(s, x0, x1, z, iron, ic):
        y = -1.02
        s.stone(x0, y, z - .15, x1, 0, z, (1, 1, 1), skip="b")
        for x in (x0 + .22, x1 - .22):
            for q in range(3):
                s.stone(x - .09, y * (.85 - .27 * q), z - .15 - .15 * (q + 1), x + .09, 0, z - .15 - .15 * q, s.tone(), skip="b")
        bars, x = [], x0 + .05
        while x <= x1 - .04:
            bars.append((x, y + .05))
            x += .13
        yy = y + .18
        while yy < -.03:
            bars += [(x0 + .05, yy), (x1 - .05, yy)]
            yy += .13
        for x, yy in bars:
            if s.t > 1 or s.wear_rnd.random() > .12:
                iron.box(x - .008, yy - .008, z, x + .008, yy + .008, z + .97, ic, skip="du")
        for h in (.08, .97):
            iron.box(x0 + .03, y + .03, z + h, x1 - .03, y + .07, z + h + .025, ic)
            for x in (x0 + .03, x1 - .07):
                iron.box(x, y + .07, z + h, x + .04, 0, z + h + .025, ic, skip="b")
        if s.t > 1:
            s.m("Wood", "ot_wood").box(x0 + .12, y - .17, z + .60, x1 - .12, y + .02, z + .79, (.36, .21, .13))
            n = round((x1 - x0) / (.29 if s.t == 3 else .5))
            for i in range(n + 1):
                x = x0 + .2 + (x1 - x0 - .4) * i / n
                s.plant(Vector((x, y - .08, z + .90)), .33 if s.t == 3 else .21, (PINK if i // 2 % 2 else RED) if s.t == 3 or i % 3 == 0 else IVY, 3 if s.t == 3 else 2, drop=.34 if s.t == 3 else 0)

    def lamp(s, x, iron, ic):
        z = 2.35
        iron.box(x - .012, -.34, z + .42, x + .012, 0, z + .445, ic)
        iron.box(x - .10, -.44, z + .30, x + .10, -.24, z + .33, ic), iron.box(x - .05, -.39, z + .33, x + .05, -.29, z + .42, ic), iron.box(x - .08, -.42, z, x + .08, -.26, z + .02, ic)
        for a in (-1, 1):
            for b in (-1, 1):
                iron.box(x + a * .07 - .008, -.34 + b * .07 - .008, z, x + a * .07 + .008, -.34 + b * .07 + .008, z + .3, ic, skip="du")
        s.m("Glass", "WindowGlass").box(x - .06, -.40, z + .03, x + .06, -.28, z + .28, skip="du")

    def awning(s, x0, x1):
        C, n = s.m("Cloth", "ot_paint"), max(6, round((x1 - x0) / .22) // 2 * 2 + 1)
        for i in range(n):
            a, b, c = x0 + (x1 - x0) * i / n, x0 + (x1 - x0) * (i + 1) / n, (.52, .06, .04) if i % 2 == 0 else (.78, .73, .62)
            q = [(a, -.03, 2.92), (b, -.03, 2.92), (b, -.65, 2.69), (a, -.65, 2.69)], [(a, -.65, 2.69), (b, -.65, 2.69), (b, -1.2, 2.40), (a, -1.2, 2.40)]
            for p in q:
                C.poly(p[::-1], c), C.poly([(v[0], v[1], v[2] - .006) for v in p], tuple(k * .8 for k in c))
            v = [(a, -1.2, 2.40), (a, -1.21, 2.21), ((a + b) / 2, -1.21, 2.15), (b, -1.21, 2.21), (b, -1.2, 2.40)]
            C.poly(v, c), C.poly([(p[0], p[1] + .006, p[2]) for p in v[::-1]], tuple(k * .8 for k in c))
        for x in (x0 + .05, x1 - .05):
            s.m("Iron", "ot_paint").box(x - .012, -1.18, 2.38, x + .012, 0, 2.40, IRON, skip="b")

    def pot(s, x, y, r, cell):
        C, n, h = s.m("Pot", "ot_paint"), 10, r * 1.7
        pr = [(.68, 0), (.95, .82), (1.08, .82), (1.08, 1.), (.9, 1.), (.88, .9), (0, .9)]
        for (r0, z0), (r1, z1) in zip(pr, pr[1:]):
            for i in range(n):
                a, b = 6.2832 * i / n, 6.2832 * (i + 1) / n
                v = [(x + r * q * math.cos(t), y + r * q * math.sin(t), z * h) for q, z, t in ((r0, z0, a), (r0, z0, b), (r1, z1, b), (r1, z1, a))]
                C.poly(v if r1 else v[:3], POT if r1 else (.05, .035, .02))
        if s.t == 1:
            s.plant(Vector((x, y, h + r * .7)), r * .9, DRY, 2)
        else:
            s.plant(Vector((x, y, h + r * (.9 if s.t == 3 else .6))), r * (1.55 if s.t == 3 else 1.05), cell if s.t == 3 else IVY, 4 if s.t == 3 else 3)

    # --- to Blender ---
    def objects(s, tier_names=True):
        w, d, (tl, tr) = s.o["w"], s.o["d"], s.o.get("taper", (0, 0))
        out = []
        for (piece, mat), m in s.parts.items():
            if not m.f:
                continue
            V = [(x + (tl * (1 - x / w) - tr * x / w) * max(0, y) / d - w / 2, y - d / 2, z) for x, y, z in m.v]
            tag = getattr(s, "tag", None) or "T%d" % s.t
            name = "%s_Kit%s" % (tag, piece if piece != "Glass" else "WindowGlassOld")
            me = bpy.data.meshes.new(name)
            me.from_pydata(V, [], m.f)
            uv, uv2 = me.uv_layers.new(name="UVMap"), me.uv_layers.new(name="UV2") if mat == "ot_plaster" else None
            ca = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER") if mat != "WindowGlass" else None
            for p, c, u, u2 in zip(me.polygons, m.c, m.uv, m.uv2):
                for li, q in zip(p.loop_indices, u):
                    uv.data[li].uv = GLASS_UV if mat == "WindowGlass" else q
                    if uv2:
                        uv2.data[li].uv = u2
                    if ca:
                        ca.data[li].color = c
            if mat == "ot_plants" or any(m.n):  # (plants and turned things; the rest is flat)
                me.normals_split_custom_set([v for n, p in zip(m.n, me.polygons) for v in (n or [tuple(p.normal)] * len(p.vertices))])
            if mat != "WindowGlass" or PREVIEW:  # (no material: Building paints it, and lights it at night)
                me.materials.append(material(mat))
            ob = bpy.data.objects.new(name, me)
            bpy.context.scene.collection.objects.link(ob)
            out.append(ob)
        return out


class Hall(House):
    """The market hall: open on every side, stone piers under a tiled roof."""
    def beam(s, a, b, w=.18, h=.22, c=(.42, .29, .19)):
        W, a, b = s.m("Wood", "ot_wood"), Vector(a), Vector(b)
        d = (b - a).normalized()
        side = d.cross(Vector((0, 0, 1)))
        side = (side.normalized() if side.length > .01 else Vector((1, 0, 0))) * w / 2
        up = side.cross(d).normalized() * h / 2
        P = [[p + side * i + up * j for i, j in ((-1, -1), (1, -1), (1, 1), (-1, 1))] for p in (a, b)]
        L = (b - a).length
        for i in range(4):
            j = (i + 1) % 4
            W.poly([P[0][j], P[0][i], P[1][i], P[1][j]], c, uv=[(0, .2 * j), (0, .2 * i), (L, .2 * i), (L, .2 * j)])
        W.poly(P[0], c), W.poly(P[1][::-1], c)

    def build(s):
        w, d, H = s.o["w"], s.o["d"], s.H
        s.stone(-.35, -.35, -.3, w + .35, d + .35, .12, (.42, .40, .37))
        y = -.33  # flagstones, in courses
        while y < d + .3:
            h, x = min(s.rnd.uniform(.5, .8), d + .33 - y), -.33
            if d + .33 - y - h < .3:
                h = d + .33 - y
            while x < w + .3:
                b = min(s.rnd.uniform(.5, 1.15), w + .33 - x)
                if w + .33 - x - b < .3:
                    b = w + .33 - x
                v = s.rnd.uniform(.50, .72)
                s.stone(x + .012, y + .012, .10, x + b - .012, y + h - .012, .145 + s.rnd.uniform(0, .008), (v, v * .95, v * .88), skip="d")
                x += b
            y += h
        xs = [.35 + (w - .7) * i / 4 for i in range(5)]
        ys = [.35, d - .35]
        posts = [(x, y) for x in xs for y in ys] + [(xs[0], d / 2), (xs[-1], d / 2)]
        top = H - .24
        for x, y in posts:
            s.stone(x - .34, y - .34, .10, x + .34, y + .34, .48, s.tone(), jit=.012)
            z = .48
            while z < top - .3:  # in courses
                h = min(s.rnd.uniform(.30, .42), top - .16 - z)
                s.stone(x - .25, y - .25, z + .006, x + .25, y + .25, z + h, s.tone(), jit=.01)
                z += h
            s.stone(x - .33, y - .33, z, x + .33, y + .33, top, s.tone(), jit=.008)
            for e in ((1, 0), (-1, 0), (0, 1), (0, -1)):  # braces up to the beams, but not outward
                q = (x + e[0] * .75, y + e[1] * .75)
                if 0 < q[0] < w and 0 < q[1] < d and (e[0] or x in (xs[0], xs[-1])):
                    s.beam((x + e[0] * .2, y + e[1] * .2, top - .62), (q[0], q[1], top + .02), .12, .14)
        for y in ys:
            s.beam((-.1, y, H - .12), (w + .1, y, H - .12), .26, .26)
        mid = H + d / 2 * PITCH
        for x in xs:  # the trusses
            s.beam((x, -.05, H - .12), (x, d + .05, H - .12), .22, .24)
            s.beam((x, d / 2, H), (x, d / 2, mid - .12), .18, .18)
            for e in (-1, 1):
                s.beam((x, d / 2, H + .15), (x, d / 2 + e * d * .24, H + d * .26 * PITCH - .1), .12, .14)
        P, k = s.m("Wall", "ot_plaster"), dict(col=(*s.o["col"], WEAR[s.t]), uv2=(H + 2, s.seed))
        for x, q in ((xs[0] - .1, 1), (xs[-1] + .1, -1)):  # the gables, plastered, both faces
            p = [(x, d, H), (x, 0, H), (x, d / 2, mid - .04)]
            P.poly(p[::q], uv=[(v[1] + 9 + x, v[2]) for v in p][::q], **k)
            r = [(x + .08 * q, b, c) for _, b, c in p]
            P.poly(r[::-q], uv=[(v[1] + 19 + x, v[2]) for v in r][::-q], **k)
        s.roof()
        iron, ic = s.m("Iron", "ot_paint"), RUST if s.t == 1 else IRON
        for x in xs[1:4:2] if s.t == 1 else xs[1:4]:  # lanterns from the tie beams
            z, y = H - .95, d / 2
            iron.box(x - .01, y - .01, z + .36, x + .01, y + .01, H - .2, ic)
            iron.box(x - .13, y - .13, z + .32, x + .13, y + .13, z + .36, ic), iron.box(x - .11, y - .11, z - .02, x + .11, y + .11, z, ic)
            for a in (-1, 1):
                for b in (-1, 1):
                    iron.box(x + a * .1 - .01, y + b * .1 - .01, z, x + a * .1 + .01, y + b * .1 + .01, z + .32, ic, skip="du")
            s.m("Glass", "WindowGlass").box(x - .08, y - .08, z + .01, x + .08, y + .08, z + .3, skip="du")
        for i, (x, y) in enumerate((x, y) for x in xs for y in ys):
            if s.t == 1:
                if i % 3 == 0:
                    s.plant(Vector((x + .2, y - .42 if y < 1 else y + .42, .30)), s.wear_rnd.uniform(.18, .28), DRY, 2)
            elif s.t == 3 or i in (0, 1, 8, 9):
                s.pot(x, -.62 if y < 1 else d + .62, s.rnd.uniform(.22, .28), RED if i % 4 < 2 else PINK)


HOUSES["market_hall"] = dict(kind="hall", w=14.4, d=8.4, floors=[3.5], col=OCHRE, trim=GREEN, front=[])
GLASS_UV = (0, 0)
PREVIEW = False


def material(name):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    return m


def export(name):
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    counts = []
    for t in (1, 2, 3):
        obs = (Hall if HOUSES[name].get("kind") == "hall" else House)(name, HOUSES[name], t).objects()
        counts.append(sum(len(p.vertices) - 2 for o in obs for p in o.data.polygons))
        spec = HOUSES[name]
        e = bpy.data.objects.new("T%d_Smoke" % t, None)
        e.location = (spec["w"] * .24, spec["d"] * -.16, sum(spec["floors"]) + spec["d"] * .34 * PITCH + 1.5)
        if t > 1 and "kind" not in spec:
            bpy.context.scene.collection.objects.link(e)
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB", export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_tangents=False, export_animations=False)
    print("KIT", name, "triangles faded %d, mended %d, loved %d" % tuple(counts))


# --- a preview with the game's own textures and the plaster shader's sums (shaders/old_plaster.gdshader)
def preview(out, W, H, spp, cam):
    import oldtown_preview
    oldtown_preview.run(sys.modules[__name__], out, W, H, spp, cam)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:]
    sys.argv = sys.argv[:sys.argv.index("--") + 1] + [os.path.join(ROOT, "models"), os.path.join(ROOT, "art", "palette.json")]  # (make_models reads them)
    from make_models import swatch_uv
    GLASS_UV = swatch_uv("neutral.2")
    sys.modules["oldtown_kit"] = sys.modules["__main__"]
    if args[:1] == ["--preview"]:
        PREVIEW = True
        preview(args[1], *(int(v) for v in args[2:5]), args[5] if len(args) > 5 else "row")
    else:
        for n in args or HOUSES:
            export(n)
