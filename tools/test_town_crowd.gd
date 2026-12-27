extends SceneTree
## Checks the old town's street life (scripts/town_life.gd, town_crowd.gd; plans/old-town.md phase 8):
##   - a few about in the faded town, more in the restored one, most on market day, nobody at night
##   - each open stall has its keeper by day; the café opens with the tavern, with seats people take
##   - they walk clear of walls and stalls, don't stand in each other, and go in at doorsteps
##   - washing hangs between two walls; the pigeons fly off from you and come down again
##   - the trader parks by the stall, and her day is market day
##   godot --headless --fixed-fps 60 --path . -s res://tools/test_town_crowd.gd -- --map=valley --save-root=user://tmp
## (No game class names: an -s script compiles before the autoloads exist.)

const FAST := 4.0

var _fails := 0
var _crowd: Node3D
var _life: Node3D
var _day: Node
var _village: Node
var _space: PhysicsDirectSpaceState3D
var _player: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.get_node("Worlds").call("play_fresh")
	while get_first_node_in_group("player") == null:
		await process_frame
	_player = get_first_node_in_group("player")
	_player.process_mode = Node.PROCESS_MODE_DISABLED
	_day = root.get_node("DayNight")
	_village = root.get_node("Village")
	_crowd = get_first_node_in_group("town_crowd")
	_life = get_first_node_in_group("town_life")
	_space = _player.get_world_3d().direct_space_state
	_check(_crowd != null, "the valley has its townsfolk")
	if _crowd == null:
		quit(1)
		return
	(_crowd.get("_rng") as RandomNumberGenerator).seed = 5
	_player.global_position = Vector3(89, 30, 4)  # over the square, out of everyone's way
	await _at(11.0)
	var few: int = _out().size()
	_check(few >= 5 and few <= 7, "a few about in the faded town (%d)" % few)
	_check((_life.call("cafes") as Array).is_empty(), "no café in it")
	_check((_life.call("lines") as Array).size() == 2, "two washing lines in it")
	var line: String = _crowd.call("line_for", _out()[0])
	_check(line != "", "they've something to say (%s)" % line)
	for b in get_nodes_in_group("building"):
		_village.call("set_tier", b.get("def").get("id"), 3)
	for i in 30:
		await physics_frame
	await _at(8.0)
	await _at(11.0)
	var more := _out()
	var keepers := more.filter(func(p: Node) -> bool: return p.get("keeper"))
	_check(more.size() >= 16 and more.size() <= 20, "more in the restored one (%d)" % more.size())
	_check(keepers.size() == 8, "a keeper at each of the eight stalls (%d)" % keepers.size())
	_check((_life.call("cafes") as Array).size() == 2, "both cafés are open")
	_check((_life.call("lines") as Array).size() == 6, "six washing lines")
	_places()
	for l in _life.call("lines"):
		var a: Vector3 = l.get("from")
		var c: Vector3 = l.get("to")
		_check(_blocked_at(a + (a - c).normalized() * 0.3) and _blocked_at(c + (c - a).normalized() * 0.3), "washing hangs from a wall at each end (%s)" % l.name)
	# a while of the day: where they walk, and what they get up to
	var seen := {}
	var stuck := 0
	var in_wall := {}
	var steps := 0
	for i in int(60.0 * 60.0 * 1.5 / FAST):
		await physics_frame
		for k in int(FAST) - 1:  # (the clock runs slow; they run on)
			for p in _out():
				p.call("step", 1.0 / 60.0, null, false)
		if i % 10:
			continue
		for p in _out():
			steps += 1
			if int(p.get("state")) == 2:
				seen[p.get("spot")["kind"]] = true
			elif _in_wall(p.global_position):
				in_wall["%s %s" % [p.name, (p.global_position as Vector3).snapped(Vector3.ONE * 0.5)]] = true
	print("test_town_crowd: seen doing ", seen.keys(), ", in the way of walls ", in_wall.size(), " places of ", steps, " looks: ", in_wall.keys().slice(0, 12))
	for kind in [&"shop", &"chat", &"cafe", &"stroll", &"post"]:
		_check(seen.has(kind), "someone's at it: %s" % kind)
	_check(in_wall.size() <= steps / 200, "they walk clear of walls and stalls (%d of %d)" % [in_wall.size(), steps])
	_apart()
	await _pigeons()
	await _market()
	await _at(1.0)
	_check(_out().is_empty(), "nobody about in the night (%d)" % _out().size())
	print("test_town_crowd: %s" % ("PASS" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails else 0)


func _out() -> Array:
	return _crowd.call("out")


## The day at hour `h`, and everyone settled.
func _at(h: float) -> void:
	_day.set("time", load("res://scripts/villager_day.gd").call("time_at", h))
	for i in 8:
		await physics_frame


## Everyone standing at a spot has room there, on the floor.
func _places() -> void:
	var bad := []
	for p in _out():
		if p.get("spot").get("seat") == null and _in_wall(p.global_position):
			bad.append("%s %s" % [p.get("spot")["kind"], p.global_position])
	_check(bad.is_empty(), "nobody stands in a wall or a stall %s" % [bad])
	var kinds := {}
	for s in _crowd.get("spots"):
		kinds[s["kind"]] = kinds.get(s["kind"], 0) + 1
	print("test_town_crowd: spots ", kinds)
	_check(kinds.get(&"cafe", 0) == 16 and kinds.get(&"shop", 0) >= 14 and kinds.get(&"chat", 0) >= 12, "there's room for everything there is to do %s" % kinds)


func _apart() -> void:
	var worst := INF
	var folk := _out()
	for i in folk.size():
		for j in range(i + 1, folk.size()):
			if int(folk[i].get("state")) == 2 and int(folk[j].get("state")) == 2 and folk[i].get("spot")["kind"] != &"stroll" and folk[j].get("spot")["kind"] != &"stroll":
				worst = minf(worst, (folk[i].global_position as Vector3).distance_to(folk[j].global_position))
	_check(worst > 0.55, "nobody stands in anybody else (%.2f m)" % worst)


func _pigeons() -> void:
	var flock := get_first_node_in_group("pigeons") as Node3D
	_check(flock != null and (flock.get("perches") as PackedVector3Array).size() > 6, "the pigeons have roofs to fly to")
	_player.global_position = flock.global_position + Vector3(10, 0, 0)
	for i in 30:
		await physics_frame
	var before: Dictionary = flock.call("states")
	_player.global_position = flock.global_position + Vector3(1.5, 0, 0)
	for i in 90:
		await physics_frame
	var after: Dictionary = flock.call("states")
	_check(before["ground"] == flock.get("count") and after["ground"] == 0, "the pigeons go up when you come close %s %s" % [before, after])
	_player.global_position = Vector3(89, 30, 4)
	for i in 60 * 36:
		await physics_frame
	_check(flock.call("states")["ground"] == flock.get("count"), "and come down again %s" % flock.call("states"))


func _market() -> void:
	var trader := get_first_node_in_group("trader")
	root.get_node("Projects").call("set_done", &"market", true)
	for i in 10:
		await physics_frame
	trader.set("_day", int(trader.get("_open_day")) + 1)
	_check(trader.call("visiting"), "the trader comes the day after the stall is up")
	await _at(5.0)
	for h in [6.6, 11.0]:  # (a new day's broken: hers)
		await _at(h)
		trader.set("_day", int(trader.get("_open_day")) + 1)
	for i in 40:
		await physics_frame
	await _at(10.0)
	await _at(11.0)
	var n := _out().size()
	_check(n >= 23 and n <= 26, "most about on market day (%d)" % n)
	_check(_life.call("flags_out"), "the flags are out")
	var stall := get_first_node_in_group("market_stall") as Node3D
	var cart := trader.get("_cart") as Node3D
	var d := cart.global_position.distance_to(stall.global_position)
	_check(cart.visible and d > 4.0 and d < 12.0, "the trader's cart stands by the stall (%.1f m)" % d)
	var room := range(0, 9).all(func(i: int) -> bool: return not _in_wall(cart.global_position + cart.global_basis.z * (i * 0.4 - 0.2)))
	_check(room, "with room round it and for the horse in front")
	var pos: Array[Vector3] = []
	for at in [0.262, 0.287]:  # driving in: the horse in front
		_day.set("time", at)
		for i in 4:
			await physics_frame
		trader.set("_day", int(trader.get("_open_day")) + 1)
		for i in 4:
			await physics_frame
		pos.append(cart.global_position)
		var a := cart.global_position
		for i in 30:
			await physics_frame
		var way := cart.global_position - a
		if way.length() > 0.05:
			_check(way.normalized().dot(cart.global_basis.z) > 0.7, "the horse pulls the cart (at %.2f)" % at)
	_check(pos[0].distance_to(pos[1]) > 20.0, "she drives in over the pass (%s to %s)" % pos)


func _in_wall(at: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new()
	s.radius = 0.16
	q.shape = s
	q.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.8)
	q.collision_mask = 1
	return not _space.intersect_shape(q, 1).is_empty()


func _blocked_at(p: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new()
	s.radius = 0.2
	q.shape = s
	q.transform = Transform3D(Basis.IDENTITY, p)
	q.collision_mask = 1
	return not _space.intersect_shape(q, 1).is_empty()


func _check(ok: bool, what: String) -> void:
	print("  %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_fails += 1
