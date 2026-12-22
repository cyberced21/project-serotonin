"""Builds the lake bed's plants (models/water/*.glb; plans/world-flow.md phase 6) from the leaves in
art/textures/waterweed.png (tools/waterweed_textures.py). Every plant stands on its origin, its first
UVs in the atlas. Heights are for a scale of 1: the planter fits them to the water's depth.

    blender -b -P tools/blender/make_waterweeds.py -- models/water
"""
import math
import os
import random
import sys

import bpy
from mathutils import Matrix, Vector

UP = Vector((0, 0, 1))
EELGRASS, PONDWEED, MILFOIL, TURF = range(4)


class Plant:
    def __init__(self, seed):
        self.rng = random.Random(seed)
        self.verts, self.faces, self.uvs = [], [], []

    def strip(self, column, spine, half, side):
        """A leaf along `spine` (points, foot first), half(t) wide each way along side(t)."""
        base = len(self.verts)
        n = len(spine) - 1
        for i, p in enumerate(spine):
            t = i / n
            s = side(t).normalized() * half(t)
            self.verts += [p - s, p + s]
        for i in range(n):
            a = base + i * 2
            self.faces.append((a, a + 1, a + 3, a + 2))
            lo, hi = i / n, (i + 1) / n
            self.uvs += [((column + u) / 4, 0.004 + v * 0.992) for u, v in ((0.02, lo), (0.98, lo), (0.98, hi), (0.02, hi))]

    def export(self, folder, name):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([tuple(v) for v in self.verts], [], self.faces)
        layer = mesh.uv_layers.new(name="UVMap")
        for loop, uv in zip(layer.data, self.uvs):
            loop.uv = uv
        mesh.shade_smooth()
        # lit as one soft plant: normals mostly up, leaning out from its middle
        mesh.normals_split_custom_set([(Vector((mesh.vertices[l.vertex_index].co.x, mesh.vertices[l.vertex_index].co.y, 0)) * 1.2
                                        + UP * 0.8).normalized() for l in mesh.loops])
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        path = os.path.join(folder, name + ".glb")
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, export_materials="NONE")
        print("exported", path, sum(len(f) - 2 for f in self.faces), "triangles")


def eelgrass(seed, blades=17, tall=1.7):
    """Long ribbons rising from one foot, bending over together near their tips."""
    p = Plant(seed)
    r = p.rng
    drift = r.uniform(0, math.tau)
    for _ in range(blades):
        a = r.uniform(0, math.tau)
        out = Vector((math.cos(a), math.sin(a), 0))
        foot = out * r.uniform(0.02, 0.2)
        way = (out * 0.6 + Vector((math.cos(drift), math.sin(drift), 0)) * 0.7).normalized()
        long, bend, wide = tall * r.uniform(0.5, 1.05), r.uniform(0.15, 0.5), r.uniform(0.016, 0.027)
        wave, turn, twist = r.uniform(0, math.tau), r.uniform(0, math.tau), r.uniform(-1.6, 1.6)
        across = way.cross(UP)
        spine = []
        for i in range(8):
            t = i / 7
            spine.append(foot + UP * long * (t - 0.22 * bend * t ** 3) + way * long * bend * t ** 2.4
                         + across * 0.05 * math.sin(wave + t * 5) * t)
        p.strip(EELGRASS, spine, lambda t: wide,
                lambda t: Vector((math.cos(turn + twist * t), math.sin(turn + twist * t), 0)))
    return p


def pondweed(seed, stems=5, tall=1.5):
    """Leafy stems: broad wavy leaves up and round each one, smaller toward the top."""
    p = Plant(seed)
    r = p.rng
    for s in range(stems):
        a = s * math.tau / stems + r.uniform(-0.5, 0.5)
        out = Vector((math.cos(a), math.sin(a), 0))
        long, lean = tall * r.uniform(0.6, 1.05), r.uniform(0.1, 0.3)
        at = lambda t: out * (0.06 + long * lean * t ** 1.6) + UP * long * t
        for turn in (0, math.pi / 2):
            side = Vector((math.cos(a + turn), math.sin(a + turn), 0))
            p.strip(EELGRASS, [at(i / 5) for i in range(6)], lambda t: 0.007 * (1.2 - 0.6 * t), lambda t, side=side: side)
        leaves = int(long / 0.075)
        for i in range(leaves):
            t = 0.14 + 0.86 * i / max(1, leaves - 1)
            b = a + i * 2.4 + r.uniform(-0.3, 0.3)
            o = Vector((math.cos(b), math.sin(b), 0))
            size = (0.36 - 0.12 * t) * r.uniform(0.8, 1.15)
            rise = 0.25 + 0.55 * t + r.uniform(-0.15, 0.15)
            spine = [at(t) + (o * math.cos(rise) + UP * math.sin(rise)) * size * u - UP * size * 0.38 * u * u for u in (0, 0.34, 0.68, 1)]
            across = Matrix.Rotation(r.uniform(-0.35, 0.35), 3, o) @ o.cross(UP)
            p.strip(PONDWEED, spine, lambda t, size=size: size * 0.2, lambda t, across=across: across)
    return p


def milfoil(seed, stems=13, tall=1.4):
    """Feathery plumes, each two sprays crossed on one stem."""
    p = Plant(seed)
    r = p.rng
    for s in range(stems):
        a = s * math.tau / stems + r.uniform(-0.6, 0.6)
        out = Vector((math.cos(a), math.sin(a), 0))
        long, lean, turn = tall * r.uniform(0.5, 1.05), r.uniform(0.08, 0.4), r.uniform(0, math.pi)
        foot = r.uniform(0.02, 0.2)
        wide = r.uniform(0.045, 0.07)
        spine = [out * (foot + long * lean * (i / 5) ** 1.8) + UP * long * (i / 5) for i in range(6)]
        for k in range(2):
            b = turn + k * math.pi / 2
            p.strip(MILFOIL, spine, lambda t: wide, lambda t, b=b: Vector((math.cos(b), math.sin(b), 0)))
    return p


def turf(seed, tufts=9, tall=0.26):
    """A mat of short grass-like leaves (quillwort and starwort), half a metre and more across."""
    p = Plant(seed)
    r = p.rng
    for _ in range(tufts):
        a, d = r.uniform(0, math.tau), 0.36 * math.sqrt(r.random())
        foot = Vector((math.cos(a) * d, math.sin(a) * d, -0.02))
        size, turn = tall * r.uniform(0.7, 1.2), r.uniform(0, math.pi)
        lean = Vector((r.uniform(-0.2, 0.2), r.uniform(-0.2, 0.2), 1))
        for k in range(2):
            b = turn + k * math.pi / 2
            p.strip(TURF, [foot + lean * size * t for t in (0, 0.5, 1)], lambda t: size * 0.55,
                    lambda t, b=b: Vector((math.cos(b), math.sin(b), 0)))
    return p


if __name__ == "__main__":
    folder = sys.argv[sys.argv.index("--") + 1]
    os.makedirs(folder, exist_ok=True)
    for n, build in enumerate((eelgrass, pondweed, milfoil, turf)):
        for v in range(1, 4):
            build(100 * n + v).export(folder, f"{build.__name__}_{v}")
