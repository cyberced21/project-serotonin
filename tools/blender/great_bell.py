"""The great bell of the clock tower (plans/ending.md, phase 2): the whole bell and its three broken
pieces (clapper, crown, rim), in three looks to pick from.

    blender -b -P tools/blender/great_bell.py                      (the pieces, for the game)
    blender -b -P tools/blender/great_bell.py -- --new             (the new bell, and what it's cast and hung with)
    blender -b -P tools/blender/great_bell.py -- --shot OUT.png LOOK whole|pieces W H SAMPLES

Everything is laid out on the bell's own skin: a profile (radius by height) spun round, and what's cast
on it (mouldings, lettering, wreaths) wrapped round that. A broken piece is a stretch of the skin,
both faces, between two ragged lines. The lip's radius is 1 here; SIZE makes it the tower's.
"""
import math, os, random, sys
import bpy
from mathutils import Matrix, Vector, noise

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SIZE = .62  # the lip's radius in the tower, m
WORDS = "I CALL THEM HOME"

LOOKS = {
    # a church bell as they've been cast for centuries: straight waist, sharp mouldings, six loops on top
    "a": dict(profile=[(.93, 0), (1, .025), (.985, .10), (.87, .27), (.76, .48), (.69, .74), (.645, 1.0), (.62, 1.2), (.595, 1.31), (.50, 1.395), (.30, 1.43), (0, 1.44)],
              rings=[(.115, .016, .012), (.30, .014, .010), (.335, .010, .008), (.375, .014, .010), (1.02, .012, .009), (1.05, .012, .009), (1.235, .014, .010), (1.27, .014, .010)],
              words=[(.165, .085)], crown="loops", metal=(.30, .155, .055), age=(.075, .055, .035), green=.42),
    # the farm town's: wide and round, wheat and leaves in a wreath about it
    "b": dict(profile=[(.93, 0), (1, .03), (.99, .10), (.91, .24), (.84, .42), (.80, .62), (.775, .80), (.745, .95), (.67, 1.08), (.50, 1.165), (.28, 1.20), (0, 1.21)],
              rings=[(.115, .02, .016), (.285, .02, .014), (.86, .022, .014)],
              words=[(.165, .085)], crown="ring", wheat=(.60, .25), metal=(.42, .235, .07), age=(.12, .072, .034), green=.36),
    # an old one, older than the town: tall and plain, rope mouldings and a line of stars
    "c": dict(profile=[(.95, 0), (1, .03), (.985, .09), (.90, .24), (.82, .46), (.765, .75), (.735, 1.05), (.71, 1.32), (.66, 1.50), (.54, 1.63), (.32, 1.70), (0, 1.72)],
              rings=[], ropes=[(.125, .022), (.315, .022), (1.33, .022)], words=[(.18, .085)], crown="hoop", stars=(1.16, .075, 14),
              metal=(.22, .125, .055), age=(.045, .040, .032), green=.62),
}

# the one picked (2026-12-27, https://claude.ai/artifact/DyQcMvynKFVhFstgM9YvRM): a's shape and bronze, b's wheat
LOOKS["bell"] = dict(LOOKS["a"], wheat=(.66, .34), break_at=(.70, .20))
PICKED = "bell"


class Skin:
    """The bell's faces: at(u, z) the outer point at turn u (radians) and height z; out(z) its normal."""
    def __init__(self, look):
        self.k = LOOKS[look]
        p = self.k["profile"]
        self.H = p[-1][1]
        q = [p[0]] + p + [p[-1]]
        self.line = []  # (r, z), fine
        for i in range(1, len(q) - 2):
            for j in range(12):
                t = j / 12
                self.line.append(tuple(.5 * (2 * q[i][a] + (q[i + 1][a] - q[i - 1][a]) * t + (2 * q[i - 1][a] - 5 * q[i][a] + 4 * q[i + 1][a] - q[i + 2][a]) * t * t
                                       + (3 * q[i][a] - q[i - 1][a] - 3 * q[i + 1][a] + q[i + 2][a]) * t ** 3) for a in (0, 1)))
        self.line.append(p[-1])
        self.run = [0.]
        for a, b in zip(self.line, self.line[1:]):
            self.run.append(self.run[-1] + math.dist(a, b))
        self.L = self.run[-1]

    def along(self, s):
        """(r, z, outward normal) at the distance s from the lip up the skin."""
        s = min(max(s, 0), self.L)
        i = next((i for i in range(len(self.run) - 1) if self.run[i + 1] >= s), len(self.run) - 2)
        t = (s - self.run[i]) / max(self.run[i + 1] - self.run[i], 1e-6)
        a, b = self.line[i], self.line[i + 1]
        d = Vector((b[0] - a[0], b[1] - a[1])).normalized()
        return a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, Vector((d.y, -d.x))

    def s_of(self, z):
        return next((self.run[i] for i, p in enumerate(self.line) if p[1] >= z), self.L)

    def thick(self, s):
        return .055 + .075 * math.exp(-((s - .10) / .11) ** 2)

    def relief(self, s):
        return sum(h * max(0, 1 - ((s - self.s_of(z)) / w) ** 2) ** .5 for z, w, h in self.k["rings"])

    def put(self, u, s, h=0.):
        r, z, n = self.along(s)
        r, z = r + n.x * h, z + n.y * h
        return Vector((r * math.cos(u), r * math.sin(u), z))


def link(name, verts, faces, smooth=True):
    m = bpy.data.meshes.new(name)
    m.from_pydata([tuple(v) for v in verts], [], faces)
    m.validate()
    if smooth:
        m.shade_smooth()
    o = bpy.data.objects.new(name, m)
    bpy.context.scene.collection.objects.link(o)
    return o


FINE = 1.  # how closely meshed: the pictures' 1, the game's less


