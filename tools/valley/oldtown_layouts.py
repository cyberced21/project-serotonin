"""The old town's candidate layouts (plans/old-town.md, phase 2), drawn to scale and checked.

  python tools/valley/oldtown_layouts.py HEIGHTS.npy OUTDIR

HEIGHTS.npy: the valley map's baked ground, two samples a metre (world -256..256 both ways).
Coordinates are make_layout.py's (x east, z south, metres). Writes OUTDIR/layouts.json and prints
every problem found: houses that overlap, stand in a lane, in the river or on a slope, and the walking
times (at the player's walk, 3.8 m/s) from your door.
"""
import heapq, json, math, sys
import numpy as np

H = np.load(sys.argv[1])
OUT = sys.argv[2]
WALK = 3.8
RIVER = [(176, 122), (182, 132), (191, 142), (197, 155), (195, 168), (200, 180), (207, 191), (212, 204), (212, 218), (212, 230),
         (207, 242), (211, 254), (206, 266), (202, 280), (198, 293), (189, 306), (190, 320)]
RIVER_HALF = 3.2
BRIDGE = (212, 212)
EXITS = {"canyon": (88, 214), "pinewood": (226, 212), "lake": (150, 134), "farm": (142, 306)}


def ground(x, z):
    return float(H[int(round((z - 210) * 2 + 512)), int(round((x - 86) * 2 + 512))])


def along(pts, s):
    for a, b in zip(pts, pts[1:]):
        d = math.dist(a, b)
        if s <= d or b is pts[-1]:
            t = s / d
            return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t), ((b[0] - a[0]) / d, (b[1] - a[1]) / d)
        s -= d


def length(pts):
    return sum(math.dist(a, b) for a, b in zip(pts, pts[1:]))


def smooth(pts, n=3):
    """Corner cutting, ends kept: a lane that bends, not one that turns corners."""
    for _ in range(n):
        out = [pts[0]]
        for a, b in zip(pts, pts[1:]):
            out += [(a[0] * .75 + b[0] * .25, a[1] * .75 + b[1] * .25), (a[0] * .25 + b[0] * .75, a[1] * .25 + b[1] * .75)]
        pts = out + [pts[-1]]
    return pts


class Town:
    def __init__(self, key, name):
        self.key, self.name = key, name
        self.houses, self.lanes, self.squares, self.stalls, self.steps, self.free = [], [], [], [], [], []
        self.raised, self.marks = None, []

    def lane(self, id, pts, width):
        pts = smooth(pts)
        self.lanes.append({"id": id, "pts": pts, "w": width})
        return pts

    def row(self, front, side, items, depth=8.0, start=0.0):
        """Joined houses along `front` (a line), on its right (side 1) or left (-1). items: width,
        (width, id) or (width, id, depth). Neighbours share their party wall exactly."""
        cuts, s = [], start
        for it in items + [0]:
            p, d = along(front, s)
            cuts.append((p, d))
            s += it if isinstance(it, (int, float)) else it[0]
        nrm = []
        for i in range(len(cuts)):
            a, b = cuts[max(i - 1, 0)][0], cuts[min(i + 1, len(cuts) - 1)][0]
            L = math.dist(a, b)
            nrm.append((-(b[1] - a[1]) / L * side, (b[0] - a[0]) / L * side))
        for i, it in enumerate(items):
            if isinstance(it, (int, float)):
                it = (it, None)
            if it[1] == "gap":
                continue
            dep = it[2] if len(it) > 2 else depth
            a, b = cuts[i][0], cuts[i + 1][0]
            q = [a, b, (b[0] + nrm[i + 1][0] * dep, b[1] + nrm[i + 1][1] * dep), (a[0] + nrm[i][0] * dep, a[1] + nrm[i][1] * dep)]
            self.houses.append({"id": it[1], "poly": q, "floors": 3 if (i * 7 + len(self.houses)) % 3 == 0 else 2})

    def lane_row(self, pts, width, side, items, start, depth=8.0):
        """A row standing along a lane, half its width off the middle."""
        off = []
        n = max(2, int(length(pts)))
        for i in range(n + 1):
            p, d = along(pts, length(pts) * i / n)
            off.append((p[0] - d[1] * side * width / 2, p[1] + d[0] * side * width / 2))
        self.row(off, side, items, depth, start)

    def box(self, id, x, z, w, d, yaw=0.0, floors=2):
        """A building standing alone; yaw 0 faces south."""
        c, s = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
        q = [(x + u * c + v * s, z - u * s + v * c) for u, v in ((-w / 2, d / 2), (w / 2, d / 2), (w / 2, -d / 2), (-w / 2, -d / 2))]
        self.houses.append({"id": id, "poly": q, "floors": floors, "alone": True})


