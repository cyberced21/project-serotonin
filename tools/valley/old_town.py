"""The old town's plan (plans/old-town.md, phase 5; layout A of oldtown_layouts.py, "one great
square"), for make_layout.py: where everything stands, the lanes, the rows of joined houses, the
ground they stand on. In the design's frame: x east, z south, metres.

A building's own frame: its door faces +z; `yaw` (degrees) turns it, 0 facing south, 90 east.
check() says what stands in what; python tools/valley/old_town.py plan.png draws it.
"""
import math, sys

SQUARE = [(155.4, 196.4), (175, 197), (194, 198.5), (193.4, 214), (192, 229), (174, 231.2), (154.6, 232), (155.1, 214)]
CENTER = (175, 214)            # the square's middle: the green's anchor, the market hall
HALL = (CENTER, 0)


def smooth(pts, n=3):
    """Corner cutting, ends kept: a lane that bends, not one that turns corners."""
    for _ in range(n):
        out = [pts[0]]
        for a, b in zip(pts, pts[1:]):
            out += [(a[0] * .75 + b[0] * .25, a[1] * .75 + b[1] * .25), (a[0] * .25 + b[0] * .75, a[1] * .25 + b[1] * .75)]
        pts = out + [pts[-1]]
    return [pts[0]] + [p for a, p in zip(pts, pts[1:]) if math.dist(a, p) > .05]


# the lanes, each out from the square: id -> (name, width, line)
LANES = {
    "lane_west": ("The lane to the canyon", 4.4, smooth([(154.9, 213.2), (147, 213.2), (138, 210), (128, 212), (118, 216), (106, 215), (88, 214), (70, 214)])),
    "lane_north": ("The lane to the lake", 3.6, smooth([(172.7, 196.6), (173, 183), (167, 172), (155, 162), (148, 150)])),
    "lane_south": ("The lane to the farm", 4.0, smooth([(176.2, 231), (175.5, 242), (169, 254), (158, 268), (149, 282), (142, 306)])),
    "lane_east": ("The lane over the bridge", 4.6, [(193.6, 211.5), (204, 212), (226, 212)]),
    "mill_path": ("The quay, and the path to the mill", 3.2, smooth([(204.6, 212), (204, 226), (201.4, 240), (203.2, 252), (198, 267), (190, 272)])),
}

# --- the houses in rows ---------------------------------------------------------------------------
# (tools/blender/oldtown_kit.py: widths; each 8 m deep, its front in the middle of +z)
WIDTH = {"a": 7.0, "b": 6.4, "c": 6.6, "d": 7.2, "e": 6.4, "f": 6.8}
DEPTH = 8.0


def length(pts):
    return sum(math.dist(a, b) for a, b in zip(pts, pts[1:]))


def along(pts, s):
    for a, b in zip(pts, pts[1:]):
        d = math.dist(a, b)
        if s <= d or b is pts[-1]:
            t = s / d
            return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t), ((b[0] - a[0]) / d, (b[1] - a[1]) / d)
        s -= d


def edge(id, side, back=0.0):
    """A lane's edge: `side` 1 on its right going out, -1 on its left; `back` m further off."""
    _, width, pts = LANES[id]
    out, n = [], max(2, int(length(pts)))
    for i in range(n + 1):
        p, d = along(pts, length(pts) * i / n)
        o = (width / 2 + back) * side
        out.append((p[0] - d[1] * o, p[1] + d[0] * o))
    return out


def row(line, side, kinds, start=0.0):
    """Houses side by side with their front corners on `line`, standing on its right (1) or left (-1):
    [(kind, x, z, yaw)]. Each one's front corners are its own width apart, whatever the bend."""
    out = []
    L = length(line)
    s = start
    p, _ = along(line, s)
    for k in kinds:
        t = s
        while math.dist(p, along(line, t)[0]) < WIDTH[k] and t < L + 20:
            t += .02
        q, _ = along(line, t)
        u = ((q[0] - p[0]) / WIDTH[k], (q[1] - p[1]) / WIDTH[k])
        n = (-u[1] * side, u[0] * side)  # into the house
        out.append((k, (p[0] + q[0]) / 2 + n[0] * DEPTH / 2, (p[1] + q[1]) / 2 + n[1] * DEPTH / 2, math.degrees(math.atan2(-n[0], -n[1]))))
        s, p = t, q
    return out


