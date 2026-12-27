"""The village's people (plans/old-town.md, phase 4): one skeleton, each with their own face, build
and clothes, in one baked texture apiece. Look B, softened: heads a tenth bigger, larger eyes,
smoother skin.

  python tools/blender/people_kit.py skins                       softens the skin photos (needs PIL)
  blender -b -P tools/blender/people_kit.py -- NAME [--still OUT.png]   makes models/people/NAME.glb

Bodies come from MPFB (MakeHuman's Blender add-on) and its CC0 assets, in SRC; `asset` refuses any that
isn't marked CC0 (some community ones are AGPL or CC BY). Clothes are cut from the body's own helper
shapes, so they fit whoever wears them. Every person's bones rest at the same angles (CANON), so
tools/blender/people_clips.py's animations fit them all; only the lengths differ.
"""
import glob, json, math, os, random, sys

SRC = os.environ.get("OLDTOWN_SRC", "E:/Godot/downloads/oldtown-pick")
DATA = SRC + "/mh/data"
WORK = SRC + "/work"
REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = REPO + "/models/people"
CANON = WORK + "/canon.json"

F, M = "middleage_caucasian_female", "middleage_caucasian_male"
PEOPLE = {
    # Greta, the smith: strong, straight-backed, a leather apron over a rolled-up linen shirt
    "greta": dict(sex="f", macro=dict(gender=.12, age=.6, muscle=.78, weight=.52, proportions=.62, height=.62, cupsize=.45, firmness=.6),
        face={"chin/chin-width-incr": .35, "chin/chin-bones-incr": .3, "cheek/*-cheek-bones-incr": .45, "nose/nose-hump-incr": .3,
              "mouth/mouth-angles-up": .8, "head/head-square": .25, "eyes/*-eye-height2-incr": .2},
        skin=F, warm=(205, 140, 105), hair="ponytail01", hair_col=(.23, .085, .035), brows="eyebrow009", eyes="brown",
        shoes="culturalibre_male_boots", shoe_col=(.10, .05, .028)),
    # Rosa, the baker: round and short, a long skirt, bodice and apron, a kerchief over her bun
    "rosa": dict(sex="f", macro=dict(gender=.03, age=.63, muscle=.42, weight=.74, proportions=.5, height=.40, cupsize=.62, firmness=.5),
        face={"head/head-round": .5, "cheek/*-cheek-volume-incr": .6, "mouth/mouth-angles-up": 1., "mouth/mouth-dimples-in": .4,
              "nose/nose-point-up": .3, "nose/nose-scale-horiz-incr": .15, "chin/chin-height-decr": .25, "eyes/*-eye-height2-incr": .25},
        skin=F, warm=(228, 165, 132), hair="ponytail01", bun=True, hair_col=(.12, .055, .03), brows="eyebrow009", eyes="brownlight", low=True,
        shoes="toigo_mj_cloth_shoes", shoe_col=(.10, .05, .028)),
    # Bram, the woodcutter: big, a full brown beard, a green wool cap and a waistcoat
    "bram": dict(sex="m", macro=dict(gender=.97, age=.62, muscle=.80, weight=.66, proportions=.6, height=.66, cupsize=.5, firmness=.5),
        face={"head/head-square": .35, "nose/nose-scale-horiz-incr": .45, "nose/nose-volume-incr": .3, "cheek/*-cheek-volume-incr": .3,
              "mouth/mouth-angles-up": .8, "eyes/*-eye-height2-incr": .15, "forehead/forehead-scale-vert-decr": .2},
        skin=M, warm=(214, 148, 116), hair="short02", hair_col=(.20, .095, .04), brows="eyebrow009", eyes="green", beard="full", hat=.055,
        shoes="culturalibre_male_boots", shoe_col=(.13, .075, .04)),
    # Mayor Hartwell: portly and pleased, plum tailcoat, gold sash, a tall hat and a grey moustache
    "hartwell": dict(sex="m", macro=dict(gender=.95, age=.76, muscle=.42, weight=.80, proportions=.42, height=.52, cupsize=.5, firmness=.5),
        face={"head/head-round": .45, "cheek/*-cheek-volume-incr": .55, "nose/nose-volume-incr": .5, "nose/nose-scale-horiz-incr": .3, "mouth/mouth-angles-up": .8,
              "chin/chin-height-decr": .2, "eyes/*-eye-height2-incr": .1},
        skin=M, warm=(224, 146, 122), hair="short04", hair_col=(.36, .34, .32), brows="eyebrow009", eyes="blue", beard="moustache", hat=.052,
        shoes="toigo_ankle_boots_male", shoe_col=(.035, .028, .026)),
    # Ollie, the fisher: young, long and lean, blue overalls and a wide straw hat
    "ollie": dict(sex="m", macro=dict(gender=.90, age=.50, muscle=.52, weight=.40, proportions=.62, height=.63, cupsize=.5, firmness=.5),
        face={"head/head-oval": .3, "nose/nose-scale-vert-incr": .2, "nose/nose-point-up": .25, "mouth/mouth-angles-up": 1., "mouth/mouth-scale-horiz-incr": .25,
              "ears/*-ear-wing-incr": .5, "eyes/*-eye-height2-incr": .25},
        skin="young_caucasian_male", warm=(216, 148, 112), hair="short02", hair_col=(.36, .20, .075), brows="eyebrow009", eyes="blue", hat=.048,
        shoes="culturalibre_male_boots", shoe_col=(.12, .075, .04)),
    # Edda, the prospector: wiry, weathered, a greying braid under a leather helmet with a lamp
    "edda": dict(sex="f", macro=dict(gender=.10, age=.84, muscle=.60, weight=.42, proportions=.5, height=.46, cupsize=.40, firmness=.4),
        face={"head/head-diamond": .3, "cheek/*-cheek-bones-incr": .55, "nose/nose-hump-incr": .45, "nose/nose-scale-vert-incr": .15, "mouth/mouth-angles-up": .7,
              "chin/chin-prominent-incr": .25, "eyes/*-eye-height2-incr": .1},
        skin="old_caucasian_female", warm=(200, 134, 100), hair="braid01", hair_col=(.27, .23, .19), brows="eyebrow009", eyes="grey", hat=.050,
        shoes="culturalibre_male_boots", shoe_col=(.085, .05, .032)),
    # Maud, who keeps the tavern: broad and merry, sleeves up, a cloth over her shoulder
    "maud": dict(sex="f", macro=dict(gender=.08, age=.68, muscle=.62, weight=.70, proportions=.5, height=.58, cupsize=.60, firmness=.45),
        face={"head/head-square": .25, "head/head-round": .2, "cheek/*-cheek-volume-incr": .45, "mouth/mouth-angles-up": 1., "mouth/mouth-scale-horiz-incr": .3,
              "nose/nose-volume-incr": .25, "eyes/*-eye-height2-incr": .2},
        skin=F, warm=(226, 152, 122), hair="ponytail01", bun=True, hair_col=(.15, .05, .03), brows="eyebrow009", eyes="bluegreen", low=True,
        shoes="toigo_mj_cloth_shoes", shoe_col=(.07, .04, .026)),
    # Old Rowan, the shepherd: thin and stooped, white hair and a long white beard, a fleece over his tunic
    "rowan": dict(sex="m", macro=dict(gender=.92, age=.95, muscle=.42, weight=.42, proportions=.5, height=.54, cupsize=.5, firmness=.5),
        face={"head/head-oval": .3, "nose/nose-volume-incr": .3, "nose/nose-hump-incr": .3, "mouth/mouth-angles-up": .7, "cheek/*-cheek-bones-incr": .3,
              "eyes/*-eye-height2-incr": .05},
        skin="old_caucasian_male", warm=(214, 150, 122), hair="short04", hair_col=(.60, .57, .52), brows="eyebrow009", eyes="lightblue", beard="long", brow=1.1,
        shoes="culturalibre_male_boots", shoe_col=(.10, .06, .036)),
    # The trader, who drives over the pass: tall, weathered, a wide felt hat, a long travelling coat
    "trader": dict(sex="f", macro=dict(gender=.06, age=.66, muscle=.60, weight=.48, proportions=.55, height=.62, cupsize=.50, firmness=.5),
        face={"head/head-oval": .3, "cheek/*-cheek-bones-incr": .4, "nose/nose-hump-incr": .25, "mouth/mouth-angles-up": 1., "mouth/mouth-scale-horiz-incr": .2, "eyes/*-eye-height2-incr": .2},
        skin=F, warm=(196, 128, 94), hair="braid01", hair_col=(.085, .045, .028), brows="eyebrow009", eyes="green", hat=.050, light=.6,
        shoes="culturalibre_male_boots", shoe_col=(.09, .05, .03)),
    # The stallkeeper you barter with: brisk and rosy, a green apron, a yellow headscarf
    "keeper": dict(sex="f", macro=dict(gender=.05, age=.58, muscle=.46, weight=.60, proportions=.5, height=.46, cupsize=.58, firmness=.5),
        face={"head/head-round": .35, "cheek/*-cheek-volume-incr": .45, "mouth/mouth-angles-up": 1., "nose/nose-point-up": .25, "eyes/*-eye-height2-incr": .25},
        skin=F, warm=(226, 158, 124), hair="ponytail01", bun=True, hair_col=(.26, .12, .045), brows="eyebrow009", eyes="brown", low=True, light=.6,
        shoes="toigo_mj_cloth_shoes", shoe_col=(.10, .05, .028)),
    # The carter: stout, bearded, a cap and a leather apron over his shirt
    "carter": dict(sex="m", macro=dict(gender=.95, age=.72, muscle=.60, weight=.70, proportions=.5, height=.50, cupsize=.5, firmness=.5),
        face={"head/head-round": .3, "nose/nose-volume-incr": .5, "cheek/*-cheek-volume-incr": .4, "mouth/mouth-angles-up": .9, "eyes/*-eye-height2-incr": .1},
        skin=M, warm=(216, 146, 116), hair="short02", hair_col=(.17, .13, .10), brows="eyebrow009", eyes="brown", beard="full", hat=.055, light=.6,
        shoes="culturalibre_male_boots", shoe_col=(.10, .06, .035)),
}
# The townsfolk (the crowd): lighter, half the picture, their clothes and hair baked pale and coloured in the
# game (shaders/townsfolk.gdshader: `tint` says which cloth takes which colour), so a few make a crowd.
def _town(sex, age, weight, height, hair, warm, skin, **more):
    f = sex == "f"
    return dict(dict(sex=sex, macro=dict(gender=.05 if f else .95, age=age, muscle=.5, weight=weight, proportions=.5, height=height, cupsize=.52, firmness=.5),
        face={"mouth/mouth-angles-up": .8, "eyes/*-eye-height2-incr": .2}, skin=skin, warm=warm, hair=hair, hair_col=(.40, .30, .22), brows="eyebrow009", eyes="brown",
        light=.30, town=True, low=f, shoes="toigo_mj_cloth_shoes" if f else "culturalibre_male_boots", shoe_col=(.09, .05, .03)), **more)