YARDS = [("barn", 10, 17, 1), ("stable", 8, 12, 1), ("storehouse", 10, 12, 1), ("granary", 6, 6, 1), ("cart_shed", 7, 5, 1)]


def far_bank(t):
    t.box("woodcutter", 220.4, 201.5, 7.5, 9, 0, 2)
    t.box("woodshed", 219.4, 192.5, 4.6, 3.4, 0, 1)
    t.box("timber_yard", 220.6, 220.5, 8, 8, 180, 1)


def one_square():
    """A: the market square in the middle, everything else round it."""
    t = Town("A", "One great square")
    t.squares.append([(156, 196), (175, 197), (194, 199), (193, 214), (192, 229), (174, 231), (154, 232), (155, 214)])
    W = t.lane("west", [(154.5, 213.2), (147, 213.2), (138, 210), (128, 212), (118, 216), (106, 215), (88, 214)], 4.5)
    N = t.lane("north", [(172.7, 196), (173, 183), (167, 172), (155, 162), (148, 150), (150, 134)], 3.6)
    S = t.lane("south", [(176.2, 231), (175.5, 242), (169, 254), (158, 268), (149, 282), (142, 306)], 4.0)
    t.lane("bridge", [(193.5, 211.5), (204, 212), (226, 212)], 5.0)
    t.lane("quay", [(203, 212), (202, 226), (199, 240), (202, 252), (197, 268)], 3.4)
    t.row([(156, 196), (170.5, 196.8)], -1, [(14, "town_hall", 12)])
    t.row([(174.6, 197), (194, 199)], -1, [(13, "tavern", 11), 6.4], 9)
    t.row([(194, 199), (193.6, 208.6)], -1, [(9.5, "baker")], 8)
    t.row([(193.2, 214.6), (192, 229)], -1, [7.2, 7.2], 7)
    t.row([(154, 232), (174, 231)], 1, [6.6, 6.6, 5.7], 9)
    t.row([(178.4, 230.6), (192, 229)], 1, [6.8, 6.8], 9)
    t.row([(156, 196), (155.2, 210.3)], 1, [7.1, 7.1], 8)
    t.row([(154.8, 216.2), (154, 232)], 1, [7.8, 7.9], 8)
    t.lane_row(W, 4.5, 1, [6.4, 7, 6.6, 7.4, 6.2], 9.4)
    t.lane_row(W, 4.5, -1, [6.8, 7.2, 6.4, 7], 9.4)
    t.lane_row(N, 3.6, -1, [6.6, 6.4, 7], 18, 7.5)
    t.lane_row(N, 3.6, 1, [(9, "home"), 6.6, 6.4], 14, 8)
    t.lane_row(S, 4.0, -1, [7, 6.6, 6.8], 13)
    t.lane_row(S, 4.0, 1, [6.6, 7, 6.4], 15)
    t.box("chapel", 142, 171, 8.2, 14, 40)
    t.box("clock_tower", 160.5, 202, 6.6, 6.6, 0, 4)
    t.box("smithy", 106.5, 204, 9.5, 11, 0); t.box("prospector", 107, 226, 9, 10, 180); t.box("ore_store", 97, 222, 6.6, 3.6, 180, 1)
    t.box("fisher", 206.5 - 13, 243, 8.4, 8, 90); t.box("washhouse", 193, 254, 8, 8.2, 90, 1)
    t.box("barn", 140, 268, 10, 17, 90, 1); t.box("stable", 133, 284, 8.2, 12, 90, 1); t.box("storehouse", 172, 277, 10, 12, -60, 1)
    t.box("granary", 160, 290, 6, 6, -70, 1); t.box("cart_shed", 127, 296, 7, 5, 90, 1)
    far_bank(t)
    t.hall = (175, 214, 15, 9, 0)
    t.stalls = [(163, 210), (163, 216), (163, 222), (187, 206), (187, 221), (180, 225), (170, 225), (183, 204)]
    t.eye = [(159, 229, 1.7), (187, 204)]
    return t


