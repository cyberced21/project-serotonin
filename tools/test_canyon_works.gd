extends SceneTree
## Checks the canyon's projects (plans/voxel-world.md, H2; CanyonWorks) in a fresh Hearthvale: the
## nine are on the board under The canyon (the bridge after the ladders, the cave's frames once
## you've been in the cave); nothing stands until paid for; paid for, every one stands; the winch
## rides you down to the floor and back up; a ladder takes you onto a mesa's top; the bridge
## carries you across; the hut's door offers a bunk at night; the timber slide makes their timber
## cheaper.
##   godot --headless --path . -s res://tools/test_canyon_works.gd -- --save-root=user://tmp
## (No game class names: an -s script compiles before the autoloads exist.)

const IDS := [&"canyon_winch", &"canyon_ramp_lamps", &"canyon_ramp_rail", &"canyon_hut", &"canyon_ladders",
	&"canyon_bridge", &"canyon_cave_frames", &"canyon_bench", &"canyon_cairns"]

var _fails := 0
var player: CharacterBody3D
var basin: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.get_node("Worlds").call("play_fresh")
	while get_first_node_in_group("player") == null:
		await process_frame
	player = get_first_node_in_group("player") as CharacterBody3D
	basin = current_scene.get_node_or_null("QuarryBasin") as Node3D
	var t0 := Time.get_ticks_msec()
	while player.process_mode == Node.PROCESS_MODE_DISABLED and Time.get_ticks_msec() - t0 < 30000:
		await physics_frame
	for i in 20:
		await physics_frame
	_check(basin != null, "the Quarry Basin is in Hearthvale")
	if basin == null:
		_finish()
		return
	var projects := root.get_node("Projects")
	var works: Node3D = basin.get("works")
	_check(works != null, "the canyon's works are built")

	# the board
	var cats: Array = projects.call("categories")
	var canyon: Array = []
	for c: Dictionary in cats:
		if c["id"] == &"canyon":
			canyon = (c["projects"] as Array).map(func(p: Dictionary) -> StringName: return p["id"])
	print("on the board: %s" % [canyon])
	_check(canyon.size() == 7 and not &"canyon_bridge" in canyon and not &"canyon_cave_frames" in canyon,
			"seven canyon projects on the board under The canyon (the bridge and the cave's frames wait)")
	var holders: Dictionary = works.get("holders")
	_check(IDS.all(func(id: StringName) -> bool: return holders.has(id) and not (holders[id] as Node3D).visible),
			"nothing stands before it's paid for")
	var base_cost: Dictionary = projects.call("get_project", &"canyon_winch")["cost"]
	var village := root.get_node("Village")
	village.call("set_tier", &"woodcutter", 9)  # (its second slot opens at its top tier)
	village.call("set_addon", &"woodcutter", &"timberslide")
	await process_frame
	var cost: Dictionary = projects.call("get_project", &"canyon_winch")["cost"]
	_check(cost[&"wood"] < base_cost[&"wood"] and cost[&"iron"] == base_cost[&"iron"],
			"the timber slide makes the canyon's timber cheaper (%s -> %s)" % [base_cost, cost])

	# the cave found, the ladders up: the rest come onto the board
	projects.call("set_done", &"canyon_ladders", true)
	basin.set("cave_found", true)
	projects.emit_signal("changed")
	await process_frame
	var ids: Array = (projects.call("all") as Array).map(func(p: Dictionary) -> StringName: return p["id"])
	_check(&"canyon_bridge" in ids and &"canyon_cave_frames" in ids, "the bridge after the ladders, the frames once you've been in the cave")
	for id: StringName in IDS:
		projects.call("set_done", id, true)
	await process_frame
	await process_frame
	for id: StringName in IDS:
		var h: Node3D = holders.get(id)
		var parts := h.find_children("*", "", true, false).size() if h else 0
		_check(h != null and h.visible and parts > 0, "%s stands (%d parts)" % [id, parts])
	var winch: Array = works.get("winch")
	_check(not winch.is_empty(), "the winch found its spot on the rim (%s, tip %s, %.1f m down)" % [
			winch[0] if winch else "-", winch[2] if winch else "-", (float(winch[3]) - float(winch[4])) if winch else 0.0])
	var ladders: Array = works.get("ladders")
	_check(ladders.size() == 5, "a ladder up each of the five mesas (%d)" % ladders.size())
	var cairns: Array = works.call("cairn_spots")
	_check(cairns.size() >= 15, "cairns across the floor (%d)" % cairns.size())
	print("bench at %s, hut at %s, bridge %s" % [works.call("bench_spot").origin, works.call("hut_spot").origin, works.call("bridge_ends")])

	# the winch: down to the floor and back up
	if not winch.is_empty():
		var p: Vector2 = winch[0]
		player.call("teleport", Vector3(p.x, float(winch[3]) + 0.2, p.y))
		await _settle(10)
		await works.call("_ride", true)
		await _settle(30)
		var y := player.global_position.y
		_check(y < float(winch[4]) + 1.0 and y > -15.0 - 3.0, "the winch takes you down to the floor (at %.1f, under the cage %.1f)" % [y, float(winch[4])])
		await works.call("_ride", false)
		await _settle(30)
		_check(absf(player.global_position.y - float(winch[3])) < 1.5, "and back up to the rim (at %.1f)" % player.global_position.y)

	# a ladder: up onto mesa M's top, and you stay there
	if ladders.size() > 2:
		var l: Dictionary = ladders[2]
		player.call("teleport", l["foot"])
		await _settle(30)
		await works.call("_climb", l, true)
		await _settle(60)
		var top: Vector3 = l["top"]
		_check(player.global_position.distance_to(top) < 1.5 and player.global_position.y > -15.0 + 25.0,
				"the ladder takes you onto the mesa's top (%.1f m up)" % player.global_position.y)

	# the bridge: stand in its middle, you don't fall through
	var ends: Array = works.call("bridge_ends")
	var mid: Vector3 = (ends[0] as Vector3).lerp(ends[1], 0.5)
	player.call("teleport", mid + Vector3.UP * 0.6)
	await _settle(60)
	_check(player.global_position.y > mid.y - 3.0, "the bridge holds you up in the middle (at %.1f, its ends at %.1f)" % [player.global_position.y, mid.y])

	# the hut at night
	var hut: Node = holders[&"canyon_hut"]
	var door: Node = null
	for n in hut.find_children("*", "StaticBody3D", true, false):
		if n.has_method("prompt"):
			door = n
	root.get_node("DayNight").set("time", load("res://scripts/villager_day.gd").time_at(22.0))
	_check(door != null and String(door.call("prompt")).contains("Sleep"), "the hut's door offers a bunk at night (%s)" % (door.call("prompt") if door else "-"))
	_finish()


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
