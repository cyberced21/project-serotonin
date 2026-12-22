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


def stone_lashing(st, eye_w, eye_h, rng, prefix="Lashing", z0=HEAD_Z):
    """Cord binding a stone head to the haft: rings round the head either side of the haft, two
    turns round the haft under it, and an X on each cheek."""
    cord = st.fit[0]
    i = 0
    for y in (-0.03, 0.03):
        bm = box((eye_w + 0.014, 0.014, eye_h + 0.014))
        put(bm, (0, y, z0))
        paint(bm, solid(cord[i % 2]))
        obj(f"{prefix}{i}", bm)
        i += 1
    for z in (z0 - eye_h / 2 - 0.012, z0 - eye_h / 2 - 0.03):
        bm = tube([Vector((0, 0, z - 0.008)), Vector((0, 0, z + 0.008))], [(st.hr_top + 0.006,) * 2] * 2,
                  st.hn, offset=math.pi / st.hn)
        paint(bm, solid(cord[i % 2]))
        obj(f"{prefix}{i}", bm)
        i += 1
    for side in (1, -1):
        for lean in (1, -1):
            bm = box((0.006, 0.013, eye_h + 0.05))
            put(bm, (side * (eye_w / 2 + 0.004), 0, z0 - 0.01), Matrix.Rotation(lean * 0.75, 3, "X"))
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


def blade(sections):
    """A flat blade out along +Y from (y, top z, bottom z, half thickness) sections: a six-sided
    section (flat cheeks, bevelled to the back and belly), so it thins to an edge at the last one."""
    bm = bmesh.new()
    rings = []
    for y, top, bot, t in sections:
        mid = (top + bot) / 2
        k = 0.55
        pts = ((-t * k, bot), (t * k, bot), (t, mid), (t * k, top), (-t * k, top), (-t, mid))
        rings.append([bm.verts.new((x, y, z)) for x, z in pts])
    for a, b in zip(rings, rings[1:]):
        for k in range(6):
            bm.faces.new((a[k], a[(k + 1) % 6], b[(k + 1) % 6], b[k]))
    bm.faces.new(rings[0])
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.normal_update()
    return bm


def metal_paint(st, tier, rng, is_edge, facets=False):
    """A head's paint: dark underneath, light on top, the honed edge bright; crystal in facets."""
    m = st.metal[tier]
    if not facets:
        return shaded(m[0], m[1], m[2], rng, alt=m[2] if tier == 0 else None, edge=m[3], is_edge=is_edge)

    def choose(f):
        if is_edge(f.calc_center_median()):
            return m[3]
        if f.normal.z > 0.45:
            return m[2]
        if f.normal.z < -0.45:
            return m[0]
        return m[1] if f.normal.x > 0 else m[0]
    return choose


def grip_wrap(st, tier, z0, z1, r, turns=5):
    """The tier's grip: cord (copper), leather (iron), blue leather between gold bands (crystal)."""
    if not st.wrap[tier]:
        return
    wrap("Wrap", z0, z1, r, st.wrap[tier], st.hn, turns=turns)
    if tier == 3:
        for i, z in enumerate((z0 - 0.005, z1 + 0.005)):
            band(f"WrapBand{i}", z, r + 0.003, 0.012, st.fit[3], st.hn)


# --- the axe ----------------------------------------------------------------------------------

AXE_Z = 0.5  # the axe's eye, up its (longer) haft