PEOPLE.update({
    "town_lucia": _town("f", .50, .45, .54, "ponytail01", (222, 156, 124), "young_caucasian_female", bun=True),
    "town_nonna": _town("f", .90, .66, .32, "ponytail01", (216, 158, 132), "old_caucasian_female", bun=True, face={"nose/nose-volume-incr": .35, "mouth/mouth-angles-up": .8, "head/head-round": .4}),
    "town_vera": _town("f", .64, .72, .46, "ponytail01", (212, 144, 112), F, bun=True, face={"head/head-round": .5, "cheek/*-cheek-volume-incr": .4, "mouth/mouth-angles-up": 1.}),
    "town_dina": _town("f", .56, .50, .60, "ponytail01", (190, 128, 94), F, hat=.050, face={"head/head-diamond": .3, "mouth/mouth-angles-up": .9, "nose/nose-scale-vert-incr": .15}),
    "town_beppe": _town("m", .92, .60, .42, "short04", (218, 154, 126), "old_caucasian_male", hat=.055, beard="moustache", face={"nose/nose-volume-incr": .5, "head/head-round": .3, "mouth/mouth-angles-up": .8}),
    "town_nico": _town("m", .50, .44, .64, "short02", (212, 146, 112), "young_caucasian_male", face={"head/head-oval": .3, "mouth/mouth-angles-up": 1., "ears/*-ear-wing-incr": .3}),
    "town_marco": _town("m", .68, .78, .54, "short04", (208, 138, 108), M, face={"head/head-square": .4, "cheek/*-cheek-volume-incr": .5, "mouth/mouth-angles-up": 1., "nose/nose-scale-horiz-incr": .3}),
    "town_tomas": _town("m", .72, .52, .60, "short02", (196, 126, 94), M, hat=.048, beard="full", face={"head/head-square": .2, "nose/nose-hump-incr": .3, "mouth/mouth-angles-up": .7}),
})
SOFT = {"eyes/*-eye-scale-incr": .55, "nose/nose-scale-vert-decr": .2, "mouth/mouth-scale-horiz-incr": .2, "cheek/*-cheek-volume-incr": .25}
HEAD, HAND = 1.10, 1.06
FACES = {"blink": ["eye-left-closure", "eye-right-closure"], "talk": ["mouth-open"], "smile": ["mouth-corner-puller"]}

def skins(names):
    from PIL import Image, ImageEnhance, ImageFilter
    for who, p in PEOPLE.items():
        if names and who not in names:
            continue
        f = [x for x in glob.glob(f"{DATA}/skins/{p['skin']}/*") if x.lower().endswith((".png", ".jpg")) and "norm" not in x.lower() and "spec" not in x.lower()][0]
        im = Image.open(f).convert("RGB").resize((2048, 2048))
        im = Image.blend(im, Image.new("RGB", im.size, p["warm"]), .22).filter(ImageFilter.GaussianBlur(4))
        # (the light that comes up off the valley's grass is yellow: skin has to have some blue to give back)
        cool = im.split()
        im = Image.merge("RGB", (cool[0], cool[1].point(lambda v: min(255, int(v * 1.02))), cool[2].point(lambda v: min(255, int(v * 1.09)))))
        ImageEnhance.Color(im).enhance(1.12).save(f"{WORK}/skin_{who}.jpg", quality=94)
        print("SKIN", who)


if sys.argv[1:2] == ["skins"]:
    skins(sys.argv[2:])
    sys.exit()

import bpy, bmesh
import numpy as np
from mathutils import Matrix, Quaternion, Vector, noise
from mathutils.kdtree import KDTree

sys.stdout.reconfigure(line_buffering=True)
import addon_utils
addon_utils.enable("bl_ext.user_default.mpfb", default_set=True)
from bl_ext.user_default.mpfb.services.humanservice import HumanService
from bl_ext.user_default.mpfb.services.targetservice import TargetService
TARGETS = SRC + "/addon/data/targets/"


def wipe():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)


def human(name, macro, face={}):
    """A MakeHuman body on the game skeleton: (body, rig)."""
    body = HumanService.create_human(macro_detail_dict={**macro, "race": dict(asian=0, caucasian=1, african=0)}, feet_on_ground=True)
    body.name = name
    for k, v in face.items():
        d, n = k.split("/")
        files = glob.glob(f"{TARGETS}{d}/{n}.target.gz")
        assert files, "no face shape " + k
        for f in files:
            TargetService.load_target(body, f, weight=v)
    TargetService.bake_targets(body)
    rig = HumanService.add_builtin_rig(body, "game_engine")
    rig.name = "Person"
    return body, rig


def canon():
    """The angles every skeleton rests at: an average body's (world 3x3 per bone), and its hip height."""
    if not os.path.exists(CANON):
        wipe()
        _, rig = human("canon", dict(gender=.5, age=.5, muscle=.5, weight=.5, proportions=.5, height=.5, cupsize=.5, firmness=.5))
        json.dump({"rot": {b.name: [list(r) for r in b.matrix_local.to_3x3()] for b in rig.data.bones},
                   "hips": rig.data.bones["pelvis"].head_local.z}, open(CANON, "w"))
        wipe()
    return json.load(open(CANON))


def only(o, *more):
    bpy.ops.object.select_all(action="DESELECT")
    for x in (o, *more):
        x.select_set(True)
    bpy.context.view_layer.objects.active = o


