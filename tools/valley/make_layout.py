"""Writes the valley's map (plans/valley.md): data/maps/valley/layout.json, from the design below.

Everything is drawn here in the design's own frame, the pages' (plans/valley.md): the valley's
300 x 420 m with (0, 0) at its north-west corner, x east, z south. The map is 384 x 512 m from
(-128, -256) in the world, so a design point (x, z) is the world's (x + OFF[0], z + OFF[1]).
Change the design here and run it again (python tools/valley/make_layout.py), then generate the
land and bake (python tools/valley/make_layout.py --help says how).

The buildings' flats (their `pad`, a radius) are pushed apart and off the lanes until none overlap,
so moving one here never leaves two on top of each other; it prints where each ended up.
"""
import json, math, os, sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
HEARTH = os.path.join(ROOT, "data", "layout", "hearthvale.json")
OUT_DIR = os.path.join(ROOT, "data", "maps", "valley")
MAPS = os.path.join(ROOT, "data", "maps.json")

WORLD = {"size": [384, 512], "origin": [-128, -256], "spacing": 0.5}
OFF = (-86.0, -210.0)

# --- the land ------------------------------------------------------------------------------------
# heights above the village's ground; the floor falls gently from the lake to the pass
FLOOR = [(30, 9.0), (96, 7.0), (140, 5.0), (214, 3.0), (300, 1.6), (395, 0.6)]
WEST_CREST = [(80, 100, 16.0), (84, 200, 14.0), (84, 300, 13.0), (78, 396, 12.0)]
EAST_CREST = [(272, 10, 30.0), (274, 150, 28.0), (266, 250, 26.0), (262, 330, 22.0), (266, 410, 22.0)]
GAP = (83, 214, 10)            # the canyon gap through the west ridge: x, z, half its width
PEAK = (64, 46, 62, 46)        # Frostpeak: x, z, radius, height over the floor
PASS = (182, 446, 9.5, 14)     # the saddle: x, z, height, half its width

GREEN = (140, 214)
LANES = {  # the village's four lanes off the green, each to its exit
    "lane_west": [(124, 214), (84, 214)],
    "lane_east": [(156, 214), (214, 214)],
    "lane_south": [(140, 230), (140, 300)],
    "lane_north": [(140, 198), (140, 150)],
}
LANE_HALF = 3.0
RIVER = [(178, 128), (192, 158), (204, 190), (212, 214), (210, 240), (206, 266), (196, 300),
         (184, 338), (186, 374)]
# the river steps down the valley in short cascades: a drop at each of these points (into RIVER)
RIVER_STEPS = [2, 4, 6, 7]
# and ends in a mere at the valley's low end, east of the pass road (it doesn't cut out through the hills)
MERE = (190, 390, 15, 1.4)     # x, z, radius, depth
LAKE = (168, 96, 34, 4.0)      # x, z, radius, depth

# --- the village (plans/valley.md, "The village") -------------------------------------------------
# id: (x, z, faces) where faces is "green" or a lane id; pads come from Hearthvale's anchors
VILLAGE = {
    "town_hall": (167, 189, "green"), "baker": (113, 190, "green"),
    "tavern": (168, 240, "green"), "home": (112, 240, "green"),
    "smithy": (98, 194, "lane_west"), "prospector": (100, 234, "lane_west"), "ore_store": (110, 246, "lane_west"),
    "woodcutter": (186, 194, "lane_east"), "timber_yard": (201, 190, "lane_east"), "woodshed": (184, 178, "lane_east"),
    "fisher": (186, 236, "lane_east"), "washhouse": (198, 250, "lane_east"),
    "barn": (121, 264, "lane_south"), "stable": (122, 292, "lane_south"), "storehouse": (160, 296, "lane_south"),
    "granary": (158, 258, "lane_south"), "cart_shed": (158, 276, "lane_south"),
    "chapel": (160, 168, "lane_north"), "empty_cottage": (121, 172, "lane_north"),
    "empty_cottage_2": (121, 156, "lane_north"), "empty_cottage_3": (159, 150, "lane_north"),
    "pump": (140, 214, None), "green": (140, 214, None), "allotments": (110, 152, None),
    "clock_tower": (147, 206, "green"),  # (the green's north-east corner: clear of the walks, moves nothing)
}
# the valley's own buildings, not Hearthvale's: added ones (a `type` from data/layout/catalog.json)
ADDED = {
    # the landmark on the green, seen from the pass, the canyon and the ridges (the stone keep,
    # picked 2026-12-19; tools/blender/clock_tower.py)
    "clock_tower": {"id": "clock_tower", "type": "clock_tower", "name": "The clock tower", "pad": 5.0},
}
PLACES = {"watermill": (196, 278, 180), "orchard": (122, 128, 0), "haven": (244, 196, 0)}

