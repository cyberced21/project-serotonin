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


## A birch in the wood, away from the others' edges.
func _a_birch() -> int:
	var entries: Array = wood.get("entries")
	var kinds: PackedInt32Array = wood.get("kinds")
	for i in kinds.size():
		if (entries[kinds[i]].scene as PackedScene).resource_path.get_file().begins_with("birch"):
			return i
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
