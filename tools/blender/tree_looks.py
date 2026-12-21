"""Builds the choppable trees in a candidate leaf look (plans/trees.md), for render_trees.py:

    blender -b -P tools/blender/tree_looks.py -- OUT_DIR art/palette.json LOOK

LOOK is now, tidy, painted or sprays (see tools/leaf_looks.py for each look's texture). It swaps
make_models.leafy for one tuned to the look, then runs the tree, oak, birch and pine builders.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_models as mm  # noqa: E402
from make_models import Matrix, Vector, bmesh, swatch_uv  # noqa: E402

LOOK = sys.argv[sys.argv.index("--") + 3]

# per look: card facing jitter, card size and density scales, core swatch (shades index), the pine's
# card size / density / droop, and the slice per species (tree, oak, birch; pine is always 1)
LOOKS = {
    "tidy": dict(jit=0.25, size=0.9, dens=1.45, core=2, pine=(0.72, 5.6, 0.35), kinds=(0, 2, 3)),
    "painted": dict(jit=0.15, size=1.45, dens=0.6, core=1, pine=(1.1, 2.6, 0.6), kinds=(0, 2, 3)),
    "sprays": dict(jit=0.3, size=1.0, dens=1.3, core=2, pine=(0.72, 5.6, 0.35), kinds=(0, 2, 3)),
}
_orig_leafy = mm.leafy


def leafy(bm, rng, shades, card_size, density, kind=mm.CARD_BROADLEAF, core=(0.72, 0.72, 0.72), droop=0.0,
          open_bottom=False):
    look = LOOKS[LOOK]
    if kind == mm.CARD_NEEDLES:
        card_size, density, droop = look["pine"]
    else:
        card_size *= look["size"]
        density *= look["dens"]
        kind = look["kinds"][1] if shades == mm.OAK_LEAVES else look["kinds"][2] if shades == mm.BIRCH_LEAVES \
            else look["kinds"][0]
    bm.normal_update()
    faces = [(f.calc_area(), f.normal.copy(), [v.co.copy() for v in f.verts]) for f in bm.faces]
    total = sum(a for a, _, _ in faces)
    top_z = max(v.co.z for v in bm.verts)
    bottom_z = min(v.co.z for v in bm.verts)
    if kind != mm.CARD_NEEDLES:
        core = (0.6, 0.6, 0.6)  # (a smaller core: from below the old one showed as dark slabs)
    for v in bm.verts:
        v.co = Vector((v.co.x * core[0], v.co.y * core[1], v.co.z * core[2]))
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        f.smooth = True
        for loop in f.loops:
            loop[uv].uv = swatch_uv(shades[look["core"]])
    cards = bm.loops.layers.uv.new("cards")
    weights = [a * (1.6 if n.z < -0.3 else 1.0) for a, n, _ in faces]  # more cards underneath
    if open_bottom:
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.normal.z < -0.9], context="FACES_ONLY")
    for _ in range(max(4, round(total * density))):
        _, n, pts = rng.choices(faces, weights)[0]
        i = rng.randrange(1, len(pts) - 1)
        a, b = rng.random(), rng.random()
        if a + b > 1:
            a, b = 1 - a, 1 - b
        p = pts[0] + (pts[i] - pts[0]) * a + (pts[i + 1] - pts[0]) * b
        p += n * rng.uniform(-0.05, 0.12) * card_size
        rnd = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1)))
        facing = (n + rnd * look["jit"] + Vector((0, 0, -droop))).normalized()
        t1 = facing.orthogonal().normalized()
        t1.rotate(Matrix.Rotation(rng.uniform(0, math.tau), 3, facing))
        t2 = facing.cross(t1)
        if LOOK == "painted" and kind == mm.CARD_NEEDLES:  # a bough points out from the trunk
            out = Vector((p.x, p.y, 0.0)).normalized() if p.xy.length > 1e-4 else Vector((1, 0, 0))
            t2 = (out - facing * out.dot(facing)).normalized()
            t1 = t2.cross(facing)
        size = card_size * rng.uniform(0.75, 1.25)
        corners = [p + (t1 * sx + t2 * sy) * size * 0.5 for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        face = bm.faces.new([bm.verts.new(c) for c in corners])
        face.smooth = True
        h = (p.z - bottom_z) / max(top_z - bottom_z, 1e-6)
        if h > 0.7:
            swatch = shades[0]
        elif h > 0.25:
            swatch = shades[3] if rng.random() < 0.4 else shades[1]
        else:
            swatch = shades[1]
        for loop, (cu, cv) in zip(face.loops, ((0, 0), (1, 0), (1, 1), (0, 1))):
            loop[uv].uv = swatch_uv(swatch)
            loop[cards].uv = (1 + kind + cu * 0.998, cv)
    return bm


# --- real: twig cards through the crown's depth, twigs pointing out, a weeping birch -------------

REAL_BIRCH = ("leaves.4", "leaves.3", "leaves.1", "leaves.2")
BIRCH_TWIGS = ("neutral.2", "neutral.1", "neutral.0", "neutral.2")  # (the branches are dark, only the trunk is white)


def card_quad(bm, uv, cards, p, facing, up, w, h, swatch, kind, hang=False):
    """One card at p facing `facing`, its image's top toward `up`; `hang` puts p at its top edge."""
    up = (up - facing * up.dot(facing)).normalized()
    side = up.cross(facing)
    base = p - up * h if hang else p - up * h * 0.5
    corners = [base - side * w * 0.5, base + side * w * 0.5, base + side * w * 0.5 + up * h, base - side * w * 0.5 + up * h]
    face = bm.faces.new([bm.verts.new(c) for c in corners])
    face.smooth = True
    for loop, (cu, cv) in zip(face.loops, ((0, 0), (1, 0), (1, 1), (0, 1))):
        loop[uv].uv = swatch_uv(swatch)
        loop[cards].uv = (1 + kind + cu * 0.998, cv)