# --- the rest ------------------------------------------------------------------------------------
FIELD = (124, 362, 46)         # Goldmeadow: centre, radius (between the canyon ridge and the pass road)
# the wood you clear to farm (plans/goldmeadow-farm.md), and Rosa's basket by the pass road
FARM_WOOD = [(94, 322), (140, 320), (146, 340), (150, 372), (156, 398), (120, 406), (96, 400), (90, 360)]
FARM_KIT = (156, 366)
FIELD_OAKS = [(94, 300), (150, 300), (154, 414), (98, 414)]
FOREST = [(236, 6), (330, 6), (330, 466), (246, 466), (236, 330), (226, 230), (224, 150), (212, 80)]
CANYON = [(4, 96), (66, 100), (72, 200), (68, 330), (52, 392), (6, 396)]
# the canyon inside it (BasinGenerator.configure): its floor's height, the mesas (x, z, radius,
# top), the ramp from the gap down the east wall, and the cave into mesa 1 (x, over the floor, z, r)
CANYON_FLOOR = -6.0
CANYON_ROUGH = 6.0             # how far its walls step in, in bays and buttresses (m: no long straight walls)
# (the mesas stand well clear of the east wall: a real way past each, not a slot)
MESAS = [(26, 366, 9, 5.0), (30, 150, 12, 9.0), (28, 248, 10, 8.0), (40, 302, 7, 6.0)]
# (the ramp hugs the east wall, its inner side cut into the rim, and comes down gently northwards:
# away from the wall it'd stand as a causeway with a slot behind it)
RAMP = [(76, 214), (68, 212), (64, 198), (62, 172), (60, 144), (58, 120)]
CAVE = [(48, 0.4, 150, 1.7), (43, 0.4, 150, 1.7), (38, -0.4, 151, 1.8), (33, -1.6, 149, 1.9),
        (28, -2.6, 150, 2.0), (23, -3.2, 151, 3.8), (19, -3.2, 149, 4.4)]
# the falls (plans/valley.md, "North"): Hearthvale's Frostveil set (the tarn on the shoulder, its
# shore, the gorge the falls drop down, the pool at their foot and the Veiled Hollow behind them)
# moved here whole: its pool's middle lands on FALLS_POOL, everything FALLS_DROP m lower. The
# stream from the pool runs on into the lake.
FALLS_POOL = (134, 66)
FALLS_DROP = -3.35
FALLS_IDS = ["frostveil_gorge", "snowcup_shore", "snowcup_tarn", "frostveil_pool"]

GROVES = [  # id, centre, radius, count, items
    ("grove_lake", (214, 116), 13, 7, {"birch": 3, "oak": 2, "tree": 2}),
    ("grove_mill", (220, 284), 10, 5, {"birch": 3, "oak": 2}),
    ("grove_ridge", (106, 112), 10, 5, {"pine": 3, "birch": 2}),
    ("grove_pass", (206, 412), 12, 6, {"oak": 3, "birch": 3}),
]
OUTCROPS = [  # id, centre, radius, items
    ("outcrop_ridge", (96, 150), 7, {"rock": 4, "coal": 1}),
    ("outcrop_pass", (130, 418), 8, {"rock": 4, "iron": 1}),
    ("outcrop_east", (232, 262), 6, {"rock": 4}),
]


def w(p):
    return [round(p[0] + OFF[0], 2), round(p[1] + OFF[1], 2)]