def shell(k, lo, hi, u0=0., u1=math.tau, n=260, m=150):
    """The skin's two faces between the ragged lines lo(u) and hi(u) (distances up the skin)."""
    n, m = int(n * FINE), int(m * FINE)
    whole = u1 - u0 >= math.tau - 1e-6
    cols = n if whole else n + 1
    V, F = [], []
    for face in (0, 1):
        for i in range(cols):
            u = u0 + (u1 - u0) * i / n
            a, b = lo(u), hi(u)
            for j in range(m + 1):
                s = a + (b - a) * j / m
                V.append(k.put(u, s, k.relief(s) if face == 0 else -k.thick(s)))
    at = lambda f, i, j: f * cols * (m + 1) + (i % cols) * (m + 1) + j
    for i in range(n):
        for j in range(m):
            F.append((at(0, i, j), at(0, i + 1, j), at(0, i + 1, j + 1), at(0, i, j + 1)))
            F.append((at(1, i, j), at(1, i, j + 1), at(1, i + 1, j + 1), at(1, i + 1, j)))
        F.append((at(0, i, 0), at(1, i, 0), at(1, i + 1, 0), at(0, i + 1, 0)))
        F.append((at(0, i, m), at(0, i + 1, m), at(1, i + 1, m), at(1, i, m)))
    if not whole:
        for i in (0, n):
            for j in range(m):
                q = (at(0, i, j), at(0, i, j + 1), at(1, i, j + 1), at(1, i, j))
                F.append(q if i == 0 else q[::-1])
    return link("shell", V, F)


def ragged(base, big, seed):
    """A break's line: slow swells and sharp small teeth."""
    def f(u):
        c, s = math.cos(u), math.sin(u)
        saw = abs(noise.noise(Vector((c * 5 + seed, s * 5, 3.3)))) * 2 - .5
        return base + big * (noise.noise(Vector((c * 1.6 + seed, s * 1.6, 0))) * 1.6 + saw * .5) + .012 * noise.noise(Vector((c * 26, s * 26, seed)))
    return f


def wrap(k, src, u, s, inside=None):
    """A flat mesh (x along the ring, y up the skin, z out) laid on the skin at turn u, distance s."""
    V = []
    for v in src[0]:
        r = k.along(s + v[1])[0]
        V.append(k.put(u + v[0] / r, s + v[1], v[2]))
    if inside and not all(inside(u + v[0], s + v[1]) for v in src[0][:1]):
        return None
    return link("cast", V, src[1])


def lump(x, y, a, b, h, turn=0., n=0, m=0):
    """A smooth bump: half an ellipsoid a by b, h high, pointed a little at its ends."""
    V, F = [], []
    n, m = n or (10 if FINE == 1 else 8), m or (5 if FINE == 1 else 3)
    c, s = math.cos(turn), math.sin(turn)
    for j in range(m + 1):
        p = j / m * math.pi / 2
        for i in range(n):
            q = math.tau * i / n
            px, py = a * math.cos(q) * math.cos(p) * (1 - .25 * abs(math.sin(q))), b * math.sin(q) * math.cos(p)
            V.append((x + px * c - py * s, y + px * s + py * c, h * math.sin(p) - .003))
    for j in range(m):
        for i in range(n):
            F.append((j * n + i, j * n + (i + 1) % n, (j + 1) * n + (i + 1) % n, (j + 1) * n + i))
    return V, F


def join_flat(parts):
    V, F = [], []
    for v, f in parts:
        F += [tuple(i + len(V) for i in q) for q in f]
        V += v
    return V, F


def star(r, h):
    V = [(0, 0, h)] + [(math.sin(math.pi * i / 5) * r * (1 if i % 2 == 0 else .42), math.cos(math.pi * i / 5) * r * (1 if i % 2 == 0 else .42), 0) for i in range(10)]
    return V, [(0, 1 + (i + 1) % 10, 1 + i) for i in range(10)]


def wheat_ear(hgt):
    P = [lump(0, hgt * .30, .010, hgt * .34, .012)]
    for i in range(6):
        y = hgt * (.45 + i * .085)
        for e in (-1, 1):
            P.append(lump(e * .030, y, .019, .036, .026, -e * .45))
    P.append(lump(0, hgt * 1.0, .018, .036, .026))
    for e in (-1, 1):
        P.append(lump(e * .050, hgt * .22, .016, .075, .012, -e * .75))
    return P


def text_mesh(ch, size):
    c = bpy.data.curves.new("t", "FONT")
    c.body, c.size, c.extrude, c.bevel_depth, c.resolution_u = ch, size * 1.42, .011, .003 if FINE == 1 else 0., 3 if FINE == 1 else 1
    c.font = bpy.data.fonts.load("C:/Windows/Fonts/georgiab.ttf", check_existing=True)
    o = bpy.data.objects.new("t", c)
    bpy.context.scene.collection.objects.link(o)
    bpy.context.view_layer.update()
    m = o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    V, F = [tuple(v.co) for v in m.vertices], [tuple(p.vertices) for p in m.polygons]
    bpy.data.objects.remove(o, do_unlink=True)
    w = max((v[0] for v in V), default=size * .4)
    return (V, F), w


def tube(pts, rad, n=14, closed=False, flat=1.):
    pts = [Vector(p) for p in pts]
    V, F, N = [], [], len(pts)
    up = None
    for i, p in enumerate(pts):
        d = (pts[(i + 1) % N] - pts[i - 1] if closed or 0 < i < N - 1 else (pts[1] - pts[0] if i == 0 else pts[-1] - pts[-2])).normalized()
        if up is None:
            up = Vector((0, 0, 1)) if abs(d.z) < .8 else Vector((1, 0, 0))
        a = d.cross(up).normalized()
        up = a.cross(d).normalized()
        r = rad(i / max(N - 1, 1)) if callable(rad) else rad
        V += [p + (a * math.cos(math.tau * j / n) * flat + up * math.sin(math.tau * j / n)) * r for j in range(n)]
    for i in range(N if closed else N - 1):
        F += [(i * n + j, i * n + (j + 1) % n, ((i + 1) % N) * n + (j + 1) % n, ((i + 1) % N) * n + j) for j in range(n)]
    if not closed:
        F += [tuple(range(n))[::-1], tuple((N - 1) * n + j for j in range(n))]
    return link("tube", V, F)


