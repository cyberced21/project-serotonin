"""The village people's movements (plans/old-town.md, phase 4): one set of clips for everyone, on the
shared skeleton people_kit.py rests everyone at.

  blender -b -P tools/blender/people_clips.py -- [--still NAME OUT.jpg]   makes models/people/clips.glb

Walking, standing, sitting, dancing and felling are Quaternius' (Universal Animation Library 1 and 2,
CC0), turned onto our bones. The trades nobody publishes (hammering, kneading, fishing...) are keyed
here: hands led to where the work is, the back leaning into it. The tools they hold are in the same
file, hung on the hand bones. Prints each clip's length, and how fast the walks cover ground.
"""
import math, os, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import people_kit as kit
import bpy
from mathutils import Matrix, Quaternion, Vector

UAL1 = kit.SRC + "/anim/ual1/Animation Library[Standard]/Godot/AnimationLibrary_Godot_Standard.glb"
UAL2 = kit.SRC + "/anim/ual2/Universal Animation Library 2 [Standard]/Unreal-Godot/UAL2_Standard.glb"
FPS = 30
STAFF = .98  # from the hand to the ground
FINGERS = ("index", "middle", "ring", "pinky", "thumb")
# ours: (theirs, whose, how much to open the hands: 0 as they are, 1 flat)
BORROWED = {"idle": ("Idle_Loop", 1, .3), "talk": ("Idle_Talking_Loop", 1, .3), "walk": ("Walk_Loop", 1, .4), "stroll": ("Walk_Formal_Loop", 1, .4), "jog": ("Jog_Fwd_Loop", 1, .3),
            "sit": ("Sitting_Idle_Loop", 1, .4), "sit_talk": ("Sitting_Talking_Loop", 1, .3), "dance": ("Dance_Loop", 1, .4), 
            "fold_arms": ("Idle_FoldArms_Loop", 2, 0.), "carry": ("Walk_Carry_Loop", 2, 0.), "gather": ("Farm_Harvest", 2, .2)}


def smooth(t):
    t = max(0., min(1., t))
    return t * t * (3 - 2 * t)


def lerp(a, b, t):
    return a + (b - a) * t


def mix(a, b, t):
    return Vector(a).lerp(Vector(b), t)


