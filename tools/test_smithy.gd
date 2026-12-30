extends SceneTree
## Checks Greta's smithy in the old town (tools/valley/old_town.py, OWN_YARDS) and the forge moment
## (ForgeCutscene): there's one forge, the one inside that's bettered; at every tier she can walk from
## each of her stations to the next, and in from the lane, through nothing; and while she forges, her
## hammer goes up and comes down on the iron on the beat, the iron goes in the water, she holds out
## her hand at the reveal, and you get your hands back. Skipping it lands on the reveal too.
##   python tools/run_tests.py smithy
## (No game class names: an -s script compiles before the autoloads exist.)

var _fails := 0
var _b: Node3D
var _greta: Node3D
var _player: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.get_node("Settings").set("persist", false)
	root.get_node("Worlds").call("play_fresh")
	await _frames(150)
	root.get_node("DayNight").set("time", 0.45)
	_player = get_first_node_in_group("player")
	for b in get_nodes_in_group("building"):
		if b.get("def").get("id") == &"smithy":
			_b = b
	for v in current_scene.find_children("*", "AnimatableBody3D", true, false):
		if v.get("building") == _b and v.has_method("script_place"):
			_greta = v
	_check(_b != null and _greta != null, "the smithy and Greta are there")
	var others := current_scene.find_children("*", "Node3D", true, false).filter(func(n: Node) -> bool:
		return n.get_parent().name == "Yard" and n.get_parent().get_parent() == _b and String(n.name) in ["Forge", "AnvilLog"])
	_check(others.is_empty(), "no second forge or anvil in the yard")
	var village := root.get_node("Village")
	for t in [1, 2, 3, 4]:
		village.call("set_tier", &"smithy", t)
		await _frames(200)
		await _stations(t)
	village.call("set_tier", &"smithy", 2)
	await _frames(200)
	await _forge(1, false)
	village.call("set_tier", &"smithy", 4)
	await _frames(200)
	await _forge(3, false)
	await _forge(2, true)
	print("test_smithy: %d FAILED" % _fails if _fails else "test_smithy: all passed")
	quit(1 if _fails else 0)


func _stations(t: int) -> void:
	var stations: Array = _b.call("stations")
	_check(stations.size() >= 3 and stations.all(func(s: Node3D) -> bool: return _b.call("inside", s.global_position)),
			"tier %d: her %d stations are inside" % [t, stations.size()])
	_greta.set("scripted", true)
	var stops: Array = [_b.call("spot", "Door")] + stations + [_b.call("spot", "Door")]
	for i in stops.size() - 1:
		var from: Vector3 = stops[i].global_position
		var to: Vector3 = stops[i + 1].global_position
		_greta.global_position = from
		await physics_frame
		var way: PackedVector3Array = _greta.call("_route_to", to)
		var at := from
		var length := 0.0
		var met := ""
		for p in way:
			met += _between(at, p)
			length += _flat(at, p)
			at = p
		_check(_flat(at, to) < 0.1 and met == "" and length < 9.0, "tier %d: %s to %s (%.1f m) %s" % [t, stops[i].name, stops[i + 1].name, length, met])
	_greta.set("scripted", false)


func _between(a: Vector3, b: Vector3) -> String:
	if _flat(a, b) < 0.01:
		return ""
	var up := Vector3.UP * 0.65
	var q := PhysicsRayQueryParameters3D.create(a + up, b + up, 1)
	var hit := _b.get_world_3d().direct_space_state.intersect_ray(q)
	return "" if hit.is_empty() else "[meets %s at %s]" % [hit["collider"].name, _b.to_local(hit["position"]).snapped(Vector3.ONE * 0.01)]


func _forge(tier: int, skip: bool) -> void:
	var what := "tier %d%s" % [tier, ", skipped" if skip else ""]
	root.get_node("Tools").call("set_tier", &"pickaxe", tier)
	_player.global_position = _b.to_global(Vector3(-0.4, 0.05, 4.2))
	await _frames(10)
	var Scene: GDScript = load("res://scripts/forge_cutscene.gd")
	var cut: Node = Scene.call("play", _greta, &"pickaxe")
	var body: Node = _greta.get("_body")
	var blows: Array = Scene.get_script_constant_map()["BLOWS"]
	var reveal: float = Scene.get_script_constant_map()["REVEAL_AT"]
	var quench: float = Scene.get_script_constant_map()["QUENCH_AT"]
	var top := [-INF, -INF, -INF]
	var down := [INF, INF, INF]
	var held := INF
	var wet := INF
	var hands := INF
	var offered := false
	var pressed := false
	for i in 1200:
		await process_frame
		if not is_instance_valid(cut):
			break
		var t: float = cut.get("_t")
		if skip and t > 1.0 and not pressed:
			pressed = true
			cut.call("_skip")
			continue
		var blank: Node3D = cut.get("_blank")
		var head: Vector3 = body.call("tool_tip", &"hammer")
		for k in blows.size():
			if head != Vector3.INF and t > blows[k] - 0.5 and t < blows[k] - 0.05:
				top[k] = maxf(top[k], head.y - blank.global_position.y)
			if head != Vector3.INF and absf(t - blows[k]) < 0.05:
				down[k] = minf(down[k], head.distance_to(blank.global_position))
		if t > blows[0] and t < blows[2] and body.call("tool_tip", &"tongs") != Vector3.INF:
			held = minf(held, (body.call("tool_tip", &"tongs") as Vector3).distance_to(blank.global_position))
		if t > quench and t < quench + 0.3:
			wet = minf(wet, blank.global_position.distance_to(cut.get("_quench")))
			hands = minf(hands, ((body.call("hand") as Vector3) + (body.call("hand", true) as Vector3)).distance_to((cut.get("_quench") as Vector3) * 2.0) / 2.0)
		if t > reveal + 0.5 and t < reveal + 2.0:
			var to_you := _player.global_position - _greta.global_position
			offered = body.get("clip") == &"offer" and _greta.global_basis.z.dot(Vector3(to_you.x, 0, to_you.z).normalized()) > 0.95
	if not skip:
		print("  %s: up %s, down %s, tongs %.2f, water %.2f, hands %.2f" % [what, top, down, held, wet, hands])
		for k in 3:
			_check(top[k] > 0.6, "%s: blow %d: the hammer goes up (%.2f m over the iron)" % [what, k + 1, top[k]])
			_check(down[k] < 0.22, "%s: blow %d: and lands on it, on the beat (%.2f m)" % [what, k + 1, down[k]])
		_check(held < 0.15, "%s: her tongs hold it on the anvil (%.2f m)" % [what, held])
		_check(wet < 0.15 and hands < 0.55, "%s: into the water, her hands over it (%.2f, %.2f m)" % [what, wet, hands])
	_check(offered, "%s: she holds out her hand to you at the reveal" % what)
	_check(not is_instance_valid(cut) and not _player.get("cutscene") and not _greta.get("scripted"), "%s: it ends, and you can move" % what)
	_check(_b.call("inside", _player.global_position), "%s: you're in the smithy, not in a wall (%s)" % [what, _b.to_local(_player.global_position).snapped(Vector3.ONE * 0.01)])


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		_fails += 1