def lettering(k, text, mid):
    """One line of words round the lip, its middle at the turn mid."""
    z, size = k.k["words"][0]
    s, out = k.s_of(z), []
    r = k.along(s)[0]
    glyphs = [(None, size * .55) if ch == " " else text_mesh(ch, size) for ch in text]
    x = mid * r - sum(w + size * .22 for _, w in glyphs) / 2
    for g, w in glyphs:
        if g:
            out.append(wrap(k, g, x / r, s))
        x += w + size * .22
    return out


def dressing(k, keep, words=True):
    """What's cast on the skin, where keep(u, s) says there's skin: the words, wreath, stars, ropes."""
    out, K = [], k.k
    for z, size in K["words"] if words else ():
        s, u = k.s_of(z), 0.
        r = k.along(s)[0]
        glyphs = [(None, size * .55) if ch == " " else text_mesh(ch, size) for ch in WORDS]
        total = sum(w + size * .22 for _, w in glyphs)
        times = 2
        gap = (math.tau * r - times * total) / times
        for t in range(times):
            x = t * (total + gap)
            for g, w in glyphs:
                if g and keep(x / r, s + size / 2):
                    out.append(wrap(k, g, x / r, s))
                x += w + size * .22
            if keep((x + gap / 2) / r, s + size / 2):
                out.append(wrap(k, star(.040, .020), (x + gap / 2 - size * .1) / r, s + size * .5))
    if "wheat" in K:
        z, hgt = K["wheat"]
        s, n = k.s_of(z) - hgt * .55, 16
        ear = wheat_ear(hgt)
        for i in range(n):
            u = math.tau * i / n
            # (an ear the break runs through keeps the grains below it)
            left = [p for p in ear if all(keep(u + v[0] / k.along(s)[0], s + v[1] - .02) for v in p[0][::7])]
            if left:
                out.append(wrap(k, join_flat(left), u, s))
    if "stars" in K:
        z, size, n = K["stars"]
        for i in range(n):
            u = math.tau * i / n
            if keep(u, k.s_of(z)):
                out.append(wrap(k, star(size * (1 if i % 2 == 0 else .62), .024), u, k.s_of(z)))
    for z, w in K.get("ropes", []):
        s = k.s_of(z)
        strand = lump(0, 0, w * 1.9, w * .62, w * .8, .55, 8, 4)
        n = round(math.tau * k.along(s)[0] / (w * 1.75))
        for i in range(n):
            u = math.tau * i / n
            if keep(u, s):
                out.append(wrap(k, strand, u, s))
    return [o for o in out if o]


def crown(k):
    """The loops it hangs by."""
    kind, H, out = k.k["crown"], k.H, []
    if kind == "loops":  # six stout loops leaning in to a thick one in the middle
        out.append(tube([(.13 * math.cos(a), 0, H + .02 + .36 * math.sin(a)) for a in [math.pi * i / 24 for i in range(25)]], .062, flat=1.35))
        for i in range(6):
            a = math.tau * (i + .5) / 6
            p = [(.36, H - .04), (.385, H + .08), (.36, H + .18), (.28, H + .25), (.17, H + .27), (.09, H + .25)]
            pts = [Vector((r * math.cos(a), r * math.sin(a), z)) for r, z in spline(p, 6)]
            out.append(tube(pts, .043, flat=1.25))
    elif kind == "ring":  # four loops up to a heavy ring
        for i in range(4):
            a = math.tau * (i + .5) / 4
            p = [(.42, H - .06), (.40, H + .08), (.27, H + .20), (.17, H + .27)]
            pts = [Vector((r * math.cos(a), r * math.sin(a), z)) for r, z in spline(p, 6)]
            out.append(tube(pts, lambda t: .062 - .015 * t))
        out.append(tube([(0, .165 * math.cos(math.tau * i / 40), H + .36 + .165 * math.sin(math.tau * i / 40)) for i in range(40)], .052, closed=True))
        out.append(tube([(.13 * math.cos(math.tau * i / 30), .13 * math.sin(math.tau * i / 30), H + .235) for i in range(30)], .045, closed=True))
    else:  # one tall twisted hoop
        for q in (0, 1):
            pts = []
            for i in range(90):
                t = i / 89
                a = math.pi * t
                c = Vector((.25 * math.cos(a), 0, H - .05 + .42 * math.sin(a) ** .8))
                w = t * math.tau * 3 + q * math.pi
                d = Vector((math.cos(a), 0, math.sin(a)))
                pts.append(c + d * .042 * math.cos(w) + Vector((0, .042 * math.sin(w), 0)))
            out.append(tube(pts, .052))
    return out


def spline(p, m):
    q, out = [p[0]] + p + [p[-1]], []
    for i in range(1, len(q) - 2):
        for j in range(m):
            t = j / m
            out.append(tuple(.5 * (2 * q[i][a] + (q[i + 1][a] - q[i - 1][a]) * t + (2 * q[i - 1][a] - 5 * q[i][a] + 4 * q[i + 1][a] - q[i + 2][a]) * t * t
                              + (3 * q[i][a] - q[i - 1][a] - 3 * q[i + 1][a] + q[i + 2][a]) * t ** 3) for a in (0, 1)))
    return out + [p[-1]]


