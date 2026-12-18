extends SceneTree
## Dig pace bench (plans/voxel-world.md, H2): on the voxel test hill, how many swings a stone takes
## in each rock layer and how many an ore chunk takes from each ore, with the pick each needs and
## the best pick, plain and with every bite boost (Shatter, the tool rack, the pasty). Swings land
## straight down, one after another into the same hole, as you'd dig.
##   godot --headless --path . -s res://tools/bench_dig_pace.gd -- --save-root=user://tmp --fresh-hill

const SCENE := "res://scenes/voxel_hill/hill.tscn"
const ROCK := {1: "sandstone", 2: "limestone", 3: "granite"}
const ORE := {4: "coal", 5: "copper", 6: "iron", 7: "gold", 8: "crystal"}
const ITEMS := {4: &"coal", 5: &"ore", 6: &"iron", 7: &"gold", 8: &"crystal"}
const SWINGS := 24

var hill: Node3D
var gen: Object
var _used: Array[Vector3] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file(SCENE)
	await process_frame
	await process_frame
	hill = current_scene.get_node("Hill")
	var player := current_scene.get_node("Player") as Node3D
	var t0 := Time.get_ticks_msec()
	while player.process_mode == Node.PROCESS_MODE_DISABLED and Time.get_ticks_msec() - t0 < 30000:
		await physics_frame
	gen = hill.get("_gen")
	var vbox := AABB(Vector3(-96, -24, -96) / 0.5, Vector3(192, 64, 192) / 0.5)
	while not hill.get("_tool").is_area_editable(vbox) and Time.get_ticks_msec() - t0 < 40000:
		await process_frame
	var village := root.get_node("Village")
	for f in ["smithy", "baker_cottage"]:
		var def: Resource = load("res://data/buildings/%s.tres" % f)
		village.call("register_building", def)
		village.call("set_tier", def.id, def.tiers.size())
	var tools := root.get_node("Tools")
	var talents: Object = root.get_node("Skills").get("talents")
	print("swings a stone (rock) / an ore chunk (ore); plain | boosted (Shatter, tool rack, pasty)")
	for k: int in ROCK:
		var line := "%-10s" % ROCK[k]
		for tier in [k - 1, 3]:
			tools.call("set_tier", &"pickaxe", tier)
			var plain := _rock_pace(k)
			_boost(village, talents, true)
			var boosted := _rock_pace(k)
			_boost(village, talents, false)
			line += "   pick %d: %4.1f | %4.1f" % [tier, plain, boosted]
		print(line)
	for k: int in ORE:
		var need: int = int(hill.get("LAYERS")[k]["tier"]) if hill.get("LAYERS") else 0
		var line := "%-10s" % ORE[k]
		for tier in [need, 3]:
			tools.call("set_tier", &"pickaxe", tier)
			line += "   pick %d: %4.1f" % [tier, _ore_pace(k)]
		print(line)
	quit(0)


func _boost(village: Node, talents: Object, on: bool) -> void:
	village.call("set_addon", &"smithy", &"toolrack" if on else &"", 2)
	village.call("set_addon", &"baker_cottage", &"pasty" if on else &"", 2)
	hill.set("pasty_used", 0)
	talents.get("mastery").erase(&"mining")
	if on:
		talents.get("mastery")[&"mining"] = &"shatter"


## Swings per stone digging straight down into layer `k` (SWINGS swings at each of a few spots).
func _rock_pace(k: int) -> float:
	var swings := 0
	(hill.get("_stone_dug") as Dictionary).clear()
	var before: int = hill.get("stones_dropped")
	for spot in _spots(k, 3):
		var p := spot
		# a shaft down to the layer first (what's above isn't counted)
		var ground: float = hill.call("height", p.x, p.z)
		hill.call("_carve_box", AABB(hill.to_local(p) + Vector3(-1.0, 0.1, -1.0), Vector3(2.0, ground - p.y + 1.0, 2.0)))
		for i in SWINGS / 3:
			var top := _surface_below(p)
			if top == Vector3.INF:
				break
			hill.call("dig", _hit(top, Vector3.UP, top + Vector3.UP * 2.0))
			swings += 1
	var stones: int = hill.get("stones_dropped") - before
	return float(swings) / maxf(stones, 1)


## Swings per chunk prying veins of ore `k`.
func _ore_pace(k: int) -> float:
	var swings := 0
	var item: StringName = ITEMS[k]
	var before: int = hill.get("drops").get(item, 0)
	var veins := 0
	for v: Array in gen.call("veins"):
		if int(v[3]) != k or veins >= 4:
			continue
		var m: Vector3 = (v[0] + v[1]) * 0.5
		if hill.call("material_at", m) != k or _used.any(func(q: Vector3) -> bool: return q.distance_to(m) < 3.0):
			continue
		_used.append(m)
		veins += 1
		var p := m + Vector3.UP * 0.2
		for i in 8:
			if int(hill.call("material_at", m)) % 16 != k:
				break
			hill.call("dig", _hit(p, Vector3.UP, p + Vector3.UP * 2.0))
			swings += 1
	var got: int = hill.get("drops").get(item, 0) - before
	return float(swings) / maxf(got, 1)


## Spots in layer `k`, fresh each call, far from veins.
func _spots(k: int, n: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i in 2000:
		var x := -80.0 + (i % 40) * 4.0
		var z := -80.0 + (i / 40) * 4.0
		var y: float = hill.call("height", x, z)
		for d in range(1, 40):
			var p := Vector3(x, y - d * 0.5, z)
			var m: int = hill.call("material_at", p)
			if m >= 0 and m % 16 == k:
				if (gen.call("nearest_vein", p) as Vector2).x > 3.0 and not _used.any(func(q: Vector3) -> bool: return Vector2(q.x, q.z).distance_to(Vector2(x, z)) < 4.0):
					_used.append(p)
					out.append(p)
				break
		if out.size() >= n:
			break
	return out


## The ground's top straight down from above `p`, if it's still in that spot's layer.
func _surface_below(p: Vector3) -> Vector3:
	var s := Vector3(p.x, p.y + 0.3, p.z)
	while hill.call("sdf_at", s) > 0.0 and s.y > p.y - 6.0:
		s.y -= 0.1
	return s if s.y > p.y - 6.0 else Vector3.INF


func _hit(at: Vector3, normal: Vector3, from: Vector3) -> RefCounted:
	return load("res://scripts/hit_info.gd").new(at, normal, hill.get("terrain"), from)
