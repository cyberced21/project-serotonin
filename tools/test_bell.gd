extends SceneTree
## Checks the great bell's quest (plans/ending.md; scripts/autoload/bell.gd, bell_quest.gd) from start
## to hanging, on the valley:
##   - nothing on the board, and an empty belfry, till the town hall is mended; then its page
##   - the mayor tells of it once
##   - each piece lies on the ground at its place with room to stand by it, and E picks it up
##   - the casting waits for all three and the Crystal Forge, the hanging for the casting
##   - hung, the bell is in the tower
##   - a save made at every step loads back to that step, and so does the world itself
##   godot --headless --fixed-fps 60 --path . -s res://tools/test_bell.gd -- --map=valley --save-root=user://tmp
## (No game class names: an -s script compiles before the autoloads exist.)

var _fails := 0
var _bell: Node
var _projects: Node
var _village: Node
var _inventory: Node
var _save: Node
var _player: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.get_node("Worlds").call("play_fresh")
	_bell = root.get_node("Bell")
	_projects = root.get_node("Projects")
	_village = root.get_node("Village")
	_inventory = root.get_node("Inventory")
	_save = root.get_node("SaveGame")
	await _in_world()
	_step("a new world", false, 0, false, false)
	_check(_bell.call("line_for", &"town_hall") == "", "the mayor keeps quiet about it in the faded town")

	_village.call("set_tier", &"town_hall", 2)
	_step("the hall mended", true, 0, false, false)
	_check(_bell.call("line_for", &"smithy") == "", "Greta says nothing of it")
	var said: String = _bell.call("line_for", &"town_hall")
	_check(said.contains("belfry"), "the mayor tells of it")
	_check(_bell.call("line_for", &"town_hall") == "", "once")
	_round_trip("told")
	_check(_bell.call("line_for", &"town_hall") == "", "and not again after loading")
	_board(3, 0)

	# the forge first: it isn't enough without the pieces
	_village.call("set_tier", &"smithy", 4)
	for item in [&"ore", &"gold", &"crystal", &"coal", &"oak", &"iron"]:
		_inventory.call("add", item, 100)
	var n := 0
	for id: StringName in [&"clapper", &"crown", &"rim"]:
		_check(not _projects.call("pay", &"bell_cast"), "no casting with %d pieces" % n)
		await _pick(id)
		n += 1
		_step("%d found" % n, true, n, false, false)
	_village.call("set_tier", &"smithy", 3)
	_check(_projects.call("get_project", &"bell_cast").is_empty(), "nor without the Crystal Forge")
	_check((_bell.call("next_text") as String).contains("Crystal Forge"), "and the board says so")
	_village.call("set_tier", &"smithy", 4)

	# the world left and come back to, half way
	_save.call("save")
	reload_current_scene()
	await process_frame
	await _in_world()
	_check(_pieces().is_empty(), "found pieces stay found in the world")
	_step("the world loaded again", true, 3, false, false)

	_check(not _projects.call("pay", &"bell_hang"), "no hanging before it's cast")
	_board(3, 1)
	_check(_projects.call("pay", &"bell_cast"), "cast")
	_step("cast", true, 3, true, false)
	_board(3, 1)
	_check(_projects.call("pay", &"bell_hang"), "hung")
	_step("hung", true, 3, true, true)
	_board(3, 0)
	_check(_inventory.call("count", &"crystal") == 96, "it cost its crystals")
	print("test_bell: %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(1 if _fails else 0)


func _in_world() -> void:
	while get_first_node_in_group("bell_quest") == null or get_first_node_in_group("player") == null:
		await process_frame
	for i in 20:
		await physics_frame
	_player = get_first_node_in_group("player")


## Where the quest stands, now and after a save and a load.
func _step(what: String, open: bool, found: int, cast: bool, hung: bool) -> void:
	for again in 2:
		var now := [_bell.call("is_open"), _bell.call("pieces_found"), _bell.call("is_cast"), _bell.call("is_hung")]
		_check(now == [open, found, cast, hung], "%s%s: %s" % [what, " (loaded)" if again else "", now])
		_check(_belfry() == hung, "%s: the belfry is %s" % [what, "full" if hung else "empty"])
		if again == 0:
			_round_trip(what)


## Through the file on disk: to another save and back.
func _round_trip(what: String) -> void:
	var path: String = _save.get("path")
	_save.call("mark_dirty")
	_save.call("use_file", path + ".other")
	_check(_bell.call("pieces_found") == 0 and not _bell.get("told"), "%s: another save knows nothing of it" % what)
	_save.call("use_file", path)


## The clock tower's bell is on show (in the state on show).
func _belfry() -> bool:
	for f in get_nodes_in_group("fixture"):
		if (f.get("model") as Resource).resource_path.contains("clock_tower"):
			var bells: Array = f.get("_bells")
			_check(not bells.is_empty(), "the tower has a bell to hide")
			return bells.any(func(b: Node3D) -> bool: return b.is_visible_in_tree())
	_check(false, "there's a clock tower")
	return false


func _pieces() -> Dictionary:
	return get_first_node_in_group("bell_quest").call("pieces")


## Walk up to a piece (well, be put there) and pick it up.
func _pick(id: StringName) -> void:
	var p: Node3D = _pieces().get(id)
	_check(p != null, "the %s is out there" % id)
	if p == null:
		return
	# flown there over the land, not dropped in: the canyon's voxel ground stops loading after a jump
	# of a few hundred metres at once (at 40 m/s it's fine)
	_player.process_mode = Node.PROCESS_MODE_DISABLED  # (and held there till there's ground)
	var to := p.global_position + Vector3(1.6, 1.0, 0)
	for stop: Vector3 in [Vector3(to.x, 60, to.z), to]:
		while _player.global_position.distance_to(stop) > 0.05:
			_player.global_position = _player.global_position.move_toward(stop, 40.0 / 60.0)
			await physics_frame
			OS.delay_msec(4)
	var space := p.get_world_3d().direct_space_state
	var gap := INF
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 40000:
		await physics_frame
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p.global_position + Vector3.UP * 0.3, p.global_position + Vector3.DOWN * 5.0, 1))
		if not hit.is_empty():
			gap = p.global_position.y - (hit["position"] as Vector3).y
			if absf(gap) < 0.1:
				break
	print("  (%d ms for its ground)" % (Time.get_ticks_msec() - t0))
	_player.process_mode = Node.PROCESS_MODE_INHERIT
	_check(absf(gap) < 0.1, "the %s lies on the ground (%.2f m off) at %s" % [id, gap, p.global_position])
	var ball := SphereShape3D.new()
	ball.radius = 0.35
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.collision_mask = 1
	q.exclude = [(_player as CollisionObject3D).get_rid()]
	q.transform.origin = p.global_position + Vector3.UP * 0.6
	var over := space.intersect_shape(q).map(func(h: Dictionary) -> String: return String((h["collider"] as Node).get_path()))
	_check(over.is_empty(), "nothing's on top of the %s %s" % [id, over])
	var sides := 0
	for k in 8:  # room to stand by it
		q.transform.origin = p.global_position + Vector3.UP * 0.9 + Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 8.0) * 1.2
		if space.intersect_shape(q).is_empty():
			sides += 1
	_check(sides >= 3, "room to stand by the %s (%d of 8 sides)" % [id, sides])
	_check((p.call("prompt") as String).contains(String(id)), p.call("prompt"))
	p.call("interact")
	await process_frame
	_check(not _pieces().has(id), "the %s is picked up" % id)


## The board opened at the bell's page: `notes` pieces, `payable` projects.
func _board(notes: int, payable: int) -> void:
	var board: Node = get_first_node_in_group("noticeboard")
	board.call("interact")
	var panel: Node = get_first_node_in_group("noticeboard_panel")
	panel.call("show_category", &"bell")
	_check((panel.get("shown") as Array).size() == payable, "%d to pay for on its page %s" % [payable, panel.get("shown")])
	_check((_bell.call("page") as Array).size() == notes, "%d notes" % notes)
	panel.call("close")


func _check(ok: bool, what: String) -> void:
	print("  %s: %s" % ["ok" if ok else "FAIL", what])
	if not ok:
		_fails += 1