def clapper(k):
    """The iron-hard bronze tongue: an eye, a swelling shaft, the ball and its tail."""
    n, V, F = 28, [], []
    p = spline([(.035, 1.02), (.040, .92), (.045, .70), (.058, .40), (.075, .24), (.150, .155), (.178, .06), (.150, -.035), (.070, -.085), (.055, -.15), (.062, -.20), (.0, -.215)], 5)
    for r, z in p:
        V += [(r * math.cos(math.tau * j / n), r * math.sin(math.tau * j / n), z) for j in range(n)]
    for i in range(len(p) - 1):
        F += [(i * n + j, (i + 1) * n + j, (i + 1) * n + (j + 1) % n, i * n + (j + 1) % n) for j in range(n)]
    return [link("clapper", V, F), tube([(.085 * math.cos(math.tau * i / 30), 0, 1.08 + .085 * math.sin(math.tau * i / 30)) for i in range(30)], .034, closed=True)]


def one(name, obs):
    """The parts as one object, at the tower's size."""
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = name
    o.data.transform(Matrix.Scale(SIZE, 4))
    return o


def whole(look):
    k = Skin(look)
    tongue = clapper(k)
    for o in tongue:
        o.data.transform(Matrix.Translation((0, 0, .06)))
    return one("bell", [shell(k, lambda u: 0., lambda u: k.L, m=220)] + dressing(k, lambda u, s: True) + crown(k) + tongue)


def pieces(look):
    """(clapper, crown, rim), each stood on its own middle as it lay in the bell."""
    k = Skin(look)
    out = [one("clapper", clapper(k))]
    lo = ragged(k.s_of(k.H * .80), .10, 7.)
    out.append(one("crown", [shell(k, lo, lambda u: k.L, m=110)] + dressing(k, lambda u, s: s > lo(u) + .05) + crown(k)))
    z, big = k.k.get("break_at", (.40, .10))
    hi = ragged(k.s_of(z), big, 21.)
    out.append(one("rim", [shell(k, lambda u: 0., hi, m=90)] + dressing(k, lambda u, s: s < hi(u) - .06)))
    return out


# --- the metal, and pictures of it ----------------------------------------------------------------------

