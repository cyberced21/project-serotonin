"""Builds and renders the satchel's high-detail item icons (plans/satchel.md), with EEVEE.

Run headless from the project folder:

    blender -b -P tools/blender/render_icons_hd.py -- <out> [id ...]

The drop models (models/items, models/fish) are a few dozen faces each: fine at 40 px, crude when
shown big. So each icon is built here, from scratch, with more detail than the game ever needs:
a stack of logs with bark and growth rings, a pitted rock with veins of ore, a crystal cluster, a
tied sheaf of grain ear by ear, a fish with fins, an eye and its species' markings. Then it is lit
like a still life (a warm key, a cool fill, a rim) and rendered twice, transparent, 512 px:

    <out>/<id>.beauty.png   the lit render
    <out>/<id>.albedo.png   flat colour, no light (for the painted / engraved looks)

tools/icon_looks.py turns those into finished icons in one look (soft, painted, engraved).
Colours are written as sRGB (as you'd pick them) and converted to linear here.
"""
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector, noise

argv = sys.argv[sys.argv.index("--") + 1:]
OUT = argv[0]
ONLY = argv[1:]
SIZE = 512


def lin(c):
    return tuple(((v + 0.055) / 1.055) ** 2.4 if v > 0.04045 else v / 12.92 for v in c[:3]) + (1.0,)


# --- shader helpers -------------------------------------------------------------------------

class Nodes:
    """A material's node tree, with small helpers so the recipes below read top to bottom."""

    def __init__(self, name):
        self.mat = bpy.data.materials.new(name)
        self.mat.use_nodes = True
        self.n = self.mat.node_tree.nodes
        self.l = self.mat.node_tree.links
        self.bsdf = self.n.get("Principled BSDF")
        self.coord = self.n.new("ShaderNodeTexCoord").outputs["Object"]

    def link(self, a, b):
        self.l.new(a, b)

    def value(self, v):
        node = self.n.new("ShaderNodeValue")
        node.outputs[0].default_value = v
        return node.outputs[0]

    def math(self, op, a, b=None, clamp=False):
        node = self.n.new("ShaderNodeMath")
        node.operation = op
        node.use_clamp = clamp
        for i, x in enumerate((a, b)):
            if x is None:
                continue
            if isinstance(x, (int, float)):
                node.inputs[i].default_value = x
            else:
                self.link(x, node.inputs[i])
        return node.outputs[0]

    def xyz(self, vec=None):
        node = self.n.new("ShaderNodeSeparateXYZ")
        self.link(vec or self.coord, node.inputs[0])
        return node.outputs

    def scaled(self, sx, sy, sz):
        node = self.n.new("ShaderNodeVectorMath")
        node.operation = "MULTIPLY"
        self.link(self.coord, node.inputs[0])
        node.inputs[1].default_value = (sx, sy, sz)
        return node.outputs[0]

    def noise(self, scale, detail=4.0, rough=0.55, vec=None):
        node = self.n.new("ShaderNodeTexNoise")
        node.inputs["Scale"].default_value = scale
        node.inputs["Detail"].default_value = detail
        node.inputs["Roughness"].default_value = rough
        self.link(vec or self.coord, node.inputs["Vector"])
        return node.outputs["Fac"]

    def voronoi(self, scale, feature="F1", vec=None, out="Distance"):
        node = self.n.new("ShaderNodeTexVoronoi")
        node.feature = feature
        node.inputs["Scale"].default_value = scale
        self.link(vec or self.coord, node.inputs["Vector"])
        return node.outputs[out]

    def wave(self, scale, kind="BANDS", direction="Z", distortion=0.0, detail=2.0, vec=None):
        node = self.n.new("ShaderNodeTexWave")
        node.wave_type = kind
        if kind == "BANDS":
            node.bands_direction = direction
        else:
            node.rings_direction = direction
        node.inputs["Scale"].default_value = scale
        node.inputs["Distortion"].default_value = distortion
        node.inputs["Detail"].default_value = detail
        self.link(vec or self.coord, node.inputs["Vector"])
        return node.outputs["Fac"]

    def ramp(self, fac, stops):
        """stops: [(position, sRGB colour)]"""
        node = self.n.new("ShaderNodeValToRGB")
        els = node.color_ramp.elements
        while len(els) < len(stops):
            els.new(0.5)
        for el, (pos, col) in zip(els, stops):
            el.position = pos
            el.color = lin(col)
        self.link(fac, node.inputs["Fac"])
        return node.outputs["Color"]

    def mix(self, fac, a, b, blend="MIX"):
        """Colour mix (indices, since the Mix node has float/vector/colour sockets of one name)."""
        node = self.n.new("ShaderNodeMix")
        node.data_type = "RGBA"
        node.blend_type = blend
        for sock, x in ((node.inputs[0], fac), (node.inputs[6], a), (node.inputs[7], b)):
            if isinstance(x, (int, float)):
                sock.default_value = x
            elif isinstance(x, tuple):
                sock.default_value = lin(x)
            else:
                self.link(x, sock)
        return node.outputs[2]

    def mixf(self, fac, a, b):
        node = self.n.new("ShaderNodeMix")
        node.data_type = "FLOAT"
        for sock, x in ((node.inputs[0], fac), (node.inputs[2], a), (node.inputs[3], b)):
            if isinstance(x, (int, float)):
                sock.default_value = x
            else:
                self.link(x, sock)
        return node.outputs[0]

    def step(self, x, edge, soft=0.02):
        """0 below edge, 1 above, with a soft ramp."""
        node = self.n.new("ShaderNodeMapRange")
        node.interpolation_type = "SMOOTHSTEP"
        node.inputs["From Min"].default_value = edge - soft
        node.inputs["From Max"].default_value = edge + soft
        self.link(x, node.inputs["Value"])
        return node.outputs["Result"]

    def bump(self, height, strength, distance=0.02):
        node = self.n.new("ShaderNodeBump")
        node.inputs["Strength"].default_value = strength
        node.inputs["Distance"].default_value = distance
        self.link(height, node.inputs["Height"])
        self.link(node.outputs["Normal"], self.bsdf.inputs["Normal"])

    def finish(self, colour, rough=0.7, metal=None, metallic=0.0, spec=0.5, coat=0.0):
        if isinstance(colour, tuple):
            self.bsdf.inputs["Base Color"].default_value = lin(colour)
            # the albedo pass needs a link to follow: route the constant through an RGB node
            rgb = self.n.new("ShaderNodeRGB")
            rgb.outputs[0].default_value = lin(colour)
            colour = rgb.outputs[0]
        self.link(colour, self.bsdf.inputs["Base Color"])
        if isinstance(rough, (int, float)):
            self.bsdf.inputs["Roughness"].default_value = rough
        else:
            self.link(rough, self.bsdf.inputs["Roughness"])
        if metal is not None:
            self.link(metal, self.bsdf.inputs["Metallic"])
        else:
            self.bsdf.inputs["Metallic"].default_value = metallic
        self.bsdf.inputs["Specular IOR Level"].default_value = spec
        self.bsdf.inputs["Coat Weight"].default_value = coat
        return self.mat