def river_street():
    """B: one long street along the water, the market where it meets the bridge."""
    t = Town("B", "River street")
    Q = t.lane("quay", [(150, 134), (166, 144), (180, 153), (184, 168), (189, 181), (197, 193), (201, 206), (201, 219), (199, 232), (196, 244), (198, 256), (194, 268), (188, 280)], 5.0)
    t.squares.append([(167, 199), (190, 197), (204, 199), (206, 212), (204, 226), (192, 227), (167, 226)])
    W = t.lane("west", [(168, 212.5), (160, 212.7), (148, 210), (138, 214), (130, 217), (112, 215), (88, 214)], 4.5)
    S = t.lane("south", [(178.2, 226), (178, 238), (169, 254), (157, 268), (148, 284), (142, 306)], 4.0)
    t.lane("bridge", [(203, 212), (226, 212)], 5.0)
    B = t.lane("back", [(173, 199), (171, 186), (166, 172), (165, 158), (166, 144)], 3.4)
    t.row([(175, 198.4), (190.5, 197)], -1, [(13.2, "town_hall", 12)])
    t.row([(167, 210), (167, 199), (171, 198.8)], -1, [10.8], 8)
    t.row([(166.9, 215), (167, 226), (175.8, 226.3)], 1, [10.8], 8)
    t.row([(167, 226.2), (175.8, 226.3)], 1, [(8.4, "baker")], 9)
    t.row([(180.2, 226.4), (194.5, 226.9)], 1, [(13, "tavern", 11)])
    t.lane_row(Q, 5.0, 1, [7, 6.4, 7.2, 6.6], 34.1, 8)
    t.lane_row(Q, 5.0, 1, [(8.4, "fisher"), 6.8, (8, "washhouse")], 122.5, 8)
    t.lane_row(W, 4.5, 1, [6.6, 7, 6.4, 7.2, 6.6], 10.2)
    t.lane_row(W, 4.5, -1, [7, 6.6, (9, "home"), 6.8], 10.2)
    t.lane_row(B, 3.4, -1, [6.6, 6.8, 6.4], 14, 7.5)
    t.lane_row(S, 4.0, 1, [6.8, 6.6, 7], 14)
    t.box("chapel", 150, 160, 8.2, 14, 90)
    t.box("clock_tower", 194.4, 219.6, 6.2, 6.2, 0, 4)
    t.box("smithy", 111, 203.5, 9.5, 11, 0); t.box("prospector", 108, 227, 9, 10, 180); t.box("ore_store", 98, 222, 6.6, 3.6, 180, 1)
    t.box("barn", 139, 268, 10, 17, 90, 1); t.box("stable", 132, 285, 8.2, 12, 90, 1); t.box("storehouse", 171, 278, 10, 12, -60, 1)
    t.box("granary", 160, 291, 6, 6, -70, 1); t.box("cart_shed", 126, 298, 7, 5, 90, 1)
    far_bank(t)
    t.hall = (181, 212.5, 13, 9, 0)
    t.stalls = [(172, 206), (172, 219), (179, 221.5), (186, 221.5), (194, 204), (180, 203), (188, 203), (194, 211)]
    t.eye = [(211.5, 212, 4.6), (186, 208.5)]
    return t