def tris(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


def smooth(t):
    t = max(0., min(1., t))
    return t * t * (3 - 2 * t)


class Person:
    def __init__(s, who):
        s.who, s.p = who, PEOPLE[who]
        s.light, s.town = s.p.get("light", 1.), s.p.get("town", False)
        s.zone = {}  # cloth's name: the colour the game gives it (1 or 2)
        s.f = s.p["sex"] == "f"
        face = dict(s.p["face"])
        for k, v in SOFT.items():
            face[k] = min(1., face.get(k, 0) + v)
        s.body, s.rig = human(who, s.p["macro"], face)
        s.gi = {g.name: g.index for g in s.body.vertex_groups}
        s.bones = {b.name: b for b in s.rig.data.bones}
        s.full = [v.co.copy() for v in s.body.data.vertices]
        s.skin_ids = [v.index for v in s.body.data.vertices if any(g.group == s.gi["body"] for g in v.groups)]
        s.face_shapes()
        Z = lambda n: s.bones[n].head_local.z
        s.hip, s.waist, s.chest, s.neck, s.knee, s.ank = Z("pelvis"), Z("spine_02") + .015, Z("spine_03"), Z("neck_01"), Z("calf_l"), Z("foot_l")
        s.headz, s.sh = Z("head"), abs(s.bones["upperarm_l"].head_local.x)
        s.top = max(s.full[i].z for i in s.skin_ids)
        s.stop = max(s.mid_all("helper-skirt"), key=lambda c: c.z).z
        s.cloth, s.alpha, s.eyes_ = [], [], []

    # --- finding things on the body
    def mid_all(s, group):
        g = s.gi[group]
        return [v.co.copy() for v in s.body.data.vertices if any(x.group == g and x.weight > .5 for x in v.groups)]

    def mark(s, joint):
        c = s.mid_all("joint-" + joint)
        return sum(c, Vector()) / len(c)

    def isarm(s, c):
        return abs(c.x) > s.sh * .98 and (c.z > s.chest - .02 or abs(c.x) > s.sh + .13) and c.z > s.hip * .9

    def torso(s, c):
        return not s.isarm(c)

    def along(s, c):
        """How far down the arm: 0 the shoulder, 1 the wrist."""
        side = "l" if c.x > 0 else "r"
        a, b, d = (s.bones[f"{x}_{side}"].head_local for x in ("upperarm", "lowerarm", "hand"))
        u, w = (b - a).length, (d - b).length
        t = (c - b).dot((d - b).normalized())
        return (u + t) / (u + w) if t > 0 else max(0., (c - a).dot((b - a).normalized()) / (u + w))

    # --- the face's movements, kept as offsets till the mesh is final
    def face_shapes(s):
        s.moves = {}
        for name, files in FACES.items():
            d = [Vector() for _ in s.full]
            for f in files:
                path = f"{TARGETS}expression/units/caucasian/{f}.target.gz"
                if not os.path.exists(path):
                    print("NO SHAPE", path)
                    continue
                TargetService.load_target(s.body, path, weight=1.)
                kb = s.body.data.shape_keys.key_blocks
                new, base = kb[-1], kb[0]
                for i in range(len(d)):
                    d[i] += new.data[i].co - base.data[i].co
                s.body.shape_key_clear()
            s.moves[name] = d
            print("SHAPE", name, round(max(x.length for x in d), 4))

    def add_shapes(s, o, joined_from):
        """Gives `o` (the finished face, brows, lashes) its movements, from the nearest skin."""
        kd = KDTree(len(s.skin_ids))
        for i in s.skin_ids:
            kd.insert(s.turned[i], i)
        kd.balance()
        near = [kd.find(v.co) for v in o.data.vertices]
        o.shape_key_add(name="Basis", from_mix=False)
        for name, d in s.moves.items():
            k = o.shape_key_add(name=name, from_mix=False)
            k.value = 0.
            for v, (_, i, dist) in zip(o.data.vertices, near):
                if v.co.z > s.neck_now and dist < .02:
                    k.data[v.index].co = v.co + s.head_turn @ d[i]

    # --- materials: colour, weave and folds, all baked at the end
    def cloth_mat(s, name, col, rough=.85, weave=600, var=.10, bump=.3, scale=9, folds=.5, worn=0.):
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        n, l = m.node_tree.nodes, m.node_tree.links
        b = n["Principled BSDF"]
        b.inputs["Roughness"].default_value = rough
        c = n.new("ShaderNodeTexCoord")
        a = n.new("ShaderNodeTexNoise")
        a.inputs["Scale"].default_value, a.inputs["Detail"].default_value = scale, 6
        l.new(c.outputs["Object"], a.inputs["Vector"])
        r = n.new("ShaderNodeValToRGB")
        e = r.color_ramp.elements
        e[0].position, e[1].position = .3, .72
        e[0].color = (*[x * (1 - var * 2) for x in col], 1)
        e[1].color = (*[min(1, x * (1 + var)) for x in col], 1)
        l.new(a.outputs["Fac"], r.inputs["Fac"])
        l.new(r.outputs["Color"], b.inputs["Base Color"])
        w = n.new("ShaderNodeTexNoise")
        w.inputs["Scale"].default_value, w.inputs["Detail"].default_value = weave, 2
        l.new(c.outputs["Object"], w.inputs["Vector"])
        bp = n.new("ShaderNodeBump")
        bp.inputs["Strength"].default_value, bp.inputs["Distance"].default_value = bump, .002
        l.new(w.outputs["Fac"], bp.inputs["Height"])
        mp = n.new("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = (1, 1, .45)
        l.new(c.outputs["Object"], mp.inputs[0])
        cr = n.new("ShaderNodeTexNoise")
        cr.inputs["Scale"].default_value, cr.inputs["Distortion"].default_value = 22, 1.2
        l.new(mp.outputs[0], cr.inputs["Vector"])
        b2 = n.new("ShaderNodeBump")
        b2.inputs["Strength"].default_value, b2.inputs["Distance"].default_value = folds, .012
        l.new(cr.outputs["Fac"], b2.inputs["Height"])
        l.new(bp.outputs["Normal"], b2.inputs["Normal"])
        l.new(b2.outputs["Normal"], b.inputs["Normal"])
        return m

    def skin_mat(s):
        m = bpy.data.materials.new("skin")
        m.use_nodes = True
        n, l = m.node_tree.nodes, m.node_tree.links
        t = n.new("ShaderNodeTexImage")
        t.image = bpy.data.images.load(f"{WORK}/skin_{s.who}.jpg")
        l.new(t.outputs["Color"], n["Principled BSDF"].inputs["Base Color"])
        n["Principled BSDF"].inputs["Roughness"].default_value = .55
        return m

    # --- ready-made parts
    def asset(s, path, kind):
        f = glob.glob(f"{DATA}/{path}/*.mhclo")[0]
        head = open(f, encoding="utf8", errors="ignore").read(3000).lower()
        assert ("cc0" in head or "cc-0" in head) and "agpl3 (see" not in head, "not CC0: " + f
        o = HumanService.add_mhclo_asset(f, s.body, asset_type=kind, subdiv_levels=0, material_type="MAKESKIN")
        for md in list(o.modifiers):
            if md.type != "ARMATURE":
                o.modifiers.remove(md)
        return o

    def thin(s, o, target, keep=None):
        """Fewer triangles, the same shape (and the points in `keep` mostly where they are)."""
        n, target = tris(o), int(target * (s.light if target > 600 else max(s.light, .6)))  # (small things keep their shape)
        if n > target:
            d = o.modifiers.new("thin", "DECIMATE")
            d.ratio = target / n
            d.use_collapse_triangulate = True
            if keep:
                g = o.vertex_groups.new(name="_thin")
                for v in o.data.vertices:
                    g.add([v.index], .25 if v.index in keep else 1., "REPLACE")
                d.vertex_group = "_thin"
            only(o)
            while o.modifiers[0].name != d.name:
                bpy.ops.object.modifier_move_up(modifier=d.name)
            bpy.ops.object.modifier_apply(modifier=d.name)
            if keep:
                o.vertex_groups.remove(o.vertex_groups["_thin"])
        return o

    # --- clothes, cut from the helper shapes round the body
    def piece(s, name, src, cuts, mat, off, budget, sub=2, thick=.006, shape=None, fold=.006, fscale=(7, 7, 3), soft=0, weights=None, where=None):
        """The faces of helper group `src`, trimmed by each field in `cuts` (kept where > 0), stood
        `off` out from the body with folds, hemmed `thick`, thinned to `budget` triangles."""
        body = s.body
        me = body.data.copy()
        o = bpy.data.objects.new(f"{s.who}_{name}", me)
        bpy.context.collection.objects.link(o)
        for g in body.vertex_groups:
            o.vertex_groups.new(name=g.name)
        gidx = s.gi[src]
        ok = {v.index for v in me.vertices if any(g.group == gidx and g.weight > .5 for g in v.groups) and (not where or where(v.co))}
        bm = bmesh.new()
        bm.from_mesh(me)
        bm.verts.ensure_lookup_table()
        loose = lambda: bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.index not in ok], context="VERTS")
        loose()
        for _ in range(soft):
            bmesh.ops.smooth_vert(bm, verts=bm.verts, factor=.5, use_axis_x=True, use_axis_y=True, use_axis_z=False)
        bmesh.ops.subdivide_edges(bm, edges=bm.edges, cuts=sub, use_grid_fill=True, smooth=.35)
        if cuts:
            bmesh.ops.triangulate(bm, faces=bm.faces)
        for f in cuts:
            s.cut(bm, f)
        bm.normal_update()
        seed = Vector((sum(map(ord, name)) % 97, 3, 7))
        mv = []
        for v in bm.verts:
            c = v.co
            q = Vector((c.x * fscale[0], c.y * fscale[1], c.z * fscale[2]))
            f = noise.noise(q + seed) + .5 * noise.noise(q * 2.3 + seed)
            mv.append(v.normal * ((off(c) if callable(off) else off) + f * fold))
        for v, d in zip(bm.verts, mv):
            v.co += d
        if shape:
            for v in bm.verts:
                shape(v.co)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(me)
        bm.free()
        me.materials.clear()
        me.materials.append(mat)
        for p in me.polygons:
            p.use_smooth, p.material_index = True, 0
        if weights:
            for g in o.vertex_groups:
                g.remove(range(len(me.vertices)))
            for v in me.vertices:
                for n, w in weights(v.co).items():
                    if w > .001:
                        o.vertex_groups[n].add([v.index], w, "REPLACE")
        n = {}  # (the hem's own points: run smooth, and kept when the rest is thinned)
        for e in me.edges:
            n[e.key] = 0
        for p in me.polygons:
            for k in p.edge_keys:
                n[k] += 1
        beside = {}
        for (a, b), k in n.items():
            if k == 1:
                beside.setdefault(a, []).append(b)
                beside.setdefault(b, []).append(a)
        for _ in range(4):
            at = {i: sum((me.vertices[j].co for j in q), Vector()) / 2 for i, q in beside.items() if len(q) == 2}
            for i, c in at.items():
                me.vertices[i].co = me.vertices[i].co.lerp(c, .5)
        s.thin(o, budget, set(beside))
        if thick:  # a turned hem, not a second layer inside
            q = o.modifiers.new("hem", "SOLIDIFY")
            q.thickness, q.offset, q.use_rim_only = thick, -1, True
            only(o)
            bpy.ops.object.modifier_apply(modifier="hem")
        a = o.modifiers.new("arm", "ARMATURE")
        a.object = s.rig
        s.cloth.append(o)
        return o

    @staticmethod
    def cut(bm, f):
        val = {v: f(v.co) for v in bm.verts}
        for v in val:
            if abs(val[v]) < 1e-5:
                val[v] = 1e-5
        new = []
        for e in list(bm.edges):
            p, q = e.verts
            x, y = val[p], val[q]
            if x * y < 0:
                _, n = bmesh.utils.edge_split(e, p, x / (x - y))
                val[n] = 0.
                new.append(n)
        ns = set(new)
        for fc in list(bm.faces):
            on = [v for v in fc.verts if v in ns]
            if len(on) == 2 and not any(set(e.verts) == set(on) for e in fc.edges):
                try:
                    bmesh.utils.face_split(fc, on[0], on[1])
                except ValueError:
                    pass
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if val.get(v, 0) < 0], context="VERTS")
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")

    def dress(s):
        getattr(s, "dress_" + s.who)()

    def shirt(s, mat, cuff, scoop, r=.13):
        isarm, along, neck, waist, chest = s.isarm, s.along, s.neck, s.waist, s.chest

        def neckline(c):
            if isarm(c):
                return 1.
            top = neck + .012 if c.y > 0 else neck - .02 - .055 * max(0, 1 - abs(c.x) / .085) * scoop
            return top - c.z if abs(c.x) < r else 1.

        def off(c):
            if isarm(c):
                return .009 + .016 * math.sin(min(1, max(0, (along(c) - .12) / (cuff - .12))) * math.pi) ** .8
            return .009 + .010 * max(0, min(1, (chest + .05 - c.z) / .12)) - .006 * smooth((c.z - neck + .05) / .04)
        s.cuff = cuff
        s.piece("shirt", "helper-tights", [neckline, lambda c: (cuff - along(c)) if isarm(c) else 1., lambda c: c.z - (waist - .03) if s.torso(c) else 1.],
                mat, off, 2300, fold=.013, fscale=(12, 12, 7))
        s.piece("cuffs", "helper-tights", [lambda c: cuff + .012 - along(c), lambda c: along(c) - (cuff - .075)], mat, .019, 300, fold=.004, where=isarm)

    def trousers(s, mat, tuck=.13):
        s.piece("trousers", "helper-tights", [lambda c: c.z - (s.ank + tuck), lambda c: s.waist + .02 - c.z], mat,
                lambda c: .010 + .012 * max(0, min(1, (s.hip - .1 - c.z) / .2)) + .022 * smooth((s.ank + .40 - c.z) / .10), 1700, fold=.012, fscale=(10, 10, 8), where=s.torso)

    def skirt_weights(s, leg, width):
        def w(c):  # hangs from the hips; each side follows its own leg, part of the way
            k = max(0, min(1, (s.hip + .04 - c.z) / (s.hip - s.ank)))
            side = .5 + .5 * max(-1, min(1, c.x / width))
            lw = leg * min(1, k * (3.5 if leg > .95 else 2.6))
            cf = 0. if leg > .95 else .30 * max(0, (k - .5) * 2)
            return {"pelvis": 1 - lw, "thigh_l": side * lw * (1 - cf), "thigh_r": (1 - side) * lw * (1 - cf), "calf_l": side * lw * cf, "calf_r": (1 - side) * lw * cf}
        return w

    def belt(s, col=(.07, .035, .02), off=.042):
        s.piece("belt", "helper-tights", [lambda c: c.z - (s.waist - .022), lambda c: s.waist + .022 - c.z], s.cloth_mat("belt", col, .5, 60, folds=0),
                off, 300, fold=0, soft=2, where=s.torso)

    def dress_greta(s):
        linen = s.cloth_mat("linen", (.52, .47, .37), .9, 700, .08)
        leather = s.cloth_mat("leather", (.17, .085, .042), .55, 90, .16, .35, 14, folds=.15)
        waist, neck, stop = s.waist, s.neck, s.stop
        s.shirt(linen, .60, .7)
        s.trousers(s.cloth_mat("wool", (.105, .088, .075), .95, 500, .15, .4))
        front = lambda c: min(.18 - abs(c.x), -c.y)
        s.piece("apron_skirt", "helper-skirt", [front, lambda c: c.z - (s.knee + .03)], leather, lambda c: .030 + .035 * max(0, min(1, (stop - c.z) / .15)),
                700, soft=3, weights=s.skirt_weights(.96, .09))
        s.piece("apron_yoke", "helper-tights", [front, lambda c: c.z - (stop - .09), lambda c: waist + .02 - c.z], leather, .040, 260, fold=.002, soft=2, where=s.torso)
        s.piece("apron_bib", "helper-tights", [lambda c: .118 + .125 * max(0, waist + .12 - c.z) - abs(c.x) if c.y < .02 else -1., lambda c: c.z - (waist - .02),
                lambda c: neck - .095 - c.z], leather, .028, 500, fold=.003, soft=3, where=s.torso)
        for sx in (-1, 1):
            s.piece("strap" + str(sx), "helper-tights", [lambda c, sx=sx: .013 - abs(c.x - sx * .088), lambda c: c.z - (neck - .115 if c.y < .0 else waist)], leather,
                    .028, 160, fold=0, sub=4, where=lambda c, sx=sx: s.torso(c) and abs(c.x - sx * .088) < .07)
        s.belt()
        s.piece("neckerchief", "body", [lambda c: c.z - (neck - .030 - .18 * max(0, -c.y)), lambda c: neck + .028 - c.z], s.cloth_mat("scarf", (.36, .07, .05), .9, 600),
                .027, 850, sub=1, fold=.006, fscale=(25, 25, 30), where=lambda c: abs(c.x) < .12 and s.torso(c))

    def gown(s, linen, wool, white, sash, vest_mat, stock, split=.014, width=.125, cuff=.66, scoop=1.25):
        """A long skirt, an apron over it, a sleeveless bodice over a linen shirt."""
        waist, neck, stop, knee, ank = s.waist, s.neck, s.stop, s.knee, s.ank
        s.shirt(linen, cuff, scoop)

        def pleat(c):
            k = max(0, min(1, (stop - c.z) / (stop - ank)))
            t = math.atan2(c.x, -(c.y - .02))
            r = 1 + k * (.20 + .035 * math.sin(t * 17 + .8 * math.sin(t * 3)) + .02 * math.sin(t * 29 + 1))
            c.x *= r
            c.y = .02 + (c.y - .02) * r
            if c.z < knee:
                c.z -= .03 * (knee - c.z) / (knee - ank)
        hang = s.skirt_weights(.93, .11)
        aw = lambda c: min(width + .12 * max(0, waist - c.z) - abs(c.x), -.02 - c.y)
        # (under the crowd's aprons no skirt but a hand's breadth in from the edge: it'd come through on a lap)
        open_ = s.town and white is not None
        skirt = [lambda c: max(.035 - aw(c), knee - .09 - c.z)] if open_ else []
        yoke = [lambda c: .035 - aw(c)] if open_ else []
        s.piece("skirt", "helper-skirt", skirt, wool, .012, 2600, shape=pleat, fold=.005, soft=2, weights=hang)
        s.piece("yoke", "helper-tights", [lambda c: c.z - (stop - (.04 if white is not None else .09)), lambda c: waist + .03 - c.z] + yoke, wool, .022 if white is not None else .034, 350, fold=.003, soft=2, where=s.torso)
        if white is not None:
          s.piece("apron", "helper-skirt", [aw, lambda c: c.z - (knee - .13)], white, .036, 1100, shape=pleat, fold=.004, soft=2, weights=hang)
          s.piece("apron_yoke", "helper-tights", [aw, lambda c: c.z - (stop - .08), lambda c: waist + .03 - c.z], white, .050, 260, fold=.002, soft=3, where=s.torso)
        s.piece("sash", "helper-tights", [lambda c: c.z - (waist - .01), lambda c: waist + .032 - c.z], sash,
                .056, 300, fold=.003, soft=2, where=s.torso)
        s.piece("stockings", "helper-tights", [lambda c: ank + .17 - c.z, lambda c: c.z - (ank - .022)], stock, .003, 350, fold=0, thick=0, sub=1, where=s.torso)
        vest = lambda c: neck - .10 - c.z if c.y > 0 else neck - .085 - .22 * max(0, .10 - abs(c.x)) - c.z
        s.piece("bodice", "helper-tights", [lambda c: c.z - waist, vest, lambda c: s.sh * .86 - abs(c.x), lambda c: neck - .012 - c.z,
                lambda c: abs(c.x) - split - .06 * max(0, c.z - waist - .05) if split and c.y < 0 else 1.], vest_mat, .034, 900, fold=.003, soft=2, where=s.torso)

    def dress_rosa(s):
        m = s.cloth_mat
        s.gown(m("linen", (.74, .68, .57), .9, 700, .05), m("skirt", (.30, .085, .065), .92, 500), m("apron", (.80, .76, .68), .9, 650, .05, .25),
               m("sash", (.62, .57, .48), .9, 650, .05, .25), m("bodice", (.10, .13, .085), .9, 500), m("stock", (.55, .5, .42)))
        head = [s.full[i] for i in s.skin_ids if s.full[i].z > s.headz + .08]
        hy, ey = min(c.y for c in head), (min(c.y for c in head) + max(c.y for c in head)) / 2
        s.piece("kerchief", "body", [lambda c: (c.y - (hy + .052)) - .55 * (s.top - c.z), lambda c: c.z - (s.top - .15), lambda c: ey + .075 - c.y],
                s.cloth_mat("scarf", (.70, .42, .12), .9, 600, .08), .017, 500, fold=.004, soft=2, where=lambda c: c.z > s.headz)

    def dress_bram(s):
        waist, neck, stop = s.waist, s.neck, s.stop
        s.shirt(s.cloth_mat("shirt", (.42, .12, .075), .92, 600, .10), .62, .6)
        s.trousers(s.cloth_mat("trousers", (.20, .135, .08), .95, 450, .15, .4))
        coat = s.cloth_mat("waistcoat", (.13, .085, .05), .8, 300, .2, .4)
        s.piece("waistcoat", "helper-tights", [lambda c: c.z - (waist - .075), lambda c: neck - .012 - c.z if c.y > 0 else neck - .012 - 1.7 * max(0, .11 - abs(c.x)) - c.z,
                lambda c: s.sh * .84 - abs(c.x), lambda c: abs(c.x) - .012 - .10 * max(0, waist + .03 - c.z) if c.y < 0 else 1.],
                coat, lambda c: .032 - .010 * smooth((c.z - neck + .09) / .06), 1500, fold=.005, soft=2, where=s.torso)
        s.belt(off=.022)
        head = [s.full[i] for i in s.skin_ids if s.full[i].z > s.headz + .08]
        hy = min(c.y for c in head)
        brim = lambda c: c.z - (s.top - .088 + .10 * -(c.y - hy - .09))
        green = lambda k: s.cloth_mat("cap", tuple(k * x for x in (.085, .125, .055)), .95, 260, .12, .8, folds=.2)

        def crown(c):  # slouches up and back a little
            h = smooth((c.z - (s.top - .06)) / .09)
            c.z += .035 * h
            c.y += .02 * h
        s.piece("cap", "body", [brim], green(1.), .020, 700, fold=.004, soft=2, shape=crown, where=lambda c: c.z > s.top - .16)
        s.piece("cap_fold", "body", [brim, lambda c: .036 - brim(c)], green(.8), .029, 420, fold=.003, thick=.010, soft=2, where=lambda c: c.z > s.top - .19)

    def braces(s, mat, x=.088, w=.017, front=None):
        """Straps over the shoulders, down to the waist behind and to `front` before."""
        front = s.waist if front is None else front
        for sx in (-1, 1):
            s.piece("strap" + str(sx), "helper-tights", [lambda c, sx=sx: w - abs(c.x - sx * x), lambda c: c.z - (front if c.y < .0 else s.waist)], mat,
                    .028, 200, fold=0, sub=4, where=lambda c, sx=sx: s.torso(c) and abs(c.x - sx * x) < .07)

    def lathe(s, name, prof, mat, z0, tilt=0., n=28, room=.013, back=0.):
        """A hat turned round the head: `prof` is (how many times the head's girth at `z0`, height above it)."""
        ring = [s.full[i] for i in s.skin_ids if abs(s.full[i].z - z0) < .012 and abs(s.full[i].x) < s.sh * .8]
        rx = max(c.x for c in ring) + room
        y0, y1 = min(c.y for c in ring) - room, max(c.y for c in ring) + room
        cy, ry = (y0 + y1) / 2, (y1 - y0) / 2
        V, Q, U = [], [], []
        turn = Matrix.Rotation(tilt, 3, "X")
        for i, (k, dz) in enumerate(prof):
            for j in range(n + 1):
                a = j / n * math.tau
                q = Vector((math.cos(a), math.sin(a), 0))
                wob = noise.noise(q * 1.7 + Vector((i * .1, 5, 3))) * .006 * max(0, k - .9)
                c = Vector((rx * k * q.x, ry * k * q.y, dz + wob * 2))
                V.append(Vector((0, cy + back, z0)) + turn @ c)
                U.append((j / n, i / len(prof)))
        for i in range(len(prof) - 1):
            for j in range(n):
                a = i * (n + 1) + j
                Q.append((a, a + 1, a + n + 2, a + n + 1))
        o = s.shell(name, V, Q, U, [[("head", 1.)]] * len(V))
        s.alpha.remove(o)
        o.data.materials.append(mat)
        s.cloth.append(o)
        return o

    def dress_hartwell(s):
        m = s.cloth_mat
        waist, neck, stop, chest = s.waist, s.neck, s.stop, s.chest
        coat = m("coat", (.115, .035, .055), .8, 520, .08, .25)
        gold = m("sash", (.55, .33, .06), .55, 400, .08, .2)
        s.shirt(coat, .95, 0.)
        s.trousers(m("breeches", (.06, .055, .06), .9, 500, .1, .3), .10)
        s.piece("waistcoat", "helper-tights", [lambda c: .085 - abs(c.x) if c.y < 0 else -1., lambda c: c.z - (waist - .05), lambda c: neck - .015 - c.z],
                m("waistcoat", (.50, .42, .28), .75, 500, .08, .2), .026, 500, fold=.002, soft=2, where=s.torso)
        s.piece("coat_front", "helper-tights", [lambda c: c.z - (waist - .04), lambda c: neck + .004 - c.z, lambda c: s.sh * .86 - abs(c.x),
                lambda c: abs(c.x) - .030 - .10 * max(0, c.z - chest + .06) if c.y < 0 else 1.],
                coat, lambda c: .036 - .010 * smooth((c.z - neck + .09) / .06), 1100, fold=.004, soft=2, where=s.torso)

        def flare(c):
            k = max(0, min(1, (stop - c.z) / (stop - s.ank)))
            c.x *= 1 + .24 * k
            c.y = .02 + (c.y - .02) * (1 + .16 * k)
        s.piece("coat_tails", "helper-skirt", [lambda c: c.z - (s.knee + .02), lambda c: abs(c.x) - .035 - .28 * max(0, stop - c.z) if c.y < .0 else 1.],
                coat, .042, 900, shape=flare, fold=.004, soft=2, weights=s.skirt_weights(.90, .10))
        s.piece("coat_hips", "helper-tights", [lambda c: c.z - (stop - .09), lambda c: waist + .01 - c.z, lambda c: abs(c.x) - .032 if c.y < 0 else 1.], coat, .052, 500, fold=.002, soft=2, where=s.torso)
        mid = (waist + neck) / 2
        s.piece("sash", "helper-tights", [lambda c: .036 - abs(c.x * .80 * (1 if c.y < 0 else 1) - (c.z - mid) * .60), lambda c: c.z - (waist - .03), lambda c: neck + .004 - c.z],
                gold, .047, 420, fold=.002, soft=2, where=s.torso)
        s.piece("cravat", "body", [lambda c: c.z - (neck - .035 - .22 * max(0, -c.y)), lambda c: neck + .034 - c.z], m("cravat", (.74, .70, .62), .85, 600, .05),
                .017, 850, sub=1, fold=.006, soft=2, where=lambda c: abs(c.x) < .11)
        felt = m("felt", (.035, .030, .032), .85, 300, .1, .4, folds=.05)
        z0 = s.top - .058
        s.lathe("hat", [(0, .172), (.55, .175), (1.0, .172), (1.05, .160), (.99, .09), (1.0, .0), (1.02, -.004), (1.35, -.006), (1.56, .006), (1.60, .016)], felt, z0, -.06)
        s.lathe("hat_band", [(1.035, .004), (1.03, .036)], gold, z0, -.06)

    def dress_ollie(s):
        m = s.cloth_mat
        waist, neck, stop = s.waist, s.neck, s.stop
        s.shirt(m("shirt", (.56, .52, .42), .92, 650, .06), .60, .8)
        blue = m("overalls", (.065, .115, .165), .92, 480, .14, .35)
        s.trousers(blue, .17)
        s.piece("bib", "helper-tights", [lambda c: .105 + .20 * max(0, waist + .10 - c.z) - abs(c.x) if c.y < .02 else -1., lambda c: c.z - (waist - .03),
                lambda c: neck - .115 - c.z], blue, .026, 600, fold=.003, soft=3, where=s.torso)
        s.piece("waistband", "helper-tights", [lambda c: c.z - (waist - .035), lambda c: waist + .030 - c.z], blue, .030, 400, fold=.002, soft=2, where=s.torso)
        s.braces(blue, .080, .018, neck - .15)
        s.piece("neckerchief", "body", [lambda c: c.z - (neck - .030 - .18 * max(0, -c.y)), lambda c: neck + .026 - c.z], m("scarf", (.36, .075, .045), .9, 600, .08),
                .018, 850, sub=1, fold=.005, soft=2, where=lambda c: abs(c.x) < .11)
        straw = m("straw", (.50, .34, .13), .9, 160, .14, .8, 30, folds=.3)
        z0 = s.top - .060
        s.lathe("straw_hat", [(0, .092), (.5, .090), (.85, .076), (1.0, .045), (1.04, .0), (1.12, -.004), (1.6, -.012), (2.05, -.026), (2.10, -.030)], straw, z0, -.10)
        s.lathe("straw_band", [(1.065, .002), (1.045, .030)], m("band", (.33, .07, .045), .8, 500), z0, -.10)

    def dress_edda(s):
        m = s.cloth_mat
        waist, neck = s.waist, s.neck
        s.shirt(m("shirt", (.42, .245, .055), .92, 600, .10), .62, .7)
        s.trousers(m("trousers", (.125, .095, .07), .95, 450, .15, .4))
        leather = m("leather", (.115, .06, .032), .55, 90, .16, .35, 14, folds=.15)
        s.braces(leather, .082, .020)
        s.belt((.08, .042, .024), .034)
        s.piece("pouch", "helper-tights", [lambda c: .045 - abs(c.x - s.sh * .72), lambda c: c.z - (waist - .115), lambda c: waist - .005 - c.z, lambda c: -c.y], leather, .050, 260, fold=.003, soft=2, where=s.torso)
        s.piece("neckerchief", "body", [lambda c: c.z - (neck - .028 - .16 * max(0, -c.y)), lambda c: neck + .024 - c.z], m("scarf", (.075, .14, .13), .9, 600, .08),
                .017, 850, sub=1, fold=.005, soft=2, where=lambda c: abs(c.x) < .11)
        z0 = s.top - .060
        s.lathe("helmet", [(0, .098), (.35, .094), (.7, .078), (.95, .046), (1.05, .004), (1.08, -.004), (1.28, -.012), (1.32, -.018)], m("helmet", (.15, .075, .035), .5, 70, .15, .4, 14, folds=.1), z0, -.10)
        s.lathe("helmet_band", [(1.075, .002), (1.05, .022)], m("iron", (.09, .085, .08), .4, 200), z0, -.10)
        # the lamp on its front: a brass drum with a pale glass
        front = min((v.co for v in s.cloth[-1].data.vertices), key=lambda c: c.y) + Vector((0, 0, .026))
        for name, r, y0, y1, mat in (("lamp", .025, .012, -.030, m("brass", (.45, .28, .07), .35, 200, .05)), ("glass", .020, -.028, -.034, m("glass", (.90, .78, .45), .3, 50, .0))):
            n, V, Q, U = 14, [], [], []
            for y, k in ((y0, 1.), (y1, 1.), (y1, 0.)):
                for j in range(n + 1):
                    a = j / n * math.tau
                    V.append(front + Vector((math.cos(a) * r * k, y, math.sin(a) * r * k)))
                    U.append((j / n, abs(y) * 10 + k))
            for i in range(2):
                Q += [(i * (n + 1) + j, i * (n + 1) + j + 1, (i + 1) * (n + 1) + j + 1, (i + 1) * (n + 1) + j) for j in range(n)]
            o = s.shell(name, V, Q, U, [[("head", 1.)]] * len(V))
            s.alpha.remove(o)
            o.data.materials.append(mat)
            s.cloth.append(o)

    def dress_maud(s):
        m = s.cloth_mat
        s.gown(m("linen", (.66, .58, .44), .9, 700, .06), m("skirt", (.062, .105, .115), .92, 500), m("apron", (.40, .235, .10), .9, 600, .08, .3),
               m("sash", (.27, .15, .065), .9, 600, .06, .25), m("bodice", (.27, .055, .05), .9, 500), m("stock", (.30, .26, .21)), split=0., width=.15, cuff=.58, scoop=1.1)
        # her cloth, over the left shoulder
        s.piece("cloth", "helper-tights", [lambda c: .040 - abs(c.x - .115), lambda c: c.z - (s.neck - (.21 if c.y < 0 else .17))], m("towel", (.74, .70, .60), .95, 400, .05, .4),
                .046, 400, fold=.005, soft=2, where=lambda c: s.torso(c) and c.x > .03)

    def dress_rowan(s):
        m = s.cloth_mat
        waist, neck, stop, chest = s.waist, s.neck, s.stop, s.chest
        tunic = m("tunic", (.235, .20, .145), .95, 480, .10)
        s.shirt(tunic, .90, .5)
        s.trousers(m("trousers", (.13, .105, .08), .95, 450, .15, .4), .13)

        def flare(c):
            k = max(0, min(1, (stop - c.z) / (stop - s.ank)))
            c.x *= 1 + .14 * k
            c.y = .02 + (c.y - .02) * (1 + .14 * k)
        s.piece("tunic_skirt", "helper-skirt", [lambda c: c.z - (s.knee + .06)], tunic, .036, 900, shape=flare, fold=.006, soft=2, weights=s.skirt_weights(.92, .11))
        s.piece("tunic_hips", "helper-tights", [lambda c: c.z - (stop - .08), lambda c: waist + .02 - c.z], tunic, .044, 300, fold=.003, soft=2, where=s.torso)
        fleece = m("fleece", (.46, .40, .30), .97, 60, .16, 1., 26, folds=1.)
        s.piece("fleece", "helper-tights", [lambda c: c.z - (waist - .035), lambda c: neck - .012 - c.z if c.y > 0 else neck - .012 - 1.3 * max(0, .11 - abs(c.x)) - c.z,
                lambda c: s.sh * .88 - abs(c.x), lambda c: abs(c.x) - .022 if c.y < 0 else 1.], fleece, lambda c: .040 - .012 * smooth((c.z - neck + .09) / .06), 1300, fold=.011, fscale=(24, 24, 20), soft=2, where=s.torso)
        s.belt((.09, .05, .028), .058)
        s.piece("scarf", "body", [lambda c: c.z - (neck - .045 - .22 * max(0, -c.y)), lambda c: neck + .030 - c.z, lambda c: c.y + .012], m("scarf", (.12, .15, .085), .95, 420, .1, .5),
                .022, 850, sub=1, fold=.008, soft=2, where=lambda c: abs(c.x) < .12)

    # --- the trader, the stallkeeper, the carter
    def kerchief(s, mat):
        head = [s.full[i] for i in s.skin_ids if s.full[i].z > s.headz + .08]
        hy, ey = min(c.y for c in head), (min(c.y for c in head) + max(c.y for c in head)) / 2
        s.piece("kerchief", "body", [lambda c: (c.y - (hy + .052)) - .55 * (s.top - c.z), lambda c: c.z - (s.top - .15), lambda c: ey + .075 - c.y],
                mat, .017, 500, fold=.004, soft=2, where=lambda c: c.z > s.headz)

    def scarf(s, mat, off=.020, low=.030):
        s.piece("neckerchief", "body", [lambda c: c.z - (s.neck - low - .18 * max(0, -c.y)), lambda c: s.neck + .026 - c.z], mat,
                off, 850, sub=1, fold=.005, soft=2, where=lambda c: abs(c.x) < .11)

    def waistcoat(s, mat, down=.075):
        waist, neck = s.waist, s.neck
        s.piece("waistcoat", "helper-tights", [lambda c: c.z - (waist - down), lambda c: neck - .012 - c.z if c.y > 0 else neck - .012 - 1.7 * max(0, .11 - abs(c.x)) - c.z,
                lambda c: s.sh * .84 - abs(c.x), lambda c: abs(c.x) - .012 - .10 * max(0, waist + .03 - c.z) if c.y < 0 else 1.],
                mat, lambda c: .032 - .010 * smooth((c.z - neck + .09) / .06), 1500, fold=.005, soft=2, where=s.torso)

    def long_apron(s, mat):
        waist, neck, stop = s.waist, s.neck, s.stop
        front = lambda c: min(.18 - abs(c.x), -c.y)
        s.piece("apron_skirt", "helper-skirt", [front, lambda c: c.z - (s.knee + .03)], mat, lambda c: .030 + .035 * max(0, min(1, (stop - c.z) / .15)),
                700, soft=3, weights=s.skirt_weights(.96, .09))
        s.piece("apron_yoke", "helper-tights", [front, lambda c: c.z - (stop - .09), lambda c: waist + .02 - c.z], mat, .040, 260, fold=.002, soft=2, where=s.torso)
        s.piece("apron_bib", "helper-tights", [lambda c: .118 + .125 * max(0, waist + .12 - c.z) - abs(c.x) if c.y < .02 else -1., lambda c: c.z - (waist - .02),
                lambda c: neck - .095 - c.z], mat, .028, 500, fold=.003, soft=3, where=s.torso)
        s.braces(mat, .088, .013, neck - .115)

    def flat_cap(s, mat):
        head = [s.full[i] for i in s.skin_ids if s.full[i].z > s.headz + .08]
        hy = min(c.y for c in head)
        brim = lambda c: c.z - (s.top - .088 + .10 * -(c.y - hy - .09))

        def crown(c):  # low, pulled forward
            h = smooth((c.z - (s.top - .06)) / .09)
            c.z -= .010 * h
            c.y -= .020 * h
        s.piece("cap", "body", [brim], mat, .022, 700, fold=.003, soft=2, shape=crown, where=lambda c: c.z > s.top - .16)
        z0 = s.top - .070
        s.lathe("cap_peak", [(1.02, .010), (1.10, .006), (1.24, -.004), (1.26, -.010)], mat, z0, .12, back=-.012)

    def hat_of(s, mat, band, wide=1.6):
        z0 = s.top - .060
        s.lathe("straw_hat", [(0, .092), (.5, .090), (.85, .076), (1.0, .045), (1.04, .0), (1.12, -.004), (wide, -.010), (wide + .35, -.020), (wide + .39, -.024)], mat, z0, -.10)
        s.lathe("straw_band", [(1.065, .002), (1.045, .030)], band, z0, -.10)

    def dress_trader(s):
        m = s.cloth_mat
        waist, neck, stop = s.waist, s.neck, s.stop
        coat = m("coat", (.26, .11, .045), .85, 420, .12, .35)
        s.shirt(m("shirt", (.60, .53, .40), .9, 650, .06), .93, .7)
        s.trousers(m("trousers", (.085, .075, .07), .95, 450, .15, .4))

        def flare(c):
            k = max(0, min(1, (stop - c.z) / (stop - s.ank)))
            c.x *= 1 + .22 * k
            c.y = .02 + (c.y - .02) * (1 + .18 * k)
        s.piece("coat_sleeves", "helper-tights", [lambda c: s.along(c) - .02, lambda c: .90 - s.along(c)], coat, .050, 900, fold=.008, soft=2, where=s.isarm)
        s.waistcoat(coat, .04)
        s.piece("coat_hips", "helper-tights", [lambda c: c.z - (stop - .09), lambda c: waist + .01 - c.z, lambda c: abs(c.x) - .032 if c.y < 0 else 1.], coat, .046, 500, fold=.002, soft=2, where=s.torso)
        s.piece("coat_tails", "helper-skirt", [lambda c: c.z - (s.knee - .02), lambda c: abs(c.x) - .040 - .20 * max(0, stop - c.z) if c.y < .0 else 1.],
                coat, .042, 900, shape=flare, fold=.005, soft=2, weights=s.skirt_weights(.90, .10))
        s.belt((.07, .038, .022), .060)
        s.scarf(m("scarf", (.055, .19, .20), .9, 600, .08), .026, .045)
        s.hat_of(m("felt", (.075, .048, .032), .9, 300, .1, .4, folds=.05), m("band", (.42, .26, .07), .8, 500), 1.55)

    def dress_keeper(s):
        m = s.cloth_mat
        s.gown(m("linen", (.72, .66, .55), .9, 700, .05), m("skirt", (.13, .085, .16), .92, 500), m("apron", (.15, .24, .10), .9, 600, .06, .3),
               m("sash", (.11, .18, .075), .9, 600, .05, .25), m("bodice", (.34, .16, .055), .9, 500), m("stock", (.5, .45, .38)), cuff=.62)
        s.kerchief(m("scarf", (.66, .40, .09), .9, 600, .08))

    def dress_carter(s):
        m = s.cloth_mat
        s.shirt(m("shirt", (.16, .22, .28), .92, 600, .10), .62, .6)
        s.trousers(m("trousers", (.15, .115, .08), .95, 450, .15, .4))
        s.long_apron(m("leather", (.20, .105, .05), .55, 90, .16, .35, 14, folds=.15))
        s.belt(off=.056)
        s.flat_cap(m("cap", (.12, .095, .07), .95, 260, .12, .8, folds=.2))

    # --- the townsfolk: `pale` cloth takes its colour in the game, zone 1 the main garment, 2 the second
    def pale(s, name, zone, weave=500, bump=.3):
        s.zone[name] = zone
        return s.cloth_mat(name, (.60, .59, .57), .92, weave, .09, bump)

    def dress_town_lucia(s):
        s.gown(s.cloth_mat("linen", (.72, .66, .55), .9, 700, .05), s.pale("skirt", 1), None, s.cloth_mat("sash", (.40, .33, .25), .9, 600), s.pale("bodice", 2), s.cloth_mat("stock", (.5, .45, .38)), cuff=.60)

    def dress_town_nonna(s):
        s.gown(s.pale("blouse", 1), s.pale("skirt", 1), s.cloth_mat("apron", (.50, .45, .37), .9, 650, .05), s.cloth_mat("sash", (.38, .33, .26), .9, 650), s.pale("bodice", 1), s.cloth_mat("stock", (.12, .10, .09)),
               split=0., cuff=.92, scoop=.2)
        s.kerchief(s.pale("scarf", 2))
        # her shawl: round the shoulders, down to a point behind
        s.piece("shawl", "helper-tights", [lambda c: c.z - (s.chest - (.02 if c.y > 0 else -.04) - (.12 * (1 - min(1, abs(c.x) / .15)) if c.y > 0 else 0.)), lambda c: s.neck + .004 - c.z,
                lambda c: abs(c.x) - .02 - .10 * max(0, s.neck - .02 - c.z) if c.y < 0 else 1.], s.pale("shawl", 2, 260, .6), .050, 900, fold=.006, soft=2, where=lambda c: s.torso(c))

    def dress_town_vera(s):
        s.gown(s.cloth_mat("linen", (.68, .62, .50), .9, 700, .05), s.pale("skirt", 1), s.cloth_mat("apron", (.72, .68, .60), .9, 650, .05, .25), s.cloth_mat("sash", (.60, .55, .47), .9, 650), s.pale("bodice", 1),
               s.cloth_mat("stock", (.45, .40, .33)), cuff=.58)
        s.kerchief(s.pale("scarf", 2))

    def dress_town_dina(s):
        s.gown(s.pale("blouse", 2), s.pale("skirt", 1), None, s.pale("sash", 2), s.pale("bodice", 1), s.cloth_mat("stock", (.5, .45, .38)), split=0., cuff=.62, scoop=1.)
        s.hat_of(s.cloth_mat("straw", (.50, .34, .13), .9, 160, .14, .8, 30, folds=.3), s.pale("band", 2))

    def dress_town_beppe(s):
        s.shirt(s.cloth_mat("shirt", (.66, .60, .50), .92, 650, .06), .92, .4)
        s.trousers(s.cloth_mat("trousers", (.13, .105, .085), .95, 450, .15, .4))
        s.waistcoat(s.pale("waistcoat", 1))
        s.scarf(s.pale("scarf", 2))
        s.flat_cap(s.pale("cap", 1, 260, .6))

    def dress_town_nico(s):
        s.shirt(s.pale("shirt", 2), .60, .8)
        s.trousers(s.pale("trousers", 1), .15)
        s.belt((.09, .05, .03), .024)
        s.braces(s.cloth_mat("leather", (.13, .07, .036), .6, 90, .16, .35))

    def dress_town_marco(s):
        s.shirt(s.pale("shirt", 2), .60, .6)
        s.trousers(s.cloth_mat("trousers", (.11, .095, .085), .95, 450, .15, .4))
        s.long_apron(s.pale("apron", 1, 600))
        s.belt((.40, .36, .30), .046)

    def dress_town_tomas(s):
        s.shirt(s.pale("shirt", 2), .90, .8)
        s.trousers(s.cloth_mat("trousers", (.16, .12, .08), .95, 450, .15, .4))
        s.waistcoat(s.pale("waistcoat", 1), .10)
        s.belt((.08, .045, .025), .046)
        s.hat_of(s.cloth_mat("straw", (.44, .30, .12), .9, 160, .14, .8, 30, folds=.3), s.pale("band", 1), 1.45)

    # --- head: hair, brows, lashes, eyes, beard
    def hair(s):
        p = s.p
        s.eye = s.asset("eyes/low-poly", "Eyes")
        parts = [("hair", s.asset("hair/" + p["hair"], "Hair"), f"{DATA}/hair/{p['hair']}/{p['hair']}_diffuse.png", p["hair_col"], (0, .25, 1, .75)),
                 ("brow", s.asset("eyebrows/" + p["brows"], "Eyebrows"), f"{DATA}/eyebrows/{p['brows']}/{p['brows']}.png", [c * p.get("brow", .7) for c in p["hair_col"]], (0, .125, .25, .125)),
                 ("lash", s.asset("eyelashes/eyelashes02", "Eyelashes"), f"{DATA}/eyelashes/eyelashes02/eyelashes02.png", (.02, .015, .012), (0, 0, .25, .125))]
        h = parts[0][1]
        bm = bmesh.new()
        bm.from_mesh(h.data)
        if p["hair"] == "ponytail01":
            low = s.top - .15 if p.get("bun") else s.chest + .10
            back = s.mark("head-2").y + .02
            bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < low or (p.get("bun") and v.co.y > back + .115)], context="VERTS")
        if p.get("hat"):  # nothing pokes through it
            bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z > s.top - p["hat"]], context="VERTS")
        if p["hair"] == "braid01":  # no fringe in her eyes
            y = s.mark("head-2").y
            bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.y < y - .035 and abs(v.co.x) < .056 and v.co.z < s.top - .04 and v.co.z > s.headz], context="VERTS")
        bm.to_mesh(h.data)
        bm.free()
        s.thin(h, 2600)
        atlas = np.zeros((1024, 1024, 4), np.float32)
        for name, o, path, col, (x, y, w, hh) in parts:
            W, H = int(w * 1024), int(hh * 1024)
            atlas[int(y * 1024):int(y * 1024) + H, int(x * 1024):int(x * 1024) + W] = s.tinted(path, col, W, H, flat=name == "lash")
            if name == "brow":  # (fine hairs are gone a few steps away: thicker)
                atlas[int(y * 1024):int(y * 1024) + H, int(x * 1024):int(x * 1024) + W, 3] **= .85 if s.f else .55
            uv = o.data.uv_layers[0].data
            a = np.empty(len(uv) * 2, np.float32)
            uv.foreach_get("uv", a)
            a = np.clip(a.reshape(-1, 2), .002, .998) * (w, hh) + (x, y)
            uv.foreach_set("uv", a.astype(np.float32).ravel())
            uv = o.data.uv_layers[0]
            uv.name = "UVMap"
            s.alpha.append(o)
        # strands for the beard's shells and the bun: u round, v from the root out; clear between hairs
        rng = np.random.default_rng(5)
        W, H = 512, 256
        strand = .7 * rng.random(W) + .3 * np.roll(rng.random(W // 4).repeat(4), 2)
        v = np.linspace(0, 1, H)[:, None]
        wav = np.stack([np.roll(strand, int(6 * math.sin(i / 37.) + 3 * math.sin(i / 11.))) for i in range(H)])
        base = np.array([c ** (1 / 2.2) for c in p["hair_col"]])
        rgb = base[None, None] * (.62 + .75 * wav[..., None])
        atlas[0:H, 512:] = np.dstack([np.clip(rgb, 0, 1), (wav > 1.02 - 1.0 * v ** .8).astype(np.float32)])
        s.hair_img = bpy.data.images.new(s.who + "_hair", 1024, 1024, alpha=True)
        s.hair_img.pixels.foreach_set(atlas.ravel())
        s.hair_img.pack()
        if p.get("bun"):
            s.bun()
        if p.get("beard"):
            s.beard()

    @staticmethod
    def tinted(path, col, W, H, flat=False):
        """A hair photo's light and dark, in this person's colour (sRGB, with its cut-out)."""
        im = bpy.data.images.load(path)
        im.scale(W, H)
        a = np.empty(W * H * 4, np.float32)
        im.pixels.foreach_get(a)
        a = a.reshape(H, W, 4)
        lum = (a[..., :3] ** 2.2) @ np.array([.3, .59, .11], np.float32)
        on = lum[a[..., 3] > .6]
        lo, hi = (np.percentile(on, 5), np.percentile(on, 95)) if on.size else (0, .5)
        t = np.clip((lum - lo) / max(hi - lo, .05), 0, 1)[..., None]
        c = np.array(col)
        lin = c * .35 + (np.minimum(1, c * 2.1) - c * .35) * t
        if flat:
            lin = np.broadcast_to(c, lin.shape)
        return np.dstack([np.clip(lin, 0, 1) ** (1 / 2.2), a[..., 3]]).astype(np.float32)

    def shell(s, name, verts, faces, uvs, groups):
        me = bpy.data.meshes.new(name)
        me.from_pydata(verts, [], faces)
        uv = me.uv_layers.new(name="UVMap")
        for p in me.polygons:
            p.use_smooth = True
            for li in p.loop_indices:
                uv.data[li].uv = uvs[me.loops[li].vertex_index]
        o = bpy.data.objects.new(f"{s.who}_{name}", me)
        bpy.context.collection.objects.link(o)
        for i, gs in enumerate(groups):
            for g, w in gs:
                (o.vertex_groups.get(g) or o.vertex_groups.new(name=g)).add([i], w, "REPLACE")
        o.modifiers.new("arm", "ARMATURE").object = s.rig
        s.alpha.append(o)
        return o

    def bun(s):
        """A coiled bun, high at the back: a twist of hair wound round twice."""
        back = max((s.full[i] for i in s.skin_ids if abs(s.full[i].z - (s.top - .075)) < .012), key=lambda c: c.y)
        c0 = back + Vector((0, .022, .012))
        out = Vector((0, .80, .60)).normalized()
        a = Vector((1, 0, 0))
        b = out.cross(a)
        V, Q, U = [], [], []
        n, m = 72, 10
        for i in range(n + 1):
            t = i / n
            ang, R, up = t * 2 * 2 * math.pi, .036 * (1 - .85 * t), -.004 + .026 * t
            r = .0225 * (1 - .15 * t)
            mid = c0 + (a * math.cos(ang) + b * math.sin(ang)) * R + out * up
            rad = (a * math.cos(ang) + b * math.sin(ang))
            for j in range(m + 1):
                q = j / m * 2 * math.pi
                V.append(mid + (rad * math.cos(q) + out * math.sin(q)) * r)
                U.append((.5 + .5 * j / m, .03 + .21 * (.96 + .03 * math.sin(t * 9))))
        for i in range(n):
            for j in range(m):
                k = i * (m + 1) + j
                Q.append((k, k + m + 1, k + m + 2, k + 1))
        s.shell("bun", V, Q, U, [[("head", 1.)]] * len(V))

    def beard(s):
        """Shells of strands over the jaw, each further out and thinner; the lips stay clear."""
        mouth, jaw, eye = s.mark("mouth"), s.mark("jaw"), s.mark("l-eye")
        style = s.p["beard"]
        thick, long = .008 if style == "moustache" else .03, style == "long"
        skin = s.body.data
        # down the middle of the face: the nose's tip, its foot (where the face steps back), the line of the lips
        mid = [s.full[i] for i in s.skin_ids if abs(s.full[i].x) < .006 and jaw.z < s.full[i].z < eye.z]
        nose = min(mid, key=lambda c: c.y)
        front = lambda z: min((c.y for c in mid if abs(c.z - z) < .0025), default=0.)
        zs = [nose.z - .0015 * i for i in range(45)]
        foot = next(z for z in zs if front(z) > nose.y + .012)
        lip_z = max((z for z in zs if foot - .026 < z < foot - .012), key=front)
        lip = Vector((0, front(lip_z), lip_z))
        print("FACE nose", round(nose.z, 3), "foot", round(foot, 3), "lips", round(lip_z, 3), "chin", round(jaw.z, 3))

        def depth(c):
            """How far inside the beard (metres): 0 at its edge, negative outside."""
            if s.isarm(c) or c.y > jaw.y + .055 or c.z < lip.z - .115:
                return -1.
            x = abs(c.x)  # moustache to the nose's foot, down past the mouth's corners, back up to the ears
            up = foot - .001 - .28 * x if x < .034 else foot - .0105 + .85 * max(0, x - .044)
            up = min(up, eye.z - .030)
            lips = (math.hypot(c.x, (c.z - (lip.z - .002)) / .36) - .027) * .5 if c.y < lip.y + .04 else 1.
            if style == "moustache":
                return min(up - c.z, c.z - (lip.z + .002 - .8 * max(0, x - .016)), .048 - x, lips, lip.y + .05 - c.y)
            return min(up - c.z, c.z - (lip.z - .100), lips, jaw.y + .055 - c.y)
        s.beard_at = depth
        bi = s.gi["body"]
        src = {v.index for v in skin.vertices if any(g.group == bi for g in v.groups) and depth(v.co) > -.012}
        names = {g.index: g.name for g in s.body.vertex_groups}
        bm = bmesh.new()  # (the skin there, twice as fine: the beard's edge is drawn between its corners)
        bm.from_mesh(skin)
        bm.faces.ensure_lookup_table()
        keep = {p.index for p in skin.polygons if all(i in src for i in p.vertices)}
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.index not in keep], context="FACES")
        bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=1, use_grid_fill=True, smooth=.6)
        bm.normal_update()
        bm.verts.index_update()
        deform = bm.verts.layers.deform.active
        used = [(v.co.copy(), v.normal.copy(), [(names[g], w) for g, w in v[deform].items()]) for v in bm.verts]
        face = [[v.index for v in f.verts] for f in bm.faces]
        bm.free()
        real = {b.name for b in s.rig.data.bones}
        layers = 6 if long else 3 if s.town else 4
        V, Q, U, G = [], [], [], []
        for L in range(layers):
            f = (L + .4) / layers
            for c, normal, groups in used:
                d = max(0., depth(c))
                full = smooth(d / thick)
                chin = smooth((lip.z - .012 - c.z) / .05)
                grow = normal * (.004 + .014 * full + .012 * chin) * f + Vector((0, -.004, -.030)) * f * f * full * (.25 + chin)
                if long:  # (combed down onto his chest, drawing in to a point)
                    fall = f ** 1.3 * full * chin
                    grow += Vector((-c.x * .45 * fall, -.022 * fall, -.115 * fall * (1 - 5 * min(.12, abs(c.x)))))
                V.append(c + grow)
                U.append((.5 + abs((math.atan2(c.x, -(c.y - jaw.y - .07)) * 1.9 + .37 + L * .137) % 2. - 1.) * .5, .25 * min(.985, .02 + (.15 + min(1., d / .009) * .85) * (1.05 - .62 * f))))
                G.append([(g, w) for g, w in groups if g in real])
            for p in face:
                Q.append([i + L * len(used) for i in p])
        s.thin(s.shell("beard", V, Q, U, G), dict(moustache=2000, long=6000).get(style, 7000))

    # --- putting it together
    def skin(s):
        """Only what shows: head, neck, forearms and hands. The beard's shadow is painted on."""
        body, nl = s.body, s.neck - (.045 if s.p.get("low") else .03)
        if s.p.get("beard"):
            a = body.data.color_attributes.new("beard", "FLOAT_COLOR", "POINT")
            for v in body.data.vertices:
                k = smooth((s.beard_at(v.co) + .004) / .010)
                a.data[v.index].color = (k, k, k, 1)
        bm = bmesh.new()
        bm.from_mesh(body.data)
        dl = bm.verts.layers.deform.active
        bi = s.gi["body"]
        kill = []
        for v in bm.verts:
            c = v.co
            arm = s.isarm(c)
            show = bi in v[dl] and (c.z > nl - .10 or (arm and s.along(c) > s.cuff - .12)) \
                and not (arm and s.along(c) < s.cuff - .12) and not (not arm and abs(c.x) > .17 and c.z < s.neck)
            if not show:
                kill.append(v)
        bmesh.ops.delete(bm, geom=kill, context="VERTS")
        # the inside of the mouth and nose, and the sockets, stay; hands lose every other ring
        bm.to_mesh(body.data)
        bm.free()
        for md in list(body.modifiers):
            if md.type != "ARMATURE":
                body.modifiers.remove(md)
        g = body.vertex_groups.new(name="_thin")
        for v in body.data.vertices:
            front = v.co.z > s.neck + .03 and v.co.y < s.mark_y
            g.add([v.index], 0. if front else 1., "REPLACE")
        d = body.modifiers.new("thin", "DECIMATE")
        d.vertex_group, d.ratio = "_thin", .42
        d.use_collapse_triangulate = True
        only(body)
        while body.modifiers[0].name != "thin":
            bpy.ops.object.modifier_move_up(modifier="thin")
        bpy.ops.object.modifier_apply(modifier="thin")
        body.vertex_groups.remove(body.vertex_groups["_thin"])
        if s.town:  # (the crowd: seen from a few steps off)
            s.thin(body, 9500)
        for p in body.data.polygons:
            p.use_smooth = True
        m = s.skin_mat()
        style_long = s.p.get("beard") == "long"
        if s.p.get("beard"):
            n, l = m.node_tree.nodes, m.node_tree.links
            b = n["Principled BSDF"]
            c, x = n.new("ShaderNodeVertexColor"), n.new("ShaderNodeMix")
            c.layer_name, x.data_type = "beard", "RGBA"
            tex = next(t for t in n if t.type == "TEX_IMAGE")
            l.new(tex.outputs["Color"], x.inputs[6])
            x.inputs[7].default_value = (*[v * (1. if style_long else .8) for v in s.p["hair_col"]], 1)
            q = n.new("ShaderNodeMath")
            q.operation = "MULTIPLY"
            q.inputs[1].default_value = .85
            l.new(c.outputs["Color"], q.inputs[0])
            l.new(q.outputs[0], x.inputs[0])
            l.new(x.outputs[2], b.inputs["Base Color"])
        body.data.materials.clear()
        body.data.materials.append(m)
        s.cloth.append(body)

    def rest(s):
        """Turns every bone to the shared resting angles, meshes with it, and makes that the rest."""
        rot = {k: Matrix(v) for k, v in canon_rot.items()}
        s.rig.animation_data_clear()
        W = {}
        for b in s.rig.data.bones:
            pb = s.rig.pose.bones[b.name]
            pb.rotation_mode = "QUATERNION"
            base = W[b.parent.name] @ (b.parent.matrix_local.inverted() @ b.matrix_local) if b.parent else b.matrix_local.copy()
            m = Matrix.Translation(base.to_translation()) @ rot[b.name].to_4x4()
            pb.rotation_quaternion = (base.to_3x3().normalized().inverted() @ rot[b.name]).to_quaternion()
            pb.location = (0, 0, 0)
            k = HEAD if b.name == "head" else HAND if b.name.startswith("hand_") else 1.
            pb.scale = (k,) * 3
            S = W[b.parent.name].to_scale().x if b.parent else 1.
            W[b.name] = m @ Matrix.Scale(S * k, 4)
        bpy.context.view_layer.update()
        turn = {b.name: s.rig.pose.bones[b.name].matrix @ b.matrix_local.inverted() for b in s.rig.data.bones}
        s.head_turn = turn["head"].to_3x3()
        # where the skin's own points end up (for add_shapes): the head's turn is near enough all of it
        s.turned = {i: turn["head"] @ s.full[i] for i in s.skin_ids}
        for o in s.cloth + s.alpha + [s.eye]:
            only(o)
            for md in list(o.modifiers):
                if md.type == "ARMATURE":
                    md.object = s.rig
                    bpy.ops.object.modifier_apply(modifier=md.name)
                else:
                    o.modifiers.remove(md)
        s.neck_now = s.rig.pose.bones["neck_01"].matrix.to_translation().z
        only(s.rig)
        bpy.ops.object.mode_set(mode="POSE")
        bpy.ops.pose.armature_apply(selected=False)
        bpy.ops.object.mode_set(mode="OBJECT")

    def join(s, parts, name):
        for o in parts:
            o.parent = None
            o.matrix_world = Matrix.Identity(4)
            while len(o.data.uv_layers) > 1:
                o.data.uv_layers.remove(o.data.uv_layers[-1])
            o.data.uv_layers[0].name = "UVMap"
        only(parts[0], *parts[1:])
        if len(parts) > 1:
            bpy.ops.object.join()
        o = bpy.context.object
        o.name = o.data.name = name
        real = {b.name for b in s.rig.data.bones}
        for g in list(o.vertex_groups):
            if g.name not in real:
                o.vertex_groups.remove(g)
        o.parent = s.rig
        o.modifiers.new("arm", "ARMATURE").object = s.rig
        only(o)
        bpy.ops.object.vertex_group_limit_total(limit=4)
        bpy.ops.object.vertex_group_normalize_all(lock_active=False)
        return o

    def unwrap(s):
        """One sheet for skin, shoes and clothes; the face gets nearly three times its share."""
        for o in s.cloth:
            weight = 1.
            only(o)
            uv0 = o.data.uv_layers[0]
            old = uv0.name
            new = o.data.uv_layers.new(name="sheet")
            if o is s.body or o is s.shoe:
                src = np.empty(len(o.data.loops) * 2, np.float32)
                o.data.uv_layers[old].data.foreach_get("uv", src)
                o.data.uv_layers["sheet"].data.foreach_set("uv", src)
            else:
                o.data.uv_layers.active = o.data.uv_layers["sheet"]
                bpy.ops.object.mode_set(mode="EDIT")
                bpy.ops.mesh.select_all(action="SELECT")
                bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=.002)
                bpy.ops.object.mode_set(mode="OBJECT")
            # scale each part so a metre of cloth gets the same share, a metre of face more
            bm = bmesh.new()
            bm.from_mesh(o.data)
            lay = bm.loops.layers.uv["sheet"]
            seen = set()
            for f0 in bm.faces:
                if f0 in seen:
                    continue
                part, todo = [], [f0]
                seen.add(f0)
                while todo:
                    f = todo.pop()
                    part.append(f)
                    for e in f.edges:
                        for g in e.link_faces:
                            if g not in seen:
                                seen.add(g)
                                todo.append(g)
                a3 = sum(f.calc_area() for f in part)
                a2 = 0.
                for f in part:
                    q = [l[lay].uv for l in f.loops]
                    a2 += abs(sum(q[i].x * q[i - 1].y - q[i - 1].x * q[i].y for i in range(len(q)))) / 2
                high = max(v.co.z for f in part for v in f.verts)
                w = (2.7 if high > s.neck_now + .05 else 1.5) if o is s.body else .8 if o is s.shoe else 1.
                k = w * math.sqrt(a3 / max(a2, 1e-9))
                for f in part:
                    for l in f.loops:
                        l[lay].uv *= k
            bm.to_mesh(o.data)
            bm.free()
        # (materials keep reading each part's first UVs: name them on the image nodes)
        for o in s.cloth:
            o.data.uv_layers[0].name = "own"
        for o in s.cloth:
            for m in o.data.materials:
                for t in [x for x in m.node_tree.nodes if x.type == "TEX_IMAGE"]:
                    u = m.node_tree.nodes.new("ShaderNodeUVMap")
                    u.uv_map = "own"
                    m.node_tree.links.new(u.outputs[0], t.inputs["Vector"])

    def finish(s):
        shoe = s.asset("clothes/" + s.p["shoes"], "Clothes")
        shoe.data.materials.clear()
        shoe.data.materials.append(s.cloth_mat("boots", s.p["shoe_col"], .55, 60, .25, folds=.15))
        s.shoe = s.thin(shoe, int(1500 * max(1., .65 / s.light)))
        s.cloth.append(shoe)
        s.mark_y = s.mark("head-2").y - .02
        s.skin()
        s.rest()
        s.unwrap()
        for o in s.cloth:
            assert len(o.data.uv_layers) == 2, o.name
        if s.town:  # which colour each cloth takes in the game: red the first, green the second
            for o in s.cloth:
                z = s.zone.get(o.data.materials[0].name.split(".")[0], 0)
                a = o.data.color_attributes.new("tint", "BYTE_COLOR", "CORNER")
                a.data.foreach_set("color_srgb", [float(z == 1), float(z == 2), 0., 1.] * len(a.data))
        only(s.body, *[o for o in s.cloth if o is not s.body])
        bpy.ops.object.join()
        o = s.body
        o.data.uv_layers.active = o.data.uv_layers["sheet"]
        o.data.uv_layers["sheet"].active_render = True  # (the one a bake writes to)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.select_all(action="SELECT")
        bpy.ops.uv.pack_islands(rotate=True, margin_method="FRACTION", margin=.0025)
        bpy.ops.object.mode_set(mode="OBJECT")
        others = [x for x in bpy.data.objects if x != o and x.type == "MESH" and not x.hide_render]
        for x in others:  # (a grey or white beard's own shade would show dark between its hairs)
            x.hide_render = s.p.get("beard") in ("long", "moustache") or s.town  # (nor under a fringe)
        img = s.bake(o)
        for x in others:
            x.hide_render = False
        o.data.uv_layers.remove(o.data.uv_layers["own"])
        if "beard" in o.data.color_attributes:
            o.data.color_attributes.remove(o.data.color_attributes["beard"])
        o.data.materials.clear()
        o.data.materials.append(s.final("pp_body", img["col"], img["nrm"], .82))
        for p in o.data.polygons:
            p.material_index = 0
        if s.town:
            o.data.color_attributes.active_color = o.data.color_attributes["tint"]
            o.data.color_attributes.render_color_index = o.data.color_attributes.active_color_index
            assert {round(c.color_srgb[2]) for c in o.data.color_attributes["tint"].data} == {0}, "tint lost"
        o = s.join([o], "Body")
        s.add_shapes(o, None)
        h = s.join(s.alpha, "Hair")
        h.data.materials.clear()
        h.data.materials.append(s.final("pp_hair", s.hair_img, None, .62, cut=True))
        for p in h.data.polygons:
            p.use_smooth, p.material_index = True, 0
        s.add_shapes(h, None)
        e = s.join([s.eye], "Eyes")
        im = bpy.data.images.load(f"{DATA}/eyes/materials/{s.p['eyes']}_eye.png")
        im.scale(256, 256)
        a = np.empty(256 * 256 * 4, np.float32)  # (the photos' colours are too strong for a face this size)
        im.pixels.foreach_get(a)
        a = a.reshape(-1, 4)
        a[:, :3] = a[:, :3] * .5 + a[:, :3].mean(1, keepdims=True) * .5
        im.pixels.foreach_set(a.ravel())
        im.pack()
        e.data.materials.clear()
        e.data.materials.append(s.final("pp_eyes", im, None, .12))
        for p in e.data.polygons:
            p.use_smooth, p.material_index = True, 0
        s.meshes = [o, h, e]
        print("PERSON", s.who, "triangles", {x.name: tris(x) for x in s.meshes}, "total", sum(tris(x) for x in s.meshes), "hips", round(s.rig.data.bones["pelvis"].head_local.z, 3))

    def bake(s, o):
        sc = bpy.context.scene
        SIZE = 1024 if s.town else 2048
        sc.render.engine = "CYCLES"
        sc.cycles.device = "CPU"
        sc.cycles.use_denoising = False
        sc.render.bake.margin = SIZE // 256
        sc.world = sc.world or bpy.data.worlds.new("w")
        sc.world.light_settings.distance = .22
        img = {}
        for key, kind, spp in (("col", "DIFFUSE", 1), ("nrm", "NORMAL", 4), ("ao", "AO", 48)):
            im = bpy.data.images.new(f"{s.who}_{key}", SIZE, SIZE, alpha=False, float_buffer=False)
            if key != "col":
                im.colorspace_settings.name = "Non-Color"
            for m in o.data.materials:
                n = m.node_tree.nodes
                t = n.get("BAKE") or n.new("ShaderNodeTexImage")
                t.name, t.image = "BAKE", im
                for x in n:
                    x.select = False
                t.select = True
                n.active = t
            sc.cycles.samples = spp
            only(o)
            kw = dict(pass_filter={"COLOR"}) if kind == "DIFFUSE" else {}
            bpy.ops.object.bake(type=kind, use_clear=True, **kw)
            img[key] = im
        a, b = np.empty(SIZE * SIZE * 4, np.float32), np.empty(SIZE * SIZE * 4, np.float32)
        img["col"].pixels.foreach_get(a)
        img["ao"].pixels.foreach_get(b)
        a, b = a.reshape(-1, 4), b.reshape(-1, 4)
        low = .74 if s.town else .42  # (the crowd's thinned cloth parts a little as it moves: no black under it)
        a[:, :3] *= (low + (1 - low) * np.clip(b[:, :1] * 1.12, 0, 1)) ** .8
        img["col"].pixels.foreach_set(a.ravel())
        for k in ("col", "nrm"):
            img[k].file_format = "JPEG"
            img[k].filepath_raw = f"{WORK}/{s.who}_{k}.jpg"
            img[k].save()
        out = {"col": bpy.data.images.load(f"{WORK}/{s.who}_col.jpg"), "nrm": bpy.data.images.load(f"{WORK}/{s.who}_nrm.jpg")}
        out["nrm"].colorspace_settings.name = "Non-Color"
        return out

    @staticmethod
    def final(name, col, nrm, rough, cut=False):
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        m.use_backface_culling = False
        n, l = m.node_tree.nodes, m.node_tree.links
        b = n["Principled BSDF"]
        b.inputs["Roughness"].default_value = rough
        t = n.new("ShaderNodeTexImage")
        t.image = col
        l.new(t.outputs["Color"], b.inputs["Base Color"])
        if cut:
            r = n.new("ShaderNodeMath")
            r.operation = "GREATER_THAN"
            r.inputs[1].default_value = .3
            l.new(t.outputs["Alpha"], r.inputs[0])
            l.new(r.outputs[0], b.inputs["Alpha"])
        if nrm:
            i, k = n.new("ShaderNodeTexImage"), n.new("ShaderNodeNormalMap")
            i.image = nrm
            l.new(i.outputs["Color"], k.inputs["Color"])
            l.new(k.outputs["Normal"], b.inputs["Normal"])
        return m

    def export(s):
        only(s.rig, *s.meshes)
        path = f"{OUT}/{s.who}.glb"
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_animations=False, export_morph=True, export_morph_normal=False,
                                  export_tangents=True, export_skins=True, export_image_format="AUTO", export_vertex_color="ACTIVE" if s.town else "NONE", export_jpeg_quality=88, export_yup=True)
        print("WROTE", path, os.path.getsize(path) // 1024, "KB")


def still(rig, out, cam="full", w=520, h=760, spp=24):
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    s = bpy.context.scene
    s.render.engine, s.cycles.samples, s.cycles.use_denoising = "CYCLES", spp, True
    s.render.resolution_x, s.render.resolution_y = w, h
    s.view_settings.view_transform, s.view_settings.look = "AgX", "AgX - Medium High Contrast"
    s.world = s.world or bpy.data.worlds.new("w")
    s.world.use_nodes = True
    bg = s.world.node_tree.nodes["Background"]
    bg.inputs[0].default_value, bg.inputs[1].default_value = (.55, .66, .80, 1), .6
    l = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    l.data.energy, l.data.angle, l.data.color = 4., .03, (1, .88, .72)
    l.rotation_euler = (math.radians(50), 0, math.radians(-38))
    s.collection.objects.link(l)
    c = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    s.collection.objects.link(c)
    s.camera = c
    H = rig.data.bones["head"].tail_local.z
    at = {"full": (Vector((0, 0, .9)), Vector((1.3, -4.2, 1.35)), 66), "face": (Vector((0, -.04, H - .06)), Vector((.40, -1.15, H)), 74),
          "back": (Vector((0, 0, .9)), Vector((-1.6, 4., 1.5)), 66)}[cam]
    c.location, c.data.lens = at[1], at[2]
    c.rotation_euler = (at[0] - at[1]).to_track_quat("-Z", "Y").to_euler()
    s.render.filepath = out
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:]
    canon_rot = canon()["rot"]
    wipe()
    who = Person(args[0])
    who.dress()
    who.hair()
    who.finish()
    who.export()
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=f"{WORK}/kit_{args[0]}.blend")
    if "--still" in args:
        o = args[args.index("--still") + 1]
        for cam in ("full", "face", "back"):
            still(who.rig, o.replace(".png", f"_{cam}.png"), cam, *((420, 640) if cam != "face" else (640, 640)))