SETBACK = .25
ROWS = [
    # round the square
    row([(155.3, 203.6), (155.1, 214)], 1, "c"),
    row([(155.0, 216.4), (154.6, 231)], 1, "da"),
    row([(152.6, 232.1), (174.6, 231.2)], 1, "fbc"),
    row([(178.6, 230.8), (192, 229.2)], 1, "ce"),
    row([(193.3, 214.6), (192.1, 229)], -1, "da"),
    # and down the lanes
    row(edge("lane_west", 1, SETBACK), 1, "bcf", 9.6),
    row(edge("lane_west", -1, SETBACK), -1, "ead", 9.6),
    row(edge("lane_north", -1, SETBACK), -1, "fb", 20.0),
    row(edge("lane_north", 1, SETBACK), 1, "ec", 37.0),
    row(edge("lane_south", -1, SETBACK), -1, "ac", 11.0),
    row(edge("lane_south", 1, SETBACK), 1, "eda", 13.0),
]


def facing_lane(id, s, side, front):
    """Beside a lane, `s` m along it, facing it: (x, z, yaw), its front (its own z) at the edge."""
    p, d = along(LANES[id][2], s)
    n = (-d[1] * side, d[0] * side)
    o = LANES[id][1] / 2 + front
    return (round(p[0] + n[0] * o, 2), round(p[1] + n[1] * o, 2), round(math.degrees(math.atan2(-n[0], -n[1])), 1))


# --- everything with a name ----------------------------------------------------------------------
# id: (x, z, yaw)
PLACES = {
    "town_hall": (162.2, 190.9, 1.5),           # on the square's north side
    "tavern": (182.4, 192.4, 0),
    "baker": (198.1, 203.3, -90),               # its east side, by the bridge's lane
    "clock_tower": (151.7, 199.6, 90),          # the north-west corner
    "home": facing_lane("lane_north", 26.0, 1, 9.6),
    "smithy": (106.5, 206.5, 0), "prospector": (107, 224.5, 180), "ore_store": (94.5, 221.5, 180),
    "woodcutter": (221.6, 200.2, 0), "timber_yard": (219.8, 218.9, 180), "woodshed": (219.6, 189.6, 0),
    "fisher": (191.4, 243.6, 90), "washhouse": (189.4, 262.5, 90),
    "barn": (139, 270, 90), "stable": (131, 287, 90), "storehouse": (172, 279, -60),
    "granary": (160, 291, -70), "cart_shed": (128, 301, 90),
    "chapel": (142, 171, 40), "empty_cottage": (133, 152, 90),
    "pump": (149.6, 161.2, 0), "green": (*CENTER, 0), "allotments": (110, 152, 0),
}
# level ground under what stands clear of the town's own (their radius, m: Hearthvale's else)
PADS = {"woodcutter": None, "timber_yard": None, "barn": None, "stable": None, "storehouse": None, "granary": None, "cart_shed": None, "town_hall": None, "tavern": None, "baker": None, "clock_tower": None, "home": None,
        "fisher": None, "washhouse": None, "chapel": None, "smithy": None, "prospector": None, "ore_store": None, "pump": None}
