extends SceneTree
## Checks Rowan's walk (plans/ending.md, phase 6; autoload/rowan_walk.gd, rowan_place.gd, rowan_walker.gd):
##   - he's at your door the morning after the festival, not before it and not at night; "later" keeps him there
##   - the walk: every place in turn, on dry open ground all the way, five minutes or so; he waits when
##     you fall behind; a drawing at the smithy, the board and the market
##   - "another day" half way, and a save loaded half way: at your door, the next place still to come
##   - the bench: he waits till you sit down beside him, then the crook's yours, on its pegs at home
##   - the credits: only while you stay seated, and once
##   godot --headless --fixed-fps 60 --path . -s res://tools/test_rowan_walk.gd -- --map=valley --save-root=user://tmp
## (No game class names: an -s script compiles before the autoloads exist.)

const AWAY := Vector3(60, 3.2, 90)
const PLACES: Array[StringName] = [&"grove", &"rocks", &"smithy", &"board", &"market", &"river", &"bench"]
const DRAWN: Array[StringName] = [&"smithy", &"board", &"market"]
enum { WAITING, WALKING, TALKING, SITTING }

var _fails := 0
var _walk: Node
var _day: Node
var _player: Node3D
var _place: Node
var _time := 0.0  # seconds of the walk itself
var _bad: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.get_node("Worlds").call("play_fresh")
	_walk = root.get_node("RowanWalk")
	_day = root.get_node("DayNight")
	await _in_world()
	for id: StringName in root.get_node("Festival").get("TOWN"):
		root.get_node("Village").call("set_tier", id, 3)
	for p: StringName in [&"bell_cast", &"bell_hang", &"market"]:
		root.get_node("Projects").call("set_done", p, true)
	_day.set("time", 0.35)
	await _ticks(60)
	await _waiting()
	await _first_half()
	await _another_day()
	await _loaded()
	await _second_half()
	await _bench()
	await _credits()
	await _pegs()
	print("test_rowan_walk: ", "PASS" if _fails == 0 else "FAIL (%d)" % _fails)
	quit(0 if _fails == 0 else 1)


func _in_world() -> void:
	while get_first_node_in_group("player") == null or get_first_node_in_group("rowan_place") == null:
		await process_frame
	_player = get_first_node_in_group("player")
	_place = get_first_node_in_group("rowan_place")
	_player.set_physics_process(false)
	_player.global_position = AWAY
	await _ticks(60)


func _check(ok: bool, what: String) -> void:
	print("  ok: " if ok else "  FAIL: ", what)
	if not ok:
		_fails += 1


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _rowan() -> Node3D:
	return get_first_node_in_group("rowan")


func _doing() -> int:
	return _rowan().get("doing") if _rowan() else -1


func _waiting() -> void:
	_check(_rowan() == null, "nobody at the door before the festival")
	root.get_node("Festival").set("held", 1)
	_day.set("time", 0.95)
	await _ticks(60)
	_check(_rowan() == null, "...nor in the night after it")
	_day.set("time", 0.3)
	await _ticks(60)
	var door: Node3D = get_first_node_in_group("home").call("door_point")
	_check(_rowan() != null and _rowan().global_position.distance_to(door.global_position) < 4.0, "in the morning Rowan's by your door")
	if _rowan() == null:
		return
	_player.global_position = door.global_position
	await _ticks(20)
	_check(is_instance_valid(_rowan().get("_label")), "he greets you")
	_rowan().call("interact")
	var panel := get_first_node_in_group("rowan_panel")
	_check(panel != null and panel.call("is_open"), "he asks you along")
	panel.call("answer", false)
	await _ticks(10)
	_check(_doing() == WAITING and not panel.call("is_open"), "\"later\", and he stays where he is")


## Walks with him, a few steps behind, till he's said his bit at `n` places.
func _along(n: int) -> void:
	var paths := get_first_node_in_group("village_paths")
	var data: Object = get_first_node_in_group("terrain").get("data")
	var from: int = _walk.get("stops")
	var last := _rowan().global_position
	var drawn := {}
	var guard := 0
	while _rowan() and int(_walk.get("stops")) < from + n and _doing() != SITTING and guard < 60 * 400:
		guard += 1
		var r := _rowan()
		_player.global_position = r.global_position - r.global_basis.z * 2.5
		await physics_frame
		if _rowan() == null:
			break
		_time += 1.0 / 60.0
		if _doing() == TALKING and (_place.get("_sheet") as Control).visible:
			drawn[_walk.call("next_stop")] = true
		if guard % 20 == 0 and _doing() == WALKING:
			var at := r.global_position
			var by_bench: Vector3 = (_place.get("_bench") as Node3D).global_transform.affine_inverse() * at
			if Vector2(by_bench.x, by_bench.z).length() < 2.2:  # (to sit on it he has to come close: round it, not through)
				if absf(by_bench.x) < 1.25 and absf(by_bench.z) < 0.55:
					_bad.append("through the bench at (%.1f, %.1f)" % [by_bench.x, by_bench.z])
			elif last.distance_to(at) > 0.05 and not paths.call("is_clear", last, at):
				_bad.append("in the way at (%.0f, %.0f)" % [at.x, at.z])
			var ground: float = data.call("get_height", at)
			if at.y < 2.0 and at.x > 110.0:
				_bad.append("wet at (%.0f, %.0f)" % [at.x, at.z])
			if absf(at.y - last.y) > 1.6 or at.y < ground - 0.3:
				_bad.append("a step of %.1f at (%.0f, %.0f)" % [at.y - last.y, at.x, at.z])
			last = at
	for p in PLACES.slice(from, from + n):
		_check(drawn.has(p) == (p in DRAWN), "%s %s" % [p, "with its drawing" if p in DRAWN else "without one"])


