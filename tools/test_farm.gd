extends SceneTree
## Headless checks for Goldmeadow's wood and farm (plans/goldmeadow-farm.md): the wood is there and
## mixed, the old sheaves are gone, a felled tree's stump digs out and stays gone, nothing grows back
## near a plot.
##   godot --headless --path . -s res://tools/test_farm.gd -- --save-root=user://tmp
## (No game class names: an -s script compiles before the autoloads exist.)

const TEX_CROP := 6
const TEX_FOREST := 3

var _fails := 0
var player: Node3D
var terrain: Node
var wood: Node3D
var _spawn := Vector3.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.get_node("Worlds").call("play_fresh")
	await process_frame
	while get_first_node_in_group("player") == null or get_first_node_in_group("farm_wood") == null \
			or not get_first_node_in_group("farm_wood").get("done"):
		await process_frame
	player = get_first_node_in_group("player") as Node3D
	terrain = get_first_node_in_group("terrain")
	wood = get_first_node_in_group("farm_wood") as Node3D
	_spawn = player.global_position
	await _frames(10)
	_test_wood()
	await _test_dig_stump()
	await _test_loop()
	await _test_reload()
	_finish()


func _check(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
		print("  FAIL: ", what)


func _finish() -> void:
	print("test_farm: %s" % ("all passed" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails > 0 else 0)


## The wood: about 90 trees of three kinds inside its outline, on forest floor; no sheaves left.
func _test_wood() -> void:
	var n: int = wood.call("size")
	_check(n >= 80 and n <= 90, "Goldmeadow's wood has about 90 trees (%d)" % n)
	var per := {}
	var entries: Array = wood.get("entries")
	for k in wood.get("kinds"):
		var name: String = (entries[k].scene as PackedScene).resource_path.get_file().get_basename()
		per[name] = per.get(name, 0) + 1
	print("  (the mix: %s)" % per)
	_check(per.size() == 3 and per.get("birch_tree", 0) > per.get("oak_tree", 0) and per.get("oak_tree", 0) > per.get("pine_tree", 0),
		"mostly birch, some oak, a few pine")
	var out := 0
	for p in wood.get("spots"):
		if not wood.call("in_zone", Vector2(p.x, p.z)):
			out += 1
	_check(out == 0, "every tree stands inside the wood's outline (%d don't)" % out)
	var sheaves := 0
	for g in get_nodes_in_group("gatherable"):
		if g.get("skill") == &"farming":
			sheaves += 1
	_check(sheaves == 0, "the sheaves are gone (%d left)" % sheaves)
	var data: Object = terrain.get("data")
	var crop := 0
	var zone: PackedVector2Array = wood.get("zone")
	var box := Rect2(zone[0], Vector2.ZERO)
	for q in zone:
		box = box.expand(q)
	for z in range(int(box.position.y), int(box.end.y), 3):
		for x in range(int(box.position.x), int(box.end.x), 3):
			if wood.call("in_zone", Vector2(x + 0.5, z + 0.5)) \
					and data.call("get_control_base_id", Vector3(x + 0.5, 0, z + 0.5)) == TEX_CROP:
				crop += 1
	_check(crop == 0, "the old crop squares under the wood are forest floor now (%d aren't)" % crop)


## Fell a tree, dig its stump out: gone, it stays asleep beside you, and is saved as dug; it grows
## back in its days when you're away, unless a plot's near (phase 2).
func _test_dig_stump() -> void:
	var spots: PackedVector3Array = wood.get("spots")
	var i := _a_birch()
	_place(spots[i] + Vector3(-3, 0, 0))
	await _frames(40)
	var tree: Node3D = wood.call("awake_tree", i)
	_check(tree != null, "the birch woke beside you")
	if tree == null:
		return
	_check(float(tree.get("respawn_time")) >= 2000.0, "a felled tree here takes days to grow back (%.0f s)" % tree.get("respawn_time"))
	_check(wood.call("stump_near", spots[i], 1.0) == -1, "a standing tree isn't a stump")
	_check(wood.call("blocked_at", spots[i] + Vector3(0.6, 0, 0), 1.2), "...and nothing can be tilled beside it")
	for k in 80:
		if not tree.call("is_available"):
			break
		_swing(tree)
		await _frames(2)
	_check(not tree.call("is_available"), "the tree came down")
	for k in 1200:
		if not tree.call("is_busy"):
			break
		await _frames(1)
	_check(wood.call("stump_near", spots[i] + Vector3(0.4, 0, 0), 1.0) == i, "its stump is found by the hoe")
	_check(wood.call("dig_stump", i), "the stump digs out")
	await _frames(20)
	_check(wood.call("awake_tree", i) == null and not wood.call("has_stump", i), "...gone: no tree, no stump drawn")
	_check(not wood.call("copy_shown", i), "...no copy either")
	_check(not wood.call("blocked_at", spots[i] + Vector3(0.6, 0, 0), 1.2), "...and its ground can be tilled")
	var saved: Dictionary = root.get_node("SaveGame").call("saved_data", wood.call("node_key", i))
	_check(saved.get("dug", false), "...saved as dug out")
	wood.call("fast_forward", 100000.0)
	await _frames(5)
	_check(wood.call("is_felled", i), "you're right here: it doesn't pop up beside you")
	_place(_spawn)
	await _frames(30)
	wood.call("fast_forward", 100000.0)
	await _frames(5)
	_check(not wood.call("is_felled", i) and wood.call("copy_shown", i), "away a couple of days, it grew back")


## The whole loop by calls: fell and dig a stump, till its spot and the squares round it, plant,
## water, grow (only while wet; dry at sunrise), harvest.
func _test_loop() -> void:
	var plots: Node = wood.get("plots")
	var inv := root.get_node("Inventory")
	var skills := root.get_node("Skills")
	var spots: PackedVector3Array = wood.get("spots")
	var k := _a_birch(1)
	_place(spots[k] + Vector3(-3, 0, 0))
	await _frames(40)
	var tree: Node3D = wood.call("awake_tree", k)
	var beside := _cell(spots[k] + Vector3(0.7, 0, 0))
	_check(plots.call("till_problem", beside) == "Too near a tree", "no tilling beside a standing tree (%s)" % plots.call("till_problem", beside))
	if tree:
		for n in 80:
			if not tree.call("is_available"):
				break
			_swing(tree)
			await _frames(2)
		for n in 1200:
			if not tree.call("is_busy"):
				break
			await _frames(1)
	_check(wood.call("dig_stump", k), "the second stump digs out")
	var c := _cell(spots[k])
	var problem: String = plots.call("till_problem", c)
	_check(problem == "", "its spot can be tilled (%s)" % problem)
	var xp0: int = (skills.get("xp") as Dictionary).get(&"farming", 0)
	_check(plots.call("till", c), "tilled")
	_check(plots.call("is_tilled", c) and not plots.call("till", c), "...once")
	_check(terrain.get("data").call("get_control_base_id", Vector3(c.x + 0.5, 0, c.y + 0.5)) == 1, "...the ground under it painted dirt")
	_check(not plots.call("plant", c, &"wheat"), "no seed, no planting")
	inv.call("add", &"wheat_seed", 2)
	_check(plots.call("plant", c, &"wheat") and inv.call("count", &"wheat_seed") == 1, "planted wheat, a seed spent")
	_check(plots.call("stage", c) == 0 and not plots.call("is_ripe", c), "...a sprout")
	var dawn := 0.15
	plots.call("advance", 0.5, dawn + 0.02)
	if not plots.call("is_wet", c):
		_check(is_zero_approx(plots.call("growth", c)), "dry, it doesn't grow")
	_check(plots.call("water", c) and plots.call("is_wet", c), "watered")
	_check(not plots.call("water", c), "...once")
	plots.call("advance", 0.5, dawn + 0.02)
	var g: float = plots.call("growth", c)
	_check(absf(g - 0.5) < 0.01 and plots.call("stage", c) == 1, "half a watered day: half grown, leafy (%.2f, stage %d)" % [g, plots.call("stage", c)])
	plots.call("advance", 0.5, dawn + 0.6)  # (sunrise comes 0.4 into this)
	g = plots.call("growth", c)
	_check(absf(g - 0.9) < 0.01, "it grew till sunrise (%.2f)" % g)
	_check(not plots.call("is_wet", c) or plots.call("is_by_water", c), "...and dried at sunrise")
	_check(not plots.call("is_ripe", c), "...not ripe yet")
	plots.call("water", c)
	plots.call("advance", 0.2, dawn + 0.1)
	_check(plots.call("is_ripe", c) and plots.call("stage", c) == 3, "watered again: ripe")
	var got: Dictionary = plots.call("harvest", c)
	_check(int(got.get(&"wheat", 0)) == 3 and int(got.get(&"wheat_seed", 0)) in [1, 2], "harvested: 3 wheat and 1-2 seed (%s)" % got)
	_check(plots.call("is_tilled", c) and plots.call("crop_at", c) == &"", "...the square stays tilled, empty")
	_check(plots.call("harvest", c).is_empty(), "...nothing more to harvest")
	var xp1: int = (skills.get("xp") as Dictionary).get(&"farming", 0)
	_check(xp1 - xp0 >= 8 + 2 + 1 + 1, "Farming XP for till, plant, water, harvest (%d)" % (xp1 - xp0))
	# a little bed round it: carrots for the reload
	inv.call("add", &"carrot_seed", 4)
	var bed := 0
	for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if plots.call("till", c + o) and plots.call("plant", c + o, &"carrot"):
			plots.call("water", c + o)
			bed += 1
	_check(bed >= 2, "a little carrot bed round it (%d)" % bed)
	_check(plots.call("count") == bed + 1, "the farm has its squares (%d)" % plots.call("count"))
	# nothing grows back on a plot, even away for days
	_place(_spawn)
	await _frames(30)
	wood.call("fast_forward", 100000.0)
	await _frames(10)
	_check(wood.call("is_felled", k) and not wood.call("copy_shown", k), "never on plots: its tree doesn't grow back on the farm")
	_loop_cell = c


var _loop_cell := Vector2i.ZERO


## Save, leave the world, come back: the squares, crops and wetness as they were, the ground painted.
func _test_reload() -> void:
	var plots: Node = wood.get("plots")
	var c := _loop_cell
	var before: Dictionary = plots.call("to_dict")
	var save_game := root.get_node("SaveGame")
	save_game.call("save")
	var worlds := root.get_node("Worlds")
	var id: String = worlds.get("current")
	save_game.call("use_file", "")
	worlds.call("play", id)
	await process_frame
	while get_first_node_in_group("player") == null or get_first_node_in_group("farm_wood") == null \
			or not get_first_node_in_group("farm_wood").get("done"):
		await process_frame
	player = get_first_node_in_group("player") as Node3D
	terrain = get_first_node_in_group("terrain")
	wood = get_first_node_in_group("farm_wood") as Node3D
	await _frames(10)
	plots = wood.get("plots")
	_check(plots.call("count") == (before["plots"] as Dictionary).size(), "reloaded: every square's back (%d)" % plots.call("count"))
	var carrots := 0
	for k in plots.call("cells"):
		if plots.call("crop_at", k) == &"carrot" and plots.call("is_wet", k):
			carrots += 1
	_check(carrots >= 2, "...the carrots still there and wet (%d)" % carrots)
	_check(plots.call("is_tilled", c) and terrain.get("data").call("get_control_base_id", Vector3(c.x + 0.5, 0, c.y + 0.5)) == 1,
		"...the ground under them painted again")
	var soil: MultiMeshInstance3D = plots.get_node("Soil")
	_check(soil.multimesh.instance_count == plots.call("count"), "...a soil tile drawn for each")


func _cell(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x), floori(at.z))


## A birch in the wood, away from the others' edges.
func _a_birch(nth := 0) -> int:
	var entries: Array = wood.get("entries")
	var kinds: PackedInt32Array = wood.get("kinds")
	for i in kinds.size():
		if (entries[kinds[i]].scene as PackedScene).resource_path.get_file().begins_with("birch"):
			if nth == 0:
				return i
			nth -= 1
	return 0


## A swing at a tree with an axe of its tier (as test_forest_stand).
func _swing(tree: Node3D) -> void:
	(root.get_node("Tools").get("tiers") as Dictionary)[&"axe"] = tree.get("tool_tier")
	var dir := (tree.global_position - player.global_position)
	dir.y = 0.0
	dir = -dir.normalized()
	var carve: RefCounted = tree.get("_carve")
	var at := tree.global_position + Vector3.UP * (1.3 if carve.call("is_started") else 1.0) + dir * 0.3
	tree.call("hit", load("res://scripts/hit_info.gd").new(at, dir, tree, at + dir * 1.4))


func _place(at: Vector3) -> void:
	var h: float = terrain.get("data").get_height(at)
	at.y = (0.0 if is_nan(h) else h) + 0.1
	player.global_position = at
	player.set("velocity", Vector3.ZERO)


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