def bronze(look, old):
    """Cast bronze: as poured (a brown bloom, bright on the edges), or `old`: dark, green in the hollows
    and in runs down it."""
    K = LOOKS[look]
    m = bpy.data.materials.new("bronze")
    m.use_nodes = True
    n, l = m.node_tree.nodes, m.node_tree.links
    b = next(x for x in n if x.type == "BSDF_PRINCIPLED")
    def node(t, **kw):
        x = n.new(t)
        for a, v in kw.items():
            setattr(x, a, v)
        return x
    def ramp(src, a, c, rev=False):
        r = node("ShaderNodeMapRange", clamp=True, interpolation_type="SMOOTHSTEP")
        l.new(src, r.inputs[0])
        r.inputs[1].default_value, r.inputs[2].default_value = a, c
        r.inputs[3].default_value, r.inputs[4].default_value = (1, 0) if rev else (0, 1)
        return r.outputs[0]
    def mix(f, a, c):
        x = node("ShaderNodeMix", data_type="RGBA")
        l.new(f, x.inputs[0]) if hasattr(f, "links") else setattr(x.inputs[0], "default_value", f)
        for s, v in ((x.inputs[6], a), (x.inputs[7], c)):
            l.new(v, s) if hasattr(v, "links") else setattr(s, "default_value", (*v, 1))
        return x.outputs[2]
    def math_(op, a, c):
        x = node("ShaderNodeMath", operation=op, use_clamp=True)
        for s, v in zip(x.inputs, (a, c)):
            l.new(v, s) if hasattr(v, "links") else setattr(s, "default_value", v)
        return x.outputs[0]
    co = node("ShaderNodeTexCoord").outputs["Object"]
    def cloud(scale, stretch=1., detail=8.):
        mp = node("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = (scale, scale, scale * stretch)
        l.new(co, mp.inputs[0])
        t = node("ShaderNodeTexNoise")
        t.inputs["Scale"].default_value, t.inputs["Detail"].default_value = 1., detail
        l.new(mp.outputs[0], t.inputs["Vector"])
        return t.outputs[0]
    ao = node("ShaderNodeAmbientOcclusion", samples=8)
    ao.inputs["Distance"].default_value = .035
    hollow = ramp(ao.outputs["AO"], .45, .95, True)
    inside = ramp(ao.outputs["AO"], .2, .7, True)
    edge = ramp(node("ShaderNodeNewGeometry").outputs["Pointiness"], .52, .60)
    big, fine, runs = cloud(3.2), cloud(26.), cloud(11., .10, 5.)
    met, age = K["metal"], K["age"]
    base = mix(ramp(big, .3, .7), age if old else tuple(v * .5 for v in met), tuple(a * .75 + c * .25 for a, c in zip(age, met)) if old else tuple(v * .88 for v in met))
    base = mix(math_("MULTIPLY", edge, .75 if old else .85), base, tuple(min(v * 1.7, 1) for v in met))
    base = mix(math_("MULTIPLY", hollow, .7), base, tuple(v * .35 for v in age))
    patina = math_("MULTIPLY", math_("ADD", math_("MULTIPLY", hollow, .8), ramp(runs, .45, .64)), ramp(big, .38, .56))
    patina = math_("MULTIPLY", patina, K["green"] * (1.9 if old else .10))
    base = mix(patina, base, mix(fine, (.045, .125, .095), (.17, .31, .24)))
    l.new(base, b.inputs["Base Color"])
    b.inputs["Metallic"].default_value = 1.
    l.new(math_("SUBTRACT", 1., patina), b.inputs["Metallic"])
    rough = node("ShaderNodeMapRange")
    l.new(fine, rough.inputs[0])
    rough.inputs[3].default_value, rough.inputs[4].default_value = (.42, .72) if old else (.30, .55)
    l.new(math_("ADD", rough.outputs[0], math_("MULTIPLY", patina, .35)), b.inputs["Roughness"])
    bump = node("ShaderNodeBump")
    bump.inputs["Strength"].default_value, bump.inputs["Distance"].default_value = .35 if old else .2, .006
    l.new(math_("ADD", math_("MULTIPLY", fine, .5), math_("MULTIPLY", cloud(75.), .5)), bump.inputs["Height"])
    l.new(bump.outputs[0], b.inputs["Normal"])
    return m


LOOP = {"loops": .36, "ring": .50, "hoop": .34}  # how high over the shoulder the beam goes


def facing(look):
    """The turn that brings the middle of the words to the front (-y)."""
    k = Skin(look)
    z, size = LOOKS[look]["words"][0]
    w = sum(size * .55 if ch == " " else text_mesh(ch, size)[1] for ch in WORDS) + size * .22 * (len(WORDS) - 1)
    return -math.pi / 2 - w / 2 / k.along(k.s_of(z))[0]


def shot(out, look, what, W, H, spp):
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import oldtown_preview as pv
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    s = bpy.context.scene
    art = ROOT + "/art/oldtown/"
    if what == "whole":
        b = whole(look)
        b.data.materials.append(bronze(look, False))
        b.location.z = 1.0
        b.rotation_euler.z = facing(look)
        top = 1.0 + SIZE * (Skin(look).H + LOOP[LOOKS[look]['crown']])
        bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, top + .06), scale=(3.4, .2, .24))
        beam = bpy.context.object
        bev = beam.modifiers.new("b", "BEVEL")
        bev.width = .015
        beam.data.materials.append(wood())
        for x in (-.10, .10):
            bpy.ops.mesh.primitive_cube_add(size=1, location=(x, 0, top + .03), scale=(.05, .225, .34))
            bpy.context.object.data.materials.append(iron())
        eye, to, lens = (0, -4.3, 1.55), (0, 0, 1.62), 62
    else:
        C, K, R = pieces(look)
        for o in (C, K, R):
            o.data.materials.append(bronze(look, True))
        q = Skin(look)
        R.rotation_euler = (math.radians(4), 0, facing(look) + math.radians(8))
        R.location = (.22, .25, .03)
        K.rotation_euler = (Matrix.Rotation(math.radians(24), 4, "Z") @ Matrix.Rotation(math.radians(-66), 4, "Y")).to_euler()
        K.location = (0, 0, 0)
        bpy.context.view_layer.update()
        c = [K.matrix_world @ v.co for v in K.data.vertices]
        K.location = (-1.08 - sum(v.x for v in c) / len(c), .1 - sum(v.y for v in c) / len(c), -min(v.z for v in c) - .01)
        C.rotation_euler = (math.radians(86), 0, math.radians(68))
        C.location = (-.28, -.80, .115)
        eye, to, lens = (-.25, -4.1, 1.75), (-.24, -.12, .24), 60
    g = link("g", [(-60, -60, 0), (60, -60, 0), (60, 60, 0), (-60, 60, 0)], [(0, 1, 2, 3)], False)
    uv = g.data.uv_layers.new()
    for i, lo in enumerate(g.data.loops):
        uv.data[i].uv = g.data.vertices[lo.vertex_index].co.xy
    g.data.materials.append(pv.photo("paving", art + "paving", 1 / 3.2, (2.0, 1.75, 1.4), vcol=False))
    if what == "whole":  # a wall behind it
        wl = link("wall", [(-9, 3, -1), (9, 3, -1), (9, 3, 9), (-9, 3, 9)], [(0, 1, 2, 3)], False)
        uv = wl.data.uv_layers.new()
        for i, lo in enumerate(wl.data.loops):
            uv.data[i].uv = wl.data.vertices[lo.vertex_index].co.x, wl.data.vertices[lo.vertex_index].co.z
        wl.data.materials.append(pv.photo("rubble", art + "rubble", 1 / 2.6, (.75, .68, .58), vcol=False))
    render(out, W, H, spp, eye, to, lens)


def render(out, W, H, spp, eye, to, lens):
    """An outdoor light with something for metal to mirror: a bright sky, a warm rim to it, dark land."""
    s = bpy.context.scene
    s.render.engine, s.cycles.device, s.cycles.samples, s.cycles.use_denoising = "CYCLES", "CPU", spp, True
    s.view_settings.view_transform, s.view_settings.look = "AgX", "AgX - Medium High Contrast"
    w = s.world = bpy.data.worlds.new("sky")
    w.use_nodes = True
    n, l = w.node_tree.nodes, w.node_tree.links
    bg = next(x for x in n if x.type == "BACKGROUND")
    c, sp, r = n.new("ShaderNodeTexCoord"), n.new("ShaderNodeSeparateXYZ"), n.new("ShaderNodeValToRGB")
    mr = n.new("ShaderNodeMapRange")
    mr.inputs[1].default_value = -1
    l.new(c.outputs["Generated"], sp.inputs[0]), l.new(sp.outputs[2], mr.inputs[0]), l.new(mr.outputs[0], r.inputs[0])
    e = r.color_ramp.elements
    e[0].position, e[0].color, e[1].position, e[1].color = .40, (.07, .055, .04, 1), 1., (.22, .38, .72, 1)
    for p, q in ((.49, (.16, .13, .09, 1)), (.51, (1.0, .84, .62, 1)), (.66, (.62, .74, .92, 1))):
        x = e.new(p)
        x.color = q
    l.new(r.outputs[0], bg.inputs[0])
    bg.inputs[1].default_value = .85
    u = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    u.data.energy, u.data.angle, u.data.color = 4.2, .02, (1, .88, .70)
    u.rotation_euler = (math.radians(48), 0, math.radians(-42))
    s.collection.objects.link(u)
    c = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    s.collection.objects.link(c)
    s.camera, c.location, c.data.lens = c, eye, lens
    c.rotation_euler = (Vector(to) - Vector(eye)).to_track_quat("-Z", "Y").to_euler()
    s.render.resolution_x, s.render.resolution_y, s.render.filepath = W, H, out
    s.render.image_settings.file_format = "JPEG" if out.endswith("jpg") else "PNG"
    s.render.image_settings.quality = 90
    bpy.ops.render.render(write_still=True)