# Per tier: the bit's sections (y out from the haft, top, bottom, half thickness), where the honed
# edge starts, and the eye block's (thickness, depth, height).
AXE_BITS = [
    # stone: a fat knapped wedge right through the haft
    ([(-0.05, 0.03, -0.03, 0.02), (-0.01, 0.045, -0.045, 0.03), (0.06, 0.05, -0.055, 0.027),
      (0.125, 0.062, -0.068, 0.014), (0.152, 0.04, -0.046, 0.003)], 0.118, None),
    # copper: a small hatchet bit
    ([(0.02, 0.034, -0.034, 0.021), (0.07, 0.036, -0.042, 0.017), (0.122, 0.062, -0.074, 0.011),
      (0.158, 0.076, -0.09, 0.004), (0.172, 0.046, -0.058, 0.0015)], 0.135, (0.052, 0.07, 0.078)),
    # iron: a bearded axe, the bit sweeping well down
    ([(0.02, 0.038, -0.038, 0.023), (0.07, 0.04, -0.048, 0.018), (0.12, 0.07, -0.112, 0.012),
      (0.162, 0.09, -0.152, 0.004), (0.178, 0.052, -0.104, 0.0015)], 0.138, (0.056, 0.074, 0.086)),
    # crystal: a broad crystal bit gripped in a gold jaw
    ([(0.055, 0.046, -0.05, 0.02), (0.1, 0.078, -0.098, 0.018), (0.165, 0.1, -0.146, 0.007),
      (0.188, 0.056, -0.09, 0.0015)], 0.148, (0.058, 0.076, 0.1)),
]


def axe(st, tier, out):
    """An axe on a long haft along +Z, its bit forward (+Y). Stone: a knapped wedge lashed through
    the haft. Copper: a hatchet bit on a riveted eye. Iron: a bearded axe with a hammer poll and
    straps. Crystal: a broad crystal bit in a gold jaw, a gem in the eye."""
    reset()
    rng = random.Random(40 + tier)
    handle(st, tier, rng, base=-0.07, top=AXE_Z + (0.07 if tier == 0 else 0.05))
    sections, edge_from, eye = AXE_BITS[tier]
    f = st.fit[tier]
    bm = blade(sections)
    if tier == 0:
        rough(bm, 0.005, rng)
    put(bm, (0, 0, AXE_Z))
    paint(bm, metal_paint(st, tier, rng, lambda c: c.y > edge_from, facets=tier == 3))
    obj("Head", bm)
    if tier == 0:
        stone_lashing(st, 0.058, 0.09, rng, z0=AXE_Z)
    else:
        w, d, h = eye
        bm = box((w, d, h))
        put(bm, (0, -0.004, AXE_Z))
        paint(bm, shaded(f[0], f[0], f[1], rng))
        obj("Eye", bm)
        if tier == 2:  # a hammer poll behind
            bm = box((w * 0.8, 0.03, h * 0.7))
            put(bm, (0, -d / 2 - 0.016, AXE_Z))
            paint(bm, metal_paint(st, 2, rng, lambda c: c.y < -d / 2 - 0.028))
            obj("Poll", bm)
        if tier == 3:  # the jaw: gold cheeks reaching out over the crystal
            for sz in (1, -1):
                bm = box((w * 0.9, 0.075, 0.018))
                put(bm, (0, 0.06, AXE_Z + sz * 0.045), Matrix.Rotation(sz * 0.3, 3, "X"))
                paint(bm, shaded(f[0], f[0], f[1], rng))
                obj(f"Jaw{'Top' if sz > 0 else 'Bottom'}", bm)
        for side in (1, -1):
            for y in ((-0.02, 0.014) if tier < 3 else (-0.004,)):
                bm = box((0.01, 0.014, 0.014)) if tier < 3 else box((0.012, 0.024, 0.024))
                put(bm, (side * (w / 2 + 0.004), y, AXE_Z), Matrix.Rotation(math.pi / 4, 3, "X") if tier == 3 else None)
                paint(bm, solid(f[1] if tier < 3 else "ore.sapphire"))
                obj(f"Rivet{'L' if side > 0 else 'R'}{y:+.3f}", bm)
        bm = box((w * 0.5, d * 0.35, 0.008))
        put(bm, (0, 0, AXE_Z + h / 2 + 0.004))
        paint(bm, solid("wood.2" if tier < 3 else "ore.gold"))
        obj("Wedge", bm)
        if tier >= 2:
            length = 0.1 if tier == 2 else 0.15
            for side in (1, -1):
                bm = box((0.022, 0.006, length))
                put(bm, (0, side * (st.hr_top + 0.002), AXE_Z - h / 2 - length / 2 + 0.004))
                paint(bm, shaded(f[0], f[0], f[1], rng))
                obj(f"Langet{'F' if side > 0 else 'B'}", bm)
            band("ButtCap", -0.066, st.knob * 0.8, 0.02, f, st.hn)
    grip_wrap(st, tier, 0.225, 0.33, st.hr + 0.004)
    block_hand("z")
    _export(st, out)