def leafy_real(bm, rng, shades, card_size, density, kind=mm.CARD_BROADLEAF, core=(0.72, 0.72, 0.72), droop=0.0,
               open_bottom=False):
    """Twig cards spread through the clump (not just over it), each twig's base toward the middle
    and its leaves out, round a small dark core; pine shoots point out from the trunk."""
    needle = kind == mm.CARD_NEEDLES
    if not needle:
        kind = 2 if shades == mm.OAK_LEAVES else 0
    bm.normal_update()
    faces = [(f.calc_area(), f.normal.copy(), [v.co.copy() for v in f.verts]) for f in bm.faces]
    total = sum(a for a, _, _ in faces)
    top_z = max(v.co.z for v in bm.verts)
    bottom_z = min(v.co.z for v in bm.verts)
    shrink = (0.6, 0.6, 0.85) if needle else (0.5, 0.5, 0.5)
    for v in bm.verts:
        v.co = Vector((v.co.x * shrink[0], v.co.y * shrink[1], v.co.z * shrink[2]))
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        f.smooth = True
        for loop in f.loops:
            loop[uv].uv = swatch_uv(shades[2])
    cards = bm.loops.layers.uv.new("cards")
    if open_bottom:
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.normal.z < -0.9], context="FACES_ONLY")
    weights = [a * (1.5 if n.z < -0.3 else 1.0) for a, n, _ in faces]
    count = round(total * (10.0 if needle else density * 2.6))
    for _ in range(max(6, count)):
        _, n, pts = rng.choices(faces, weights)[0]
        i = rng.randrange(1, len(pts) - 1)
        a, b = rng.random(), rng.random()
        if a + b > 1:
            a, b = 1 - a, 1 - b
        p = pts[0] + (pts[i] - pts[0]) * a + (pts[i + 1] - pts[0]) * b
        if needle:
            out = Vector((p.x, p.y, 0.0))
            out = out.normalized() if out.length > 1e-4 else Vector((1, 0, 0))
            facing = (Vector((0, 0, 1)) * 0.8 + out * 0.4 + Vector([rng.uniform(-0.3, 0.3) for _ in range(3)])).normalized()
            up = out + Vector((0, 0, -0.25))
            size = 1.05 * rng.uniform(0.8, 1.2)
        else:
            p *= rng.uniform(0.62, 1.04)  # through the depth of the clump
            out = p.normalized() if p.length > 1e-4 else Vector((0, 0, 1))
            facing = (n + Vector([rng.uniform(-1, 1) for _ in range(3)]) * 0.6).normalized()
            up = out + Vector((0, 0, 0.3))
            size = card_size * 0.95 * rng.uniform(0.8, 1.2)
        if abs(up.normalized().dot(facing)) > 0.95:
            facing = (facing + Vector((0.3, 0.2, 0))).normalized()
        h = (p.z - bottom_z) / max(top_z - bottom_z, 1e-6)
        swatch = shades[0] if h > 0.7 else (shades[3] if rng.random() < 0.4 else shades[1]) if h > 0.25 else shades[1]
        card_quad(bm, uv, cards, p, facing, up, size, size, swatch, kind)
    return bm