# --- geometry helpers -----------------------------------------------------------------------

def make_object(name, bm, mats, smooth=True):
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    for m in mats:
        mesh.materials.append(m)
    for p in mesh.polygons:
        p.use_smooth = smooth
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def tube(bm, a, b, radius, segments=8, radius_b=None, mat=0, caps=True):
    """A cylinder from point a to point b."""
    a, b = Vector(a), Vector(b)
    axis = b - a
    rot = axis.to_track_quat("Z", "Y")
    rb = radius if radius_b is None else radius_b
    rings = []
    for end, r in ((a, radius), (b, rb)):
        ring = []
        for i in range(segments):
            t = 2 * math.pi * i / segments
            ring.append(bm.verts.new(end + rot @ Vector((math.cos(t) * r, math.sin(t) * r, 0))))
        rings.append(ring)
    for i in range(segments):
        j = (i + 1) % segments
        f = bm.faces.new((rings[0][i], rings[0][j], rings[1][j], rings[1][i]))
        f.material_index = mat
    if caps:
        bm.faces.new(list(reversed(rings[0]))).material_index = mat
        bm.faces.new(rings[1]).material_index = mat


def ellipsoid(bm, centre, radii, rot=Matrix(), mat=0, segs=10, rings=6):
    geom = bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=1.0)
    m = Matrix.Translation(centre) @ rot.to_4x4() @ Matrix.Diagonal((*radii, 1.0))
    bmesh.ops.transform(bm, matrix=m, verts=geom["verts"])
    for f in {f for v in geom["verts"] for f in v.link_faces}:
        f.material_index = mat


# --- logs ----------------------------------------------------------------------------------

# bark, bark furrows, wood, ring lines, bark pattern ("plates", "furrows", "papery")
WOODS = {
    "wood": ((0.36, 0.24, 0.15), (0.18, 0.11, 0.07), (0.86, 0.66, 0.42), (0.62, 0.42, 0.24), "furrows"),
    "pine": ((0.52, 0.28, 0.16), (0.2, 0.1, 0.06), (0.93, 0.76, 0.5), (0.74, 0.5, 0.28), "plates"),
    "oak": ((0.38, 0.33, 0.27), (0.15, 0.13, 0.11), (0.78, 0.58, 0.36), (0.55, 0.36, 0.2), "furrows"),
    "birch": ((0.93, 0.91, 0.86), (0.12, 0.11, 0.1), (0.94, 0.85, 0.66), (0.78, 0.64, 0.44), "papery"),
    "heartwood": ((0.4, 0.26, 0.17), (0.17, 0.1, 0.06), (0.62, 0.2, 0.12), (0.4, 0.1, 0.06), "furrows"),
    "trophy_log": ((0.5, 0.32, 0.16), (0.22, 0.12, 0.05), (1.0, 0.82, 0.42), (0.85, 0.55, 0.15), "plates"),
}


def bark_material(kind):
    bark, deep, _, _, pattern = WOODS[kind]
    s = Nodes("Bark_" + kind)
    if pattern == "papery":  # birch: white with dark dashes running round the trunk
        stretched = s.scaled(1.0, 1.0, 9.0)
        dash = s.noise(3.5, 2.0, 0.5, stretched)
        marks = s.step(dash, 0.66, 0.03)
        colour = s.mix(marks, bark, deep)
        colour = s.mix(s.noise(6.0), colour, (0.8, 0.76, 0.68), "MULTIPLY")
        s.bump(s.math("SUBTRACT", 1.0, marks), 0.35)
        return s.finish(colour, 0.6)
    stretch = s.scaled(1.0, 1.0, 0.22 if pattern == "furrows" else 0.5)
    # wobble the cells so the plates aren't tiles
    warp = s.n.new("ShaderNodeVectorMath")
    warp.operation = "ADD"
    s.link(stretch, warp.inputs[0])
    wob = s.n.new("ShaderNodeTexNoise")
    wob.inputs["Scale"].default_value = 4.0
    s.link(s.coord, wob.inputs["Vector"])
    scale = s.n.new("ShaderNodeVectorMath")
    scale.operation = "SCALE"
    s.link(wob.outputs["Color"], scale.inputs[0])
    scale.inputs["Scale"].default_value = 0.18
    s.link(scale.outputs[0], warp.inputs[1])
    stretch = warp.outputs[0]
    cells = s.voronoi(11.0 if pattern == "furrows" else 7.0, "DISTANCE_TO_EDGE", stretch)
    ridge = s.step(s.math("ADD", cells, s.math("MULTIPLY", s.noise(25.0), 0.08)), 0.09, 0.06)  # 0 in the cracks, 1 on the plates
    grain = s.noise(18.0, 6.0, 0.6)
    colour = s.mix(ridge, deep, bark)
    colour = s.mix(s.math("MULTIPLY", grain, 0.5), colour, (0.15, 0.1, 0.07), "MIX")
    s.bump(s.math("ADD", ridge, s.math("MULTIPLY", grain, 0.3)), 0.9)
    return s.finish(colour, 0.85)


