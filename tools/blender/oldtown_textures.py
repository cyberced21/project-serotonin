"""The old town's textures (plans/old-town.md, phase 3), into art/oldtown/.

  python tools/blender/oldtown_textures.py SOURCES_DIR     the photo ones (Poly Haven, CC0), and the wear map
  blender -b -P tools/blender/oldtown_textures.py          the plant cards (ours)

wear.png holds four seamless noises, each evened out so a threshold t covers a share t of the wall:
R broad patches, G ragged edges, B fine grain, A long streaks.
"""
import math, os, random, sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "art", "oldtown")
PHOTOS = {"rubble": "byzantine_stone_wall", "roof": "clay_roof_tiles_02", "limestone": "medieval_wall_01", "paving": "patterned_cobblestone"}


def photos(src):
    import numpy as np
    from PIL import Image
    for name, tex in PHOTOS.items():
        for kind, suffix in (("Diffuse", "albedo"), ("nor_gl", "normal")):
            im = Image.open(os.path.join(src, tex, kind + ".jpg")).convert("RGB").resize((1024, 1024), Image.LANCZOS)
            im.save(os.path.join(OUT, "%s_%s.jpg" % (name, suffix)), quality=88)
    n = 512
    fx, fy = np.meshgrid(np.fft.fftfreq(n) * n, np.fft.fftfreq(n) * n)
    rng = np.random.default_rng(11)

    def noise(lo, slope, stretch=1.0):
        r = np.hypot(fx * stretch, fy / stretch)
        amp = np.where(r < lo, 0, 1 / np.maximum(r, 1e-6) ** slope)
        v = np.fft.ifft2(np.fft.fft2(rng.normal(size=(n, n))) * amp).real
        rank = np.empty(n * n)
        rank[np.argsort(v.ravel())] = np.arange(n * n) / (n * n)  # (evened out: a uniform spread)
        return (rank.reshape(n, n) * 255.99).astype("u1")

    Image.fromarray(np.dstack([noise(4, 1.9), noise(12, 1.5), noise(40, 1.0), noise(6, 1.5, 0.3)]), "RGBA").save(os.path.join(OUT, "wear.png"))


