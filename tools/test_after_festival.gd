extends SceneTree
## Checks the days after the first Lantern Festival (plans/ending.md, phase 7):
##   - the great bell rings at noon and at sunset by herself, and not before you've rung her, nor for an hour slept through
##   - Rowan's old hut stands empty on the hill till the morning after his walk; then he's by it, on the bench
##     towards evening, in bed at night, with something new to say each day
##   - two families move in, their boxes out for a few days, and the town's busier for them
##   - a smaller festival comes round every 16 days: announced the day before, half the jobs' asking, no speech, and
##     the square's itself again after; Rowan comes down for it
##   - all of it comes back from a save, and a save from before all this loads
##   godot --headless --fixed-fps 60 --path . -s res://tools/test_after_festival.gd -- --map=valley --save-root=user://tmp
## (No game class names: an -s script compiles before the autoloads exist.)

const AWAY := Vector3(60, 3.2, 90)
const HILL := Vector3(172.5, 24.5, -33)

var _fails := 0
var _festival: Node
var _walk: Node
var _day: Node
var _player: Node3D
var _tolls := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.get_node("Worlds").call("play_fresh")
	_festival = root.get_node("Festival")
	_walk = root.get_node("RowanWalk")
	_day = root.get_node("DayNight")
	await _in_world()
	for id: StringName in _festival.get("TOWN"):
		root.get_node("Village").call("set_tier", id, 3 if id == &"town_hall" else 2)
	for p: StringName in [&"bell_cast", &"bell_hang"]:
		root.get_node("Projects").call("set_done", p, true)
	_bell().connect("tolled", func() -> void: _tolls += 1)
	await _hours()
	await _hut()
	await _families()
	await _small_one()
	await _loaded()
	print("test_after_festival: ", "PASS" if _fails == 0 else "FAIL (%d)" % _fails)
	quit(0 if _fails == 0 else 1)


func _in_world() -> void:
	while get_first_node_in_group("player") == null or get_first_node_in_group("rowan_place") == null:
		await process_frame
	_player = get_first_node_in_group("player")
	_player.process_mode = Node.PROCESS_MODE_DISABLED
	_player.global_position = AWAY
	await _ticks(60)


func _check(ok: bool, what: String) -> void:
	print("  ok: " if ok else "  FAIL: ", what)
	if not ok:
		_fails += 1


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _bell() -> Node:
	for f in get_nodes_in_group("fixture"):
		if f.get("great_bell") != null:
			return f.get("great_bell")
	return null


func _clock(h: float) -> float:
	return load("res://scripts/villager_day.gd").call("time_at", h)


## A night goes by.
func _morning() -> void:
	_day.set("time", 0.08)
	_day.set("_was_night", true)
	await process_frame
	_day.set("time", 0.2)
	await _ticks(20)


## The clock passes `h` as it does on its own: how often she tolls.
func _past(h: float) -> int:
	_day.set("time", _clock(h) - 0.0003)
	await _ticks(3)
	_tolls = 0
	await _ticks(60 * 25)
	return _tolls


func _hours() -> void:
	print("the hours")
	_check(await _past(12.0) == 0, "she keeps quiet till you've rung her yourself")
	_festival.set("held", 1)
	var noon := await _past(12.0)
	var dusk := await _past(20.0)
	_check(noon == 5 and dusk == 3, "five at noon (%d), three at sunset (%d)" % [noon, dusk])
	_day.set("time", 0.3)
	await _ticks(3)
	_tolls = 0
	_day.set("time", 0.6)
	await _ticks(300)
	_check(_tolls == 0, "nothing for a noon that was skipped")


func _hut_node() -> Node:
	return get_first_node_in_group("rowan_place").get_node_or_null("rowans_hut")


func _home() -> Node3D:
	return get_first_node_in_group("rowan_home") as Node3D


func _hut() -> void:
	print("Rowan's hut")
	var hut := _hut_node() as Node3D
	_check(hut != null and hut.call("state") == 1, "his old hut stands on the hill, empty")
	var trunks := 0
	for s in get_nodes_in_group("forest_stand"):
		for p: Vector3 in s.get("spots"):
			var g: Vector3 = (s as Node3D).global_transform * p
			if Vector2(g.x - hut.global_position.x - 1.7, g.z - hut.global_position.z).length() < 3.6:
				trunks += 1
	_check(trunks == 0, "no tree grows through it (%d)" % trunks)
	_walk.set("stops", 7)
	_walk.set("done", true)
	_walk.get("changed").emit()
	await _ticks(60)
	_check(_home() == null and hut.call("state") == 1, "still empty the evening of the walk")
	await _morning()
	_day.set("time", _clock(10.0))
	await _ticks(90)
	_check(_walk.get("home") and hut.call("state") == 2, "mended the morning after")
	var him := _home()
	_check(him != null and him.global_position.distance_to(hut.global_position) < 4.0, "and he's by its door")
	if him == null:
		return
	var space := him.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var c := CapsuleShape3D.new()
	c.radius = 0.25
	c.height = 1.2
	q.shape = c
	q.transform.origin = him.global_position + Vector3.UP * 1.0
	q.collision_mask = 1
	_check(space.intersect_shape(q, 1).is_empty(), "with room to stand")
	var said := {}
	for i in 14:
		var line: String = _walk.call("home_line")
		_check(not said.has(line) and not line in _walk.get("HOME_AGAIN"), "day %d: %s" % [i + 1, line])
		said[line] = true
		if i == 0:
			_check(_walk.call("home_line") in _walk.get("HOME_AGAIN"), "asked again the same day, only a word")
		_walk.set("_said_today", false)
	_player.global_position = him.global_position - him.global_basis.z * -4.0
	_player.look_at(him.global_position)
	_day.set("time", _clock(18.0))
	await _ticks(90)
	_check(_home() == him, "he doesn't vanish while you're looking")
	_player.global_position = AWAY
	await _ticks(90)
	var bench: Node3D = get_first_node_in_group("rowan_place").get("his_seat")
	_check(_home() != null and _home().global_position.distance_to(bench.global_position) < 0.3, "towards evening he's on the bench")
	_day.set("time", _clock(22.0))
	await _ticks(90)
	_check(_home() == null, "in bed at night")
	_check(not bench.has_meta(&"taken_by") or not is_instance_valid(bench.get_meta(&"taken_by")), "and his seat's free")