def birch_real():
    """A silver birch: the white trunk, light branches climbing at a slant, and curtains of thin
    twigs hanging from them, small leaves all along (no solid clumps)."""
    mm.reset()
    rng = mm.seeded(72)
    r = mm.recipe(72, tall=(0.85, 1.0, 1.18), lean=(0.3, 1.0, 1.8), bushy=(0.85, 1.0, 1.18), reach=(0.8, 1.0, 1.3))
    top = 4.3 * r.tall
    lean = (0.3 * r.lean, -0.1 * r.lean)
    out, rise, girth = mm.TREE_SIZE["birch"]
    trunk = mm.ringed_trunk(rng, 10, 0.17 * girth, 0.09 * girth, mm.lifted(rise)(top), mm.BIRCH_BARK,
                            flare=0.15, lobes=4, lean=(lean[0] * out, lean[1] * out), marks=("neutral.1", 0.16))
    mm.make_object("Body_Trunk", mm.add_roots(trunk, rng, 3, 0.17 * girth, 0.2,
                                              ("neutral.4", "neutral.5", "neutral.4", "neutral.6")))
    pairs, ends = [], []
    n = 13
    for i in range(n):
        z = 2.0 + (top - 0.15 - 2.0) * i / (n - 1)
        a = i * 2.4 + rng.uniform(-0.3, 0.3)
        bend = ((z - 1.45) / (top - 1.45)) ** 2
        base = (lean[0] * bend, lean[1] * bend, z)
        reach = (0.75 - 0.35 * i / n) * r.reach
        tip = (base[0] + math.cos(a) * reach, base[1] + math.sin(a) * reach, z + reach * 0.8)
        pairs.append((base, tip, 0.035, 0.015))
        twigs, tips = mm.fork(rng, [(base, tip)], 0.4, 0.012, count=(3, 4), rise=0.05)
        pairs += twigs
        ends += [tip] + tips
    mm.limbs(rng, pairs, BIRCH_TWIGS)
    mm.grow_crown(out, rise)
    lift = mm.lifted(rise)
    grown = [Vector((x * out, y * out, lift(z))) for x, y, z in ends]
    centre = sum(grown, Vector()) / len(grown)
    for i, g in enumerate(grown):
        bm = bmesh.new()
        uv = bm.loops.layers.uv.verify()
        cards = bm.loops.layers.uv.new("cards")
        way = Vector((g.x - centre.x, g.y - centre.y, 0.0))
        way = way.normalized() if way.length > 1e-4 else Vector((1, 0, 0))
        for k in range(rng.randint(5, 7)):
            p = g + Vector((rng.uniform(-0.4, 0.4), rng.uniform(-0.4, 0.4), rng.uniform(-0.25, 0.15)))
            p = p.lerp(Vector((centre.x, centre.y, p.z)), rng.uniform(0.0, 0.45))  # some hang further in
            facing = (Matrix.Rotation(rng.uniform(-1.1, 1.1), 3, "Z") @ way).normalized()
            up = Vector((0, 0, 1)) + way * rng.uniform(0.0, 0.35)
            w, h = rng.uniform(0.55, 0.75), rng.uniform(0.8, 1.15)
            swatch = REAL_BIRCH[0] if p.z > centre.z + 0.8 else REAL_BIRCH[3] if rng.random() < 0.4 else REAL_BIRCH[1]
            card_quad(bm, uv, cards, p, facing, up, w, h, swatch, 3, hang=True)
        obj = mm.make_object(f"Body_Canopy{i}", bm)
        mm.spherical_normals(obj, centre=tuple(centre), squash=(1, 1, 1.6))
    mm.join_parts("Body_Limb", "Body_Limbs")
    mm.join_parts("Body_Canopy", "Body_Canopy", 3)
    mm.cut_stump(0.17 * girth, 0.16 * girth, mm.BIRCH_BARK, rng)
    mm.export("birch")


builds = [mm.tree, mm.oak, mm.birch, mm.pine]
if LOOK == "real":
    mm.leafy = leafy_real
    builds[2] = birch_real
elif LOOK != "now":
    mm.leafy = leafy
os.makedirs(mm.OUT_DIR, exist_ok=True)
for build in builds:
    build()