def end_material(kind):
    bark, _, wood, ring, _ = WOODS[kind]
    s = Nodes("End_" + kind)
    rings = s.wave(9.0, "RINGS", "Z", 1.6, 2.0)
    line = s.step(rings, 0.82, 0.08)
    x, y, _ = s.xyz()
    radius = s.math("SQRT", s.math("ADD", s.math("MULTIPLY", x, x), s.math("MULTIPLY", y, y)))
    colour = s.mix(line, wood, ring)
    heart = s.math("SUBTRACT", 1.0, s.step(radius, 0.3, 0.2))
    colour = s.mix(s.math("MULTIPLY", heart, 0.35), colour, ring)  # darker heart
    rim = s.step(radius, 0.9, 0.02)  # the bark lip round the cut
    colour = s.mix(rim, colour, bark)
    cracks = s.voronoi(2.0, "DISTANCE_TO_EDGE")
    crack = s.math("SUBTRACT", 1.0, s.step(cracks, 0.015, 0.01))
    colour = s.mix(s.math("MULTIPLY", crack, 0.6), colour, (0.25, 0.15, 0.08))
    s.bump(s.math("ADD", s.math("MULTIPLY", line, 0.3), s.math("MULTIPLY", crack, -0.6)), 0.3)
    return s.finish(colour, 0.8)


def log(bm, length, radius, seed):
    """A log along Z, centred: bark round the side (material 0), sawn ends (material 1)."""
    rng = random.Random(seed)
    segs, rings = 48, 24
    off = Vector((rng.random() * 50, rng.random() * 50, 0))
    grid = []
    for j in range(rings + 1):
        z = -length / 2 + length * j / rings
        ring = []
        for i in range(segs):
            t = 2 * math.pi * i / segs
            d = Vector((math.cos(t), math.sin(t), z * 0.6)) * 1.5 + off
            r = radius * (1.0 + 0.05 * noise.noise(d) + 0.015 * noise.noise(d * 4))
            ring.append(bm.verts.new((math.cos(t) * r, math.sin(t) * r, z)))
        grid.append(ring)
    for j in range(rings):
        for i in range(segs):
            k = (i + 1) % segs
            bm.faces.new((grid[j][i], grid[j][k], grid[j + 1][k], grid[j + 1][i]))
    for ring, flip in ((grid[0], True), (grid[-1], False)):
        centre = bm.verts.new(sum((v.co for v in ring), Vector()) / segs)
        for i in range(segs):
            k = (i + 1) % segs
            f = bm.faces.new((centre, ring[k], ring[i]) if flip else (centre, ring[i], ring[k]))
            f.material_index = 1
            f.smooth = False


def build_logs(kind):
    mats = [bark_material(kind), end_material(kind)]
    # three logs: two side by side, one on top in the dip between them; ends a little uneven
    for n, (x, z, length, radius) in enumerate(((-0.26, 0.0, 1.55, 0.25), (0.26, 0.0, 1.45, 0.24),
                                                (0.0, 0.42, 1.6, 0.235))):
        bm = bmesh.new()
        log(bm, length, radius, n + hash(kind) % 97)
        obj = make_object("Log%d" % n, bm, mats)
        obj.matrix_world = (Matrix.Translation((x, n * 0.08 - 0.08, z))
                            @ Matrix.Rotation(math.radians(90), 4, "X"))
    return (1.0, -1.0, 0.75)


# --- rocks and ore -------------------------------------------------------------------------

# rock, rock dark, vein colour, vein metallic, vein roughness, vein amount (0 = none)
ORES = {
    "stone": ((0.62, 0.6, 0.56), (0.36, 0.35, 0.33), (0.7, 0.72, 0.5), 0.0, 0.9, 0.12),  # lichen
    "ore": ((0.5, 0.45, 0.4), (0.27, 0.24, 0.21), (0.9, 0.5, 0.28), 1.0, 0.35, 0.42),
    "iron": ((0.42, 0.4, 0.4), (0.2, 0.19, 0.19), (0.62, 0.3, 0.18), 0.55, 0.55, 0.45),
    "gold": ((0.78, 0.76, 0.72), (0.5, 0.48, 0.45), (1.0, 0.78, 0.3), 1.0, 0.25, 0.36),
    "coal": ((0.11, 0.1, 0.1), (0.04, 0.04, 0.045), (0.2, 0.2, 0.22), 0.3, 0.25, 0.5),
}


def rock_material(kind):
    rock, dark, vein, metal, vein_rough, amount = ORES[kind]
    s = Nodes("Rock_" + kind)
    pits = s.noise(9.0, 8.0, 0.62)
    colour = s.ramp(pits, [(0.3, dark), (0.65, rock)])
    speck = s.step(s.noise(60.0, 2.0), 0.68, 0.03)
    colour = s.mix(s.math("MULTIPLY", speck, 0.4), colour, (0.9, 0.88, 0.84))
    height = s.math("MULTIPLY", pits, 1.0)
    rough, metallic = s.value(0.85 if kind != "coal" else 0.35), s.value(0.0)
    if amount > 0:
        # veins: thin wandering seams (where a noise crosses its middle), fattening into nuggets
        seam = s.math("ABSOLUTE", s.math("SUBTRACT", s.noise(1.6, 4.0, 0.6), 0.5))
        blob = s.noise(5.0, 2.0)
        width = s.math("ADD", 0.012, s.math("MULTIPLY", s.step(blob, 0.62, 0.08), amount * 0.12))
        veins = s.math("SUBTRACT", 1.0, s.step(s.math("SUBTRACT", seam, width), 0.0, 0.006))
        if kind == "stone":  # lichen: soft patches, not seams
            veins = s.step(s.noise(3.0, 3.0), 0.66, 0.03)
        cells = seam
        colour = s.mix(veins, colour, vein)
        if kind == "ore":  # copper: green patina round the veins
            halo = s.math("SUBTRACT", s.math("SUBTRACT", 1.0, s.step(s.math("SUBTRACT", cells, width), 0.03, 0.02)),
                          veins)
            colour = s.mix(s.math("MULTIPLY", halo, 0.55), colour, (0.36, 0.6, 0.5))
        rough = s.mixf(veins, rough, vein_rough)
        metallic = s.mixf(veins, metallic, metal)
        height = s.math("ADD", height, s.math("MULTIPLY", veins, 0.6))
    s.bump(height, 0.75 if kind != "coal" else 0.5)
    return s.finish(colour, rough, metallic, spec=0.6 if kind == "coal" else 0.4)


