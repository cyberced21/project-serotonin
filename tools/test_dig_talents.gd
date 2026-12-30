extends SceneTree
## Checks the mining talents and the village's help with digging (plans/voxel-world.md, H2) on the
## voxel test hill: Shatter, the tool rack and the pasty make bites bigger (the pasty for the day's
## first 40); Heavy blow's charged bite is far bigger; Rockslide brings a wall's face down; Feel
## the grain hears ore from twice as far; Fault sight finds layer lines and bites twice as much on
## them; Split shot looses ore a strike sooner; Vein sense draws the veins near you; Gem eye's
## glints show and a pry on one finds a gem; the lamp room names what's behind the rock; the survey
## board lists veins near where you've dug.
##   godot --headless --path . -s res://tools/test_dig_talents.gd -- --save-root=user://tmp --fresh-hill
## (No game class names: an -s script compiles before the autoloads exist.)

const SCENE := "res://scenes/voxel_hill/hill.tscn"

var _fails := 0
var player: CharacterBody3D
var hill: Node3D
var gen: Object
var talents: Object
var village: Node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file(SCENE)
	await process_frame
	await process_frame
	hill = current_scene.get_node("Hill")
	player = current_scene.get_node("Player")
	var t0 := Time.get_ticks_msec()
	while player.process_mode == Node.PROCESS_MODE_DISABLED and Time.get_ticks_msec() - t0 < 30000:
		await physics_frame
	gen = hill.get("_gen")
	talents = root.get_node("Skills").get("talents")
	village = root.get_node("Village")
	root.get_node("Tools").call("set_tier", &"pickaxe", 3)
	var vbox := AABB(Vector3(-96, -24, -96) / 0.5, Vector3(192, 64, 192) / 0.5)
	while not hill.get("_tool").is_area_editable(vbox) and Time.get_ticks_msec() - t0 < 40000:
		await process_frame
	for f in ["smithy", "baker_cottage", "prospector_cottage"]:
		var def: Resource = load("res://data/buildings/%s.tres" % f)
		village.call("register_building", def)
		village.call("set_tier", def.id, def.tiers.size())

	# spots in plain rock: sandstone a metre under the ground, well away from any vein
	var spots := _rock_spots(1, 8)
	_check(spots.size() >= 8, "found %d plain rock spots to bite" % spots.size())
	if spots.size() < 8:
		_finish()
		return

	# the bite's size
	_check(is_equal_approx(hill.call("bite_boost", spots[0]), 1.0), "a plain bite takes the plain amount")
	_talent(&"shatter")
	_check(is_equal_approx(hill.call("bite_boost", spots[0]), 1.25), "Shatter: a quarter more (%.2f)" % hill.call("bite_boost", spots[0]))
	_talent(&"")
	village.call("set_addon", &"smithy", &"toolrack")
	_check(is_equal_approx(hill.call("bite_boost", spots[0]), 1.15), "the tool rack: 15%% more (%.2f)" % hill.call("bite_boost", spots[0]))
	_unbuild(&"smithy", &"toolrack")
	village.call("set_addon", &"baker_cottage", &"pasty")
	_check(hill.call("pasty_left") == 40 and is_equal_approx(hill.call("bite_boost", spots[0]), 1.5),
			"the pasty: the day's first 40 bites half again as big")
	var plain: float = await _bite_volume(spots[1], false)
	_check(hill.call("pasty_left") == 39, "one bite eats one (%d left)" % hill.call("pasty_left"))
	root.get_node("DayNight").emit_signal("day_broke")
	_check(hill.call("pasty_left") == 40, "a fresh pasty the next day")
	_unbuild(&"baker_cottage", &"pasty")
	plain = await _bite_volume(spots[2], false)

	# Heavy blow and Rockslide
	_talent(&"heavy_blow")
	var heavy: float = await _bite_volume(spots[3], true)
	print("a plain bite took %.2f m3, a charged one %.2f m3" % [plain, heavy])
	_check(heavy > plain * 4.0, "Heavy blow: a charged bite is twice as wide")
	_talent(&"rockslide")
	var wall: Vector3 = spots[4]
	var pit := AABB(hill.to_local(wall) + Vector3(-2.0, -1.0, 0.2), Vector3(4.0, 3.0, 2.0))
	hill.call("_carve_box", pit)  # (a pit with a wall facing -z... +z: the wall at wall.z)
	await _settle(4)
	var above := wall + Vector3(0, 0.8, -0.3)  # (still under the ground: the wall's face above the blow)
	var solid_before: bool = hill.call("sdf_at", above) < 0.0
	hill.call("dig", _hit(wall + Vector3(0, 0, 0.18), Vector3.BACK, wall + Vector3(0, 0.5, 2.0), true))
	await _settle(4)
	_check(hill.get("last_slide") and solid_before and hill.call("sdf_at", above) > 0.0,
			"Rockslide: a charged blow into a wall brings the face above it down (%s, %s, %.2f)" % [hill.get("last_slide"), solid_before, hill.call("sdf_at", above)])

	# Feel the grain
	_talent(&"")
	var near: float = hill.call("ring_reach")
	_talent(&"feel_the_grain")
	_check(is_equal_approx(hill.call("ring_reach"), near * 2.0), "Feel the grain: ore rings from %.1f m (was %.1f)" % [hill.call("ring_reach"), near])

	# Fault sight: a layer line, and a bite on it
	var line := _layer_line()
	_check(line != Vector3.INF, "found where sandstone meets limestone (%s)" % line)
	_talent(&"fault_sight")
	if line != Vector3.INF:
		_check(hill.call("on_layer_line", line) and is_equal_approx(hill.call("bite_boost", line), 2.0),
				"Fault sight: a bite on the layer line takes twice as much")
	_check(is_equal_approx(hill.call("bite_boost", spots[5]), 1.0), "and off it, the plain amount")
	var mat: ShaderMaterial = hill.get("ground_mat")
	_check(mat != null and mat.get_shader_parameter("fault_sight") == 1.0, "and the ground draws the layer lines")

	# Split shot: copper loose in one strike with the best pick
	var copper := _vein_middle(5)
	_talent(&"split_shot")
	if copper != Vector3.INF:
		var before: int = hill.get("ore_chunks")
		var p := copper + Vector3.UP * 0.2
		hill.call("dig", _hit(p, Vector3.UP, p + Vector3.UP * 2.0))
		_check(hill.get("ore_chunks") == before + 1, "Split shot: copper comes loose a strike sooner (in one)")

	# Vein sense: the veins near you show
	_talent(&"vein_sense")
	var iron := _vein_middle(6)
	player.process_mode = Node.PROCESS_MODE_DISABLED  # (it may be solid there: you'd be put straight back)
	player.call("teleport", iron + Vector3(0, 3, 0))
	await _settle(40)
	var lines: Node3D = hill.get("_vein_lines")
	_check(lines != null and lines.visible, "Vein sense: the veins near you show through the rock")
	player.process_mode = Node.PROCESS_MODE_INHERIT

	# Gem eye: glints on some clusters, and a pry on one finds a gem
	_talent(&"gem_eye")
	var clusters: Dictionary = hill.get("clusters")
	var pockets := clusters.keys().filter(func(v: Vector3i) -> bool: return hill.call("is_gem_pocket", v))
	print("%d crystal clusters, %d of them gem pockets" % [clusters.size(), pockets.size()])
	_check(not pockets.is_empty() and (clusters[pockets[0]] as Node).get_node("Glint").visible,
			"Gem eye: some clusters glint")
	if not pockets.is_empty():
		var v: Vector3i = pockets[0]
		var at: Vector3 = hill.to_global(Vector3(v) * 0.5)
		var gems: int = hill.get("gems")
		var trophies: int = (root.get_node("Trophies") if root.has_node("Trophies") else null).get("carried").size() \
				if root.has_node("Trophies") else -1
		for i in 8:
			if hill.get("gems") > gems:
				break
			hill.call("dig", _hit(at + Vector3.UP * 0.2, Vector3.UP, at + Vector3.UP * 2.0))
		_check(hill.get("gems") == gems + 1, "a pry on the glint finds a gem (%d)" % hill.get("gems"))

	# the lamp room: what's behind the rock
	village.call("set_addon", &"prospector_cottage", &"lamproom")
	var hint := ""
	for v: Array in gen.call("veins"):
		var m: Vector3 = (v[0] + v[1]) * 0.5
		var face := m + Vector3.UP * 1.0
		if hill.call("material_at", face + Vector3.DOWN * 0.2) >= 0 and int(hill.call("material_at", face + Vector3.DOWN * 0.2)) % 16 < 4 \
				and int(hill.call("material_at", m)) % 16 >= 4:
			hint = hill.call("hint_text", face, Vector3.UP)
			if hint != "":
				break
	_check(hint.begins_with("1 m in: ") and hint != "1 m in: open air", "the lamp room names what's behind the rock (%s)" % hint)

	# the survey board: veins near where you've dug
	_check((hill.call("surveyed_veins") as Array).is_empty(), "no survey without the survey board")
	village.call("set_addon", &"prospector_cottage", &"survey")
	var surveyed: Array = hill.call("surveyed_veins")
	_check(not surveyed.is_empty() and (hill.get("dug_cells") as Dictionary).size() > 0,
			"with it, %d veins near the %d places you've dug" % [surveyed.size(), (hill.get("dug_cells") as Dictionary).size()])
	_check(is_equal_approx(hill.call("finds"), 1.0), "the assay table doesn't help on the test hill (only in the canyon)")
	_finish()