# where each stands on the ground: (x0, z0, x1, z1) in its own frame, all its tiers and add-ons
BOX = {
    "town_hall": (-6.6, -7.9, 5.9, 5.3), "tavern": (-6.9, -9.1, 7.6, 5.2), "baker": (-7.4, -5.8, 5.7, 5.5), "home": (-7.7, -5.9, 6.9, 8.1),
    "smithy": (-4.6, -7.6, 4.7, 3.6), "prospector": (-5.4, -6.8, 5.7, 3.0), "woodcutter": (-5.6, -4.9, 5.3, 4.8), "fisher": (-4.2, -3.7, 4.4, 6.7),
    "clock_tower": (-3.3, -3.3, 3.3, 3.3), "ore_store": (-3.3, -2, 3.3, 1.6), "timber_yard": (-3.9, -4.0, 3.9, 4.4), "woodshed": (-2.3, -1.7, 2.3, 1.7),
    "washhouse": (-4.1, -3.9, 9.9, 4.1), "barn": (-5, -7.9, 5, 9), "stable": (-4.1, -5.9, 4.1, 6), "storehouse": (-5, -5.9, 5, 6),
    "granary": (-2.8, -2.8, 3, 3.2), "cart_shed": (-3.3, -2.4, 3.3, 2.5), "chapel": (-4.1, -6.5, 4.1, 7.5), "empty_cottage": (-4.1, -3.9, 4.1, 4.3),
}

# the working yards, in each building's frame: {thing: [x, z, yaw]} and its stations' {motion: [x, z, yaw]}
# (Hearthvale's else). A station faces its thing.
YARDS = {
    "town_hall": ({}, {"TEND": [-1.1, 11.1, -116]}),  # (at the noticeboard, before it, a little to its side)
    "tavern": ({"table_large": [4.4, 7.6, 0]}, {"WIPE": [4.4, 8.9, 180]}),
    "woodcutter": ({"chopping_log": [6.0, 7.2, 0], "woodpile": [6.6, -7.6, 0], "workbench": [3.6, -8.4, 0], "axe": [7.2, 8.0, 0]},
                   {"CHOP": [6.0, 8.4, 180], "TEND": [6.6, -5.9, 180], "SAW": [3.6, -7.1, 180]}),
    # the jetty across the quay; the fish cleaned and hung beside the house
    "fisher": ({"jetty_deck": [0.6, 14.6, 90], "gutting_table": [5.6, 3.6, 90], "fish_rack": [7.0, 5.2, 0]},
               {"FISH": [0.6, 16.0, 0], "SORT": [7.0, 3.6, -90], "HANG": [7.0, 6.15, 180]}),
}

# ...and a yard of its own, whole. Greta works indoors, open to the lane: one forge, the one that's mended
# and bettered (the anvil, the hearth, the barrel or trough, the grindstone: oldtown_buildings.smithy).
OWN_YARDS = {
    "smithy": {"props": [["metal_crate", [8.4, -6.6], 17.19, True]],
               "stations": [[[0.5, -0.47], 0.0, "HAMMER", 1], [[0.0, -1.15], 180.0, "STOKE", 1], [[-0.85, 0.9], -90.0, "DUNK", 1], [[1.2, 1.25], 90.0, "GRIND", 3]]},
}

# --- on the square (the green's frame: metres from its middle, and which way it faces) --------------
SPOTS = {
    "noticeboard": [-15.0, -12.6, 35],
    "Lamp1": [-9.6, -6.6, 0], "Lamp2": [9.6, -6.6, 0], "Lamp3": [9.6, 6.6, 0], "Lamp4": [-9.6, 6.6, 0],
    "BenchA": [-10.5, 14.4, 180], "BenchB": [9.0, 13.6, 180], "woodcutter_Bench": [-10.5, 14.4, 180], "fisher_Bench": [9.0, 13.6, 180],
    "Crates1": [-8.7, 1.6, 20],
    "baker_cottage_Square": [10.4, 2.0, -100], "prospector_cottage_Square": [-10.6, -4.0, 100],
    "benches/0": [-17.6, -6.4, 90], "benches/1": [16.6, -8.0, -90],
    "flower_boxes/0": [-9.6, -4.6, 90], "flower_boxes/1": [9.6, -4.6, -90], "flower_boxes/2": [9.6, 4.6, -90], "flower_boxes/3": [-9.6, 4.6, 90],
    "well/0": [-15.0, 8.6, 60], "fountain/0": [15.2, 10.6, -50],
    "deco_weathervane/0": [4.6, -12.2, 0], "deco_cart/0": [-17.0, 14.6, 120],
    "stall": [-4.4, 12.6, 180],
    "Arrive": [1.0, 15.6, 187],  # (you, in a new world: in from the farm, the hall before you)
}
RING = [(-12.6, -4), (-12.6, 4), (-9.4, 9.6), (0, 9.6), (9.4, 9.6), (12.6, 4), (12.6, -4), (9.4, -9.6), (0, -9.6), (-9.4, -9.6), (-12.6, -4)]