def rock(bm, seed, size=1.0, squash=0.72, chip=0.35):
    """A chunky rock: a displaced sphere, flattened, with a few flat chipped faces."""
    geom = bmesh.ops.create_icosphere(bm, subdivisions=5, radius=size)
    rng = random.Random(seed)
    off = Vector((rng.random() * 99, rng.random() * 99, rng.random() * 99))
    cuts = [(Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-0.3, 1))).normalized(),
             rng.uniform(0.62, 0.8) * size) for _ in range(5)]
    for v in geom["verts"]:
        n = v.co.normalized()
        r = size * (1.0 + 0.22 * noise.fractal(n * 1.3 + off, 0.6, 2.0, 3) + 0.04 * noise.noise(n * 6 + off))
        p = n * r
        for normal, dist in cuts:  # a chip: clamp to a plane
            d = p.dot(normal)
            if d > dist:
                p -= normal * (d - dist) * (1.0 - chip * 0.2)
        p.z *= squash
        v.co = p


def build_ore(kind):
    mats = [rock_material(kind)]
    bm = bmesh.new()
    if kind == "coal":  # a heap of glossy lumps
        for i, (pos, s) in enumerate((((-0.35, 0, 0), 0.5), ((0.35, 0.05, 0), 0.45), ((0.0, 0.1, 0.38), 0.42),
                                      ((0.05, -0.35, 0.05), 0.35))):
            part = bmesh.new()
            rock(part, i * 7 + 3, s, 0.8, 0.9)
            bmesh.ops.translate(part, vec=pos, verts=part.verts)
            mesh = bpy.data.meshes.new("tmp")
            part.to_mesh(mesh)
            part.free()
            bm.from_mesh(mesh)
    else:
        rock(bm, len(kind) * 13 + 5)
    obj = make_object("Rock", bm, mats)
    obj.data.polygons.foreach_set("use_smooth", [kind != "coal"] * len(obj.data.polygons))
    return (1.0, -1.0, 0.8)


def crystal_material():
    s = Nodes("Crystal")
    z = s.xyz()[2]
    colour = s.ramp(z, [(0.0, (0.42, 0.36, 0.78)), (0.7, (0.72, 0.8, 1.0)), (1.2, (0.95, 0.97, 1.0))])
    s.bump(s.noise(4.0, 2.0), 0.08)
    mat = s.finish(colour, 0.08, spec=1.0, coat=0.8)
    s.bsdf.inputs["Emission Color"].default_value = lin((0.55, 0.5, 1.0))
    s.bsdf.inputs["Emission Strength"].default_value = 0.25
    s.bsdf.inputs["Transmission Weight"].default_value = 0.35
    return mat


def prism_spike(bm, base, direction, length, radius, mat):
    rot = Vector(direction).normalized().to_track_quat("Z", "Y")
    base = Vector(base)
    ring_lo, ring_hi = [], []
    for i in range(6):
        t = math.pi / 3 * i
        off = Vector((math.cos(t) * radius, math.sin(t) * radius, 0))
        ring_lo.append(bm.verts.new(base + rot @ off))
        ring_hi.append(bm.verts.new(base + rot @ (off * 0.92 + Vector((0, 0, length * 0.78)))))
    tip = bm.verts.new(base + rot @ Vector((0, 0, length)))
    for i in range(6):
        j = (i + 1) % 6
        bm.faces.new((ring_lo[i], ring_lo[j], ring_hi[j], ring_hi[i])).material_index = mat
        bm.faces.new((ring_hi[i], ring_hi[j], tip)).material_index = mat
    bm.faces.new(list(reversed(ring_lo))).material_index = mat


def build_crystal():
    mats = [crystal_material(), rock_material("stone")]
    bm = bmesh.new()
    rng = random.Random(4)
    for i in range(7):
        a = 2 * math.pi * i / 7 + rng.uniform(-0.3, 0.3)
        lean = 0.0 if i == 0 else rng.uniform(0.35, 0.7)
        d = (math.cos(a) * lean, math.sin(a) * lean, 1.0)
        length = 1.25 if i == 0 else rng.uniform(0.55, 0.95)
        prism_spike(bm, (math.cos(a) * 0.12 * (i > 0), math.sin(a) * 0.12 * (i > 0), 0.05), d, length,
                    0.17 if i == 0 else rng.uniform(0.09, 0.13), 0)
    base = bmesh.new()
    rock(base, 11, 0.5, 0.45)
    bmesh.ops.translate(base, vec=(0, 0, -0.05), verts=base.verts)
    for f in base.faces:
        f.material_index = 1
    mesh = bpy.data.meshes.new("tmp")
    base.to_mesh(mesh)
    base.free()
    bm.from_mesh(mesh)
    obj = make_object("Crystal", bm, mats, smooth=False)
    return (1.0, -1.0, 0.55)


# --- grain ---------------------------------------------------------------------------------

GRAINS = {  # stalk, ear, ear shade, awns (barley's long whiskers)
    "wheat": ((0.86, 0.72, 0.42), (0.92, 0.7, 0.32), (0.7, 0.48, 0.18), False),
    "barley": ((0.84, 0.8, 0.52), (0.9, 0.84, 0.5), (0.66, 0.6, 0.3), True),
}


def grain_material(name, colour, shade):
    s = Nodes(name)
    streak = s.noise(30.0, 2.0, 0.5, s.scaled(1.0, 1.0, 0.1))
    col = s.mix(s.math("MULTIPLY", streak, 0.6), colour, shade)
    s.bump(streak, 0.2)
    return s.finish(col, 0.6, spec=0.35)