## Takes add-on `addon` off building `id` (its own slot).
func _unbuild(id: StringName, addon: StringName) -> void:
	var a: Resource = village.call("get_def", id).call("get_addon", addon)
	village.call("set_addon", id, &"", a.slot)


## Takes the mining talent `id` alone (mastery slot), or none with &"".
func _talent(id: StringName) -> void:
	talents.get("picks").erase(&"mining")
	talents.get("mastery").erase(&"mining")
	if id != &"":
		talents.get("mastery")[&"mining"] = id
	talents.emit_signal("changed", &"mining")


## Up to `n` points (world) in sandstone a metre under the surface, far from veins and each other.
func _rock_spots(_layer: int, n: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i in 400:
		var x := -70.0 + (i % 20) * 7.0
		var z := -70.0 + (i / 20) * 7.0
		var y: float = hill.call("height", x, z)
		var p := Vector3(x, y - 1.2, z)
		var k: int = hill.call("material_at", p)
		if k < 0 or k % 16 != 1 or (gen.call("nearest_vein", p) as Vector2).x < 4.0:
			continue
		if out.any(func(q: Vector3) -> bool: return q.distance_to(p) < 6.0):
			continue
		out.append(p)
		if out.size() >= n:
			break
	return out


## The solid volume (m3, sampled) a bite at `p` (struck from above) takes out.
func _bite_volume(p: Vector3, power: bool) -> float:
	var top := p + Vector3.UP * 0.2
	var before := _solid_round(p)
	hill.call("dig", _hit(top, Vector3.UP, top + Vector3.UP * 2.0, power))
	await _settle(2)
	return (before - _solid_round(p)) * 0.125 * 0.125 * 0.125


func _solid_round(p: Vector3) -> int:
	var n := 0
	for x in range(-12, 13):
		for y in range(-12, 13):
			for z in range(-12, 13):
				if hill.call("sdf_at", p + Vector3(x, y, z) * 0.125) < 0.0:
					n += 1
	return n


## A point right where sandstone (above) meets limestone (below).
func _layer_line() -> Vector3:
	for i in 100:
		var x := -60.0 + (i % 10) * 12.0
		var z := -60.0 + (i / 10) * 12.0
		var y: float = hill.call("height", x, z)
		var last := -1
		var d := 0.5
		while d < 30.0:
			var p := Vector3(x, y - d, z)
			var k: int = hill.call("material_at", p)
			var l := k % 16 if k >= 0 else -1
			if last == 1 and l == 2:
				var q := p + Vector3.UP * 0.25
				if hill.call("on_layer_line", q):
					return q
			last = l
			d += 0.5
	return Vector3.INF


func _vein_middle(ore: int) -> Vector3:
	for v: Array in gen.call("veins"):
		var m: Vector3 = (v[0] + v[1]) * 0.5
		if int(v[3]) == ore and hill.call("material_at", m) == ore:
			return m
	return Vector3.INF


func _hit(at: Vector3, normal: Vector3, from: Vector3, power := false) -> RefCounted:
	var h: RefCounted = load("res://scripts/hit_info.gd").new(at, normal, hill.get("terrain"), from)
	h.set("power", power)
	return h


func _settle(frames: int) -> void:
	for i in frames:
		await physics_frame


func _check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		_fails += 1


func _finish() -> void:
	print("%d failed" % _fails if _fails else "all passed")
	quit(1 if _fails else 0)
