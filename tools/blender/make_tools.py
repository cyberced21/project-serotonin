"""The forged tools, every tier (scripts/autoload/tools.gd LADDER), as .glb (plans/tool-models.md).

Run headless from the project folder (Blender 5.x):

    blender -b -P tools/blender/make_tools.py -- models art/palette.json [style] [builder ...]

`style` is a key of STYLES (default: STYLE). Builders: pickaxe, axe, sickle, spear, rod (default:
all), written to <out>/tools/<tool>_<tier>.glb. `candidates` writes the pickaxe in every style to
<out>/candidates/pickaxe_<style>_<tier>.glb instead (the style page).

Same conventions as make_models.py (whose helpers this borrows): Blender Z up, +Y forward (Godot
-Z); each face points its UVs at a palette swatch; the grip is at the origin. Pick, axe and sickle
handles run up +Z with the head's working end toward +Y; the spear and rod lie along +Y.
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_models import (OUT_DIR, argv, auto_smooth, block_hand, bmesh, box, export, make_object,  # noqa: E402
                         paint, reset)
from mathutils import Matrix, Vector  # noqa: E402

STYLE = "A"


class Style:
    """A look: proportions and how tiers are coloured."""

    def __init__(self, **kw):
        self.__dict__.update(kw)


STYLES = {
    # Chunky storybook: big faceted heads, a bowed handle with a fat knob, bright tier colours.
    "A": Style(
        title="Chunky storybook", hn=8, hr=0.022, hr_top=0.025, knob=0.033, bow=0.014, head=1.12,
        sn=4, s_off=0.0, sh=0.046, sw=0.034, droop=0.055, tip_round=0.0, smooth=None, rough=1.0,
        wood=[("wood.4", "wood.3", "wood.2", "wood.5"), ("wood.6", "wood.5", "wood.4", "wood.6"),
              ("wood.5", "wood.4", "wood.3", "wood.5"), ("wood.2", "wood.1", "wood.0", "wood.2")],
        metal=[("stone.3", "stone.4", "stone.6", "stone.7"),
               ("ore.copper_dark", "ore.copper", "ore.copper", "ore.gold"),
               ("metal.2", "metal.4", "metal.5", "metal.7"),
               ("accent.6", "ore.amethyst", "accent.7", "neutral.7")],
        fit=[("wood.7", "neutral.5"), ("ore.copper_dark", "ore.copper"), ("metal.1", "metal.3"),
             ("ore.gold", "accent.3")],
        wrap=[None, ("wood.7", "neutral.5"), ("accent.0", "accent.1"), ("accent.4", "accent.5")],
    ),
    # Craftsman: true-to-life proportions, a straight pale ash handle every tier, muted metal;
    # the crystal is an inlaid edge on a steel head.
    "B": Style(
        title="Village craftsman", hn=6, hr=0.018, hr_top=0.019, knob=0.023, bow=0.0, head=0.96,
        sn=4, s_off=math.pi / 4, sh=0.034, sw=0.026, droop=0.028, tip_round=0.0, smooth=None, rough=0.6,
        wood=[("wood.5", "wood.4", "wood.3", "wood.5")] + [("wood.7", "wood.6", "wood.5", "wood.6")] * 3,
        metal=[("stone.2", "stone.3", "stone.4", "stone.5"),
               ("ore.copper_dark", "ore.copper_dark", "ore.copper", "ore.copper"),
               ("metal.1", "metal.2", "metal.3", "metal.6"),
               ("metal.2", "metal.3", "metal.4", "ore.amethyst")],
        fit=[("wood.6", "wood.7"), ("ore.copper_dark", "ore.copper_dark"), ("metal.0", "metal.1"),
             ("metal.4", "metal.5")],
        wrap=[None, ("wood.2", "wood.3"), ("wood.1", "wood.2"), ("neutral.1", "neutral.2")],
    ),
    # Soft and round: toy-like, smooth-shaded, fat rounded heads and a ball knob, sunny colours.
    "C": Style(
        title="Soft and round", hn=12, hr=0.024, hr_top=0.024, knob=0.04, bow=0.0, head=1.06,
        sn=8, s_off=0.0, sh=0.05, sw=0.04, droop=0.035, tip_round=0.32, smooth=55, rough=0.0,
        wood=[("wood.5", "wood.5", "wood.4", "wood.5"), ("wood.7", "wood.6", "wood.6", "wood.7"),
              ("wood.6", "wood.6", "wood.5", "wood.6"), ("accent.6", "accent.6", "neutral.3", "accent.6")],
        metal=[("stone.4", "stone.5", "stone.6", "stone.7"),
               ("ore.copper", "ore.copper", "accent.2", "accent.3"),
               ("ore.iron_dark", "ore.iron", "metal.6", "neutral.7"),
               ("ore.amethyst", "accent.7", "accent.7", "neutral.7")],
        fit=[("accent.1", "accent.2"), ("accent.1", "accent.3"), ("accent.4", "accent.5"),
             ("ore.gold", "accent.3")],
        wrap=[None, ("accent.1", "accent.3"), ("accent.4", "neutral.6"), ("ore.gold", "accent.7")],
    ),
}

HEAD_Z = 0.42  # the pick's eye, up the handle (the swing's contact point is tuned to it)


# --- geometry ---------------------------------------------------------------------------------

def _frame(t, up):
    t = t.normalized()
    if abs(t.dot(up)) > 0.98:
        up = Vector((1, 0, 0)) if abs(t.x) < 0.9 else Vector((0, 1, 0))
    u = up.cross(t).normalized()
    return u, t.cross(u).normalized()


def tube(path, radii, n, up=Vector((0, 1, 0)), offset=0.0, caps=True):
    """A tube along `path` (Vectors) with an n-sided cross-section of half-extents radii[i] =
    (along u, along v): u = up x tangent, v = tangent x u. A (0, 0) radius closes to a point."""
    bm = bmesh.new()
    rings = []
    for i, p in enumerate(path):
        t = path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]
        u, v = _frame(t, up)
        ru, rv = radii[i]
        if ru < 1e-5 and rv < 1e-5:
            rings.append([bm.verts.new(p)])
            continue
        ring = []
        for k in range(n):
            a = offset + 2 * math.pi * k / n
            ring.append(bm.verts.new(p + u * math.cos(a) * ru + v * math.sin(a) * rv))
        rings.append(ring)
    for a, b in zip(rings, rings[1:]):
        if len(a) == 1 and len(b) == 1:
            continue
        if len(a) == 1:
            for k in range(n):
                bm.faces.new((a[0], b[k], b[(k + 1) % n]))
        elif len(b) == 1:
            for k in range(n):
                bm.faces.new((a[k], a[(k + 1) % n], b[0]))
        else:
            for k in range(n):
                bm.faces.new((a[k], a[(k + 1) % n], b[(k + 1) % n], b[k]))
    if caps:
        for ring in (rings[0], rings[-1]):
            if len(ring) > 2:
                bm.faces.new(ring)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.normal_update()
    return bm


def rough(bm, amount, rng):
    """Knock each vertex a little off true (chipped stone, a whittled stick)."""
    for v in bm.verts:
        v.co += Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1))) * amount


def put(bm, location=(0, 0, 0), rotation=None):
    """Moves a bmesh built round the origin into place (rotation: Matrix)."""
    if rotation is not None:
        bmesh.ops.transform(bm, matrix=rotation, verts=bm.verts)
    bmesh.ops.translate(bm, vec=Vector(location), verts=bm.verts)
    bm.normal_update()
    return bm


def obj(name, bm):
    """A finished, already-placed bmesh as an object at the origin."""
    return make_object(name, bm)


def shaded(dark, mid, light, rng, alt=None, edge=None, is_edge=None):
    """Light on top, dark underneath, mid (with a sprinkle of `alt`) round the sides; faces for
    which is_edge(centre) is true are `edge`."""
    def choose(f):
        c = f.calc_center_median()
        if edge and is_edge and is_edge(c):
            return edge
        if f.normal.z > 0.45:
            return light
        if f.normal.z < -0.45:
            return dark
        return alt if alt and rng.random() < 0.3 else mid
    return choose


def solid(name):
    return lambda f: name


# --- shared parts -----------------------------------------------------------------------------

def handle(st, tier, rng, base=-0.07, top=0.47, name="Handle"):
    """The haft along +Z: a knob at the butt, gently bowed forward, a touch thicker by the head."""
    prof = [(0.0, st.knob * 0.72), (0.014, st.knob), (0.034, st.knob * 0.9), (0.055, st.hr)]
    steps = 8
    for i in range(1, steps + 1):
        s = i / steps
        prof.append((0.055 + s * (top - base - 0.055), st.hr + (st.hr_top - st.hr) * s))
    path, radii = [], []
    length = top - base
    for d, r in prof:
        s = d / length
        path.append(Vector((0, st.bow * math.sin(math.pi * s), base + d)))
        radii.append((r, r))
    bm = tube(path, radii, st.hn, up=Vector((0, 1, 0)), offset=math.pi / st.hn)
    if tier == 0 and st.rough:  # a cut branch, not a turned haft
        rough(bm, 0.0025 * st.rough, rng)
    w = st.wood[tier]
    paint(bm, shaded(w[2], w[1], w[0], rng, alt=w[3]))
    obj(name, bm)
    return path


def band(name, z, r, height, sw, n, y=0.0):
    """A ring round the haft at height z."""
    bm = tube([Vector((0, y, z - height / 2)), Vector((0, y, z + height / 2))], [(r, r)] * 2, n,
              offset=math.pi / n)
    paint(bm, solid(sw) if isinstance(sw, str) else (lambda f, s=sw: s[0] if f.normal.z < 0.3 else s[1]))
    obj(name, bm)


def wrap(prefix, z0, z1, r, sw, n, turns=6):
    """A grip wrap: leather / cord in tilted turns, alternating two shades so it reads as a spiral."""
    h = (z1 - z0) / turns
    for i in range(turns):
        z = z0 + h * (i + 0.5)
        bm = tube([Vector((0, 0, -h * 0.48)), Vector((0, 0, h * 0.48))], [(r, r)] * 2, n, offset=math.pi / n)
        for v in bm.verts:  # each turn leans, like a strip wound on
            v.co.z += v.co.x * 0.28
        put(bm, (0, 0, z))
        paint(bm, solid(sw[i % 2]))
        obj(f"{prefix}{i}", bm)


def spike(st, tier, sign, root, length, rng, tip="point", h=None, w=None, droop=None, n=None,
          rough_amt=0.0):
    """One arm of a pick head: from `root` out along sign*Y, curving down, a diamond / square /
    round section (st.sn) narrowing to a point, or flattening and flaring to a chisel edge."""
    h = h if h is not None else st.sh * st.head
    w = w if w is not None else st.sw * st.head
    droop = droop if droop is not None else st.droop * st.head
    n = n or st.sn
    steps = 7
    path, radii = [], []
    for i in range(steps + 1):
        s = i / steps
        path.append(Vector((0, sign * (root + s * length), HEAD_Z - droop * s * s)))
        if tip == "chisel":
            radii.append((h * 0.5 * (1 - 0.82 * s), w * 0.5 * (1 + 0.55 * s)))
        else:
            k = max(1 - s, st.tip_round) if st.tip_round else (1 - s)
            radii.append((h * 0.5 * k ** 0.8, w * 0.5 * k ** 0.65))
    if tip != "chisel" and not st.tip_round:
        radii[-1] = (0, 0)
    elif st.tip_round:  # a rounded nose
        last = path[-1] + (path[-1] - path[-2]).normalized() * h * 0.22
        path.append(last)
        radii.append((radii[-1][0] * 0.45, radii[-1][1] * 0.45))
    bm = tube(path, radii, n, up=Vector((1, 0, 0)), offset=st.s_off)
    if rough_amt:
        rough(bm, rough_amt, rng)
    m = st.metal[tier]
    paint(bm, shaded(m[0], m[1], m[2], rng, alt=m[2] if tier == 0 else None, edge=m[3],
                     is_edge=lambda c: (abs(c.y) - root) / length > 0.74))
    return bm


def crystal_spike(st, sign, root, length, rng):
    """A crystal arm: a gold socket, then a faceted six-sided crystal ending in a sharp point,
    its facets in alternating amethyst shades and the point bright."""
    m = st.metal[3]
    socket = 0.045 * st.head
    h, w = st.sh * st.head, st.sw * st.head
    droop = st.droop * st.head
    path, radii = [], []
    for s, k in ((0.0, 0.86), (0.18, 1.0), (0.55, 0.92), (0.78, 0.7), (0.92, 0.32), (1.0, 0.0)):
        path.append(Vector((0, sign * (root + socket + s * (length - socket)), HEAD_Z - droop * s * s)))
        radii.append((h * 0.5 * k, w * 0.5 * k))
    n = 6 if st.sn <= 6 else st.sn
    bm = tube(path, radii, n, up=Vector((1, 0, 0)), offset=math.pi / 6)
    def facet(f):
        c = f.calc_center_median()
        if (abs(c.y) - root) / length > 0.86:
            return m[3]
        if f.normal.z > 0.45:
            return m[2]
        return m[1] if f.normal.x * sign > 0 else m[0]
    if st.title == "Village craftsman":  # a steel arm, the crystal only along its last third
        b = spike(st, 3, sign, root, length, rng)
        return b
    paint(bm, facet)
    sock = tube([Vector((0, sign * root, HEAD_Z)), Vector((0, sign * (root + socket), HEAD_Z))],
                [(h * 0.56, w * 0.56), (h * 0.5, w * 0.5)], n, up=Vector((1, 0, 0)), offset=math.pi / 6)
    f = st.fit[3]
    paint(sock, shaded(f[0], f[0], f[1], rng))
    return bm, sock


def stone_lashing(st, eye_w, eye_h, rng, prefix="Lashing"):
    """Cord binding a stone head to the haft: rings round the head either side of the haft, two
    turns round the haft under it, and an X on each cheek."""
    cord = st.fit[0]
    i = 0
    for y in (-0.03, 0.03):
        bm = box((eye_w + 0.014, 0.014, eye_h + 0.014))
        put(bm, (0, y, HEAD_Z))
        paint(bm, solid(cord[i % 2]))
        obj(f"{prefix}{i}", bm)
        i += 1
    for z in (HEAD_Z - eye_h / 2 - 0.012, HEAD_Z - eye_h / 2 - 0.03):
        bm = tube([Vector((0, 0, z - 0.008)), Vector((0, 0, z + 0.008))], [(st.hr_top + 0.006,) * 2] * 2,
                  st.hn, offset=math.pi / st.hn)
        paint(bm, solid(cord[i % 2]))
        obj(f"{prefix}{i}", bm)
        i += 1
    for side in (1, -1):
        for lean in (1, -1):
            bm = box((0.006, 0.013, eye_h + 0.05))
            put(bm, (side * (eye_w / 2 + 0.004), 0, HEAD_Z - 0.01), Matrix.Rotation(lean * 0.75, 3, "X"))
            paint(bm, solid(cord[i % 2]))
            obj(f"{prefix}{i}", bm)
            i += 1


# --- the pickaxe ------------------------------------------------------------------------------

def pickaxe(st, tier, out):
    """A pick on a haft along +Z, its pointed arm forward (+Y) and a chisel or shorter arm behind.
    Stone: two knapped lumps lashed into a split branch. Copper: a curved head on a riveted eye,
    a cord grip. Iron: longer, a chisel behind, straps (langets) down the haft, a leather grip and
    a butt cap. Crystal: crystal arms in gold sockets on a gold eye set with a gem."""
    reset()
    rng = random.Random(30 + tier)
    g = st.head
    top = HEAD_Z + (0.05 if tier == 0 else 0.03)
    handle(st, tier, rng, top=top)
    eye_w, eye_d, eye_h = 0.058 * g, 0.072 * g, 0.075 * g
    f = st.fit[tier]
    if tier == 0:
        for sign, length in ((1, 0.17), (-1, 0.12)):
            bm = spike(st, 0, sign, 0.012, length * g, rng, tip="chisel", h=0.06 * g, w=0.05 * g,
                       droop=0.012, n=5, rough_amt=0.006 * max(st.rough, 0.4))
            obj("SpikeFront" if sign > 0 else "SpikeBack", bm)
        stone_lashing(st, 0.05 * g, 0.06 * g, rng)
    else:
        bm = box((eye_w, eye_d, eye_h + (0.02 if tier == 3 else 0.0)))
        put(bm, (0, 0, HEAD_Z))
        paint(bm, shaded(f[0], f[0], f[1], rng))
        obj("Eye", bm)
        root = eye_d / 2 - 0.004
        if tier == 1:
            obj("SpikeFront", spike(st, 1, 1, root, 0.19 * g, rng))
            obj("SpikeBack", spike(st, 1, -1, root, 0.14 * g, rng))
        elif tier == 2:
            obj("SpikeFront", spike(st, 2, 1, root, 0.22 * g, rng))
            obj("SpikeBack", spike(st, 2, -1, root, 0.17 * g, rng, tip="chisel"))
        else:
            for sign, length, label in ((1, 0.25, "Front"), (-1, 0.2, "Back")):
                parts = crystal_spike(st, sign, root, length * g, rng)
                if isinstance(parts, tuple):
                    obj(f"Spike{label}", parts[0])
                    obj(f"Socket{label}", parts[1])
                else:
                    obj(f"Spike{label}", parts)
        # rivets on the cheeks (copper), a wedge on top
        if tier >= 1:
            for side in (1, -1):
                for y in ((-0.018, 0.018) if tier < 3 else (0.0,)):
                    bm = box((0.01, 0.014, 0.014)) if tier < 3 else box((0.012, 0.022, 0.022))
                    rot = Matrix.Rotation(math.pi / 4, 3, "X") if tier == 3 else None
                    put(bm, (side * (eye_w / 2 + 0.004), y, HEAD_Z), rot)
                    paint(bm, solid(f[1] if tier < 3 else "ore.sapphire"))
                    obj(f"Rivet{'L' if side > 0 else 'R'}{y:+.2f}", bm)
            bm = box((eye_w * 0.5, eye_d * 0.35, 0.008))
            put(bm, (0, 0, HEAD_Z + eye_h / 2 + (0.014 if tier == 3 else 0.004)))
            paint(bm, solid("wood.2" if tier < 3 else "ore.gold"))
            obj("Wedge", bm)
        if tier >= 2:  # langets: metal straps down the haft, front and back
            length = 0.09 if tier == 2 else 0.14
            for side in (1, -1):
                bm = box((0.022, 0.006, length))
                put(bm, (0, side * (st.hr_top + 0.002), HEAD_Z - eye_h / 2 - length / 2 + 0.004))
                paint(bm, shaded(f[0], f[0], f[1], rng))
                obj(f"Langet{'F' if side > 0 else 'B'}", bm)
            band("ButtCap", -0.066, st.knob * 0.8, 0.02, f, st.hn)
    if st.wrap[tier]:
        r = st.hr + 0.004
        wrap("Wrap", 0.225, 0.32 if tier < 3 else 0.34, r, st.wrap[tier], st.hn, turns=5 if tier < 2 else 6)
        if tier == 3:
            for z in (0.22, 0.345):
                band(f"WrapBand{z:.2f}", z, r + 0.003, 0.012, f, st.hn)
    block_hand("z")
    _export(st, out)


def _export(st, name):
    if st.smooth:
        auto_smooth(st.smooth)
    export(name)


# --- run --------------------------------------------------------------------------------------

def candidates():
    os.makedirs(os.path.join(OUT_DIR, "candidates"), exist_ok=True)
    for key, st in STYLES.items():
        for tier in range(4):
            pickaxe(st, tier, f"candidates/pickaxe_{key}_{tier}")


if __name__ == "__main__":
    rest = argv[2:]
    style = STYLE
    if rest and rest[0] in STYLES:
        style, rest = rest[0], rest[1:]
    if "candidates" in rest:
        candidates()
    else:
        os.makedirs(os.path.join(OUT_DIR, "tools"), exist_ok=True)
        st = STYLES[style]
        if not rest or "pickaxe" in rest:
            for tier in range(4):
                pickaxe(st, tier, f"tools/pickaxe_{tier}")
