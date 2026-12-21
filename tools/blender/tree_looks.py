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


if LOOK != "now":
    mm.leafy = leafy
os.makedirs(mm.OUT_DIR, exist_ok=True)
for build in (mm.tree, mm.oak, mm.birch, mm.pine):
    build()