def plain(name, col, rough, metal=0.):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = next(x for x in m.node_tree.nodes if x.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value, b.inputs["Roughness"].default_value, b.inputs["Metallic"].default_value = (*col, 1), rough, metal
    return m


def wood():
    m = plain("wood", (.12, .065, .032), .8)
    n, l = m.node_tree.nodes, m.node_tree.links
    c, mp, t, r = n.new("ShaderNodeTexCoord"), n.new("ShaderNodeMapping"), n.new("ShaderNodeTexNoise"), n.new("ShaderNodeValToRGB")
    mp.inputs["Scale"].default_value = (1.2, 22, 22)
    t.inputs["Scale"].default_value, t.inputs["Detail"].default_value = 2., 10.
    r.color_ramp.elements[0].color, r.color_ramp.elements[1].color = (.035, .019, .010, 1), (.21, .125, .066, 1)
    r.color_ramp.elements[0].position, r.color_ramp.elements[1].position = .3, .72
    l.new(c.outputs["Object"], mp.inputs[0]), l.new(mp.outputs[0], t.inputs["Vector"]), l.new(t.outputs[0], r.inputs[0])
    l.new(r.outputs[0], next(x for x in n if x.type == "BSDF_PRINCIPLED").inputs["Base Color"])
    return m


def iron():
    return plain("iron", (.05, .048, .045), .55, .8)


# --- the game's models ------------------------------------------------------------------------------------

def bake(o, name, size):
    """The metal painted onto the model: colour, roughness and metal, fine bumps, one image each."""
    s = bpy.context.scene
    s.render.engine, s.cycles.device, s.cycles.samples, s.cycles.use_denoising = "CYCLES", "CPU", 24, False
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=.004)
    bpy.ops.object.mode_set(mode="OBJECT")
    m = o.data.materials[0]
    n, l = m.node_tree.nodes, m.node_tree.links
    b = next(x for x in n if x.type == "BSDF_PRINCIPLED")
    end = next(x for x in n if x.type == "OUTPUT_MATERIAL").inputs[0]
    e = n.new("ShaderNodeEmission")
    orm = n.new("ShaderNodeCombineColor")
    orm.inputs[0].default_value = 1.
    for what, to in (("Roughness", 1), ("Metallic", 2)):
        if b.inputs[what].links:
            l.new(b.inputs[what].links[0].from_socket, orm.inputs[to])
        else:
            orm.inputs[to].default_value = b.inputs[what].default_value
    done = {}
    for what, src in (("color", b.inputs["Base Color"].links[0].from_socket), ("orm", orm.outputs[0]), ("normal", None)):
        img = bpy.data.images.new("%s_%s" % (name, what), size, size)
        img.colorspace_settings.name = "sRGB" if what == "color" else "Non-Color"
        t = n.new("ShaderNodeTexImage")
        t.image = img
        n.active = t
        if src:
            l.new(src, e.inputs[0])
            l.new(e.outputs[0], end)
            bpy.ops.object.bake(type="EMIT", margin=6)
        else:
            l.new(b.outputs[0], end)
            bpy.ops.object.bake(type="NORMAL", margin=6)
        done[what] = img
    g = bpy.data.materials.new("bell_bronze")
    g.use_nodes = True
    n, l = g.node_tree.nodes, g.node_tree.links
    b = next(x for x in n if x.type == "BSDF_PRINCIPLED")
    def tex(what):
        t = n.new("ShaderNodeTexImage")
        t.image = done[what]
        return t.outputs[0]
    l.new(tex("color"), b.inputs["Base Color"])
    sp = n.new("ShaderNodeSeparateColor")
    l.new(tex("orm"), sp.inputs[0]), l.new(sp.outputs[1], b.inputs["Roughness"]), l.new(sp.outputs[2], b.inputs["Metallic"])
    nm = n.new("ShaderNodeNormalMap")
    l.new(tex("normal"), nm.inputs[1]), l.new(nm.outputs[0], b.inputs["Normal"])
    o.data.materials.clear()
    o.data.materials.append(g)


def export(size=1024):
    """models/bell/{clapper,crown,rim}.glb: the broken pieces, lying as they're found, on the ground."""
    global FINE
    FINE = .42
    out = os.path.join(ROOT, "models", "bell")
    os.makedirs(out, exist_ok=True)
    lie = {"clapper": Matrix.Rotation(math.radians(86), 4, "X"), "crown": Matrix.Rotation(math.radians(-66), 4, "Y"), "rim": Matrix.Rotation(math.radians(4), 4, "X")}
    for i, name in enumerate(("clapper", "crown", "rim")):
        for o in list(bpy.data.objects):
            bpy.data.objects.remove(o, do_unlink=True)
        got = pieces(PICKED)
        for o in got:
            if o.name.split(".")[0] != name:
                bpy.data.objects.remove(o, do_unlink=True)
        o = bpy.data.objects[0]
        o.data.materials.append(bronze(PICKED, True))
        bake(o, "bell_" + name, size)
        o.data.transform(lie[name])
        v = [p.co for p in o.data.vertices]
        mid = [(min(p[a] for p in v) + max(p[a] for p in v)) / 2 for a in (0, 1)]
        o.data.transform(Matrix.Translation((-mid[0], -mid[1], -min(p.z for p in v) - .015)))
        bpy.ops.export_scene.gltf(filepath=os.path.join(out, name + ".glb"), export_format="GLB", export_image_format="JPEG", export_jpeg_quality=88,
                                  export_tangents=False, export_animations=False)
        print("BELL", name, "triangles", sum(len(p.vertices) - 2 for p in o.data.polygons), "size", [round(d, 2) for d in o.dimensions])


