"""The roads' edging (plans/world-refine.md): kerb stones for a cobbled road, timber boards on stakes
for a packed one, as real meshes UV-mapped in metres for the photo materials
(materials/refine/stone.tres, wood.tres: tools/make_prop_materials.py). Run from the project folder:

    blender -b -P tools/blender/make_road_edging.py

Writes models/road/edging.glb: kerb_a, kerb_b, kerb_c (about 0.55 m long, 0.22 wide, top 0.10 m
over the ground and sunk 0.08 under it) and board_a, board_b (1.9 m, 0.05 thick, 0.12 high, a stake
at each end). Each lies along Blender Y (the road), origin on the ground line; RoadLook lays them.
"""
import math
import os
import random

import bmesh
import bpy
from mathutils import Vector

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "models", "road", "edging.glb")


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def metre_uvs(bm):
    """Box-projected UVs in metres: each face takes the two axes it lies across."""
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        n = f.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        for loop in f.loops:
            co = loop.vert.co
            if ax == 0:
                loop[uv].uv = (co.y, co.z)
            elif ax == 1:
                loop[uv].uv = (co.x, co.z)
            else:
                loop[uv].uv = (co.x, co.y)


def block(bm, size, at, bevel, rnd, wobble=0.0, cuts=0):
    """Adds to `bm` a bevelled box (size x, y, z) with its bottom-centre at `at`, its top jittered."""
    tmp = bmesh.new()
    bmesh.ops.create_cube(tmp, size=1.0)
    for v in tmp.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], (v.co.z + 0.5) * size[2])) + Vector(at)
    if cuts:
        bmesh.ops.subdivide_edges(tmp, edges=list(tmp.edges), cuts=cuts, use_grid_fill=True)
    top = max(v.co.z for v in tmp.verts)
    for v in tmp.verts:
        if wobble and v.co.z > top - 0.03:
            v.co.z += rnd.uniform(-wobble, wobble * 0.4)
            v.co.x += rnd.uniform(-wobble, wobble) * 0.5
    bmesh.ops.bevel(tmp, geom=list(tmp.edges), offset=bevel, segments=2, affect="EDGES", profile=0.7)
    me = bpy.data.meshes.new("tmp")
    tmp.to_mesh(me)
    tmp.free()
    bm.from_mesh(me)
    bpy.data.meshes.remove(me)


def make(name, build, rnd):
    bm = bmesh.new()
    build(bm, rnd)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    metre_uvs(bm)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    # a smooth-but-crisp look: weighted normals keep the bevels round and the faces flat
    wn = ob.modifiers.new("wn", "WEIGHTED_NORMAL")
    wn.keep_sharp = True
    return ob


def kerb(length, tilt):
    def build(bm, rnd):
        block(bm, (0.22, length, 0.18), (0, 0, -0.08), 0.025, rnd, wobble=0.012, cuts=2)
        for v in bm.verts:  # the top slopes a little toward the road (+X is the road side? either)
            v.co.z += v.co.x * tilt
    return build


def board(length):
    def build(bm, rnd):
        block(bm, (0.05, length, 0.17), (0, 0, -0.05), 0.008, rnd)
        for s in (-1, 1):
            # stakes outside the board, at its ends
            block(bm, (0.05, 0.05, 0.36), (0.05, s * (length * 0.5 - 0.12), -0.22), 0.006, rnd)
    return build


def main():
    reset()
    rnd = random.Random(21)
    make("kerb_a", kerb(0.55, 0.06), rnd)
    make("kerb_b", kerb(0.50, -0.04), rnd)
    make("kerb_c", kerb(0.60, 0.02), rnd)
    make("board_a", board(1.9), rnd)
    make("board_b", board(1.85), rnd)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True, export_materials="NONE",
                              export_yup=True)
    print("wrote", OUT)


main()