def floor_at(z):
    if z <= FLOOR[0][0]:
        return FLOOR[0][1]
    for (z0, h0), (z1, h1) in zip(FLOOR, FLOOR[1:]):
        if z <= z1:
            return h0 + (h1 - h0) * (z - z0) / (z1 - z0)
    return FLOOR[-1][1]


def seg_dist(p, a, b):
    ax, az = a; bx, bz = b; px, pz = p
    vx, vz = bx - ax, bz - az
    t = max(0.0, min(1.0, ((px - ax) * vx + (pz - az) * vz) / (vx * vx + vz * vz)))
    cx, cz = ax + t * vx, az + t * vz
    return math.hypot(px - cx, pz - cz), (cx, cz)


def settle(pads):
    """Pushes the buildings' flats apart and off the lanes and the river until nothing overlaps."""
    pos = {k: [VILLAGE[k][0], VILLAGE[k][1]] for k in pads}
    fixed = {"pump", "green"}
    for _ in range(400):
        moved = 0.0
        ids = list(pads)
        for i, a in enumerate(ids):
            for b in ids[i + 1:]:
                if {a, b} & fixed and not ({a, b} <= fixed):
                    pass
                need = pads[a] + pads[b] + 1.5
                dx, dz = pos[b][0] - pos[a][0], pos[b][1] - pos[a][1]
                d = math.hypot(dx, dz)
                if d < need and not ({a, b} <= fixed):
                    if d < 1e-6:
                        dx, dz, d = 1.0, 0.0, 1.0
                    push = (need - d) / 2
                    ux, uz = dx / d, dz / d
                    if a not in fixed:
                        pos[a][0] -= ux * push * (2 if b in fixed else 1); pos[a][1] -= uz * push * (2 if b in fixed else 1)
                    if b not in fixed:
                        pos[b][0] += ux * push * (2 if a in fixed else 1); pos[b][1] += uz * push * (2 if a in fixed else 1)
                    moved += push
        for k in ids:
            if k in fixed:
                continue
            for lane in LANES.values():
                for a, b in zip(lane, lane[1:]):
                    d, c = seg_dist(pos[k], a, b)
                    need = pads[k] + LANE_HALF
                    if d < need:
                        ux, uz = (pos[k][0] - c[0]) / max(d, 1e-6), (pos[k][1] - c[1]) / max(d, 1e-6)
                        pos[k][0] += ux * (need - d); pos[k][1] += uz * (need - d)
                        moved += need - d
            for a, b in zip(RIVER, RIVER[1:]):
                d, c = seg_dist(pos[k], a, b)
                need = pads[k] + 9.0  # (its half width, the vale its banks are eased over, and a margin)
                if d < need:
                    ux, uz = (pos[k][0] - c[0]) / max(d, 1e-6), (pos[k][1] - c[1]) / max(d, 1e-6)
                    pos[k][0] += ux * (need - d); pos[k][1] += uz * (need - d)
                    moved += need - d
        if moved < 0.01:
            break
    return pos


def facing(p, faces):
    if faces is None:
        return 0.0
    if faces == "green":
        t = GREEN
    else:
        best = None
        for a, b in zip(LANES[faces], LANES[faces][1:]):
            d, c = seg_dist(p, a, b)
            if best is None or d < best[0]:
                best = (d, c)
        t = best[1]
    return round(math.degrees(math.atan2(t[0] - p[0], t[1] - p[1])), 1)