# the line you choose for her (scripts/autoload/bell.gd LINES, in the same order)
NEW_WORDS = ["AND HOME THEY CAME", "NO ROAD IS TOO LONG", "THE LAMPS ARE LIT"]


def surface(name, a, b, scale, rough, metal=0., bump=.006):
    """A plain rough stuff: two tones in clouds (scale per axis), a bump to match."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    n, l = m.node_tree.nodes, m.node_tree.links
    p = next(x for x in n if x.type == "BSDF_PRINCIPLED")
    c, mp, t, r, bu = (n.new("ShaderNode" + k) for k in ("TexCoord", "Mapping", "TexNoise", "ValToRGB", "Bump"))
    mp.inputs["Scale"].default_value = scale
    t.inputs["Scale"].default_value, t.inputs["Detail"].default_value = 1., 9.
    l.new(c.outputs["Object"], mp.inputs[0]), l.new(mp.outputs[0], t.inputs["Vector"]), l.new(t.outputs[0], r.inputs[0])
    e = r.color_ramp.elements
    e[0].position, e[0].color, e[1].position, e[1].color = .32, (*a, 1), .68, (*b, 1)
    l.new(r.outputs[0], p.inputs["Base Color"])
    p.inputs["Roughness"].default_value, p.inputs["Metallic"].default_value = rough, metal
    bu.inputs["Strength"].default_value, bu.inputs["Distance"].default_value = .6, bump
    l.new(t.outputs[0], bu.inputs["Height"]), l.new(bu.outputs[0], p.inputs["Normal"])
    return m


def beam(a, b, w, h, mats, seed=0):
    """A hewn timber from a to b, w wide and h deep, its grain along it, edges off."""
    a, b = Vector(a), Vector(b)
    bpy.ops.mesh.primitive_cube_add(size=1)
    o = bpy.context.object
    o.data.transform(Matrix.Diagonal((w, h, (b - a).length, 1)))
    bm = o.modifiers.new("b", "BEVEL")
    bm.width, bm.segments = .018, 1
    bpy.ops.object.modifier_apply(modifier="b")
    o.data.transform((b - a).to_track_quat("Z", "Y").to_matrix().to_4x4())
    o.data.transform(Matrix.Translation((a + b) / 2))
    d = b - a
    o.data.materials.append(mats[max(range(3), key=lambda i: abs(d[i]))] if isinstance(mats, list) else mats)
    return o


def lathe(p, n, mats, wob=0.):
    V, F = [], []
    for r, z in p:
        for j in range(n):
            u = math.tau * j / n
            q = r + (wob * noise.noise(Vector((math.cos(u) * 2.2, math.sin(u) * 2.2, z * 3))) if r > .01 else 0)
            V.append((q * math.cos(u), q * math.sin(u), z))
    for i in range(len(p) - 1):
        F += [(i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j) for j in range(n)]
    o = link("lathe", V, F)
    o.data.materials.append(mats)
    return o


def joined(name, obs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    if len(obs) > 1:
        bpy.ops.object.join()
    bpy.context.object.name = name
    return bpy.context.object


def bake_many(o, name, size):
    """bake() for one made of several stuffs: each slot's own nodes, into the same images."""
    s = bpy.context.scene
    s.render.engine, s.cycles.device, s.cycles.samples, s.cycles.use_denoising = "CYCLES", "CPU", 16, False
    joined(name, [o])
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=.004)
    bpy.ops.object.mode_set(mode="OBJECT")
    done = {}
    for what in ("color", "orm", "normal"):
        img = bpy.data.images.new("%s_%s" % (name, what), size, size)
        img.colorspace_settings.name = "sRGB" if what == "color" else "Non-Color"
        done[what] = img
        for m in {sl.material for sl in o.material_slots}:
            n, l = m.node_tree.nodes, m.node_tree.links
            b = next(x for x in n if x.type == "BSDF_PRINCIPLED")
            end = next(x for x in n if x.type == "OUTPUT_MATERIAL").inputs[0]
            t = n.new("ShaderNodeTexImage")
            t.image = img
            n.active = t
            if what == "normal":
                l.new(b.outputs[0], end)
                continue
            e = n.new("ShaderNodeEmission")
            if what == "color":
                l.new(b.inputs["Base Color"].links[0].from_socket, e.inputs[0])
            else:
                e.inputs[0].default_value = (1, b.inputs["Roughness"].default_value, b.inputs["Metallic"].default_value, 1)
            l.new(e.outputs[0], end)
        bpy.ops.object.bake(type="NORMAL" if what == "normal" else "EMIT", margin=6)
    g = bpy.data.materials.new(name)
    g.use_nodes = True
    n, l = g.node_tree.nodes, g.node_tree.links
    b = next(x for x in n if x.type == "BSDF_PRINCIPLED")
    def tex(what):
        t = n.new("ShaderNodeTexImage")
        t.image = done[what]
        return t.outputs[0]
    sp, nm = n.new("ShaderNodeSeparateColor"), n.new("ShaderNodeNormalMap")
    l.new(tex("color"), b.inputs["Base Color"]), l.new(tex("orm"), sp.inputs[0])
    l.new(sp.outputs[1], b.inputs["Roughness"]), l.new(sp.outputs[2], b.inputs["Metallic"])
    l.new(tex("normal"), nm.inputs[1]), l.new(nm.outputs[0], b.inputs["Normal"])
    o.data.materials.clear()
    o.data.materials.append(g)