def world(id, p):
    """Building `id`'s own point (x, z) on the plan."""
    x, z, yaw = PLACES[id][:3]
    a = math.radians(yaw)
    return (x + p[0] * math.cos(a) + p[1] * math.sin(a), z - p[0] * math.sin(a) + p[1] * math.cos(a))


def green(x, z):
    return (CENTER[0] + x, CENTER[1] + z)


DOORS = {"town_hall": (.8, 6.4), "tavern": (-1.0, 6.4), "baker": (0, 6.2), "home": (1.0, 8.6), "smithy": (3.3, 4.6), "prospector": (0, 4.6),
         "woodcutter": (.6, 6.0), "fisher": (1.0, 7.4), "washhouse": (0, 5.0), "chapel": (0, 8.4), "empty_cottage": (0, 5.4),
         "barn": (0, 10.2), "stable": (0, 7.2), "storehouse": (0, 7.2), "clock_tower": (0, 4.6)}


def walkways():
    """The ways people walk: [(id, points, stroll)]: round the hall, out along each lane, and a
    spur to each door."""
    ring = [green(*p) for p in RING]
    W, N, So, E, Q = (LANES[k][2] for k in ("lane_west", "lane_north", "lane_south", "lane_east", "mill_path"))
    out = [("walk_hall", [green(1.7, 9.6), green(1.7, 5.2), green(1.7, 0), green(-4.8, 0)], False),  # in to the stalls
           ("walk_hall_east", [green(1.7, 0), green(4.8, 0)], False),
           ("walk_green", ring, True),
           ("walk_lane_west", [green(-12.6, 0), (160, 213.6)] + W[:-1], False),
           ("walk_lane_north", [green(0, -9.6)] + N, False),
           ("walk_lane_south", [green(0, 9.6)] + So, False),
           ("walk_lane_east", [green(12.6, 0)] + E, False),
           ("walk_quay", Q[:-2], False)]

    def spur(id, *via):
        out.append(("walk_" + id, [world(id, DOORS[id])] + list(via), False))
    near = lambda k, p: min((q for q in LANES[k][2]), key=lambda q: math.dist(q, p))
    spur("town_hall", green(-9.4, -9.6))
    spur("tavern", green(9.4, -9.6))
    spur("baker", green(12.6, -4))
    spur("clock_tower", green(-12.6, -4))
    for id, k in (("home", "lane_north"), ("smithy", "lane_west"), ("prospector", "lane_west"), ("woodcutter", "lane_east"), ("fisher", "mill_path"),
                  ("washhouse", "mill_path"), ("chapel", "lane_north"), ("empty_cottage", "lane_north"), ("barn", "lane_south"), ("stable", "lane_south"), ("storehouse", "lane_south")):
        a = world(id, DOORS[id])
        spur(id, near(k, a))
    # Bram's bench and woodpile, on the level behind his house
    out.append(("walk_woodcutter_yard", [world("woodcutter", DOORS["woodcutter"]), (227.8, 205.6), (228.2, 196.0), (226.6, 194.3)], False))
    # Rosa's yard, round behind the tavern's end
    out.append(("walk_baker_yard", [green(12.6, -4), (191.6, 200.5), (192.6, 193.0), (196.0, 188.6)], False))
    return out