# --- the sickle -------------------------------------------------------------------------------

SICKLE_C, SICKLE_R = (0.13, 0.29), 0.13  # the blade's arc: centre (y, z) and radius


def _sickle_at(a):
    return Vector((0, SICKLE_C[0] + math.cos(a) * SICKLE_R, SICKLE_C[1] - math.sin(a) * SICKLE_R))


def _sickle_arc(a0, a1, steps):
    return [_sickle_at(a0 + (a1 - a0) * i / steps) for i in range(steps + 1)]


def sickle(st, tier, out):
    """A sickle on a short haft along +Z, the blade hooking up and forward (+Y) round an arc.
    Stone: a bent branch set with flint teeth. Copper: a broad crescent blade on a ferrule."""
    reset()
    rng = random.Random(50 + tier)
    handle(st, tier, rng, base=-0.03, top=0.285)
    f = st.fit[tier]
    m = st.metal[tier]
    centre = Vector((0, SICKLE_C[0], SICKLE_C[1]))
    if tier == 0:
        path = _sickle_arc(math.pi * 0.98, math.pi * 1.92, 8)
        radii = [(0.017 - 0.008 * i / 8, 0.016 - 0.007 * i / 8) for i in range(9)]
        bm = tube(path, radii, 6, up=Vector((1, 0, 0)))
        rough(bm, 0.002, rng)
        w = st.wood[0]
        paint(bm, shaded(w[2], w[1], w[0], rng, alt=w[3]))
        obj("Arm", bm)
        for i, a in enumerate((1.2, 1.36, 1.52, 1.68, 1.83)):  # flint teeth along the inside
            p = _sickle_at(math.pi * a)
            inward = (centre - p).normalized()
            tooth = tube([p + inward * 0.004, p + inward * 0.02, p + inward * 0.042],
                         [(0.017, 0.008), (0.013, 0.006), (0, 0)], 4, up=Vector((1, 0, 0)))
            rough(tooth, 0.002, rng)
            paint(tooth, lambda fc, p=p, inward=inward: m[3] if (fc.calc_center_median() - p).dot(inward) > 0.022
                  else (m[2] if fc.normal.x > 0 else m[1]))
            obj(f"Tooth{i}", tooth)
        for i, a in enumerate((1.28, 1.6, 1.76)):  # cord between the teeth
            p = _sickle_at(math.pi * a)
            d = (_sickle_at(math.pi * (a + 0.01)) - p).normalized()
            bm = tube([p - d * 0.007, p + d * 0.007], [(0.02, 0.019)] * 2, 6, up=Vector((1, 0, 0)))
            paint(bm, solid(f[i % 2]))
            obj(f"Lashing{i}", bm)
    else:
        band("Ferrule", 0.27, st.hr_top + 0.006, 0.04, f, st.hn)
        path = _sickle_arc(math.pi * 0.97, math.pi * 2.07, 11)
        prof = [0.5, 0.75, 0.95, 1.0, 1.0, 0.98, 0.92, 0.82, 0.68, 0.5, 0.28, 0.0]
        radii = [(0.03 * k, 0.0075 * (0.5 + 0.5 * k)) for k in prof]
        bm = tube(path, radii, 4, up=Vector((1, 0, 0)))

        def choose(fc):
            c = fc.calc_center_median()
            dist = math.hypot(c.y - SICKLE_C[0], c.z - SICKLE_C[1])
            if dist < SICKLE_R - 0.004:
                return m[3] if dist < SICKLE_R - 0.012 else m[2]
            return m[1] if fc.normal.x > 0 else m[0]
        paint(bm, choose)
        obj("Blade", bm)
        for side in (1, -1):
            bm = box((0.008, 0.012, 0.012))
            put(bm, (side * 0.011, 0.004, 0.305))
            paint(bm, solid(f[1]))
            obj(f"Rivet{'L' if side > 0 else 'R'}", bm)
    grip_wrap(st, tier, 0.19, 0.245, st.hr + 0.004, turns=3)
    block_hand("z", grip=0.12)
    _export(st, out)


