extends SceneTree
## Checks the great bell's quest (plans/ending.md; scripts/autoload/bell.gd, bell_quest.gd) from start
## to hanging, on the valley:
##   - nothing on the board, and an empty belfry, till the town hall is mended; then its page
##   - the mayor tells of it once
##   - each piece lies on the ground at its place with room to stand by it, and E picks it up
##   - the clues get plainer: by asking the one who knows, or by themselves, at last with a ring on the map
##   - the crown's rock takes a copper pick; found pieces stand in Greta's yard, clear of everything
##   - from the path to the falls you walk in behind the water and on to the rim, once the ice is dug
##   - at Greta's gantry you choose the words and pay; both scenes run (one skipped) and give all back
##   - she tolls as often as asked and comes to rest
##   - the casting waits for all three and the Crystal Forge, the hanging for the casting
##   - hung, the bell is in the tower
##   - a save made at every step loads back to that step, and so does the world itself
##   godot --headless --fixed-fps 60 --path . -s res://tools/test_bell.gd -- --map=valley --save-root=user://tmp
## (No game class names: an -s script compiles before the autoloads exist.)

## The end of the path to the falls, round the pool's shore, over the stones, along the wet ledge and
## through the three chambers.
const WAY_IN: Array = [Vector2(52.2, -130.1), Vector2(54, -135), Vector2(54.5, -141), Vector2(54.5, -148), Vector2(51, -152.5), Vector2(46.2, -154.5), Vector2(42.2, -152.8), Vector2(41, -150.7),
		Vector2(40.45, -148.5), Vector2(40, -146.5), Vector2(38.8, -145.7), Vector2(37, -144.5), Vector2(30.2, -144.6),
		Vector2(25.7, -144.6), Vector2(20.6, -144.9), Vector2(16.6, -143.8), Vector2(11.2, -143.1), Vector2(5.6, -142.7), Vector2(0.8, -142.0)]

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

	_clues()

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
	_check(_bell.call("line_for", &"smithy").contains("All of her"), "Greta says what's next")
	for i in 3:
		await physics_frame
	await _yard()
	_player.process_mode = Node.PROCESS_MODE_INHERIT
	_village.call("set_tier", &"smithy", 3)
	_check(_projects.call("get_project", &"bell_cast").is_empty(), "nor without the Crystal Forge")
	_check((_bell.call("next_text") as String).contains("Crystal Forge"), "and the board says so")
	_village.call("set_tier", &"smithy", 4)

	# the world left and come back to, half way
	_save.call("save")
	reload_current_scene()
	while is_instance_valid(_player):  # (the old world goes a frame or two later)
		await process_frame
	await _in_world()
	_check(_pieces().is_empty(), "found pieces stay found in the world")
	_step("the world loaded again", true, 3, false, false)

	_check(not _projects.call("pay", &"bell_hang"), "no hanging before it's cast")
	_board(3, 0)  # (it's paid for at the mould)
	await _casting()
	_step("cast", true, 3, true, false)
	_board(3, 1)
	await _hanging()
	_step("hung", true, 3, true, true)
	_check(_bell.get("line") == 1, "her words are kept")
	await _ringing()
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


## At the gantry in Greta's yard: the words, the price, the scene to its end.
func _casting() -> void:
	var g: Node3D = get_first_node_in_group("bell_quest").get("gantry")
	_check(g != null, "the gantry stands in the yard")
	if g == null:
		return
	_player.global_position = g.global_transform * Vector3(0, 0.5, 3.5)
	for i in 5:
		await physics_frame
	var box := BoxShape3D.new()
	box.size = Vector3(3.6, 1.8, 2.2)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.collision_mask = 1
	q.exclude = [(g as CollisionObject3D).get_rid(), (_player as CollisionObject3D).get_rid()]
	q.transform = g.global_transform.translated_local(Vector3.UP * 1.4)
	var over := g.get_world_3d().direct_space_state.intersect_shape(q).map(func(h: Dictionary) -> String: return String((h["collider"] as Node).get_path()))
	_check(over.is_empty(), "it stands clear %s" % [over])
	_check((g.get("mould") as Node3D).visible and not (g.get("bell") as Node3D).visible, "the mould's under it, no bell yet")
	g.call("interact")
	var panel: Node = get_first_node_in_group("bell_panel")
	_check(panel != null and panel.call("is_open"), "E opens the choice of words")
	panel.call("choose", 1)
	await process_frame
	panel.call("cast")
	_check(_bell.call("is_cast") and _bell.get("line") == 1, "paid for, with the second line")
	_check((get_first_node_in_group("bell_quest").call("in_yard") as Dictionary).size() == 3, "the pieces lie there till the pour")
	await _scene_over("the casting", 25.0)
	_check(_inventory.call("count", &"crystal") == 96, "it cost its crystals")
	_check((get_first_node_in_group("bell_quest").call("in_yard") as Dictionary).is_empty(), "the pieces are gone from the yard")
	var bell: Node3D = g.get("bell")
	_check(bell.visible and not (g.get("mould") as Node3D).visible, "the new bell hangs in the gantry")
	var words: Array = bell.get("_words").map(func(w: Node3D) -> bool: return w.visible)
	_check(words == [false, true, false], "her words are the ones chosen %s" % [words])
	var time: float = root.get_node("DayNight").get("time")
	_check(time > 0.8 and time < 0.9, "it was evening (%.2f)" % time)