def clear():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)


def save(name):
    bpy.ops.export_scene.gltf(filepath=os.path.join(ROOT, "models", "bell", name + ".glb"), export_format="GLB", export_image_format="JPEG",
                              export_jpeg_quality=88, export_tangents=False, export_animations=False)
    print("BELL", name, [(o.name, sum(len(p.vertices) - 2 for p in o.data.polygons), [round(d, 2) for d in o.dimensions]) for o in bpy.data.objects])


def new_bell():
    """models/bell/great_bell.glb: the bell as Greta pours it, hung from its top (the origin): the
    Bell with the old words behind, Words0-2 (one shows: the line you chose) in front, the Clapper on
    its own pin (it swings later than she does)."""
    global FINE
    FINE = .5
    clear()
    k = Skin(PICKED)
    top = k.H + LOOP["loops"]
    b = one("Bell", [shell(k, lambda u: 0., lambda u: k.L, m=200)] + dressing(k, lambda u, s: True, False) + lettering(k, WORDS, math.pi / 2) + crown(k))
    b.data.materials.append(bronze(PICKED, False))
    bake(b, "great_bell", 2048)
    g = plain("words_bronze", tuple(v * 1.5 for v in LOOKS[PICKED]["metal"]), .34, 1.)
    for i, w in enumerate(NEW_WORDS):
        o = one("Words%d" % i, lettering(k, w, -math.pi / 2))
        o.data.materials.append(g)
    c = one("Clapper", clapper(k))
    c.data.materials.append(plain("clapper_bronze", (.10, .06, .035), .5, 1.))
    for o in bpy.data.objects:
        o.data.transform(Matrix.Translation((0, 0, -top * SIZE)))
    pin = (1.10 + .06 - top) * SIZE  # (the clapper's eye)
    c.data.transform(Matrix.Translation((0, 0, .06 * SIZE - pin)))
    c.location.z = pin
    save("great_bell")


def workings():
    """models/bell/{gantry,mould,crucible,headstock}.glb: Greta's timber frame, the clay mould under
    it, the pot she pours from, and the oak beam the bell hangs by in the tower."""
    oak = lambda: [surface("oak%d" % a, (.085, .048, .024), (.23, .145, .078), tuple(1.2 if i == a else 14 for i in range(3)), .82) for a in range(3)]  # (its grain along x, y or z)
    ironed = lambda: surface("iron", (.035, .032, .03), (.09, .075, .06), (9, 9, 9), .55, .7, .003)
    clear()
    o, i = oak(), ironed()
    P = [beam((-1.75, 0, 2.86), (1.75, 0, 2.86), .24, .22, o)]
    for x in (-1.35, 1.35):
        P += [beam((x, -.95, 0), (x, -.06, 2.78), .17, .17, o), beam((x, .95, 0), (x, .06, 2.78), .17, .17, o), beam((x, -.72, .62), (x, .72, .62), .12, .14, o)]
        P += [beam((x, 0, 2.15), (x * .55, 0, 2.78), .11, .11, o)]
        bpy.ops.mesh.primitive_cube_add(size=1)
        s = bpy.context.object
        s.data.transform(Matrix.Translation((x, 0, 2.80)) @ Matrix.Diagonal((.22, .30, .07, 1)))
        s.data.materials.append(i)
        P.append(s)
    bake_many(joined("Gantry", P), "gantry", 1024)
    save("gantry")
    clear()
    clay, i = surface("clay", (.20, .115, .065), (.37, .235, .145), (4, 4, 4), .95, 0., .02), ironed()
    P = [lathe([(.98, 0), (.96, .12), (.90, .3), (.80, .62), (.74, .95), (.68, 1.2), (.52, 1.38), (.26, 1.46), (.20, 1.56), (.13, 1.56), (.10, 1.46), (0, 1.44)], 40, clay, .05)]
    for z, r in ((.26, .955), (.78, .80), (1.16, .725)):
        P.append(lathe([(r, z), (r + .03, z + .005), (r + .03, z + .065), (r - .01, z + .07)], 40, i, .05))
    bake_many(joined("Mould", P), "mould", 1024)
    save("mould")
    clear()
    clay, i = surface("pot", (.045, .036, .032), (.13, .09, .07), (8, 8, 8), .9), ironed()
    P = [lathe([(0, -.30), (.17, -.29), (.235, -.18), (.27, .02), (.285, .16), (.24, .16), (.225, .02), (.19, -.16), (0, -.20)], 28, clay),
         lathe([(.27, -.03), (.30, -.02), (.305, .05), (.275, .06)], 28, i)]
    bail = tube([(0, .30 * math.cos(math.pi * q / 20), .02 + .46 * math.sin(math.pi * q / 20)) for q in range(21)], .017, 8)
    bail.data.materials.append(i)
    bake_many(joined("Crucible", P + [bail]), "crucible", 512)
    save("crucible")
    clear()
    o, i = oak(), ironed()
    P = [beam((-1.5, 0, .13), (1.5, 0, .13), .24, .26, o)]
    for x in (-.115, .115):
        bpy.ops.mesh.primitive_cube_add(size=1)
        s = bpy.context.object
        s.data.transform(Matrix.Translation((x, 0, .10)) @ Matrix.Diagonal((.05, .28, .36, 1)))
        s.data.materials.append(i)
        P.append(s)
    bake_many(joined("Headstock", P), "headstock", 512)
    save("headstock")


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if a[:1] == ["--shot"]:
        shot(a[1], a[2], a[3], *(int(v) for v in a[4:7]))
    elif a[:1] == ["--new"]:
        workings()
        new_bell()
    else:
        export()