# --- the fishing spear ------------------------------------------------------------------------

def _along_y(y0, y1, r0, r1, n, steps=1, wobble=0.0, rng=None, offset=0.0):
    """A shaft along +Y from y0 to y1, round, tapering r0 -> r1, optionally a little crooked."""
    path, radii = [], []
    for i in range(steps + 1):
        s = i / steps
        off = Vector((rng.uniform(-1, 1), 0, rng.uniform(-1, 1))) * wobble if wobble and 0 < i < steps else Vector()
        path.append(Vector((0, y0 + (y1 - y0) * s, 0)) + off)
        radii.append((r0 + (r1 - r0) * s,) * 2)
    return tube(path, radii, n, up=Vector((0, 0, 1)), offset=offset)


def _leaf(y0, length, prof, n=4, offset=0.0):
    """A spear head from y0: prof is (how far along 0..1, half width in x, half thickness in z)."""
    path = [Vector((0, y0 + s * length, 0)) for s, _, _ in prof]
    return tube(path, [(w, t) for _, w, t in prof], n, up=Vector((0, 0, 1)), offset=offset)


SPEAR_BUTT = 0.45


def spear(st, tier, out):
    """A fishing spear along +Y from the grip, longer each tier: its point SpearFishing.FRONT[tier]
    past the hand (plans/spear.md), SPEAR_BUTT behind it. A sharpened, fire-hardened
    stick; a copper leaf head bound on with cord; a longer barbed iron head with a leather grip and
    a butt spike; a faceted crystal head with two side prongs in a gold socket."""
    reset()
    rng = random.Random(60 + tier)
    end = (1.705, 1.79, 1.92, 2.06)[tier]  # where the shaft ends and the head begins
    w = st.wood[tier]
    f = st.fit[tier]
    bm = _along_y(-SPEAR_BUTT, end, 0.023, 0.019, 6, steps=10, wobble=0.006 if tier == 0 else 0.0, rng=rng)
    if tier == 0:
        rough(bm, 0.0015, rng)
    paint(bm, shaded(w[2], w[1], w[0], rng, alt=w[3]))
    obj("Shaft", bm)
    head = 0.2 + 0.03 * tier

    def tip_edge(c):
        return c.y > end + head * 0.72
    if tier == 0:
        bm = _leaf(end - 0.005, 0.15, [(0, 0.019, 0.019), (0.35, 0.017, 0.016), (1, 0, 0)], n=6)
        paint(bm, lambda fc: "wood.0" if fc.calc_center_median().y > end + 0.05 else "wood.1")
        obj("Tip", bm)
        for i, y in enumerate((end - 0.16, end - 0.13)):
            b = _along_y(y, y + 0.022, 0.026, 0.026, 6)
            paint(b, solid(f[i % 2]))
            obj(f"Wrap{i}", b)
        stub = tube([Vector((0, 1.05, 0.015)), Vector((0.012, 1.09, 0.045))], [(0.008, 0.008), (0.005, 0.005)], 5,
                    up=Vector((1, 0, 0)))
        paint(stub, shaded(w[2], w[1], w[0], rng))
        obj("Twig", stub)
    else:
        sock = _along_y(end - 0.09, end + 0.01, 0.027, 0.024, 6)
        paint(sock, shaded(f[0], f[0], f[1], rng))
        obj("Socket", sock)
        if tier == 1:
            bm = _leaf(end, head, [(0, 0.014, 0.013), (0.14, 0.018, 0.012), (0.36, 0.046, 0.011), (0.62, 0.036, 0.008), (1, 0, 0)])
            paint(bm, metal_paint(st, 1, rng, tip_edge))
            obj("Tip", bm)
            for i in range(3):  # cord over the socket
                b = _along_y(end - 0.085 + i * 0.03, end - 0.07 + i * 0.03, 0.03, 0.03, 6)
                paint(b, solid(st.wrap[1][i % 2]))
                obj(f"Binding{i}", b)
        elif tier == 2:
            bm = _leaf(end, head, [(0, 0.015, 0.014), (0.2, 0.017, 0.013), (0.38, 0.04, 0.012), (0.7, 0.028, 0.008), (1, 0, 0)])
            paint(bm, metal_paint(st, 2, rng, tip_edge))
            obj("Tip", bm)
            for side in (1, -1):  # barbs swept back from the shoulders
                p0 = Vector((side * 0.03, end + head * 0.42, 0))
                b = tube([p0, p0 + Vector((side * 0.022, -0.045, 0)), p0 + Vector((side * 0.03, -0.085, 0))],
                         [(0.011, 0.007), (0.008, 0.005), (0, 0)], 4, up=Vector((0, 0, 1)))
                paint(b, metal_paint(st, 2, rng, lambda c: c.y < end + head * 0.42 - 0.055))
                obj(f"Barb{'L' if side > 0 else 'R'}", b)
        else:
            bm = _leaf(end, head, [(0, 0.02, 0.02), (0.16, 0.036, 0.03), (0.5, 0.032, 0.026), (0.8, 0.02, 0.016), (1, 0, 0)],
                       n=6, offset=math.pi / 6)
            paint(bm, metal_paint(st, 3, rng, lambda c: c.y > end + head * 0.8, facets=True))
            obj("Tip", bm)
            for side in (1, -1):  # two crystal prongs beside it
                p0 = Vector((side * 0.02, end - 0.02, 0))
                b = tube([p0, p0 + Vector((side * 0.03, 0.05, 0)), p0 + Vector((side * 0.034, 0.1, 0)),
                          p0 + Vector((side * 0.03, 0.15, 0))],
                         [(0.012, 0.012), (0.014, 0.012), (0.011, 0.009), (0, 0)], 6, up=Vector((0, 0, 1)))
                paint(b, metal_paint(st, 3, rng, lambda c: c.y > end + 0.09, facets=True))
                obj(f"Prong{'L' if side > 0 else 'R'}", b)
            for i, y in enumerate((end - 0.12, 0.2, 0.62, 1.3)):
                b = _along_y(y, y + 0.016, 0.027, 0.027, 6)
                paint(b, shaded(f[0], f[0], f[1], rng))
                obj(f"Ring{i}", b)
        if tier >= 2:  # a grip ahead of the hand, a butt spike behind
            for i in range(5):
                b = _along_y(0.5 + i * 0.024, 0.52 + i * 0.024, 0.026, 0.026, 6)
                paint(b, solid(st.wrap[tier][i % 2]))
                obj(f"Wrap{i}", b)
            b = _leaf(-SPEAR_BUTT, -0.07, [(0, 0.024, 0.024), (0.4, 0.02, 0.02), (1, 0, 0)], n=6)
            paint(b, shaded(f[0], f[0], f[1], rng))
            obj("Butt", b)
    block_hand("y", grip=0.42)
    _export(st, out)


