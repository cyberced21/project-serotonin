extends SceneTree
## Checks what drifts in the air near you (plans/motion.md, phases 3-5), on the valley: by a grove
## leaves fall from its trees' crowns (and only near you); out on the canyon floor, with no trees,
## none do; they ride the wind.
##   godot --headless --path . -s res://tools/test_airborne.gd -- --map=valley --save-root=user://test_run/test_airborne
## (No game class names: an -s script compiles before the autoloads exist.)

const OFF := Vector3(-86.0, 0.0, -210.0)  # (the valley design's frame: tools/valley/make_layout.py)

var _fails := 0
var player: CharacterBody3D
var terrain: Node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.get_node("Worlds").call("play_fresh")
	await process_frame
	while get_first_node_in_group("player") == null:
		await process_frame
	player = get_first_node_in_group("player") as CharacterBody3D
	terrain = get_first_node_in_group("terrain")
	while player.process_mode == Node.PROCESS_MODE_DISABLED:
		await process_frame
	player.set_physics_process(false)
	var air := root.get_node_or_null("Airborne")
	_check(air != null, "there's an Airborne")
	if air == null:
		return _finish()
	var leaves: CPUParticles3D = air.get("leaves")

	# by the grove near the lake (design (214, 116))
	var grove := Vector3(214, 0, 116) + OFF
	await _stand(grove + Vector3(6, 0, 6))
	_check(leaves.emitting and int(air.get("leaf_trees")) > 0, "by the lake's grove, leaves fall (%d trees)" % int(air.get("leaf_trees")))
	var far := 0.0
	for p in leaves.emission_points:
		far = maxf(far, Vector2(p.x - player.global_position.x, p.z - player.global_position.z).length())
	_check(far < 36.0, "...from trees near you (the farthest %.0f m)" % far)
	var low := INF
	for p in leaves.emission_points:
		low = minf(low, p.y - _h(p))
	_check(low > 1.0, "...high in their crowns (the lowest %.1f m up)" % low)
	var g := leaves.gravity
	_check(g.y < 0.0 and Vector2(g.x, g.z).normalized().dot(Vector2(0.8, 0.6)) > 0.95, "...sinking and drifting downwind (%s)" % g)

	# pollen: on open grass by day, not at night
	var day_night := root.get_node("DayNight")
	var vd: GDScript = load("res://scripts/villager_day.gd")
	day_night.set("frozen", true)
	day_night.set("time", vd.call("time_at", 13.0))
	var pollen: CPUParticles3D = air.get("pollen")
	await _stand(Vector3(104, 0, 262) + OFF)  # (the grass between the canyon ridge and the barn)
	_check(bool(air.get("on_meadow")) and pollen.emitting, "pollen floats over open grass at 13:00 (on meadow %s)" % air.get("on_meadow"))
	_check(pollen.global_position.distance_to(player.global_position) < 3.0, "...round you")
	day_night.set("time", vd.call("time_at", 23.0))
	await _frames(5)
	_check(not pollen.emitting, "...and not at night")
	day_night.set("time", vd.call("time_at", 13.0))

	# snow: round the tarn up on Frostpeak's shoulder (design (113, 56)), not down on the green
	var snow: CPUParticles3D = air.get("snow")
	await _stand(Vector3(113, 0, 56) + OFF)
	_check(bool(air.get("snowy")) and snow.emitting, "flakes blow round the tarn (snowy %s)" % air.get("snowy"))
	_check(snow.gravity.y < 0.0, "...falling (%s)" % snow.gravity)
	await _stand(Vector3(140, 0, 230) + OFF)
	_check(not snow.emitting, "...and none on the green")

	# the falls: a tall one's spray leans with the wind (and its mist is there)
	var tall: Node3D = null
	for f in get_nodes_in_group("falls"):
		if float(f.get("drop")) >= 5.0:
			tall = f
	_check(tall != null, "the valley has a tall fall")
	if tall:
		var spray := tall.get_node_or_null("Spray") as GPUParticles3D
		var pm := spray.process_material as ParticleProcessMaterial if spray else null
		_check(pm != null and Vector2(pm.gravity.x, pm.gravity.z).length() > 0.1 and tall.get_node_or_null("Mist") != null,
				"...its spray leans downwind (%s), its mist over the pool" % (pm.gravity if pm else Vector3.ZERO))

	# flecks down the river, below the bridge (design (208, 250)): on the water, going downstream
	var flecks := root.get_node_or_null("Flecks")
	_check(flecks != null, "there's Flecks")
	if flecks:
		await _stand(Vector3(196, 0, 252) + OFF)
		_check(int(flecks.get("active")) > 10, "by the river, flecks ride it (%d)" % int(flecks.get("active")))
		var f: Array = (flecks.get("_flecks") as Array)[0]
		var s0: float = f[1]
		var river0: int = f[0]
		await _frames(30)
		var f1: Array = (flecks.get("_flecks") as Array)[0]
		_check(f1[0] != river0 or float(f1[1]) > s0, "...downstream (%.1f -> %.1f)" % [s0, float(f1[1])])

	# out on the canyon floor (design (40, 210)): no trees, no leaves, no pollen
	await _stand(Vector3(40, 0, 210) + OFF, -6.0)
	_check(not leaves.emitting and int(air.get("leaf_trees")) == 0, "on the canyon floor, with no trees, none fall (%d)" % int(air.get("leaf_trees")))
	_check(not pollen.emitting, "...and no pollen down there")
	if flecks:
		_check(int(flecks.get("active")) == 0, "...nor flecks (%d)" % int(flecks.get("active")))
	_finish()


func _stand(at: Vector3, y := INF) -> void:
	at.y = _h(at) + 1.0 if y == INF else y + 1.0
	player.global_position = at
	for i in 90:  # (the stands wake their trees round you, and Airborne looks every second)
		await process_frame


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _h(p: Vector3) -> float:
	var h: float = terrain.get("data").call("get_height", p)
	return 0.0 if is_nan(h) else h


func _check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		_fails += 1


func _finish() -> void:
	print("test_airborne: " + ("all passed" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails else 0)