# --- the ground -----------------------------------------------------------------------------------
# level under the town as far as the quay; and a shelf cut into the far bank's foot for Bram
FLATS = [
    ("village_flat", "The town's ground", [(92, 178), (118, 160), (144, 148), (170, 146), (186, 158), (194, 178), (201, 194), (206, 210), (206, 228), (203, 242), (204, 254),
                                          (199, 272), (184, 288), (164, 303), (120, 306), (112, 280), (94, 250)], 3.0, 13),
    ("woodcutter_flat", "Bram's ground", [(216, 185), (236, 185), (237, 208), (229, 222), (216, 223)], 3.5, 6),
    ("mill_flat", "The mill's ground", [(189, 271), (203, 271), (203, 286), (189, 286)], 2.5, 5),  # (lower: its wheel is in the river)
]


# --- checks ---------------------------------------------------------------------------------------
def corners(x, z, yaw, box):
    a = math.radians(yaw)
    return [(x + u * math.cos(a) + v * math.sin(a), z - u * math.sin(a) + v * math.cos(a)) for u, v in ((box[0], box[3]), (box[2], box[3]), (box[2], box[1]), (box[0], box[1]))]


def overlap(p, q):
    """How deep two convex shapes are into each other (0: clear)."""
    best = 1e9
    for poly in (p, q):
        for a, b in zip(poly, poly[1:] + poly[:1]):
            L = math.dist(a, b)
            n = (-(b[1] - a[1]) / L, (b[0] - a[0]) / L)
            u = [v[0] * n[0] + v[1] * n[1] for v in p]
            w = [v[0] * n[0] + v[1] * n[1] for v in q]
            best = min(best, min(max(u), max(w)) - max(min(u), min(w)))
    return max(best, 0)


def seg_dist(p, a, b):
    dx, dz = b[0] - a[0], b[1] - a[1]
    t = max(0, min(1, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dz) / (dx * dx + dz * dz)))
    return math.hypot(p[0] - a[0] - dx * t, p[1] - a[1] - dz * t)


def rim(poly, step=.4):
    return [(a[0] + (b[0] - a[0]) * i / n, a[1] + (b[1] - a[1]) * i / n)
            for a, b in zip(poly, poly[1:] + poly[:1]) for n in [max(1, int(math.dist(a, b) / step))] for i in range(n)]


def inside(p, poly):
    s = 0
    for a, b in zip(poly, poly[1:] + poly[:1]):
        if (a[1] > p[1]) != (b[1] > p[1]) and p[0] < (b[0] - a[0]) * (p[1] - a[1]) / (b[1] - a[1]) + a[0]:
            s ^= 1
    return bool(s)


def houses():
    """Every house in the rows: [(id, kind, x, z, yaw)]."""
    out = []
    for r in ROWS:
        for k, x, z, yaw in r:
            out.append(("house_%02d" % (len(out) + 1), k, x, z, yaw))
    return out


def solids():
    out = {id: corners(x, z, yaw, (-WIDTH[k] / 2, -DEPTH / 2, WIDTH[k] / 2, DEPTH / 2)) for id, k, x, z, yaw in houses()}
    for id, b in BOX.items():
        out[id] = corners(*PLACES[id][:3], b)
    out["the hall"] = corners(*CENTER, 0, (-7.8, -4.8, 7.8, 4.8))
    return out