# --- the rod ----------------------------------------------------------------------------------

def _rod_section(name, base_y, length, r0, r1, n, sw, rng, wobble=0.0):
    """A rod section along +Y whose origin is its own base (RodFishing bends the rod by turning
    Mid and Tip about theirs)."""
    bm = _along_y(0, length, r0, r1, n, steps=4, wobble=wobble, rng=rng)
    paint(bm, shaded(sw[2], sw[1], sw[0], rng, alt=sw[3] if len(sw) > 3 else None))
    return make_object(name, bm, (0, base_y, 0))


def rod(st, tier, out):
    """A fishing rod along +Y from the grip: Butt, Mid and Tip sections (0.6, 0.55, 0.45 m, each
    with its origin at its base) and Guide* line rings, as RodFishing rigs them. A willow pole
    with the line knotted to its tip; a cork grip and a copper reel; an iron reel with a spoked
    drum and a leather grip; a dark rod banded in gold with a crystal reel and tip."""
    reset()
    rng = random.Random(70 + tier)
    f = st.fit[tier]
    m = st.metal[tier]
    if tier == 0:
        blank = st.wood[0]
        bm = _along_y(-0.14, 0.23, 0.022, 0.019, 6, steps=3, wobble=0.003, rng=rng)
        paint(bm, shaded(blank[2], blank[1], blank[0], rng, alt=blank[3]))
        obj("Grip", bm)
        for i in range(4):
            b = _along_y(-0.12 + i * 0.022, -0.103 + i * 0.022, 0.026, 0.026, 6)
            paint(b, solid(f[i % 2]))
            obj(f"Wrap{i}", b)
        _rod_section("Butt", 0.23, 0.6, 0.019, 0.014, 6, blank, rng, wobble=0.004)
        _rod_section("Mid", 0.83, 0.55, 0.014, 0.008, 6, blank, rng, wobble=0.003)
        _rod_section("Tip", 1.38, 0.45, 0.008, 0.004, 5, blank, rng)
        stub = tube([Vector((0, 0.5, 0.012)), Vector((0.01, 0.54, 0.04))], [(0.007, 0.007), (0.004, 0.004)], 5,
                    up=Vector((1, 0, 0)))
        paint(stub, shaded(blank[2], blank[1], blank[0], rng))
        obj("Twig", stub)
        b = _along_y(-0.011, 0.011, 0.008, 0.008, 6)  # the line's knot at the tip
        paint(b, solid("neutral.6"))
        make_object("Guide0", b, (0, 1.8, 0))
        block_hand("y", grip=0.0)
        _export(st, out)
        return
    cork = ("wood.7", "wood.6", "wood.5", "wood.7") if tier < 3 else ("accent.5", "accent.4", "accent.6", "accent.4")
    bm = tube([Vector((0, y, 0)) for y in (-0.13, -0.11, 0.0, 0.14, 0.2, 0.23)],
              [(r, r) for r in (0.019, 0.024, 0.021, 0.024, 0.021, 0.017)], 8, up=Vector((0, 0, 1)))
    paint(bm, shaded(cork[2], cork[1], cork[0], rng, alt=cork[3]))
    obj("Cork", bm)
    if tier == 2:  # leather over the cork ahead of the hand
        for i in range(4):
            b = _along_y(0.09 + i * 0.024, 0.11 + i * 0.024, 0.027, 0.027, 8)
            paint(b, solid(st.wrap[2][i % 2]))
            obj(f"Wrap{i}", b)
    # the seat behind the hand, the reel hung under it: a drum on an axle across the rod (X)
    seat = _along_y(-0.24, -0.13, 0.018, 0.018, 8)
    paint(seat, shaded(f[0], f[0], f[1], rng))
    obj("Seat", seat)
    butt = _leaf(-0.24, -0.035, [(0, 0.022, 0.022), (0.6, 0.024, 0.024), (1, 0.014, 0.014)], n=8)
    paint(butt, solid("ore.sapphire") if tier == 3 else shaded(f[0], f[0], f[1], rng))
    obj("ButtCap", butt)
    r = 0.04 + 0.006 * tier
    zc = -0.03 - r
    foot = box((0.014, 0.03, 0.03))
    put(foot, (0, -0.185, -0.028))
    paint(foot, shaded(f[0], f[0], f[1], rng))
    obj("ReelFoot", foot)
    drum_n = 8 if tier < 3 else 6
    drum = tube([Vector((x, -0.185, zc)) for x in (-0.017, -0.013, 0.013, 0.017)],
                [(r * k, r * k) for k in (0.82, 1.0, 1.0, 0.82)], drum_n, up=Vector((0, 0, 1)))
    if tier == 3:
        paint(drum, lambda fc: m[3] if abs(fc.normal.x) > 0.9 else (m[2] if fc.normal.z > 0.3 else (m[1] if fc.normal.y > 0 else m[0])))
    else:
        paint(drum, shaded(m[0], m[1], m[2], rng))
    obj("Reel", drum)
    for i, x in enumerate((-0.019, 0.019)):  # side plates (spoked on iron, gold on crystal)
        plate = tube([Vector((x - 0.002, -0.185, zc)), Vector((x + 0.002, -0.185, zc))], [(r * 0.5, r * 0.5)] * 2,
                     drum_n, up=Vector((0, 0, 1)))
        paint(plate, solid(f[1]))
        obj(f"ReelHub{i}", plate)
        if tier >= 2:
            for k in range(3):
                spoke = box((0.004, r * 1.9, 0.007))
                put(spoke, (x * 1.05, -0.185, zc), Matrix.Rotation(k * math.pi / 3, 3, "X"))
                paint(spoke, solid(f[1] if tier == 3 else f[0]))
                obj(f"ReelSpoke{i}{k}", spoke)
    arm = box((0.012, 0.008, r * 1.1))
    put(arm, (0.028, -0.185, zc + r * 0.3))
    paint(arm, solid(f[0]))
    obj("ReelArm", arm)
    knob = box((0.026, 0.016, 0.016))
    put(knob, (0.046, -0.185, zc + r * 0.78))
    paint(knob, solid("wood.2" if tier < 3 else "ore.amethyst"))
    obj("ReelKnob", knob)
    blank = [None, ("wood.4", "wood.3", "wood.2", "wood.4"), ("wood.2", "wood.1", "wood.0", "wood.2"),
             ("neutral.3", "neutral.2", "neutral.1", "neutral.2")][tier]
    _rod_section("Butt", 0.23, 0.6, 0.015, 0.011, 6, blank, rng)
    _rod_section("Mid", 0.83, 0.55, 0.011, 0.007, 6, blank, rng)
    _rod_section("Tip", 1.38, 0.45, 0.007, 0.003, 5, blank, rng)
    ferr = _along_y(0.22, 0.26, 0.02, 0.016, 8)
    paint(ferr, shaded(f[0], f[0], f[1], rng))
    obj("Winding", ferr)
    for i, y in enumerate((0.55, 0.95, 1.25, 1.55, 1.8)):  # line guides: a ring under the rod
        size = 0.013 - i * 0.0015
        b = _along_y(-0.004, 0.004, size, size, 6)
        paint(b, solid(m[2] if tier < 3 else "ore.gold"))
        make_object(f"Guide{i}", b, (0, y, -size - 0.004 + i * 0.001))
    if tier == 3:  # gold joints on the butt section
        for i, y in enumerate((0.4, 0.8)):
            b = _along_y(y, y + 0.02, 0.018, 0.017, 6)
            paint(b, shaded(f[0], f[0], f[1], rng))
            obj(f"Joint{i}", b)
    block_hand("y", grip=0.0)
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


BUILDERS = {"pickaxe": (pickaxe, 4), "axe": (axe, 4), "sickle": (sickle, 2), "spear": (spear, 4), "rod": (rod, 4)}

if __name__ == "__main__":
    rest = argv[2:]
    style = STYLE
    if rest and rest[0] in STYLES:
        style, rest = rest[0], rest[1:]
    if "candidates" in rest:
        candidates()
    else:
        os.makedirs(os.path.join(OUT_DIR, "tools"), exist_ok=True)
        for tool, (build, tiers) in BUILDERS.items():
            if not rest or tool in rest:
                for tier in range(tiers):
                    build(STYLES[style], tier, f"tools/{tool}_{tier}")
