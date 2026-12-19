class_name QuarryBasinShape
extends RefCounted
## Where the voxel ground is (plans/voxel-world.md, "The two halves"): the mining half, the
## outline of Hearthvale's `mining` terrain shape (data/layout/hearthvale.json, drawn in the map
## editor): the quarry, everything behind Frostpeak to the north edge, the west side to the south
## edge. Frostpeak and Frostveil stay outside it (Terrain3D). Plain maths, safe on the voxel engine's
## threads once load() has run (on the main thread, before the generator is made).

## The outline (x, z in m), round the mining half; its box. DEFAULT if the layout has none.
const DEFAULT: Array[Vector2] = [
	Vector2(-256.0, -256.0), Vector2(-30.0, -256.0), Vector2(-30.0, -88.0), Vector2(-174.0, -54.0),
	Vector2(-90.0, 22.0), Vector2(-90.0, 58.0), Vector2(-66.0, 58.0), Vector2(-66.0, 512.0), Vector2(-256.0, 512.0),
]
static var OUTLINE: Array[Vector2] = DEFAULT
static var MIN := Vector2(-256.0, -256.0)
static var MAX := Vector2(-30.0, 512.0)
## The world's edges (m): where the outline runs along one there's no Terrain3D past it (the map's,
## from its layout's `world`; Hearthvale's 768 m square from before maps had one).
static var WORLD_MIN := Vector2(-256.0, -256.0)
static var WORLD_MAX := Vector2(512.0, 512.0)
## The mining shape's `canyon` (BasinGenerator.configure()): {} for Hearthvale's.
static var CANYON: Dictionary = {}


## Reads the outline from the layout at `path` (the map's `mining` shape).
static func load_from(path: String) -> void:
	var layout: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	var pts: Array[Vector2] = []
	CANYON = {}
	WORLD_MIN = Vector2(-256.0, -256.0)
	WORLD_MAX = Vector2(512.0, 512.0)
	if layout is Dictionary:
		for s: Dictionary in layout.get("terrain", []):
			if s.get("type", "") == "mining" and s.get("points", []).size() >= 3:
				for p: Array in s["points"]:
					pts.append(Vector2(float(p[0]), float(p[1])))
				CANYON = s.get("canyon", {})
				break
		var world: Dictionary = layout.get("world", {})
		if world.has("size"):
			WORLD_MIN = Vector2(float(world["origin"][0]), float(world["origin"][1]))
			WORLD_MAX = WORLD_MIN + Vector2(float(world["size"][0]), float(world["size"][1]))
	OUTLINE = pts if not pts.is_empty() else DEFAULT
	MIN = Vector2(INF, INF)
	MAX = -MIN
	for p in OUTLINE:
		MIN = MIN.min(p)
		MAX = MAX.max(p)


## (x, z) is on the voxel ground.
static func inside(x: float, z: float) -> bool:
	return edge_distance(x, z) > 0.0


## How far (m) (x, z) is inside the outline: negative outside.
static func edge_distance(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var best := INF
	var crossings := 0
	var n := OUTLINE.size()
	for i in n:
		var a := OUTLINE[i]
		var b := OUTLINE[(i + 1) % n]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		best = minf(best, p.distance_squared_to(a + ab * t))
		if (a.y > z) != (b.y > z) and x < a.x + (z - a.y) / (b.y - a.y) * ab.x:
			crossings += 1
	var d := sqrt(best)
	return d if crossings % 2 == 1 else -d


## How far (m) (x, z) is from the world's edge.
static func world_edge_distance(x: float, z: float) -> float:
	return minf(minf(x - WORLD_MIN.x, WORLD_MAX.x - x), minf(z - WORLD_MIN.y, WORLD_MAX.y - z))


## The nearest edge at (x, z), `d` m in, is one with Terrain3D past it (not the world's edge).
static func rimmed_at(x: float, z: float, d: float) -> bool:
	return world_edge_distance(x, z) > absf(d) + 0.01


static func rimmed(x: float, z: float) -> bool:
	return rimmed_at(x, z, edge_distance(x, z))