def build_grain(kind):
    stalk_c, ear_c, shade, awns = GRAINS[kind]
    mats = [grain_material("Stalk", stalk_c, shade), grain_material("Ear", ear_c, shade),
            Nodes("Twine").finish((0.5, 0.34, 0.2), 0.9)]
    bm = bmesh.new()
    rng = random.Random(9 if kind == "wheat" else 21)
    tie = Vector((0, 0, 0.55))
    count = 55
    for i in range(count):
        a = rng.uniform(0, 2 * math.pi)
        r = math.sqrt(rng.random())
        foot = Vector((math.cos(a) * r * 0.22, math.sin(a) * r * 0.22, 0.0))
        at_tie = tie + Vector((math.cos(a) * r * 0.07, math.sin(a) * r * 0.07, 0))
        head = tie + (at_tie - tie) * 3.2 + Vector((rng.uniform(-0.05, 0.05), rng.uniform(-0.05, 0.05),
                                                    rng.uniform(0.8, 1.0)))
        tube(bm, foot, at_tie, 0.012, 6)
        tube(bm, at_tie, head, 0.012, 6)
        # the ear: kernels in two staggered rows up the last stretch, leaning with the stalk
        up = (head - at_tie).normalized()
        rot = up.to_track_quat("Z", "Y").to_matrix()
        ear_len = 0.34 if kind == "wheat" else 0.28
        n = 9
        for k in range(n):
            t = k / (n - 1)
            for side in (-1, 1):
                ang = side * 0.9 + (k % 2) * 0.4 + a
                out = rot @ Vector((math.cos(ang) * 0.03, math.sin(ang) * 0.03, 0))
                c = head + up * (t * ear_len) + out
                tilt = rot @ Matrix.Rotation(side * 0.35, 3, "X")
                ellipsoid(bm, c, (0.024, 0.022, 0.045 * (1.0 - 0.35 * t)), tilt, 1, 8, 5)
                if awns:
                    tube(bm, c, c + up * 0.24 + out * 2.0, 0.003, 3, 0.001, 1, caps=False)
    # the twine round the middle
    geom = bmesh.ops.create_cone(bm, cap_ends=False, segments=24, radius1=0.135, radius2=0.135, depth=0.07)
    bmesh.ops.translate(bm, vec=tie, verts=geom["verts"])
    for f in {f for v in geom["verts"] for f in v.link_faces}:
        f.material_index = 2
    obj = make_object("Sheaf", bm, mats)
    obj.matrix_world = Matrix.Rotation(math.radians(-58), 4, "Y")  # lying on its side, heads up-right
    return (0.25, -1.0, 0.55)


# --- the farm's crops and seed --------------------------------------------------------------

def veg_material(name, colour, dark, scale=8.0, strength=0.5, rough=0.7):
    s = Nodes(name)
    n = s.noise(scale, 6.0, 0.6)
    col = s.ramp(n, [(0.3, dark), (0.7, colour)])
    s.bump(n, strength)
    return s.finish(col, rough)


def lumpy(bm, centre, radii, seed, amount=0.12, mat=0, rot=Matrix()):
    geom = bmesh.ops.create_icosphere(bm, subdivisions=4, radius=1.0)
    rng = random.Random(seed)
    off = Vector((rng.random() * 50, rng.random() * 50, rng.random() * 50))
    for v in geom["verts"]:
        n = v.co.normalized()
        v.co = n * (1.0 + amount * noise.fractal(n * 1.4 + off, 0.6, 2.0, 3))
    m = Matrix.Translation(centre) @ rot.to_4x4() @ Matrix.Diagonal((*radii, 1.0))
    bmesh.ops.transform(bm, matrix=m, verts=geom["verts"])
    for f in {f for v in geom["verts"] for f in v.link_faces}:
        f.material_index = mat
    return geom["verts"]


def build_potato(seed_potato=False):
    mats = [veg_material("Potato", (0.78, 0.6, 0.38), (0.5, 0.36, 0.2), 14.0, 0.6),
            Nodes("Eye").finish((0.36, 0.24, 0.14), 0.8), Nodes("Sprout").finish((0.86, 0.82, 0.62), 0.6)]
    bm = bmesh.new()
    rng = random.Random(5)
    spots = (((-0.38, 0.0, 0.0), (0.42, 0.3, 0.28)), ((0.36, 0.08, 0.0), (0.38, 0.28, 0.26)),
             ((0.0, 0.05, 0.36), (0.36, 0.27, 0.25)))
    for i, (c, r) in enumerate(spots):
        lumpy(bm, Vector(c), r, i * 3 + 1, 0.1, 0, Matrix.Rotation(rng.uniform(-0.6, 0.6), 3, "Z"))
        for k in range(5):  # eyes: little dark dimples
            d = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-0.2, 1))).normalized()
            p = Vector(c) + Vector((d.x * r[0], d.y * r[1], d.z * r[2])) * 0.97
            ellipsoid(bm, p, (0.025, 0.025, 0.012), d.to_track_quat("Z", "Y").to_matrix(), 1, 8, 4)
            if seed_potato and k < 2:  # pale sprouts reaching up
                tube(bm, p, p + d * 0.16 + Vector((0, 0, 0.08)), 0.018, 6, 0.01, 2)
    make_object("Potatoes", bm, mats)
    return (1.0, -1.0, 0.8)