func _first_half() -> void:
	_rowan().call("answer", true)
	await _ticks(60)
	_check(_doing() == WALKING, "\"walk with him\", and off he goes")
	# you stay behind
	var guard := 0
	while not _rowan().get("_held_up") and guard < 1200:
		guard += 1
		await physics_frame
	var at := _rowan().global_position
	await _ticks(200)
	_check(guard < 1200 and at.distance_to(_rowan().global_position) < 1.5, "fall behind and he waits (%.0f m off)" % at.distance_to(_player.global_position))
	await _along(3)
	_check(_walk.get("stops") == 3, "the first three places (%s)" % [_walk.get("stops")])


func _another_day() -> void:
	_player.global_position = _rowan().global_position + Vector3(2, 0, 0)
	await _ticks(30)
	_rowan().call("interact")
	get_first_node_in_group("rowan_panel").call("answer", false)
	_player.global_position = AWAY
	await _ticks(120)
	var door: Node3D = get_first_node_in_group("home").call("door_point")
	_check(_rowan() != null and _doing() == WAITING and _rowan().global_position.distance_to(door.global_position) < 4.0
			and _walk.get("stops") == 3, "\"another day\": back by your door, three places behind you")


func _loaded() -> void:
	var save := root.get_node("SaveGame")
	save.call("save")
	var path: String = save.get("path")
	save.call("use_file", "")
	_check(_walk.get("stops") == 0, "no world, no walk")
	save.call("use_file", path)
	reload_current_scene()
	await process_frame
	await process_frame
	await _in_world()
	_day.set("time", 0.35)
	await _ticks(60)
	_check(_walk.get("stops") == 3 and _walk.call("next_stop") == &"board" and _doing() == WAITING, "the world loaded again: by your door, the board next")


func _second_half() -> void:
	_player.global_position = _rowan().global_position + Vector3(2, 0, 0)
	await _ticks(20)
	_rowan().call("answer", true)
	await _along(4)
	_check(_walk.get("stops") == 6 and _doing() == SITTING, "all of them, and up to the bench")
	_check(_bad.is_empty(), "dry and open ground all the way (%s)" % ", ".join(_bad.slice(0, 6)))
	_check(_time > 200.0 and _time < 480.0, "%.1f minutes of walking and talking" % (_time / 60.0))


func _bench() -> void:
	await _ticks(300)
	_check(not _walk.get("done"), "he waits till you sit down")
	var seat: Marker3D = _place.get("your_seat")
	var his: Marker3D = _place.get("his_seat")
	_check(seat and _rowan().global_position.distance_to(his.global_position) < 0.1 and seat.global_basis.z.x < -0.9, "he's on the bench, looking out over the valley")
	_player.global_position = seat.global_position + Vector3(-1.4, 0.1, 0.0)
	_player.rotation.y = -PI / 2.0
	_player.set("_pitch", -0.5)
	await _ticks(5)
	_player.set_physics_process(true)
	await _ticks(30)
	var under: Object = _player.call("_seat_under_crosshair")
	_check(under == seat, "the place beside him is yours to sit on")
	_player.call("sit", seat)
	var guard := 0
	while not _walk.get("done") and guard < 60 * 60:
		guard += 1
		await physics_frame
	_check(_walk.get("done"), "his last words (%.0f s)" % (guard / 60.0))
	var crook: Node = _place.get("crook")
	_check(crook != null and crook.get("collision_layer") != 0, "his crook leans there, yours to take")


func _credits() -> void:
	await _ticks(60 * 10)
	_check(_place.call("are_credits_on"), "the credits play")
	_player.call("stand")
	await _ticks(60)
	_check(not _place.call("are_credits_on") and not _walk.get("credits_seen") and (get_first_node_in_group("hud") as CanvasLayer).visible, "stand up and they're gone")
	_player.call("sit", _place.get("your_seat"))
	var guard := 0
	while not _walk.get("credits_seen") and guard < 60 * 90:
		guard += 1
		await physics_frame
	_check(_walk.get("credits_seen"), "sit down again and they play through (%.0f s)" % (guard / 60.0))
	await _ticks(60 * 8)
	_check(not _place.call("are_credits_on"), "...once")
	(_place.get("crook") as Node).call("interact")
	await _ticks(5)
	_check(_walk.get("crook_taken") and _place.get("crook") == null, "the crook, taken")
	_player.call("stand")


func _pegs() -> void:
	_player.set_physics_process(false)
	_player.global_position = AWAY
	await _ticks(90)
	_check(_rowan() == null, "he's gone once you're far away, and not at your door")
	var pegs: Node3D = null
	for p in get_nodes_in_group("trophies_listener"):
		if p.get("place") == "CrookPegs" and (p as Node3D).is_visible_in_tree():
			pegs = p
	_check(pegs != null, "pegs for it on your wall at home")
	if pegs:
		pegs.call("interact")
		await _ticks(5)
		var hung: Dictionary = pegs.call("hung")
		_check(hung.get("kind") == "crook", "and there it hangs (%s)" % [pegs.call("prompt")])