class Source:
    """One of Quaternius' libraries, posed frame by frame and read back onto `rig`."""
    def __init__(s, path, rig):
        s.rig = rig
        old, acts = set(bpy.data.objects), set(bpy.data.actions)
        bpy.ops.import_scene.gltf(filepath=path)
        new = [o for o in bpy.data.objects if o not in old]
        s.new = new
        s.src = next(o for o in new if o.type == "ARMATURE")
        s.actions = {a.name.split(".")[0]: a for a in bpy.data.actions if a not in acts}
        for t in list(s.src.animation_data.nla_tracks):
            s.src.animation_data.nla_tracks.remove(t)
        s.names = {}
        for b in rig.data.bones:
            h = [x for x in s.theirs(b.name) if x in s.src.data.bones]
            if h:
                s.names[b.name] = h[0]
        s.turn()

    @staticmethod
    def theirs(n):
        c = [n, n.lower()]
        if n == "head":
            c += ["Head", "DEF-head"]
        if n[-2:] in ("_l", "_r"):
            side, k = n[-1].upper(), n[:-2]
            c.append("DEF-" + {"clavicle": "shoulder", "upperarm": "upper_arm", "lowerarm": "forearm", "calf": "shin", "ball": "toe"}.get(k, k) + "." + side)
            if "_0" in k:
                q, i = k.split("_")
                c.append(f'DEF-{"" if q == "thumb" else "f_"}{q}.{i}.{side}')
        return c + {"pelvis": ["DEF-hips"], "spine_01": ["DEF-spine.001"], "spine_02": ["DEF-spine.002"], "spine_03": ["DEF-spine.003"], "neck_01": ["DEF-neck"]}.get(n, [])

    def turn(s):
        """Each bone's difference at rest, limbs lined up first (their arms rest straight out)."""
        s.world = s.src.matrix_world.to_3x3().normalized()
        s.fix = {}
        child = lambda b: (b.children[0].head_local - b.head_local) if b.children else (b.tail_local - b.head_local)
        pick = lambda b, k: next(c for c in b.children if k in c.name).head_local
        for t, n in s.names.items():
            tb, sb = s.rig.data.bones[t], s.src.data.bones[n]
            line = Quaternion()
            if any(k in t for k in ("arm", "thigh", "calf", *FINGERS)):
                line = child(tb).normalized().rotation_difference((s.world @ child(sb)).normalized())
            elif t.startswith("hand"):
                def frame(b, m):
                    y = (m @ (pick(b, "middle") - b.head_local)).normalized()
                    x = m @ (pick(b, "index") - pick(b, "pinky"))
                    x = (x - y * x.dot(y)).normalized()
                    return Matrix((x, y, x.cross(y))).transposed()
                line = (frame(sb, s.world) @ frame(tb, Matrix.Identity(3)).transposed()).to_quaternion()
            s.fix[t] = (s.world @ sb.matrix_local.to_3x3().normalized()).inverted(), line.to_matrix() @ tb.matrix_local.to_3x3()
        hips = s.src.data.bones[s.names["pelvis"]]
        s.h0 = s.src.matrix_world @ hips.head_local
        s.k = s.rig.data.bones["pelvis"].head_local.z / s.h0.z

    def use(s, clip):
        act = s.actions[clip]
        s.src.animation_data.action = act
        if act.slots:
            s.src.animation_data.action_slot = act.slots[0]
        return act.frame_range

    def pose(s, frame, relax):
        bpy.context.scene.frame_set(int(frame), subframe=frame - int(frame))
        W = {}
        for b in s.rig.data.bones:
            t, pb = b.name, s.rig.pose.bones[b.name]
            base = W[b.parent.name] @ (b.parent.matrix_local.inverted() @ b.matrix_local) if b.parent else b.matrix_local.copy()
            m = base
            if t in s.names:
                theirs = s.src.pose.bones[s.names[t]].matrix
                rot = ((s.world @ theirs.to_3x3().normalized()) @ s.fix[t][0] @ s.fix[t][1]).normalized()
                loc = base.to_translation()
                if t == "pelvis":
                    loc = b.matrix_local.to_translation() + ((s.src.matrix_world @ theirs).to_translation() - s.h0) * s.k
                m = Matrix.Translation(loc) @ rot.to_4x4()
            local = base.inverted() @ m
            q = local.to_quaternion()
            if relax and any(k in t for k in FINGERS):
                q = q.slerp(Quaternion(), relax)
                m = base @ q.to_matrix().to_4x4()
            W[t] = m
            pb.rotation_quaternion = q
            pb.location = local.to_translation() if t == "pelvis" else (0, 0, 0)