def build_carrot():
    s = Nodes("Carrot")
    rings = s.step(s.math("SINE", s.math("MULTIPLY", s.xyz()[2], 90.0)), 0.85, 0.1)
    col = s.mix(s.math("MULTIPLY", rings, 0.35), (0.95, 0.5, 0.14), (0.6, 0.28, 0.08))
    s.bump(rings, 0.25)
    carrot = s.finish(col, 0.55)
    leaf = veg_material("Leaf", (0.36, 0.62, 0.22), (0.18, 0.36, 0.12), 20.0, 0.2, 0.6)
    twine = Nodes("Twine").finish((0.5, 0.34, 0.2), 0.9)
    bm = bmesh.new()
    rng = random.Random(3)
    for i, a in enumerate((-0.35, 0.0, 0.35)):
        top = Vector((math.sin(a) * 0.12, 0.0, 0.0))
        tip = Vector((math.sin(a) * 0.55, rng.uniform(-0.08, 0.08), -1.0))
        segs = 10
        for k in range(segs):  # a taper, a little knobbly
            t0, t1 = k / segs, (k + 1) / segs
            r0 = 0.11 * (1 - t0) ** 0.8 + 0.006
            r1 = 0.11 * (1 - t1) ** 0.8 + 0.006
            tube(bm, top.lerp(tip, t0), top.lerp(tip, t1), r0, 16, r1, 0, caps=(k in (0, segs - 1)))
        for j in range(7):  # feathery tops: thin stems fanning up
            b = (j - 3) * 0.2 + a * 0.5
            end = top + Vector((math.sin(b) * 0.35, rng.uniform(-0.1, 0.1), 0.55 + rng.uniform(0, 0.2)))
            tube(bm, top, end, 0.012, 5, 0.006, 1)
            for q in range(4):
                p = top.lerp(end, 0.45 + q * 0.15)
                ellipsoid(bm, p, (0.05, 0.02, 0.025), Matrix.Rotation(b + q, 3, "Y"), 1, 6, 4)
    geom = bmesh.ops.create_cone(bm, cap_ends=False, segments=20, radius1=0.15, radius2=0.15, depth=0.05)
    for f in {f for v in geom["verts"] for f in v.link_faces}:
        f.material_index = 2
    obj = make_object("Carrots", bm, [carrot, leaf, twine])
    obj.matrix_world = Matrix.Rotation(math.radians(-60), 4, "Y")
    return (0.3, -1.0, 0.5)


SEEDS = {  # sack colour, seed colour, seed size
    "wheat_seed": ((0.72, 0.6, 0.42), (0.86, 0.66, 0.3), (0.035, 0.022, 0.022)),
    "barley_seed": ((0.66, 0.6, 0.44), (0.88, 0.8, 0.5), (0.04, 0.022, 0.022)),
    "carrot_seed": ((0.62, 0.52, 0.4), (0.45, 0.32, 0.18), (0.022, 0.014, 0.01)),
}


def build_seed(kind):
    sack_c, seed_c, seed_r = SEEDS[kind]
    s = Nodes("Sack")
    weave = s.math("MULTIPLY", s.wave(110.0, "BANDS", "X"), s.wave(110.0, "BANDS", "Z"))
    col = s.mix(s.math("MULTIPLY", weave, 0.55), sack_c, (0.36, 0.27, 0.17))
    col = s.mix(s.math("MULTIPLY", s.noise(5.0), 0.5), col, (0.5, 0.4, 0.28))
    s.bump(weave, 0.6, 0.01)
    sack = s.finish(col, 0.95)
    seed = veg_material("Seed", seed_c, tuple(c * 0.6 for c in seed_c), 30.0, 0.3, 0.5)
    twine = Nodes("Twine").finish((0.45, 0.3, 0.18), 0.9)
    bm = bmesh.new()
    lumpy(bm, Vector((0, 0, 0.26)), (0.4, 0.37, 0.27), 7, 0.14, 0)  # the sack's belly, slumped and wide
    tube(bm, (0, 0, 0.42), (0, 0, 0.6), 0.24, 20, 0.085, 0, caps=False)  # drawn in to the neck
    tube(bm, (0, 0, 0.6), (0, 0, 0.76), 0.085, 20, 0.19, 0, caps=False)  # the cloth flaring out above the tie
    tube(bm, (0, 0, 0.59), (0, 0, 0.635), 0.1, 20, 0.1, 2)  # the tie
    ellipsoid(bm, Vector((0, 0, 0.74)), (0.16, 0.16, 0.035), Matrix(), 1, 16, 6)  # seed showing at the top
    rng = random.Random(2)
    for i in range(40):  # a little heap spilled in front, against the sack
        a = rng.gauss(-1.0, 0.45)
        r = rng.uniform(0.3, 0.52)
        h = seed_r[2] + max(0.0, 0.08 - (r - 0.3) * 0.35) * rng.random()
        ellipsoid(bm, Vector((math.cos(a) * r, math.sin(a) * r, h)), tuple(x * 1.3 for x in seed_r),
                  Matrix.Rotation(rng.uniform(0, 6.3), 3, "Z"), 1, 8, 5)
    make_object("Seed", bm, [sack, seed, twine])
    return (1.0, -1.0, 0.7)


# --- fish ----------------------------------------------------------------------------------

# length, depth (height), width, back, side, belly, fin, markings, marking colour, sail dorsal
FISH = {
    "perch": (1.0, 0.36, 0.16, (0.28, 0.38, 0.16), (0.68, 0.72, 0.36), (0.96, 0.92, 0.78), (0.92, 0.42, 0.2),
              "bars", (0.16, 0.2, 0.1), False),
    "trout": (1.0, 0.27, 0.14, (0.33, 0.4, 0.26), (0.8, 0.8, 0.72), (0.96, 0.94, 0.88), (0.6, 0.55, 0.42),
              "stripe", (0.92, 0.46, 0.5), False),
    "pike": (1.0, 0.2, 0.12, (0.2, 0.3, 0.14), (0.46, 0.56, 0.26), (0.92, 0.9, 0.76), (0.55, 0.45, 0.25),
             "pale_spots", (0.88, 0.88, 0.58), False),
    "char": (1.0, 0.27, 0.14, (0.24, 0.3, 0.33), (0.46, 0.5, 0.5), (0.96, 0.42, 0.24), (0.95, 0.4, 0.25),
             "pale_spots", (0.98, 0.84, 0.74), False),
    "grayling": (1.0, 0.26, 0.13, (0.3, 0.32, 0.38), (0.66, 0.69, 0.74), (0.93, 0.91, 0.89), (0.5, 0.36, 0.55),
                 "dark_spots", (0.12, 0.12, 0.14), True),
    "salmon": (1.0, 0.27, 0.15, (0.3, 0.42, 0.5), (0.84, 0.87, 0.9), (0.97, 0.97, 0.97), (0.45, 0.5, 0.55),
               "dark_spots", (0.1, 0.1, 0.12), False),
}