def moved_falls(hearth, lake_level):
    """Hearthvale's falls, its cave and its stream, moved onto the valley's lake (FALLS_POOL)."""
    src = {t["id"]: t for t in hearth["terrain"]}
    pool = src["frostveil_pool"]
    pc = [sum(p[0] for p in pool["points"]) / len(pool["points"]), sum(p[1] for p in pool["points"]) / len(pool["points"])]
    dx, dz = FALLS_POOL[0] + OFF[0] - pc[0], FALLS_POOL[1] + OFF[1] - pc[1]
    mv = lambda p: [round(p[0] + dx, 2), round(p[1] + dz, 2)] + list(p[2:])
    up = lambda h: round(h + FALLS_DROP, 2)
    out = []
    for tid in FALLS_IDS:
        t = json.loads(json.dumps(src[tid]))
        for k in ("points", "gaps", "jumps"):
            if k in t:
                t[k] = [mv(p) for p in t[k]]
        if "center" in t:
            t["center"] = mv(t["center"])
        for k in ("level", "height"):
            if k in t:
                t[k] = up(t[k])
        if "jumps" in t:
            t["jumps"] = [p[:2] + [p[2]] for p in t["jumps"]]
        out.append(t)
    vw = src["veilwater"]
    stream = {"id": "veilwater", "name": "Veilwater", "type": "river", "width": 3.5, "depth": 0.7, "fish": True, "vale": 6,
              "points": [mv(p) for p in vw["points"][:5]], "levels": [up(vw["levels"][0]), up(vw["levels"][1])], "steps": [2]}
    # on from the pool's outflow into the lake
    end = stream["points"][-1]
    lake = (LAKE[0] + OFF[0], LAKE[1] + OFF[1])
    d = math.hypot(lake[0] - end[0], lake[1] - end[1])
    into = [round(end[0] + (lake[0] - end[0]) * (d - LAKE[2] + 6) / d, 2), round(end[1] + (lake[1] - end[1]) * (d - LAKE[2] + 6) / d, 2)]
    stream["points"].append(into)
    stream["levels"].append(lake_level)
    stream["steps"].append(len(stream["points"]) - 2)
    out.append(stream)
    cave = json.loads(json.dumps(hearth["caves"][0]))
    m = cave["mouth"]
    m["hole"] = [mv(p) for p in m["hole"]]
    m["ledge"]["min"] = mv(m["ledge"]["min"]); m["ledge"]["max"] = mv(m["ledge"]["max"]); m["ledge"]["top"] = up(m["ledge"]["top"])
    m["top"] = up(m["top"]); m["x"] = round(m["x"] + dx, 2); m["z"] = round(m["z"] + dz, 2)
    for r in cave["rooms"]:
        r["at"] = mv(r["at"]); r["floor"] = up(r["floor"])
        if "pool" in r:
            r["pool"] = mv(r["pool"])
    for t in cave["tunnels"]:
        t["from"] = mv(t["from"]); t["to"] = mv(t["to"]); t["floor"] = [up(f) for f in t["floor"]]
    path = {"id": "falls_walk", "name": "The walk up to the falls", "type": "path", "route": True,
            "points": [w((150, 124)), w((132, 116)), w((124, 98)), mv([-22, 50])]}
    return out, cave, path