def check(river=()):
    """What stands where it shouldn't, as sentences."""
    bad, S = [], solids()
    ids = list(S)
    for i, a in enumerate(ids):
        for b in ids[i + 1:]:
            o = overlap(S[a], S[b])
            both = a.startswith("house") and b.startswith("house")
            if o > (2.6 if both else .15):  # (neighbours round a bend run into each other at the back: unseen)
                bad.append("%s is %.1f m into %s" % (a, o, b))
        R = rim(S[a])
        for k, (_, width, pts) in LANES.items():
            d = min(seg_dist(p, *q) for p in R for q in zip(pts, pts[1:]))
            if d < width / 2 - .1:
                bad.append("%s stands in %s (%.1f m from its middle)" % (a, k, d))
        if river:
            d = min(seg_dist(p, *q) for p in R for q in zip(river, river[1:]))
            if d < 3.0:
                bad.append("%s is in the river (%.1f m from its middle)" % (a, d))
        if a != "the hall":
            o = max((min(seg_dist(p, *q) for q in zip(SQUARE, SQUARE[1:] + SQUARE[:1])) for p in R if inside(p, SQUARE)), default=0)
            if o > 1.7:
                bad.append("%s stands %.1f m into the square" % (a, o))
    things = {k: green(*v[:2]) for k, v in SPOTS.items()}
    for b, (props, stations) in YARDS.items():
        for k, v in {**props, **stations}.items():
            things["%s's %s" % (b, k)] = world(b, v[:2])
    for t, p in things.items():
        for a, q in S.items():
            if inside(p, q) or min(math.dist(p, r) for r in rim(q)) < .5:
                bad.append("%s is in %s" % (t, a))
    for id, pts, _ in walkways():
        for a, q in S.items():
            if a == "the hall" and id.startswith("walk_hall"):  # (it's open: they walk between its posts)
                continue
            for u, v in zip(pts, pts[1:]):
                n = max(1, int(math.dist(u, v) / .3))
                if any(inside((u[0] + (v[0] - u[0]) * i / n, u[1] + (v[1] - u[1]) * i / n), q) for i in range(n + 1)):
                    bad.append("the walk %s goes through %s" % (id, a))
                    break
    return bad


def draw(path, river, box=(84, 128, 240, 312), k=9):
    from PIL import Image, ImageDraw
    img = Image.new("RGB", (int((box[2] - box[0]) * k), int((box[3] - box[1]) * k)), (178, 190, 140))
    d = ImageDraw.Draw(img)
    X = lambda p: ((p[0] - box[0]) * k, (p[1] - box[1]) * k)
    d.line([X(p) for p in river], fill=(110, 160, 190), width=5 * k, joint="curve")
    for _, w, pts in LANES.values():
        d.line([X(p) for p in pts], fill=(214, 190, 150), width=int(w * k), joint="curve")
    d.polygon([X(p) for p in SQUARE], fill=(222, 200, 160))
    for id, q in solids().items():
        d.polygon([X(p) for p in q], fill=(205, 120, 80) if id.startswith("house") else (190, 170, 220) if id == "the hall" else (235, 175, 70), outline=(60, 40, 30))
        d.line([X(q[0]), X(q[1])], fill=(20, 20, 20), width=4)
        c = X((sum(p[0] for p in q) / 4, sum(p[1] for p in q) / 4))
        d.text((c[0] - 20, c[1] - 5), id.replace("house_", ""), fill=(0, 0, 0))
    for id, pts, _ in walkways():
        d.line([X(p) for p in pts], fill=(40, 90, 200), width=2)
    for key, v in SPOTS.items():
        c = X(green(*v[:2])); d.ellipse([c[0] - 5, c[1] - 5, c[0] + 5, c[1] + 5], fill=(200, 30, 30)); d.text((c[0] + 6, c[1] - 5), key, fill=(120, 0, 0))
    for b, (props, stations) in YARDS.items():
        for key, v in {**props, **stations}.items():
            c = X(world(b, v[:2])); d.ellipse([c[0] - 4, c[1] - 4, c[0] + 4, c[1] + 4], fill=(30, 130, 30)); d.text((c[0] + 5, c[1] - 5), key, fill=(0, 70, 0))
    img.save(path)


if __name__ == "__main__":
    import make_layout
    for b in check(make_layout.RIVER):
        print("!", b)
    if len(sys.argv) > 1:
        draw(sys.argv[1], make_layout.RIVER)