def two_squares():
    """C: the market down by the bridge, the town hall's square above it, steps between."""
    t = Town("C", "Upper and lower town")
    t.squares.append([(172, 200), (190, 199), (204, 202), (205, 212), (203, 224), (188, 227), (171, 226)])
    t.squares.append([(134, 176), (147, 173), (160, 176), (161, 190), (149, 194), (134, 193)])
    t.raised = {"poly": [(119, 165), (147, 160), (172, 166), (172, 192), (157, 204), (122, 204)], "h": 2.6}
    W = t.lane("west", [(171.5, 213.2), (164, 213.2), (154, 216), (146, 219), (130, 220), (112, 215), (88, 214)], 4.5)
    St = t.lane("steps", [(172.5, 203), (167, 198), (161, 186)], 4.0)
    t.steps.append({"lane": "steps", "from": 1.5, "to": 11.0})
    R = t.lane("ramp", [(135, 219.8), (128, 208), (126, 196), (134, 185)], 3.6)
    N = t.lane("north", [(147.4, 174), (147.2, 163), (143, 150), (150, 134)], 3.6)
    S = t.lane("south", [(180.1, 226.5), (180, 238), (169, 254), (158, 268), (149, 284), (142, 306)], 4.0)
    t.lane("bridge", [(204, 212), (226, 212)], 5.0)
    Q = t.lane("quay", [(203, 220), (201, 234), (198, 246), (200, 256), (195, 270)], 3.4)
    # lower
    t.row([(176, 199.8), (190, 199), (200, 201)], -1, [(13.6, "tavern", 11), 9.6], 9)
    t.row([(171.2, 215.9), (171, 226)], 1, [10], 8)
    t.row([(171, 226), (177.8, 226.4)], 1, [6.6], 9)
    t.row([(182.2, 226.8), (188, 227), (197, 225)], 1, [(9.4, "baker"), 5.4], 9)
    t.lane_row(W, 4.5, -1, [6.6, 7, 6.4, 6.8, 7], 11.2)
    t.lane_row(W, 4.5, 1, [6.4, 6.8, (6.6, None)], 10.4, 7.5)
    # upper
    t.row([(149.5, 173.4), (160, 176)], -1, [10.6], 8)
    t.row([(134, 176), (145.2, 173.4)], -1, [(11.4, None)], 8)
    t.row([(149, 194), (161, 190.4)], 1, [6, 6.4], 7.5)
    t.row([(134, 193), (149, 194)], 1, [(9, "home"), 6], 8)
    t.row([(134, 176), (134, 181)], 1, [5.0], 8)
    t.lane_row(S, 4.0, 1, [6.8, 6.6, 7], 13)
    t.lane_row(S, 4.0, -1, [6.6], 13)
    t.box("town_hall", 168.6, 178.5, 13, 12, -90, 2)
    t.box("chapel", 160, 156, 8.2, 14, 0)
    t.box("clock_tower", 141, 181, 6.2, 6.2, 0, 4)
    t.box("fisher", 192.4, 243.5, 8.4, 8, 90); t.box("washhouse", 191.6, 257, 8, 8.2, 90, 1)
    t.box("smithy", 109, 203, 9.5, 11, 0); t.box("prospector", 106, 226.5, 9, 10, 180); t.box("ore_store", 96, 222, 6.6, 3.6, 180, 1)
    t.box("barn", 139, 268, 10, 17, 90, 1); t.box("stable", 132, 285, 8.2, 12, 90, 1); t.box("storehouse", 172, 279, 10, 12, -60, 1)
    t.box("granary", 160, 292, 6, 6, -70, 1); t.box("cart_shed", 126, 298, 7, 5, 90, 1)
    far_bank(t)
    t.hall = (187, 213, 14, 8, 0)
    t.stalls = [(176.5, 207), (176.5, 220), (184, 221.5), (192, 221.5), (199, 206), (186, 204.5), (193, 204.5)]
    t.eye = [(178.6, 215.5, 1.7), (167, 196)]
    return t


