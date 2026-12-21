"""The picked Poly Haven plant scans (plans/world-refine.md, all CC0), made light enough to scatter:

    blender -b -P tools/blender/make_photo_plants.py -- <scans dir> [name ...]

<scans dir> holds one folder per scan as Poly Haven's 1k glTF download (<id>/<id>_1k.gltf with its
.bin and textures/): E:/Godot/downloads/refine-pick/models on the dev box.
Writes models/plants/<id>_<variant>.glb (PLANTS), origin at its base in the middle, one material
(its photo colour, 512 px), decimated where it's heavier than its budget. (as_cards, unused now:
renders a too-heavy scan onto crossed cards.)
SceneryScatter draws them with shaders/plant_photo.gdshader (alpha-cut, swaying).
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "models", "plants")
TMP = os.path.join(ROOT, ".godot", "plant_cards")

# id: [(variant name, its objects in the scan (substrings; "" = all of them, joined), triangles at most,
#       how it's taken from them)]
# Each scan holds several plants (Poly Haven's 1k glTF is already a game LOD): a variant is one
# object; "row:N" the Nth biggest plant of a row of them in one object (the shrubs); "patch" all the
# little pieces gathered into one tuft (the lawn grass, the moss).
PLANTS = {
    "fern_02": [("a", "fern_02_b", 3000), ("b", "fern_02_a", 3000)],
    "weed_plant_02": [("a", "weed_plant_02_a", 3000), ("b", "weed_plant_02_c", 3000)],
    "nettle_plant": [("a", "nettle_plant_tall_a", 3500), ("b", "nettle_plant_medium_a", 3000)],
    "dandelion_01": [("a", "dandelion_01_a", 3500), ("b", "dandelion_01_c", 3000)],
    "shrub_04": [("a", "shrub_04", 6000, "row:0"), ("b", "shrub_04", 6000, "row:1")],
    "shrub_01": [("a", "shrub_01", 6000, "row:0"), ("b", "shrub_01", 6000, "row:1")],
    "grass_bermuda_01": [("patch", "", 3000, "patch")],
    "grass_medium_01": [("a", "grass_medium_01_tall_a", 3000), ("b", "grass_medium_01_mid_b", 3000), ("c", "grass_medium_01_large_b", 3000)],
    "grass_medium_02": [("a", "grass_medium_02_c", 3000), ("b", "grass_medium_02_e", 3000)],
    "celandine_01": [("a", "celandine_01_c", 3000), ("b", "celandine_01_d", 3000)],
    "moss_01": [("patch", "", 3000, "patch")],
}


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def load(src, name, part):
    """The scan's objects whose names hold `part` ("" = all), joined into one, transforms applied."""
    bpy.ops.import_scene.gltf(filepath=os.path.join(src, name, f"{name}_1k.gltf"))
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH" and part in o.name]
    if not meshes:
        raise SystemExit(f"{name}: nothing called {part}")
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if len(meshes) > 1:
        bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    for o in list(bpy.context.scene.objects):
        if o != ob:
            bpy.data.objects.remove(o)
    return ob


def islands(bm):
    """The mesh's loose parts, as lists of faces."""
    seen = set()
    out = []
    for f in bm.faces:
        if f.index in seen:
            continue
        part, stack = [], [f]
        seen.add(f.index)
        while stack:
            g = stack.pop()
            part.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h.index not in seen:
                        seen.add(h.index)
                        stack.append(h)
        out.append(part)
    return out