def main():
    hearth = json.load(open(HEARTH, encoding="utf-8"))
    by_id = {a["id"]: a for a in hearth["anchors"]}
    by_id.update(ADDED)
    pads = {k: float(by_id[k].get("pad", 4.0)) for k in VILLAGE}
    pads["green"] = 0.0
    pos = settle(pads)

    anchors = []
    for k, (_, _, faces) in VILLAGE.items():
        a = dict(by_id[k])
        p = pos[k]
        a["at"] = w(p)
        a["yaw"] = facing(p, faces)
        a["area"] = "village"
        a.pop("placed", None)
        anchors.append(a)
        moved = math.hypot(p[0] - VILLAGE[k][0], p[1] - VILLAGE[k][1])
        print("%-16s at %6.1f %6.1f  yaw %6.1f  pad %4.1f%s" % (k, p[0], p[1], a["yaw"], pads[k], "  (moved %.1f m)" % moved if moved > 0.3 else ""))
    for k, (x, z, yaw) in PLACES.items():
        a = dict(by_id[k])
        a["at"] = w((x, z))
        a["yaw"] = yaw
        a.pop("placed", None)
        anchors.append(a)

    spec = {
        "floor": [[round(z + OFF[1], 2), h] for z, h in FLOOR],
        "west": [[round(x + OFF[0], 2), round(z + OFF[1], 2), h] for x, z, h in WEST_CREST],
        "east": [[round(x + OFF[0], 2), round(z + OFF[1], 2), h] for x, z, h in EAST_CREST],
        "west_slope": 12.0, "east_slope": 45.0,
        "gaps": [[round(GAP[0] + OFF[0], 2), round(GAP[1] + OFF[1], 2), GAP[2]]],
        "edge": 37.0,  # (the hills round the map's edge: as high as they go under the snow line, 40 m)
        "peak": [round(PEAK[0] + OFF[0], 2), round(PEAK[1] + OFF[1], 2), PEAK[2], PEAK[3]],
        "pass": [round(PASS[0] + OFF[0], 2), round(PASS[1] + OFF[1], 2), PASS[2], PASS[3]],
        "north": round(60 + OFF[1], 2), "south": round(400 + OFF[1], 2),
    }

    lake_level = round(floor_at(LAKE[1]) - 0.4, 2)
    terrain = [
        {"id": "mining_half", "name": "The canyon", "type": "mining", "shape": "polygon", "points": [w(p) for p in CANYON],
         "canyon": {"floor_y": CANYON_FLOOR, "rough": CANYON_ROUGH, "mesas": [w(m[:2]) + [m[2], m[3]] for m in MESAS], "ramp": [w(p) for p in RAMP],
                    "cave": [[round(c[0] + OFF[0], 2), c[1], round(c[2] + OFF[1], 2), c[3]] for c in CAVE]}},
        {"id": "lake", "area": "lake", "name": "Stillwater (the lake)", "type": "pond", "shape": "circle", "center": w(LAKE[:2]),
         "radius": LAKE[2], "depth": LAKE[3], "level": lake_level, "fish": ["trout", "trout", "perch", "char", "char"],
         "lilies": 16, "reeds": 12, "stones": 16, "seed": 31},
        {"id": "river", "name": "The river", "type": "river", "width": 4, "depth": 1.2, "fish": True, "vale": 6,
         "points": [w(p) for p in RIVER], "steps": RIVER_STEPS,
         "levels": [round(min(floor_at(RIVER[i][1]), lake_level) - 0.6, 2) for i in [0] + RIVER_STEPS]},
        {"id": "mere", "name": "The mere", "type": "pond", "shape": "circle", "center": w(MERE[:2]), "radius": MERE[2],
         "depth": MERE[3], "level": round(floor_at(RIVER[RIVER_STEPS[-1]][1]) - 0.6, 2), "fish": ["perch", "perch", "trout"],
         "lilies": 10, "reeds": 14, "stones": 8, "seed": 33},
    ]
    falls, cave, falls_path = moved_falls(hearth, lake_level)
    terrain += falls
    terrain.append(falls_path)
    roads = [
        ("pass_road", "The road over the pass", "road", [(184, 476), (180, 446), (166, 400), (150, 330), (140, 300), (140, 230)]),
        ("lane_west", "The lane to the canyon", "road", LANES["lane_west"] + [(70, 214)]),
        ("lane_east", "The lane to the Pinewood", "road", LANES["lane_east"] + [(226, 212)]),
        ("lane_north", "The lane to the lake", "road", LANES["lane_north"]),
        ("lake_path", "The path to Stillwater", "path", [(140, 150), (144, 134), (150, 124)]),
        # up the wooded ridge's steep flank (~32 degrees) by a switchback: south along its foot, one
        # hairpin, then a long traverse back up to the haven (62 m for 6 m: ~10%; straight up was 49%)
        ("haven_path", "The path to the haven", "path",
         [(226, 212), (228, 226), (231, 236), (236, 226), (240, 214), (241, 204), (240, 200)]),
        ("mill_path", "The path to the mill", "path", [(170, 214), (184, 248), (190, 272)]),
    ]
    for rid, name, kind, pts in roads:
        terrain.append({"id": rid, "name": name, "type": kind, "points": [w(p) for p in pts]})
    terrain.append({"id": "village_flat", "name": "The village's ground", "type": "flat", "shape": "circle",
                    "center": w(GREEN), "radius": 58, "height": floor_at(GREEN[1]), "soft": 18})

    walkways = []
    for lid, pts in LANES.items():
        walkways.append({"area": "village", "id": "walk_" + lid, "type": "walkway", "points": [w(p) for p in [GREEN] + pts[1:]]})
    ring = [w((GREEN[0] + 18 * math.cos(a), GREEN[1] + 18 * math.sin(a))) for a in [i * math.pi / 8 for i in range(17)]]
    walkways.append({"area": "village", "id": "walk_green", "type": "walkway", "stroll": True, "points": ring})

    patches = [
        {"area": "pinewood", "biome": "pinewood", "id": "forest", "name": "Pinewood Trees", "shape": "polygon", "stand": True,
         "points": [w(p) for p in FOREST], "count": 650, "spacing": 3.5, "fringe": 16, "ground": ["forest"],
         "items": {"birch": 0.6, "pine": 2.4}, "seed": 4},
        {"area": "goldmeadow", "biome": "goldmeadow", "id": "goldmeadow_wood", "name": "Goldmeadow Wood", "shape": "polygon",
         "stand": True, "farm": True, "kit": w(FARM_KIT), "points": [w(p) for p in FARM_WOOD], "count": 80, "spacing": 4,
         "fringe": 6, "ground": ["crop", "meadow"], "items": {"birch": 0.6, "oak": 0.3, "pine": 0.1}, "seed": 21},
        {"area": "goldmeadow", "biome": "goldmeadow", "id": "field_oak", "name": "Goldmeadow Oaks", "shape": "polygon",
         "points": [w(p) for p in FIELD_OAKS], "count": 5, "spacing": 20, "ground": ["meadow"], "items": {"oak": 1}, "seed": 23},
    ]
    for i, (gid, c, r, n, items) in enumerate(GROVES):
        patches.append({"biome": "country", "id": gid, "name": gid.replace("_", " ").capitalize(), "shape": "circle", "center": w(c),
                        "radius": r, "inner": 0, "count": n, "spacing": 4, "ground": [], "items": items, "seed": 7100 + i})
    for i, (oid, c, r, items) in enumerate(OUTCROPS):
        patches.append({"biome": "country", "id": oid, "name": oid.replace("_", " ").capitalize(), "shape": "circle", "center": w(c),
                        "radius": r, "inner": 0, "count": 5, "spacing": 2.5, "ground": [], "items": items, "seed": 7200 + i})

    areas = [
        {"id": "village", "type": "village", "at": w(GREEN), "pond": False},  # (a well on the green, no pond)
        {"id": "lake", "type": "lake", "at": w(LAKE[:2]), "radius": LAKE[2]},
        {"id": "frostpeak", "type": "frostpeak", "at": w(PEAK[:2]), "radius": PEAK[2]},
        {"id": "goldmeadow", "type": "goldmeadow", "at": w(FIELD[:2]), "radius": FIELD[2]},
        {"id": "pinewood", "type": "pinewood", "at": w((272, 236)), "radii": [40, 210]},
    ]
    layout = {
        "version": 1, "world": WORLD, "valley": spec, "areas": areas, "terrain": terrain, "caves": [cave],
        "patches": patches, "lines": walkways, "points": [], "spots": [], "anchors": anchors, "labels": [],
    }
    os.makedirs(OUT_DIR, exist_ok=True)
    with open(os.path.join(OUT_DIR, "layout.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(layout, f, indent="\t")
    reg = json.load(open(MAPS, encoding="utf-8"))
    if not any(m["id"] == "valley" for m in reg["maps"]):
        reg["maps"].append({"id": "valley", "name": "The valley"})
        with open(MAPS, "w", encoding="utf-8", newline="\n") as f:
            json.dump(reg, f, indent="\t")
            f.write("\n")
    print("wrote", os.path.join(OUT_DIR, "layout.json"))


if __name__ == "__main__":
    if "--help" in sys.argv:
        print(__doc__)
        print("Then: godot --headless --path . -s res://tools/generate_test_terrain.gd -- --map=valley\n"
              "      godot --headless --path . -s res://tools/bake_layout.gd -- --map=valley")
    else:
        main()