def today():
    t = Town("today", "Today")
    t.squares.append([(140 + 18 * math.cos(i * math.pi / 8), 214 + 18 * math.sin(i * math.pi / 8)) for i in range(16)])
    for id, p in {"west": [(124, 214), (88, 214)], "east": [(156, 214), (226, 212)], "south": [(140, 230), (142, 306)], "north": [(140, 198), (140, 150), (150, 134)]}.items():
        t.lanes.append({"id": id, "pts": p, "w": 6})
    B = {"town_hall": (156.4, 188.2, 12.5, 14, -32.4), "baker": (115.5, 189.4, 11, 9.8, 44.9), "tavern": (165.1, 240.2, 14.4, 13.4, -136.1), "home": (121, 239.4, 12, 11, 143.2),
         "smithy": (95.6, 194.7, 10, 11, 0), "prospector": (95.6, 231.8, 9, 10, 180), "ore_store": (105.4, 248.8, 6.6, 3.6, 180), "woodcutter": (175.9, 198.7, 9, 9.7, 0),
         "timber_yard": (191.9, 203.8, 8, 8, 0), "woodshed": (184, 178, 4.6, 3.4, 0), "fisher": (187.6, 232.6, 8.4, 8, 180), "washhouse": (186.8, 254.8, 8, 8, 180),
         "barn": (121, 264, 10, 17, 90), "stable": (122, 292, 8.2, 12, 90), "storehouse": (160, 296, 10, 12, -90), "granary": (157.8, 258.4, 6, 6, -90), "cart_shed": (158, 276, 7, 5, -90),
         "chapel": (159.8, 165.7, 8.2, 14, -90), "cottage1": (121, 172, 8.2, 8.2, 90), "cottage2": (121.4, 156.1, 8.2, 8.2, 90), "cottage3": (158.9, 148.1, 8.2, 8.2, -84), "clock_tower": (147, 206, 6.6, 6.6, -41)}
    for k, v in B.items():
        t.box(k, *v)
    t.hall = None
    t.eye = None
    return t


# --- checks ---------------------------------------------------------------------------------------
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


def line_dist(p, pts):
    return min(seg_dist(p, a, b) for a, b in zip(pts, pts[1:]))


def rim(poly, step=0.5):
    return [(a[0] + (b[0] - a[0]) * i / n, a[1] + (b[1] - a[1]) * i / n)
            for a, b in zip(poly, poly[1:] + poly[:1]) for n in [max(1, int(math.dist(a, b) / step))] for i in range(n)]


def inside(p, poly):
    s = 0
    for a, b in zip(poly, poly[1:] + poly[:1]):
        if (a[1] > p[1]) != (b[1] > p[1]) and p[0] < (b[0] - a[0]) * (p[1] - a[1]) / (b[1] - a[1]) + a[0]:
            s ^= 1
    return bool(s)


def hall_poly(t):
    x, z, w, d, _ = t.hall
    return [(x - w / 2, z + d / 2), (x + w / 2, z + d / 2), (x + w / 2, z - d / 2), (x - w / 2, z - d / 2)]