## Paid for on the board: up the tower, with E pressed on the way.
func _hanging() -> void:
	_check(_projects.call("pay", &"bell_hang"), "hung")
	await process_frame
	_check(not _belfry(), "not in the belfry before she's up there")
	for i in 60 * 4:
		await process_frame
	var s: Node = get_first_node_in_group("bell_scene")
	_check(s != null, "the hoist is on")
	if s:
		_sees(s, 4.0)
		_check((s.get("_bell") as Node3D).global_position.y > 5.0, "she's on her way up (%.1f)" % (s.get("_bell") as Node3D).global_position.y)
		s.call("_skip")
	await _scene_over("the hanging", 10.0)
	_check(get_first_node_in_group("bell_quest").get("gantry") == null, "the gantry's taken down")


func _scene_over(what: String, most: float) -> void:
	var took := 0
	var scene: Node = get_first_node_in_group("bell_scene")
	while get_first_node_in_group("bell_scene") != null and took < most * 60:
		took += 1
		if is_instance_valid(scene) and get_first_node_in_group("hint_card") != null and took > 2:
			_check(false, "a tip over the scene")
			took += 60
		if took % 90 == 0 and scene and (scene.get("_look") as Vector3).is_finite():
			_sees(scene, took / 60.0)
		await process_frame
	_check(get_first_node_in_group("bell_scene") == null, "%s is over (%.1f s)" % [what, took / 60.0])
	_check(_player.get("cutscene_zoom") == 0.0 and not root.get_node("Tutorial").get("hold_cards"), "your eyes and the tips are back as they were")
	_check(not _player.get("cutscene"), "you have your hands back")
	var held := root.find_children("*", "AnimatableBody3D", true, false).filter(func(v: Node) -> bool: return v.get("scripted") == true)
	_check(held.is_empty(), "and everyone their evening %s" % [held])


## Nothing solid between you and what the scene's about, nor between you and the people in it.
func _sees(scene: Node, at: float) -> void:
	var cam: Camera3D = _player.get("camera")
	var skip: Array[RID] = [(_player as CollisionObject3D).get_rid()]
	var gantry: Node = get_first_node_in_group("bell_quest").get("gantry")
	if gantry:
		skip.append((gantry as CollisionObject3D).get_rid())
	var ray := func(to: Vector3) -> Dictionary:
		var q := PhysicsRayQueryParameters3D.create(cam.global_position, to, 1)
		q.exclude = skip
		return cam.get_world_3d().direct_space_state.intersect_ray(q)
	var hit: Dictionary = ray.call(scene.get("_look"))
	var near := not hit.is_empty() and (hit["position"] as Vector3).distance_to(scene.get("_look")) < 2.6  # (a pier she's passing)
	_check(hit.is_empty() or near, "%.1f s: a clear view of it %s" % [at, "" if hit.is_empty() else hit["collider"].get_path()])
	var hidden := (scene.get("_cast_of") as Array).filter(func(v: Node3D) -> bool: return not (ray.call(v.global_position + Vector3.UP * 1.4) as Dictionary).is_empty())
	for v: Node3D in hidden:
		var h: Dictionary = ray.call(v.global_position + Vector3.UP * 1.4)
		print("    %s behind %s" % [v.global_position, h["collider"].get_path()])
	print("    %d of %d people in sight" % [(scene.get("_cast_of") as Array).size() - hidden.size(), (scene.get("_cast_of") as Array).size()])


func _ringing() -> void:
	for f in get_nodes_in_group("fixture"):
		var bell: Node = f.get("great_bell")
		if bell == null:
			continue
		var n := [0]
		bell.connect("tolled", func() -> void: n[0] += 1)
		bell.call("ring", 3)
		for i in 60 * 16:
			await process_frame
		_check(n[0] == 3 and not bell.call("is_ringing"), "three tolls (%d)" % n[0])
		for i in 60 * 6:
			await process_frame
		_check(not bell.is_processing(), "and she comes to rest")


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
		if f.get("great_bell"):
			return (f.get("great_bell") as Node3D).is_visible_in_tree()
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
	if id == &"crown":
		await _free_crown(p)
	if id == &"rim":
		await _walk_in(p)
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


## Rock off the crown: not with a stone pick.
func _free_crown(p: Node3D) -> void:
	_check(p.call("pinned") and (p.call("prompt") as String).contains("rock"), "a rock lies on the crown")
	p.call("interact")
	_check(not _bell.call("has_piece", &"crown"), "it can't be pulled out from under it")
	var rock: Node3D = p.get("_rock")
	var tools := root.get_node("Tools")
	var info_script: GDScript = load("res://scripts/hit_info.gd")
	var had: int = tools.call("tier", &"pickaxe")
	for tier in [0, 1]:
		tools.call("set_tier", &"pickaxe", tier)
		for i in 14:
			if not p.call("pinned"):
				break
			var at := rock.global_position + Vector3(1.0, 0.8, 0)
			rock.call("hit", info_script.new(at, Vector3.LEFT, _player, at + Vector3.RIGHT * 1.4))
			for f in 30:
				await physics_frame
		_check(p.call("pinned") == (tier == 0), "a stone pick bounces off it" if tier == 0 else "a copper pick breaks it")
	tools.call("set_tier", &"pickaxe", had)
	_round_trip("the crown freed")
	_check(_bell.get("crown_free"), "freed for good")