def fish_material(kind):
    length, depth, _, back, side, belly, _, mark, mark_c, _ = FISH[kind]
    s = Nodes("Fish_" + kind)
    x, y, z = s.xyz()
    zn = s.math("DIVIDE", z, depth / 2)  # -1 belly .. 1 back
    colour = s.ramp(s.math("ADD", s.math("MULTIPLY", zn, 0.5), 0.5),
                    [(0.18, belly), (0.45, side), (0.62, side), (0.85, back)])
    upper = s.step(zn, -0.05, 0.25)
    if mark == "bars":
        bars = s.step(s.math("SINE", s.math("MULTIPLY", x, 26.0)), 0.35, 0.15)
        colour = s.mix(s.math("MULTIPLY", s.math("MULTIPLY", bars, upper), 0.85), colour, mark_c)
    elif mark == "stripe":
        band = s.math("SUBTRACT", 1.0, s.step(s.math("ABSOLUTE", s.math("SUBTRACT", zn, -0.05)), 0.17, 0.08))
        colour = s.mix(s.math("MULTIPLY", band, 0.75), colour, mark_c)
        spots = s.math("SUBTRACT", 1.0, s.step(s.voronoi(28.0), 0.13, 0.02))
        colour = s.mix(s.math("MULTIPLY", spots, upper), colour, (0.12, 0.12, 0.1))
    else:
        spots = s.math("SUBTRACT", 1.0, s.step(s.voronoi(18.0 if mark == "pale_spots" else 24.0),
                                                0.16 if mark == "pale_spots" else 0.12, 0.02))
        colour = s.mix(s.math("MULTIPLY", spots, upper), colour, mark_c)
    # the gill cover's edge: a dark curve behind the head
    gill_x = length / 2 - 0.2
    curve = s.math("ADD", s.math("SUBTRACT", x, gill_x), s.math("MULTIPLY", s.math("MULTIPLY", zn, zn), 0.05))
    gill = s.math("SUBTRACT", 1.0, s.step(s.math("ABSOLUTE", curve), 0.007, 0.004))
    colour = s.mix(s.math("MULTIPLY", gill, 0.55), colour, (0.1, 0.08, 0.06))
    # a wet sheen in the scales
    scales = s.voronoi(110.0, "DISTANCE_TO_EDGE", s.scaled(1.0, 1.0, 1.6))
    s.bump(s.step(scales, 0.05, 0.05), 0.12, 0.01)
    return s.finish(colour, 0.32, spec=0.75, coat=0.35)


def fin_material(kind):
    fin = FISH[kind][6]
    s = Nodes("Fin_" + kind)
    rays = s.step(s.math("SINE", s.math("MULTIPLY", s.math("ARCTANGENT", s.xyz()[0]), 160.0)), 0.6, 0.3)
    colour = s.mix(s.math("MULTIPLY", rays, 0.35), fin, (0.2, 0.15, 0.12))
    return s.finish(colour, 0.5)


def fin(bm, points, thickness, mat):
    """A flat fin from an outline in the XZ plane (y = 0), given a little thickness."""
    front = [bm.verts.new((p[0], -thickness, p[1])) for p in points]
    back = [bm.verts.new((p[0], thickness, p[1])) for p in points]
    bm.faces.new(front).material_index = mat
    bm.faces.new(list(reversed(back))).material_index = mat
    for i in range(len(points)):
        j = (i + 1) % len(points)
        bm.faces.new((front[i], front[j], back[j], back[i])).material_index = mat


def build_fish(kind):
    length, depth, width, *_, sail = FISH[kind]
    mats = [fish_material(kind), fin_material(kind), Nodes("Eye").finish((0.03, 0.03, 0.03), 0.05, coat=1.0),
            Nodes("Iris").finish((0.9, 0.78, 0.4), 0.3)]
    bm = bmesh.new()
    # the body: ellipse sections along X, nose at +X
    n_len, n_round = 40, 28
    sections = []
    for i in range(n_len + 1):
        u = i / n_len  # 0 tail stalk .. 1 nose
        # deepest a little ahead of the middle, a slim tail stalk, a blunt head
        prof = 0.13 + 0.87 * math.sin(math.pi * (0.03 + 0.9 * u) ** 1.25) ** 0.65
        if u > 0.9:  # a rounded head, not a needle
            prof *= math.sqrt(max(0.0, 1.0 - ((u - 0.9) / 0.1) ** 2)) * 0.7 + 0.3
        h, w = depth / 2 * prof, width / 2 * prof
        x = -length / 2 + length * u
        zc = 0.03 * depth * math.sin(math.pi * u)  # back arched a little more than the belly
        ring = []
        for k in range(n_round):
            t = 2 * math.pi * k / n_round
            ring.append(bm.verts.new((x, math.sin(t) * w, zc + math.cos(t) * h)))
        sections.append(ring)
    for i in range(n_len):
        for k in range(n_round):
            m = (k + 1) % n_round
            bm.faces.new((sections[i][k], sections[i][m], sections[i + 1][m], sections[i + 1][k]))
    tail_x = -length / 2
    nose = bm.verts.new((length / 2 + 0.01, 0, 0))
    for k in range(n_round):
        m = (k + 1) % n_round
        bm.faces.new((sections[-1][k], sections[-1][m], nose))
    end = bm.verts.new((tail_x, 0, 0))
    for k in range(n_round):
        m = (k + 1) % n_round
        bm.faces.new((sections[0][m], sections[0][k], end))
    h = depth / 2
    # tail: a forked fan
    fin(bm, [(tail_x + 0.04, 0.05 * h), (tail_x - 0.2, 0.95 * h), (tail_x - 0.15, 0.2 * h), (tail_x - 0.1, 0),
             (tail_x - 0.15, -0.2 * h), (tail_x - 0.2, -0.95 * h), (tail_x + 0.04, -0.05 * h)], 0.006, 1)
    # dorsal (a tall sail on the grayling)
    if sail:
        fin(bm, [(-0.05, 0.75 * h), (-0.08, 2.1 * h), (0.12, 1.9 * h), (0.25, 0.85 * h)], 0.005, 1)
    else:
        fin(bm, [(-0.08, 0.8 * h), (-0.02, 1.5 * h), (0.14, 1.25 * h), (0.18, 0.85 * h)], 0.005, 1)
    fin(bm, [(-0.3, 0.45 * h), (-0.33, 0.85 * h), (-0.25, 0.5 * h)], 0.004, 1)  # little back dorsal
    fin(bm, [(-0.18, -0.75 * h), (-0.23, -1.25 * h), (-0.08, -0.8 * h)], 0.005, 1)  # anal
    # the eye
    eye_x = length / 2 - 0.11
    ellipsoid(bm, Vector((eye_x, width / 2 * 0.62, 0.18 * h)), (0.03, 0.02, 0.03), Matrix(), 3, 14, 8)
    ellipsoid(bm, Vector((eye_x + 0.002, width / 2 * 0.62 + 0.012, 0.18 * h)), (0.019, 0.012, 0.019),
              Matrix(), 2, 12, 8)
    obj = make_object("Fish", bm, mats)
    # pectoral fin, its own object so it can stick out at an angle
    pb = bmesh.new()
    fin(pb, [(0, 0), (-0.14, -0.08), (-0.12, 0.0)], 0.004, 0)
    pec = make_object("Pectoral", pb, [mats[1]])
    pec.matrix_world = (Matrix.Translation((length / 2 - 0.2, width / 2 * 0.8, -0.35 * h))
                        @ Matrix.Rotation(math.radians(-35), 4, "X"))
    obj.matrix_world = Matrix.Rotation(math.radians(8), 4, "Y")  # nose up a touch, lively
    pec.matrix_world = obj.matrix_world @ pec.matrix_world
    return (0.35, 1.0, 0.35)