def take_row(ob, n):
    """Keeps the `n`th biggest plant of a row of them: loose parts grouped by gaps along X."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.faces.ensure_lookup_table()
    parts = []
    for faces in islands(bm):
        xs = [v.co.x for f in faces for v in f.verts]
        parts.append((min(xs), max(xs), faces))
    parts.sort(key=lambda p: p[0])
    groups, cur, reach = [], [], -1e9
    for lo, hi, faces in parts:
        if cur and lo > reach + 0.02:
            groups.append(cur)
            cur = []
        cur.extend(faces)
        reach = max(reach, hi) if cur else hi
    groups.append(cur)
    groups.sort(key=len, reverse=True)
    keep = set(f.index for f in groups[min(n, len(groups) - 1)])
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.index not in keep], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(ob.data)
    bm.free()


def gather(ob, radius, copies):
    """The scan's little pieces (laid out in a row) gathered round the middle into one tuft,
    `copies` times over, each turned."""
    import random
    rnd = random.Random(5)
    src = bmesh.new()
    src.from_mesh(ob.data)
    pieces = islands(src)
    out = bmesh.new()
    uv_src = src.loops.layers.uv.active
    uv_out = out.loops.layers.uv.verify()
    for c in range(copies):
        for faces in pieces:
            vs = {v for f in faces for v in f.verts}
            cx = sum(v.co.x for v in vs) / len(vs)
            cy = sum(v.co.y for v in vs) / len(vs)
            cz = min(v.co.z for v in vs)
            a = rnd.uniform(0, math.tau)
            r = radius * math.sqrt(rnd.random())
            to = Vector((math.cos(a) * r, math.sin(a) * r, 0))
            turn = rnd.uniform(0, math.tau)
            ca, sa = math.cos(turn), math.sin(turn)
            new = {}
            for v in vs:
                d = v.co - Vector((cx, cy, cz))
                new[v] = out.verts.new(Vector((d.x * ca - d.y * sa, d.x * sa + d.y * ca, d.z)) + to)
            for f in faces:
                try:
                    nf = out.faces.new([new[v] for v in f.verts])
                except ValueError:
                    continue
                for l_src, l_out in zip(f.loops, nf.loops):
                    l_out[uv_out].uv = l_src[uv_src].uv
    out.to_mesh(ob.data)
    out.free()
    src.free()


def base_to_origin(ob):
    vs = [v.co for v in ob.data.vertices]
    lo = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
    hi = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
    shift = Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z))
    for v in ob.data.vertices:
        v.co -= shift
    return hi - lo


def crop(ob, width):
    """Keeps the middle `width` m square of the scan (a long strip of tufts: one tuft's worth)."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    xs = [v.co.x for v in bm.verts]
    ys = [v.co.y for v in bm.verts]
    cx, cy = (min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2
    gone = [f for f in bm.faces if any(abs(v.co.x - cx) > width / 2 or abs(v.co.y - cy) > width / 2 for v in f.verts)]
    bmesh.ops.delete(bm, geom=gone, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(ob.data)
    bm.free()


def tris(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def diffuse_image(ob):
    for slot in ob.material_slots:
        if slot.material and slot.material.use_nodes:
            for n in slot.material.node_tree.nodes:
                if n.type == "TEX_IMAGE" and n.image and "diff" in n.image.name:
                    return n.image
    raise SystemExit(f"{ob.name}: no diffuse texture")


def photo_material(name, image, size):
    """One plain material: the photo colour, alpha-clipped (Godot: alpha scissor)."""
    if size and max(image.size) > size:
        image.scale(size, size)
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = image
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
    bsdf.inputs["Roughness"].default_value = 0.9
    mat.blend_method = "CLIP" if hasattr(mat, "blend_method") else mat.blend_method
    return mat


def as_mesh(ob, name, target):
    n = tris(ob)
    if n > target:
        dec = ob.modifiers.new("dec", "DECIMATE")
        dec.ratio = target / n
        dec.use_collapse_triangulate = True
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.modifier_apply(modifier="dec")
    img = diffuse_image(ob)
    img.scale(512, 512)
    mat = photo_material(name, img, 512)
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    return ob


def render_view(ob, name, view, px, dims):
    """The scan seen straight on from `view` ('x', 'y' or 'top'), unlit colour on a clear ground.
    Returns (path, width m, height m)."""
    sc = bpy.context.scene
    for eng in ("BLENDER_EEVEE_NEXT", "BLENDER_EEVEE"):
        try:
            sc.render.engine = eng
            break
        except TypeError:
            pass
    sc.render.film_transparent = True
    sc.view_settings.view_transform = "Standard"
    img = diffuse_image(ob)
    # unlit: the photo colour, a little darker down in the tuft (its ambient occlusion)
    mat = bpy.data.materials.new("unlit")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    em = nt.nodes.new("ShaderNodeEmission")
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(tex.outputs["Color"], em.inputs["Color"])
    nt.links.new(em.outputs[0], out.inputs["Surface"])
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    w = dims.x if view == "y" else dims.y
    h = dims.z
    if view == "top":
        w, h = dims.x, dims.y
    cam_data = bpy.data.cameras.new("cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = max(w, h)
    cam = bpy.data.objects.new("cam", cam_data)
    sc.collection.objects.link(cam)
    sc.camera = cam
    if view == "y":
        cam.location = (0, -10, h / 2)
        cam.rotation_euler = (math.radians(90), 0, 0)
    elif view == "x":
        cam.location = (10, 0, h / 2)
        cam.rotation_euler = (math.radians(90), 0, math.radians(90))
    else:
        cam.location = (0, 0, 10)
        cam.rotation_euler = (0, 0, 0)
    aspect = w / h
    sc.render.resolution_x = px if aspect >= 1 else max(16, int(px * aspect))
    sc.render.resolution_y = px if aspect < 1 else max(16, int(px / aspect))
    path = os.path.join(TMP, f"{name}_{view}.png")
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam)
    return path, w, h


def as_cards(ob, name, width, px, top):
    crop(ob, width)
    dims = base_to_origin(ob)
    os.makedirs(TMP, exist_ok=True)
    views = ["top"] if top else ["y", "x"]
    shots = [render_view(ob, name, v, px, dims) for v in views]
    bpy.data.objects.remove(ob)
    # one picture: the views side by side
    imgs = [bpy.data.images.load(p) for p, _, _ in shots]
    W = sum(i.size[0] for i in imgs)
    H = max(i.size[1] for i in imgs)
    atlas = bpy.data.images.new(name + "_card", W, H, alpha=True)
    pix = [0.0] * (W * H * 4)
    x0 = 0
    regions = []
    for im in imgs:
        iw, ih = im.size
        src = list(im.pixels)
        for y in range(ih):
            row = src[y * iw * 4:(y + 1) * iw * 4]
            start = (y * W + x0) * 4
            pix[start:start + iw * 4] = row
        regions.append((x0 / W, (x0 + iw) / W, ih / H))
        x0 += iw
    atlas.pixels = pix
    atlas.filepath_raw = os.path.join(TMP, name + "_card.png")
    atlas.file_format = "PNG"
    atlas.save()
    bm = bmesh.new()
    uv = bm.loops.layers.uv.verify()
    for (u0, u1, vtop), (_, w, h), view in zip(regions, shots, views):
        if view == "top":
            z = 0.02
            corners = [(-w / 2, -h / 2, z), (w / 2, -h / 2, z), (w / 2, h / 2, z), (-w / 2, h / 2, z)]
            uvs = [(u0, 0), (u1, 0), (u1, vtop), (u0, vtop)]
        elif view == "y":
            corners = [(-w / 2, 0, 0), (w / 2, 0, 0), (w / 2, 0, h), (-w / 2, 0, h)]
            uvs = [(u0, 0), (u1, 0), (u1, vtop), (u0, vtop)]
        else:
            corners = [(0, -w / 2, 0), (0, w / 2, 0), (0, w / 2, h), (0, -w / 2, h)]
            uvs = [(u0, 0), (u1, 0), (u1, vtop), (u0, vtop)]
        vs = [bm.verts.new(c) for c in corners]
        f = bm.faces.new(vs)
        for loop, t in zip(f.loops, uvs):
            loop[uv].uv = t
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    card = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(card)
    me.materials.append(photo_material(name, atlas, 0))
    return card


def main():
    argv = sys.argv[sys.argv.index("--") + 1:]
    src, only = argv[0], argv[1:]
    os.makedirs(OUT, exist_ok=True)
    for name, variants in PLANTS.items():
        if only and name not in only:
            continue
        for variant in variants:
            vname, part, target = variant[:3]
            how = variant[3] if len(variant) > 3 else ""
            reset()
            ob = load(src, name, part)
            before = tris(ob)
            if how.startswith("row:"):
                take_row(ob, int(how[4:]))
            elif how == "patch":
                gather(ob, 0.18 if name.startswith("moss") else 0.25, 3 if name.startswith("moss") else 2)
            base_to_origin(ob)
            ob = as_mesh(ob, f"{name}_{vname}", target)
            ob.name = f"{name}_{vname}"
            bpy.ops.object.select_all(action="DESELECT")
            ob.select_set(True)
            path = os.path.join(OUT, f"{name}_{vname}.glb")
            bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True)
            d = ob.dimensions
            print(f"PLANT {name}_{vname}: {before} -> {tris(ob)} triangles, {d.x:.2f} x {d.y:.2f} x {d.z:.2f} m")


main()