func _families() -> void:
	print("the families")
	var crowd := get_first_node_in_group("town_crowd")
	_festival.set("since", 0)
	_day.set("time", 0.3)
	_festival.set("families", 0)
	var before: int = crowd.call("size")
	var put: Node = get_first_node_in_group("village_decor").get_node("Newcomers")
	await _morning()
	_check(_festival.get("families") == 0, "nobody the first morning")
	await _morning()
	_check(_festival.get("families") == 1 and put.get_child_count() == 4, "the second, the Marlows, boxes by their door (%d)" % put.get_child_count())
	for i in 3:
		await _morning()
	_check(_festival.get("families") == 2 and crowd.call("size") == before + 4, "then the Penhales: %d about, %d before" % [crowd.call("size"), before])
	for i in 3:
		await _morning()
	_check(put.get_child_count() == 2, "all unpacked, a planter each (%d)" % put.get_child_count())
	var paths := get_first_node_in_group("village_paths")
	for p: Node3D in put.get_children():
		var clear := true
		for f in get_nodes_in_group("fixture") + get_nodes_in_group("building"):
			if f.has_method("door_point") and f.call("door_point") != null and (f.call("door_point") as Node3D).global_position.distance_to(p.global_position) < 0.8:
				clear = false
		_check(clear and paths != null, "%s keeps off the doors" % p.global_position.round())


func _small_one() -> void:
	print("the next festival")
	while int(_festival.get("since")) < 14:
		await _morning()
	_check(_festival.get("day") == 0 and String(_festival.call("waits_text")).contains("2 days"), "two days to go, says the board")
	await _morning()
	_check(_festival.get("day") == 2 and _festival.call("is_small"), "announced on the fifteenth day")
	_check(_festival.call("need", &"fish") == 4 and _festival.call("need", &"logs") == 15, "half the asking")
	for b: StringName in [&"town_hall", &"fisher", &"tavern"]:
		_check(_festival.call("line_for", b) != "", "%s speaks of it" % b)
	root.get_node("Inventory").call("add", &"perch", 9)
	_check(_festival.call("give", &"fish") == 4 and _festival.call("is_done", &"fish"), "Ollie takes four fish, no more")
	await _morning()
	_check(_festival.get("day") == 3, "and it's held on the sixteenth")
	_day.set("time", _clock(20.6))
	await _ticks(90)
	_player.global_position = Vector3(89, 3.2, 17)
	var night := get_first_node_in_group("festival_night")
	var t := 0
	while _festival.get("night") == 0 and t < 600:
		t += 1
		await physics_frame
	_check(_festival.get("night") == 1, "it begins when you come to the square")
	t = 0
	while night.get("scene") != null and t < 60 * 40:
		t += 1
		await physics_frame
	await _ticks(120)
	_check(_home() != null and _home().global_position.distance_to(night.call("fire_at")) < 4.5, "Rowan's come down, and stands by the fire")
	var mayor: Node
	for v in night.call("villagers"):
		if v.get("building").def.id == &"town_hall":
			mayor = v
	night.call("talk_to", mayor)
	_check(_festival.get("night") == 1, "the mayor first says hello")
	night.call("talk_to", mayor)
	_check(_festival.get("night") == 2 and night.get("scene") == null, "then a few words, no speech, and the rope is yours")
	night.call("ring")
	t = 0
	while _festival.get("night") != 3 and t < 60 * 90:
		t += 1
		await physics_frame
	_check(_festival.get("night") == 3, "you ring her, and the lanterns go down the river")
	_player.process_mode = Node.PROCESS_MODE_DISABLED
	_player.global_position = AWAY
	await _morning()
	_check(_festival.get("held") == 2 and _festival.get("day") == 0 and _festival.get("since") == 0, "the morning after: sixteen days to the next")


func _loaded() -> void:
	print("saved and loaded")
	_festival.set("since", 6)
	_walk.set("_said", 4)
	var save := root.get_node("SaveGame")
	save.call("save")
	var path: String = save.get("path")
	save.call("use_file", "")
	_check(_festival.get("families") == 0 and not _walk.get("home"), "no world, nobody")
	save.call("use_file", path)
	reload_current_scene()
	await process_frame
	await process_frame
	await _in_world()
	_day.set("time", _clock(10.0))
	await _ticks(90)
	_check(_festival.get("families") == 2 and _festival.get("since") == 6 and _walk.get("home") and _walk.get("_said") == 4, "as it was")
	_check(_home() != null and _hut_node().call("state") == 2, "and Rowan's at home")
	_festival.call("from_dict", {"held": 1})
	_walk.call("from_dict", {"stops": 7, "done": true, "crook": true})
	await _morning()
	_check(_festival.get("since") == 1 and _walk.get("home"), "a save from before this goes on from there")