def check(t):
    bad = []
    name = lambda i: t.houses[i]["id"] or "house%d(%.0f,%.0f)" % (i, *t.houses[i]["poly"][0])
    for i, h in enumerate(t.houses):
        P = h["poly"]
        for j in range(i):
            o = overlap(P, t.houses[j]["poly"])
            if o > 0.25:
                bad.append("%s in %s by %.1f m" % (name(i), name(j), o))
        R = rim(P)
        for l in t.lanes:
            d = min(line_dist(p, l["pts"]) for p in R)
            if d < l["w"] / 2 - 0.4 or inside(l["pts"][len(l["pts"]) // 2], P):
                bad.append("%s in lane %s (%.1f of %.1f m)" % (name(i), l["id"], d, l["w"] / 2))
        d = min(line_dist(p, RIVER) for p in R)
        if d < RIVER_HALF + 0.8:
            bad.append("%s in the river (%.1f m)" % (name(i), d))
        g = [ground(*p) for p in R]
        if max(g) - min(g) > 1.8:
            bad.append("%s on a slope (%.1f m across)" % (name(i), max(g) - min(g)))
        for q in t.squares:
            if h["id"] != "clock_tower" and (o := max((min(seg_dist(p, a, b) for a, b in zip(q, q[1:] + q[:1])) for p in R if inside(p, q)), default=0)) > 0.6:
                bad.append("%s in a square by %.1f m" % (name(i), o))
    if t.hall:
        for s in t.stalls:
            for i, h in enumerate(t.houses):
                if min(math.dist(s, p) for p in rim(h["poly"])) < 2.6 or inside(s, h["poly"]):
                    bad.append("stall %s against %s" % (s, name(i)))
            if min(math.dist(s, p) for p in rim(hall_poly(t))) < 2.8:
                bad.append("stall %s against the hall" % (s,))
    return bad


def times(t):
    """Seconds on foot from your door, round the houses and over the bridge (a 0.5 m grid)."""
    x0, z0, n, m = 84, 130, 292, 360
    block = np.zeros((m, n), bool)
    X = x0 + np.arange(n) * .5
    for h in t.houses + ([] if not t.hall else []):
        P = h["poly"]
        for iz in range(max(0, int((min(p[1] for p in P) - z0) * 2)), min(m, int((max(p[1] for p in P) - z0) * 2) + 2)):
            for ix in range(max(0, int((min(p[0] for p in P) - x0) * 2)), min(n, int((max(p[0] for p in P) - x0) * 2) + 2)):
                block[iz, ix] |= inside((X[ix], z0 + iz * .5), P)
    for iz in range(m):
        for ix in range(n):
            p = (X[ix], z0 + iz * .5)
            if p[0] > 170 and abs(p[1] - 212) > 2.5 and line_dist(p, RIVER) < RIVER_HALF:
                block[iz, ix] = True
    def cell(p):
        ix, iz = int((p[0] - x0) * 2), int((p[1] - z0) * 2)
        return min(((a - iz) ** 2 + (b - ix) ** 2, a, b) for a in range(max(0, iz - 12), min(m, iz + 13)) for b in range(max(0, ix - 12), min(n, ix + 13)) if not block[a, b])[1:]
    def door(id):
        P = next(h["poly"] for h in t.houses if h["id"] == id)
        a, b, c, d = P
        fx, fz = (a[0] + b[0]) / 2, (a[1] + b[1]) / 2
        bx, bz = (c[0] + d[0]) / 2, (c[1] + d[1]) / 2
        L = math.hypot(fx - bx, fz - bz)
        return (fx + (fx - bx) / L * 1.2, fz + (fz - bz) / L * 1.2)
    start = cell(door("home"))
    D = np.full((m, n), 1e9); D[start] = 0
    Q = [(0.0, start)]
    nb = [(a, b, math.hypot(a, b) * .5) for a in (-1, 0, 1) for b in (-1, 0, 1) if a or b] + [(a, b, math.hypot(a, b) * .5) for a in (-2, -1, 1, 2) for b in (-2, -1, 1, 2) if abs(a) != abs(b)]
    while Q:
        d, (a, b) = heapq.heappop(Q)
        if d > D[a, b]:
            continue
        for da, db, c in nb:
            u, v = a + da, b + db
            if 0 <= u < m and 0 <= v < n and not block[u, v] and d + c < D[u, v]:
                D[u, v] = d + c
                heapq.heappush(Q, (d + c, (u, v)))
    goal = {"market": t.hall[:2] if t.hall else (140, 214), **{k: door(k) for k in ("town_hall", "tavern", "baker", "smithy", "woodcutter", "fisher")}, **EXITS}
    return {k: round(float(D[cell(p)]) / WALK) for k, p in goal.items()}


def main():
    out = []
    for t in (today(), one_square(), river_street(), two_squares()):
        print("==", t.key, t.name, "| houses", len(t.houses), "joined", sum(1 for h in t.houses if not h.get("alone")))
        for b in ([] if t.key == "today" else check(t)):
            print("  !", b)
        T = times(t)
        print("  ", T)
        d = {k: getattr(t, k) for k in ("key", "name", "houses", "lanes", "squares", "stalls", "steps", "raised", "hall", "eye")}
        out.append({**d, "times": T})
    json.dump({"river": RIVER, "towns": out}, open(OUT + "/layouts.json", "w"), default=float)


main()