def cards():
    """A 2 x 2 sheet of plant clumps: ivy, red geraniums / purple and pink, dry stalks."""
    import bpy
    from mathutils import Vector
    rnd = random.Random(4)
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    vs, fs, cs = [], [], []

    def poly(p, c):
        i = len(vs)
        vs.extend(tuple(q) for q in p)
        fs.append(tuple(range(i, i + len(p))))
        cs.append(c)

    def frame(d):
        u = d.cross(Vector((0, 0, 1)))
        u = u.normalized() if u.length > .01 else Vector((1, 0, 0))
        return u, d.cross(u)

    def leaf(p, d, s, base):
        u, v = frame(d)
        t = rnd.uniform(0, 6.3)
        a = u * math.cos(t) + v * math.sin(t)
        c = d.cross(a)
        k = rnd.uniform(.55, 1.35)
        g = tuple(x * k * w for x, w in zip(base, (rnd.uniform(.8, 1.4), 1, rnd.uniform(.6, 1.1))))
        out = [(-1, 0), (-.55, .5), (.1, .52), (.65, .28), (1.05, 0), (.65, -.28), (.1, -.52), (-.55, -.5)]
        mid = p - a * s, p + a * s * 1.05
        for side in (out[:5], [out[0]] + out[:3:-1]):
            poly([p + a * s * x + c * s * y + d * s * abs(y) * .35 for x, y in side], g if side is not out else g)

    def flower(p, d, col, s):
        u, v = frame(d)
        k = rnd.uniform(.8, 1.15)
        for r, h, n in ((1., .0, 5), (.62, .25, 4)):
            for i in range(n):
                t = 6.283 * i / n + h
                q = u * math.cos(t) + v * math.sin(t)
                w = d.cross(q) * s * .46 * r
                shade = k * rnd.uniform(.85, 1.1)
                poly([p + d * s * h * .5, p + q * s * .45 * r + w + d * s * h, p + q * s * .8 * r + w * .6 + d * s * (.12 + h),
                      p + q * s * .8 * r - w * .6 + d * s * (.12 + h), p + q * s * .45 * r - w + d * s * h], tuple(c * shade for c in col))
        poly([p + (u * math.cos(i) + v * math.sin(i)) * s * .13 + d * s * .36 for i in range(6)], (.75, .5, .08))

    def clump(cx, cz, leaves, flowers, cols, base, size):
        for i in range(leaves):
            t, r = rnd.uniform(0, 6.283), math.sqrt(rnd.random()) * .80 * rnd.uniform(.75, 1.08)
            p = Vector((cx + r * math.cos(t), rnd.uniform(-.25, .25) * (1 - r), cz + r * math.sin(t)))
            leaf(p, Vector((rnd.gauss(math.cos(t) * r, .35), -1, rnd.gauss(.35 + math.sin(t) * r * .4, .35))).normalized(), size * rnd.uniform(.7, 1.25), base)
        for i in range(flowers):
            t, r = rnd.uniform(0, 6.283), math.sqrt(rnd.random()) * .74
            flower(Vector((cx + r * math.cos(t), -.32 - rnd.random() * .12, cz + r * math.sin(t))), Vector((rnd.gauss(0, .35), -1, rnd.gauss(.3, .3))).normalized(), rnd.choice(cols), size * rnd.uniform(1.0, 1.35))

    green = (.085, .19, .035)
    clump(-1, 1, 210, 0, [], green, .125)
    clump(1, 1, 170, 34, [(.62, .022, .02), (.70, .05, .04), (.62, .022, .02), (.75, .16, .05)], green, .105)
    clump(-1, -1, 170, 38, [(.30, .10, .55), (.70, .10, .24), (.42, .16, .62), (.80, .62, .66)], green, .105)
    for i in range(150):  # dry stalks
        t = rnd.uniform(-1.1, 1.1)
        a = Vector((1 + rnd.gauss(0, .16), rnd.uniform(-.2, .2), -1.85))
        b = a + Vector((math.sin(t) * .8, 0, math.cos(t))) * rnd.uniform(.5, 1.45)
        m = a.lerp(b, .55) + Vector((rnd.gauss(0, .06), 0, .06))
        k = rnd.uniform(.6, 1.3)
        c = (.30 * k, .22 * k, .11 * k)
        for p, q, w in ((a, m, .012), (m, b, .007)):
            n = Vector((q.z - p.z, 0, p.x - q.x)).normalized() * w
            poly([p - n, p + n, q + n * .7, q - n * .7], c)
        if rnd.random() < .7:
            leaf(m, Vector((rnd.gauss(0, .6), -1, rnd.gauss(0, .6))).normalized(), .07, (.26, .19, .09))
    me = bpy.data.meshes.new("cards")
    me.from_pydata(vs, [], fs)
    ca = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    for p, c in zip(me.polygons, cs):
        for li in p.loop_indices:
            ca.data[li].color = (*c, 1)
    m = bpy.data.materials.new("m")
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    vc = m.node_tree.nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "Col"
    m.node_tree.links.new(vc.outputs[0], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 1
    b.inputs["Specular IOR Level"].default_value = 0
    me.materials.append(m)
    bpy.context.scene.collection.objects.link(bpy.data.objects.new("cards", me))
    s = bpy.context.scene
    s.render.engine = "CYCLES"
    s.cycles.device = "CPU"
    s.cycles.samples = 48
    s.render.film_transparent = True
    s.view_settings.view_transform = "Standard"
    w = bpy.data.worlds.new("w")
    s.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (1, 1, 1, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 1.15
    c = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    s.collection.objects.link(c)
    s.camera = c
    c.data.type = "ORTHO"
    c.data.ortho_scale = 4
    c.location = (0, -10, 0)
    c.rotation_euler = (math.pi / 2, 0, 0)
    s.render.resolution_x = s.render.resolution_y = 1024
    s.render.image_settings.color_mode = "RGBA"
    s.render.filepath = os.path.join(OUT, "plants.png")
    bpy.ops.render.render(write_still=True)


def bleed():
    """The colour under the cards' clear parts, so far-off (shrunk) cards get no dark edges."""
    import numpy as np
    from PIL import Image
    p = os.path.join(OUT, "plants.png")
    a = np.asarray(Image.open(p).convert("RGBA")).astype("f4") / 255
    rgb, al = a[..., :3] * (a[..., 3:] > .5), (a[..., 3:] > .5).astype("f4")
    for s in (2, 4, 8, 16, 32, 64):
        for ax in (0, 1):
            k = lambda v: sum(np.roll(v, d, ax) for d in (-s, -s // 2, 0, s // 2, s))
            m, w = k(rgb), k(al)
            fill = (al == 0) & (w > 0)
            rgb = np.where(fill, m / np.maximum(w, 1e-6), rgb)
            al = np.where(fill, 1, al)
    Image.fromarray((np.dstack([rgb, a[..., 3:]]) * 255).clip(0, 255).astype("u1"), "RGBA").save(p)


if __name__ == "__main__":
    try:
        import bpy
        cards()
    except ImportError:
        bleed() if sys.argv[1] == "bleed" else photos(sys.argv[1])