## On foot from the end of the path to the falls to the rim, the two walls of ice dug through.
func _walk_in(p: Node3D) -> void:
	var cave: Node = get_first_node_in_group("veiled_hollow")
	for t: int in cave.call("plug_tunnels"):
		var plug: Node = cave.call("plug", t)
		plug.call("dig_layers", int(plug.get("give_way_at")))
	for i in 30:
		await physics_frame
	var pts := WAY_IN + [Vector2(p.global_position.x + 1.0, p.global_position.z)]
	var ground: float = get_first_node_in_group("terrain").get("data").call("get_height", Vector3(pts[0].x, 0, pts[0].y))
	_player.call("teleport", Vector3(pts[0].x, ground + 0.3, pts[0].y), Vector3(pts[1].x, ground + 1.5, pts[1].y))
	var k := 1
	var swam := false
	Input.action_press("move_up")
	for i in 60 * 60:
		var d: Vector2 = pts[k] - Vector2(_player.global_position.x, _player.global_position.z)
		if d.length() < 0.9:
			k += 1
			if k == pts.size():
				break
			continue
		_player.rotation.y = atan2(-d.x, -d.y)
		if _player.get("swimming") and not swam:
			swam = true
			print("  swimming at %s, heading for point %d" % [_player.global_position, k])
		await physics_frame
	Input.action_release("move_up")
	_check(k == pts.size(), "walked in to the rim (point %d of %d, at %s)" % [k, pts.size(), _player.global_position])
	_check(not swam, "without swimming")


## The clues: as pinned up, then asked about, then plainer by themselves, then rings on the map.
func _clues() -> void:
	var before: Array = _bell.call("page")
	_check(_bell.call("clue_level", &"clapper") == 0, "clues start vague")
	_check((_bell.call("line_for", &"woodcutter") as String).contains("stream"), "Bram knows of the glade")
	_check(_bell.call("line_for", &"woodcutter") == "", "and says so once")
	_check(_bell.call("page")[0][1] != before[0][1] and _bell.call("page")[1][1] == before[1][1], "his word goes up on the board, the others' clues stay")
	_check((_bell.call("map_rings") as Array).is_empty(), "no rings on the map yet")
	for i in 6:
		root.get_node("DayNight").emit_signal("day_broke")
		if i == 2:
			_check(_bell.call("clue_level", &"rim") == 1, "after three days every clue is plainer")
			var page: Array = _bell.call("page")
			_check((page[0][1] as String).begins_with("Bram: ") and (page[1][1] as String).begins_with("It's at the end"), "signed only by who you asked")
	var rings: Array = _bell.call("map_rings")
	_check(rings.size() == 3, "after six there are three rings on the map (%d)" % rings.size())
	for r: Dictionary in rings:
		var inside := _pieces().values().any(func(p: Node3D) -> bool: return Vector2(p.global_position.x, p.global_position.z).distance_to(r["pos"]) < r["radius"])
		_check(inside, "a piece is in the ring at %s" % r["pos"])
	_round_trip("the clues")
	_check(_bell.get("days") == 6 and _bell.call("line_for", &"woodcutter") == "", "days and who you've asked are kept")


## The three in Greta's yard, also after standing by them a while: on the ground, in nobody's way, telling their story.
func _yard() -> void:
	var yard: Dictionary = get_first_node_in_group("bell_quest").call("in_yard")
	_check(yard.size() == 3, "all three stand in Greta's yard")
	_player.process_mode = Node.PROCESS_MODE_DISABLED
	_player.global_position = (yard[&"crown"] as Node3D).global_position + Vector3(3, 1, 0)
	for i in 150:
		await physics_frame
	var land: Object = get_first_node_in_group("terrain").get("data")
	for id: StringName in yard:
		var p: Node3D = yard[id]
		_check(absf(p.global_position.y - float(land.call("get_height", p.global_position))) < 0.05, "the %s stands on the ground" % id)
		var ball := SphereShape3D.new()
		ball.radius = 0.5
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = ball
		q.collision_mask = 1
		q.exclude = [(p as CollisionObject3D).get_rid()]
		q.transform.origin = p.global_position + Vector3.UP * 0.7
		var over := p.get_world_3d().direct_space_state.intersect_shape(q).map(func(h: Dictionary) -> String: return String((h["collider"] as Node).get_path()))
		_check(over.is_empty(), "the %s stands clear at %s %s" % [id, p.global_position, over])
		_check((p.call("prompt") as String).contains("Look at"), p.call("prompt"))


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