# --- scene ---------------------------------------------------------------------------------

def add_light(scene, name, energy, colour, direction, angle):
    data = bpy.data.lights.new(name, "SUN")
    data.energy = energy
    data.color = colour
    data.angle = math.radians(angle)
    obj = bpy.data.objects.new(name, data)
    scene.collection.objects.link(obj)
    d = Vector(direction).normalized()
    obj.location = d * 10
    obj.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()


def setup_scene():
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = SIZE
    scene.render.resolution_y = SIZE
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Base Contrast"
    scene.eevee.taa_render_samples = 64
    world = bpy.data.worlds.new("World")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.6, 0.64, 0.72, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.45
    scene.world = world
    add_light(scene, "Key", 4.0, (1.0, 0.88, 0.72), (0.5, -1.0, 1.4), 10)
    add_light(scene, "Fill", 1.2, (0.72, 0.82, 1.0), (1.0, 0.7, 0.25), 30)
    add_light(scene, "Rim", 3.5, (1.0, 0.95, 0.85), (-0.7, 1.0, 0.9), 5)
    return scene


def frame(scene, view):
    meshes = [o for o in scene.objects if o.type == "MESH"]
    bpy.context.view_layer.update()
    corners = [o.matrix_world @ v.co for o in meshes for v in o.data.vertices]
    direction = Vector(view).normalized()
    rot = (-direction).to_track_quat("-Z", "Y")
    right, up = rot @ Vector((1, 0, 0)), rot @ Vector((0, 1, 0))
    xs = [c.dot(right) for c in corners]
    ys = [c.dot(up) for c in corners]
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = max(max(xs) - min(xs), max(ys) - min(ys)) * 1.12
    cam = bpy.data.objects.new("Cam", cam_data)
    scene.collection.objects.link(cam)
    centre = right * (max(xs) + min(xs)) / 2 + up * (max(ys) + min(ys)) / 2
    cam.location = centre + direction * 20
    cam.rotation_euler = rot.to_euler()
    cam_data.clip_end = 100
    scene.camera = cam


BUILDERS = {}
for _k in WOODS:
    BUILDERS[_k] = (lambda k: lambda: build_logs(k))(_k)
for _k in ORES:
    BUILDERS[_k] = (lambda k: lambda: build_ore(k))(_k)
BUILDERS["crystal"] = build_crystal
for _k in GRAINS:
    BUILDERS[_k] = (lambda k: lambda: build_grain(k))(_k)
for _k in FISH:
    BUILDERS[_k] = (lambda k: lambda: build_fish(k))(_k)
BUILDERS["carrot"] = build_carrot
BUILDERS["potato"] = build_potato
BUILDERS["seed_potato"] = lambda: build_potato(True)
for _k in SEEDS:
    BUILDERS[_k] = (lambda k: lambda: build_seed(k))(_k)


def render(item_id):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = setup_scene()
    view = BUILDERS[item_id]()
    frame(scene, view)
    base = os.path.abspath(os.path.join(OUT, item_id))
    scene.render.filepath = base + ".beauty.png"
    bpy.ops.render.render(write_still=True)
    # the flat colour: no light, each material's base colour as emission
    for light in [o for o in scene.objects if o.type == "LIGHT"]:
        bpy.data.objects.remove(light)
    scene.world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.0
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    for mat in bpy.data.materials:
        if not mat.use_nodes or not mat.node_tree.nodes.get("Principled BSDF"):
            continue
        nodes, links = mat.node_tree.nodes, mat.node_tree.links
        base_in = nodes["Principled BSDF"].inputs["Base Color"]
        emit = nodes.new("ShaderNodeEmission")
        if base_in.links:
            links.new(base_in.links[0].from_socket, emit.inputs["Color"])
        else:
            emit.inputs["Color"].default_value = base_in.default_value
        links.new(emit.outputs["Emission"], nodes["Material Output"].inputs["Surface"])
    scene.render.filepath = base + ".albedo.png"
    bpy.ops.render.render(write_still=True)
    print("rendered", base)


os.makedirs(OUT, exist_ok=True)
for item_id in BUILDERS:
    if not ONLY or item_id in ONLY:
        render(item_id)