class Clips:
    def __init__(s):
        s.rig = kit.human("canon", dict(gender=.5, age=.5, muscle=.5, weight=.5, proportions=.5, height=.5, cupsize=.5, firmness=.5))[1]
        for o in list(bpy.data.objects):
            if o is not s.rig and o.name != s.rig.name:
                bpy.data.objects.remove(o, do_unlink=True)
        s.B = s.rig.data.bones
        s.k = max(b.tail_local.z for b in s.B) / 1.7
        for pb in s.rig.pose.bones:
            pb.rotation_mode = "QUATERNION"
        bpy.context.scene.render.fps = FPS
        s.lib = {1: Source(UAL1, s.rig), 2: Source(UAL2, s.rig)}
        s.done = []
        s.ends = {}
        for side in "lr":
            e = bpy.data.objects.new("reach_" + side, None)
            bpy.context.scene.collection.objects.link(e)
            s.ends[side] = e
            hx, y = s.palm(side)
            thumb = s.B["thumb_03_" + side].tail_local - s.B["index_01_" + side].head_local
            setattr(s, "curl_" + side, 1. if hx.cross(y).dot(thumb) > 0 else -1.)

    def palm(s, side):
        """At rest: across the palm towards the forefinger, and along the fingers."""
        x = (s.B["index_01_" + side].head_local - s.B["pinky_01_" + side].head_local).normalized()
        y = s.B["middle_01_" + side].head_local - s.B["hand_" + side].head_local
        return x, (y - x * y.dot(x)).normalized()

    # --- posing
    def reach(s, on, sides="lr"):
        for side in sides:
            for bone, kind in (("lowerarm_", "IK"), ("hand_", "COPY_ROTATION")):
                pb = s.rig.pose.bones[bone + side]
                for c in list(pb.constraints):
                    pb.constraints.remove(c)
                if on:
                    c = pb.constraints.new(kind)
                    c.target = s.ends[side]
                    if kind == "IK":
                        c.chain_count = 2

    def hand(s, side, at, across, fingers):
        """Leads a hand to `at` (metres on a 1.7 m body, -y in front, +x their left): `across` the way
        the forefinger's side points (along whatever they grip), `fingers` the way they point."""
        x = Vector(across).normalized()
        y = Vector(fingers)
        y = (y - x * y.dot(x)).normalized()
        rx, ry = s.palm(side)
        rest = Matrix((rx, ry, rx.cross(ry))).transposed()
        turn = Matrix((x, y, x.cross(y))).transposed() @ rest.transposed() @ s.B["hand_" + side].matrix_local.to_3x3()
        s.ends[side].matrix_world = Matrix.Translation(Vector(at) * s.k) @ turn.to_4x4()

    def lean(s, forward, twist=0., side=0.):
        for n in ("spine_01", "spine_02", "spine_03"):
            pb = s.rig.pose.bones[n]
            m = s.B[n].matrix_local.to_3x3().inverted()
            for axis, a in (((1, 0, 0), forward), ((0, 0, 1), twist), ((0, 1, 0), side)):
                pb.rotation_quaternion = pb.rotation_quaternion @ Quaternion(m @ Vector(axis), a / 3)

    def nod(s, down, turn=0.):
        pb = s.rig.pose.bones["head"]
        m = s.B["head"].matrix_local.to_3x3().inverted()
        pb.rotation_quaternion = pb.rotation_quaternion @ Quaternion(m @ Vector((1, 0, 0)), down) @ Quaternion(m @ Vector((0, 0, 1)), turn)

    def sink(s, down, back=0.):
        """Lowers the hips; the legs are the borrowed stance's, so only a little."""
        pb = s.rig.pose.bones["pelvis"]
        pb.location = pb.location + s.B["pelvis"].matrix_local.to_3x3().inverted() @ Vector((0, back, -down))

    def grip(s, side, tight):
        for f in FINGERS[:4]:
            for i, q in (("01", 1.), ("02", 1.15), ("03", .8)):
                n = f"{f}_{i}_{side}"
                axis = (s.B[n].matrix_local.to_3x3().inverted() @ s.palm(side)[0]).normalized()
                s.rig.pose.bones[n].rotation_quaternion = Quaternion(axis, tight * q * getattr(s, "curl_" + side))

    # --- recording
    def record(s, name, frames, pose):
        """Poses the rig at each frame and keys what came out (reaching and all)."""
        out = []
        for f in range(frames + 1):
            pose(f / frames)
            bpy.context.view_layer.update()
            row = {}
            for b in s.B:
                m = s.rig.pose.bones[b.name].matrix
                base = s.rig.pose.bones[b.parent.name].matrix @ (b.parent.matrix_local.inverted() @ b.matrix_local) if b.parent else b.matrix_local
                local = base.inverted() @ m
                row[b.name] = local.to_quaternion(), local.to_translation()
            out.append(row)
        s.done.append((name, out))
        print("CLIP", name, round(frames / FPS, 2), "s")

    def borrowed(s):
        for name, (theirs, lib, relax) in BORROWED.items():
            src = s.lib[lib]
            a, b = src.use(theirs)
            n = max(2, round(b - a))
            s.record(name, n, lambda u: src.pose(a + (b - a) * u, relax))
            row = s.done[-1][1]
            if name in ("walk", "stroll", "carry", "jog"):
                s.pace(name, a, b, lambda u: src.pose(a + (b - a) * u, relax))

    def brisk(s, much=.42):
        """Between the walk and the run, stride for stride: the pace they cross the village at."""
        walk, run = (dict(s.done)[n] for n in ("walk", "jog"))
        at = lambda rows, u: rows[round((u % 1.) * (len(rows) - 1))]
        legs = ("thigh_l", "thigh_r", "calf_l", "calf_r")
        apart = lambda o: sum(at(walk, i / 16)[n][0].rotation_difference(at(run, i / 16 + o)[n][0]).angle for i in range(16) for n in legs)
        shift = min((i / 32 for i in range(32)), key=apart)

        def pose(u):
            a, b = at(walk, u), at(run, u + shift)
            for n, (q, p) in a.items():
                pb = s.rig.pose.bones[n]
                pb.rotation_quaternion = q.slerp(b[n][0], much)
                pb.location = p.lerp(b[n][1], much) if n == "pelvis" else (0, 0, 0)
        s.record("brisk", 28, pose)
        s.pace("brisk", 0, 28, pose)

    def pace(s, name, a, b, pose):
        """How fast a walk covers ground: how fast the planted foot slides back."""
        n = 48
        feet = {side: [] for side in "lr"}
        for i in range(n):
            pose(i / n)
            bpy.context.view_layer.update()
            for side in "lr":
                feet[side].append(s.rig.pose.bones["ball_" + side].head.copy())
        dt = (b - a) / FPS / n
        v = []
        for q in feet.values():
            low = min(p.z for p in q)
            v += [(q[(i + 1) % n].y - q[i - 1].y) / dt / 2 for i in range(n) if q[i].z < low + .035]
        v.sort()
        print("PACE", name, round(v[len(v) // 2], 3), "m/s at hips", round(s.B["pelvis"].head_local.z, 3))

    def stand(s, u, clip="Idle_Loop", at=.05, lib=1):
        a, b = s.lib[lib].use(clip)
        s.lib[lib].pose(a + (b - a) * at, .3)

    def work(s, name, seconds, pose, clip="Idle_Loop", at=.05):
        def full(u):
            s.stand(u, clip, at)
            pose(u)
        s.reach(True)
        s.record(name, round(seconds * FPS), full)
        s.reach(False)

    def staff(s, name, base, planted, pace):
        """An old man's walk: `base` with a crook in the right hand, set down with the left foot and
        left standing (it goes back at `pace`) while he passes it. Standing: held still beside him."""
        rows = dict(s.done)[base]
        n = len(rows) - 1

        def body(u):
            for b, (q, p) in rows[round(u * n) % n if base != "idle" else round(u * n)].items():
                pb = s.rig.pose.bones[b]
                pb.rotation_quaternion, pb.location = q, p if b == "pelvis" else (0, 0, 0)

        def foot(u):
            body(u)
            bpy.context.view_layer.update()
            return s.rig.pose.bones["ball_l"].head.y
        first = min((i / 32 for i in range(32)), key=foot) if pace else 0.
        T = n / FPS

        def pose(u):
            body(u)
            t, up = -.30, 0.
            if pace:
                w, reach = (u - first) % 1., pace * planted * T
                ahead = -.22 - reach / 2
                if w < planted:
                    t = ahead + reach * w / planted
                else:
                    k = (w - planted) / (1 - planted)
                    t, up = ahead + reach * (1 - smooth(k)), .10 * math.sin(k * math.pi)
            hold = -.30 + .38 * (t + .22)
            lean, side = t - hold, .05
            z = math.sqrt(max(.5, STAFF ** 2 - lean ** 2 - side ** 2)) + up
            s.lean(.13 if pace else .10), s.nod(-.06)
            d = Vector((side, -lean, z - up))
            s.hand("r", (-.27, hold, z), d, (.15, -1, 0)), s.grip("r", 1.2)
        s.reach(True, "r")
        s.record(name, n, pose)
        s.reach(False)

    def trades(s):
        s.staff("staff_idle", "idle", 0, 0)
        s.staff("staff_talk", "idle", 0, 0)
        s.staff("staff_walk", "walk", .62, 1.02)
        s.staff("staff_brisk", "brisk", .34, 3.07)

        def offer(u):  # holds something out to you
            b = math.sin(u * math.tau)
            s.lean(.10), s.nod(.05)
            s.hand("r", (-.13, -.47, 1.10 + .008 * b), (.95, -.25, 0), (.1, -1, -.05)), s.grip("r", 1.1)
        s.work("offer", 2.4, offer)
        sin, cos, tau = math.sin, math.cos, math.tau
        wave = lambda u, n=1, o=0.: sin((u * n + o) * tau)

        def both(poker, right, left, tight=1.25, drop=(0, 0, -1)):
            s.hand("r", right, poker, drop), s.hand("l", left, poker, drop)
            s.grip("r", tight), s.grip("l", tight)

        def hammer(u):  # lift to .55, hang to .64, strike by .76, rest on the iron
            q = smooth(u / .55) if u < .55 else 1. if u < .64 else 1 - ((u - .64) / .12) ** 2 if u < .76 else .06 * sin((u - .76) / .24 * math.pi)
            a = lerp(-.12, 1.75, q)
            s.lean(lerp(.30, .05, q), lerp(.10, -.16, q)), s.nod(.12)
            s.hand("r", (lerp(-.10, -.30, q), lerp(-.44, -.20, q) - .10 * sin(q * math.pi), lerp(.94, 1.40, q)), (0, -cos(a), sin(a)), (.12, -sin(a) * .9, -cos(a)))
            s.hand("l", (.26, -.42, .93), (-.45, -.85, -.10), (-.5, -.25, -.8))
            s.grip("r", 1.25), s.grip("l", 1.2)
        s.work("hammer", 1.0, hammer)

        def chop(u):  # both hands: up over the head by .55, down by .65, a rest in the log
            q = smooth(u / .55) if u < .55 else 1 - ((u - .55) / .10) ** 2 if u < .65 else .05 * sin(min(1, (u - .65) / .2) * math.pi)
            a = lerp(-.38, 2.0, q)
            d = Vector((0, -cos(a), sin(a)))
            s.lean(lerp(.62, -.12, q)), s.nod(lerp(.05, .1, q)), s.sink(.05 * (1 - q), .04 * (1 - q))
            low = Vector((.03, lerp(-.40, -.24, q) - .10 * sin(q * math.pi), lerp(.80, 1.56, q)))
            across = (-sin(a) * 0, -sin(a), -cos(a))
            s.hand("l", low, d, across), s.hand("r", low + d * .24, d, across)
            s.grip("l", 1.25), s.grip("r", 1.25)
        s.work("chop", 1.6, chop)

        def knead(u):
            q = .5 - .5 * cos(u * tau)
            s.lean(lerp(.20, .46, q), .05 * wave(u)), s.nod(.2)
            for side, x in (("l", 1), ("r", -1)):
                s.hand(side, (x * .085, lerp(-.44, -.60, q), .80 + lerp(.115, .07, q)), (-x, -.25, .05), (-x * .25, -1, lerp(-.25, -.10, q)))
                s.grip(side, .28)
        s.work("knead", 1.8, knead)

        def stoke(u):
            a = wave(u)
            d = Vector((.10, -.92, -.36))
            r = Vector((-.20, -.30 - .09 * a, 1.0 + .02 * wave(u, 2)))
            s.lean(.28 + .06 * a, .08), s.nod(.1)
            both(d, r, r + d.normalized() * .30)
        s.work("stoke", 2.6, stoke)

        def fish(u):
            t = max(wave(u, 1) * wave(u, 3, .1), 0) ** 2 * .10
            d = Vector((0, -.86, .42 + t * 2))
            s.lean(.05 - t * .3), s.nod(.12, .06 * wave(u))
            both(d, (-.13, -.24, 1.0 + t), Vector((-.02, -.24, 1.0 + t)) + d.normalized() * .26)
        s.work("fish", 5., fish)

        def saw(u):
            a = wave(u, 2)
            s.lean(.42, -.10 + .05 * a), s.nod(.15)
            s.hand("r", (-.14, -.40 - .12 * a, .95 - .03 * a), (0, -.35, .94), (0, -.94, -.35)), s.grip("r", 1.2)
            s.hand("l", (.24, -.50, .80), (-.9, -.45, 0), (-.35, -.9, -.12)), s.grip("l", .15)
        s.work("saw", 1.5, saw)

        def sweep(u):
            a = wave(u)
            d = Vector((.42 * a, -.55, -.80))
            s.lean(.22, .22 * a), s.nod(.15)
            top = Vector((-.10 + .05 * a, -.24, 1.14))
            s.hand("r", top, d, (.9, -.3, 0)), s.hand("l", top + d.normalized() * .34, d, (-.9, -.3, 0))
            s.grip("r", 1.25), s.grip("l", 1.25)
        s.work("sweep", 2.2, sweep)

        def wipe(u):
            s.lean(.36, .06 * wave(u, 2)), s.nod(.12)
            s.hand("r", (-.08 + .15 * wave(u, 2), -.52 + .08 * wave(u, 2, .25), .87), (.95, -.3, 0), (.2, -1, -.12)), s.grip("r", .15)
            s.hand("l", (.28, -.36, .87), (-.9, -.45, 0), (-.35, -.9, -.12)), s.grip("l", .15)
        s.work("wipe", 2.4, wipe)

        def dunk(u):
            q = smooth(u / .25) * (1 - smooth((u - .55) / .25))
            s.lean(lerp(.12, .80, q)), s.nod(lerp(.05, .15, q)), s.sink(.05 * q, .07 * q)
            for side, x in (("l", 1), ("r", -1)):
                s.hand(side, (x * lerp(.13, .11, q), lerp(-.36, -.44, q), lerp(1.02, .56, q)), (0, -.8, .4), (-x * .5, -.35, -.8)), s.grip(side, 1.)
        s.work("dunk", 2.8, dunk)

        def grind(u):
            w = .05 * wave(u, 2)
            s.lean(.34, w), s.nod(.18)
            both((1, 0, 0), (-.15 + w, -.44, .98), (.15 + w, -.44, .98), 1.1, (0, -.5, -.85))
            for side, x in (("l", -1), ("r", 1)):
                s.hand(side, (-x * .15 + w, -.44, .98), (x, 0, 0), (0, -.55, -.85))
        s.work("grind", 2., grind)

        def sort(u):  # take one from the heap, turn it over, set it to one side
            up, out = smooth(u / .3) * (1 - smooth((u - .85) / .15)), smooth((u - .45) / .2) * (1 - smooth((u - .82) / .15))
            s.lean(.40 - .14 * up, -.30 * out), s.nod(.18, -.2 * out)
            p = mix(mix((-.08, -.52, .90), (-.05, -.38, 1.08), up), (-.46, -.36, .93), out)
            s.hand("r", p, (.75, -.6, .1), (.45, -.8, -.4)), s.grip("r", .75)
            s.hand("l", mix((.20, -.48, .90), (.06, -.38, 1.05), up * (1 - out)), (-.8, -.5, 0), (-.35, -.9, -.2)), s.grip("l", .5)
        s.work("sort", 2.6, sort)

        def tend(u):  # bent low, hands busy by turns
            a = wave(u)
            s.lean(.92, .10 * a), s.nod(-.12), s.sink(.07, .10)
            for side, x, o in (("l", 1, a), ("r", -1, -a)):
                s.hand(side, (x * .13, -.50 - .05 * o, .60 + .07 * o), (-x * .6, -.7, .2), (-x * .2, -.5, -.85)), s.grip(side, .55 + .35 * o)
        s.work("tend", 2.2, tend)

        def hang(u):  # reaching up to something hung on a rail, turning it, down to the next
            a = wave(u)
            s.lean(-.03, .12 * a), s.nod(-.38, .15 * a)
            for side, x, o in (("l", 1, a), ("r", -1, -a)):
                s.hand(side, (x * .13 + .05 * a, -.47, 1.50 + .10 * o), (-x * .25, -.55, .8), (-x * .8, -.5, -.1)), s.grip(side, .75 + .25 * o)
        s.work("hang", 2.6, hang)

        def orate(u):  # hands behind the back, then a grand gesture
            g = smooth((u - .30) / .15) * (1 - smooth((u - .72) / .16))
            s.lean(-.06 - .03 * g, -.12 * g), s.nod(-.06 + .05 * wave(u, 3) * g)
            s.hand("r", mix((-.05, .19, .98), (-.42, -.34, 1.32 + .05 * wave(u, 4)), g), mix((0, .2, 1), (.2, -.3, 1), g), mix((1, .1, -.1), (-.55, -.8, .35), g)), s.grip("r", lerp(.6, .12, g))
            s.hand("l", (.05, .16, .96), (0, .2, 1), (-1, .1, -.1)), s.grip("l", .6)
        s.work("orate", 5., orate)

        def cheer(u):
            h = abs(wave(u, 1))
            s.lean(-.10), s.nod(-.15)
            pb = s.rig.pose.bones["pelvis"]
            s.sink(-.10 * h + .02)
            for side, x in (("l", 1), ("r", -1)):
                s.hand(side, (x * (.30 + .05 * wave(u, 2)), -.10, 1.86 + .10 * h), (0, -.6, .3), (x * .15, .05, 1)), s.grip(side, 1.1 if side == "r" else .2)
        s.work("cheer", .8, cheer)

        def drink(seat):
            def f(u):
                q = smooth(u / .28) * (1 - smooth((u - .62) / .30))
                y, z = (.12, -.37) if seat else (0, 0)
                s.nod(-.20 * q)
                s.hand("r", mix((-.22, -.36 + y, 1.12 + z), (-.145, -.215 + y, 1.44 + z), q), mix((0, -.1, 1), (.15, .75, .75), q), (.9, -.45, 0)), s.grip("r", 1.15)
                s.hand("l", (.20, -.33 + y, (.62 if seat else .98)), (-.7, -.6, .1), (-.1, -.9, -.3)), s.grip("l", .3)
            return f
        s.work("drink", 3.2, drink(False))
        s.work("sit_drink", 3.2, drink(True), "Sitting_Idle_Loop")

        def throw(u):  # the dice: back, then a flick over the table
            q, o = smooth(u / .45) * (1 - smooth((u - .5) / .14)), smooth((u - .5) / .14) * (1 - smooth((u - .78) / .2))
            s.lean(.10 + .18 * o), s.nod(.15)
            s.hand("r", mix(mix((-.18, -.36, .80), (-.27, -.12, .98), q), (-.08, -.58, .86), o), mix((.6, -.5, .5), (.9, -.2, 0), o), (.3, -.9, -.25)), s.grip("r", lerp(.9, .1, o))
            s.hand("l", (.20, -.35, .62), (-.7, -.6, .1), (-.1, -.9, -.3)), s.grip("l", .3)
        s.work("throw", .9, throw, "Sitting_Idle_Loop")

        def fiddle(u):
            b = wave(u, 2)
            s.lean(.02, .10, .05 * wave(u)), s.nod(.10, .28)
            s.hand("l", (.37, -.41, 1.24), (.68, -.72, -.08), (-.35, -.2, .9)), s.grip("l", .9)
            s.hand("r", (-.20 - .13 * b, -.36, 1.30 - .05 * b), (.92, 0, .30), (.25, -.75, -.5)), s.grip("r", .8)
        s.work("fiddle", 1.2, fiddle)

        def sleep(u):
            pb = s.rig.pose.bones["pelvis"]
            s.lean(.012 * wave(u)), s.nod(0, .25)
            s.hand("r", (-.02, -.165 - .006 * wave(u), 1.10), (0, 0, 1), (1, -.1, -.1)), s.grip("r", .3)
            s.hand("l", (.24, .02, .82), (0, -1, 0), (.1, 0, -1)), s.grip("l", .3)
        s.work("sleep", 4.5, sleep)

    # --- the things they hold
    def tools(s):
        """Each lies along the gripping hand's palm, its working end towards the forefinger."""
        import bmesh
        mats = {}

        def mat(name, col, rough, metal=0.):
            m = bpy.data.materials.new("pp_" + name)
            m.use_nodes = True
            b = m.node_tree.nodes["Principled BSDF"]
            b.inputs["Base Color"].default_value, b.inputs["Roughness"].default_value, b.inputs["Metallic"].default_value = (*col, 1), rough, metal
            mats[name] = m
        mat("wood", (.24, .13, .06), .8), mat("iron", (.16, .16, .17), .42, .8), mat("pale", (.62, .50, .30), .9), mat("cloth", (.66, .60, .48), .95), mat("clay", (.42, .22, .12), .8)
        mat("varnish", (.30, .10, .035), .35)

        def rod(a, b, r0, r1=None, m="wood", n=8, flat=1.):
            return ("rod", Vector(a), Vector(b), r0, r1 or r0, m, n, flat)
        bits = {  # x along the grip, y the way the fingers point, z out of the back of the hand
            "hammer": ("r", [rod((-.08, 0, 0), (.32, 0, 0), .014), rod((.31, -.075, 0), (.31, .085, 0), .028, .028, "iron")]),
            "tongs": ("l", [rod((-.06, 0, 0), (.36, .012, 0), .008, .006, "iron", 6), rod((-.06, .02, 0), (.36, -.004, 0), .008, .006, "iron", 6)]),
            "axe": ("r", [rod((-.12, 0, 0), (.66, 0, 0), .016), rod((.60, -.045, 0), (.60, .05, 0), .030, .026, "iron", 6, .45), rod((.60, .05, 0), (.60, .15, 0), .034, .075, "iron", 6, .12)]),
            "poker": ("r", [rod((-.12, 0, 0), (.02, 0, 0), .014), rod((.02, 0, 0), (.95, 0, 0), .008, .007, "iron", 6)]),
            "rod": ("r", [rod((-.25, 0, 0), (.45, 0, 0), .015, .011), rod((.45, 0, 0), (2.2, 0, .0), .010, .003, "pale", 6)]),
            "saw": ("r", [rod((-.05, 0, 0), (.05, 0, 0), .017), rod((-.055, .03, 0), (-.03, .60, 0), .055, .022, "iron", 4, .03)]),
            "broom": ("r", [rod((-.18, 0, 0), (1.02, 0, 0), .013), rod((.98, 0, 0), (1.32, 0, 0), .035, .095, "pale", 8, .5)]),
            "cloth": ("r", [rod((-.09, .02, -.030), (.09, .05, -.030), .06, .055, "cloth", 7, .18)]),
            "mug": ("r", [rod((-.055, .045, -.02), (.065, .045, -.02), .042, .046, "clay", 12)]),
            "fiddle": ("l", [rod((.07, 0, 0), (-.18, 0, 0), .012, .013, "wood"), rod((-.15, 0, 0), (-.28, 0, 0), .070, .080, "varnish", 12, -.32), rod((-.27, 0, 0), (-.44, 0, 0), .070, .098, "varnish", 12, -.32)]),
            "staff": ("r", [rod((-STAFF * 1.05, 0, 0), (.42, 0, 0), .013, .012), *[rod((.42 + .055 * math.sin(a), -.055 + .055 * math.cos(a), 0), (.42 + .055 * math.sin(b), -.055 + .055 * math.cos(b), 0), .012, .011)
                             for a, b in [(k * .6, (k + 1) * .6 + .05) for k in range(6)]]]),
            "bow": ("r", [rod((-.06, .02, 0), (.62, .02, 0), .005, .004, "varnish", 5)]),
        }
        s.held = []
        for name, (side, parts) in bits.items():
            bm = bmesh.new()
            order = []
            for _, a, b, r0, r1, m, n, flat in parts:
                if m not in order:
                    order.append(m)
                d = b - a
                x = d.normalized()
                zz = Vector((0, 0, 1))
                yy = zz.cross(x).normalized()
                rings = []
                for p, r in ((a, r0), (b, r1)):
                    rings.append([bm.verts.new(p + yy * math.cos(i / n * math.tau) * r * (-flat if flat < 0 else 1) + zz * math.sin(i / n * math.tau) * r * (1 if flat < 0 else flat)) for i in range(n)])
                fs = [bm.faces.new([rings[0][i], rings[0][(i + 1) % n], rings[1][(i + 1) % n], rings[1][i]]) for i in range(n)]
                fs += [bm.faces.new(rings[0][::-1]), bm.faces.new(rings[1])]
                for f in fs:
                    f.material_index, f.smooth = order.index(m), len(f.verts) == 4 and n > 6
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            me = bpy.data.meshes.new("Tool_" + name)
            bm.to_mesh(me)
            bm.free()
            for m in order:
                me.materials.append(mats[m])
            o = bpy.data.objects.new("Tool_" + name, me)
            bpy.context.scene.collection.objects.link(o)
            # in the fist: a little out from the palm's middle, where the curled fingers meet it
            hx, y = s.palm(side)
            z = hx.cross(y)
            inside = z * (getattr(s, "curl_" + side))
            b = s.B["hand_" + side]
            mid = sum((s.B[f"{f}_01_{side}"].head_local for f in FINGERS[:4]), Vector()) / 4
            at = mid + y * .008 + inside * .026
            frame = Matrix.Translation(at) @ Matrix((hx, y, z)).transposed().to_4x4()
            o.parent, o.parent_type, o.parent_bone = s.rig, "BONE", b.name
            bpy.context.view_layer.update()
            o.matrix_world = frame
            s.held.append(o)

    def write(s):
        for lib in s.lib.values():
            for o in lib.new:
                bpy.data.objects.remove(o, do_unlink=True)
        for a in list(bpy.data.actions):
            bpy.data.actions.remove(a)
        s.rig.animation_data_clear()
        for pb in s.rig.pose.bones:
            pb.rotation_quaternion, pb.location = Quaternion(), (0, 0, 0)
        bpy.context.view_layer.update()
        s.tools()
        ad = s.rig.animation_data_create()
        for name, rows in s.done:
            if name == "jog":  # (only there to make the brisk walk from)
                continue
            act = bpy.data.actions.new(name)
            ad.action = act
            last = {}
            for f, row in enumerate(rows):
                for n, (q, p) in row.items():
                    pb = s.rig.pose.bones[n]
                    if n in last and last[n].dot(q) < 0:
                        q = -q
                    last[n] = q
                    pb.rotation_quaternion = q
                    pb.keyframe_insert("rotation_quaternion", frame=f)
                    if n == "pelvis":
                        pb.location = p
                        pb.keyframe_insert("location", frame=f)
            t = ad.nla_tracks.new()
            t.name = name
            t.strips.new(name, 0, act)
            t.mute = True
            ad.action = None
        for pb in s.rig.pose.bones:
            pb.rotation_quaternion, pb.location = Quaternion(), (0, 0, 0)
        kit.only(s.rig, *s.held)
        path = kit.OUT + "/clips.glb"
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_animations=True, export_animation_mode="NLA_TRACKS",
                                  export_force_sampling=False, export_yup=True, export_optimize_animation_size=True)
        bpy.ops.wm.save_as_mainfile(filepath=kit.WORK + "/kit_clips.blend")
        print("WROTE", path, os.path.getsize(path) // 1024, "KB")


if __name__ == "__main__":
    kit.canon()
    kit.wipe()
    c = Clips()
    c.borrowed()
    c.brisk()
    c.trades()
    c.write()
