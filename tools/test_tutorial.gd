extends SceneTree
## Checks the new-game tour (plans/tutorial.md) on the valley: with "Show me around" off a fresh
## world starts nothing; with it on the tour starts at the first step; steps tick in and out of
## order (walking, the first log / fish / ore, the noticeboard); save and load keep them; a world
## from an old save (no tutorial data) counts as done. The elder turns up, walks to the current
## step's spot (the copper rock, the smithy) without going through anything, moves on when a step ticks, and walks off at the end.
## A hint card shows once and never again (saved too), and the "First-time hints" setting silences them.
##   godot --headless --path . -s res://tools/test_tutorial.gd -- --save-root=user://test_run/test_tutorial --map=valley
## (No game class names: an -s script compiles before the autoloads exist.)

var _fails := 0
var tut: Node
var worlds: Node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	tut = root.get_node("Tutorial")
	worlds = root.get_node("Worlds")
	root.get_node("Settings").set("persist", false)

	# the Worlds screen offers "Show me around" only for a world with no save
	worlds.call("reset", "classic")
	var screen: Control = load("res://scripts/menu/worlds_screen.gd").new()
	root.add_child(screen)
	await process_frame
	var box := _find_check(screen, "Show me around")
	_check(box != null and box.visible and box.button_pressed, "the Worlds screen offers \"Show me around\" (on) for a world with no save")

	# "Show me around" off: nothing starts
	await _fresh(false)
	_check(not tut.get("active") and tut.call("current_step") == &"", "with the choice off, a fresh world starts no tour")

	# on: the tour starts at the first step
	await _fresh(true)
	_check(tut.get("active") and tut.call("current_step") == &"move", "with it on, the tour starts at step 1 (moving)")
	for i in 5:
		await process_frame
	var elder := get_first_node_in_group("elder") as Node3D
	_check(elder != null and elder.get("step") == &"move", "the elder turns up for step 1")
	await _comes_to_you(elder)

	# out of order: a fish and a log before walking
	var inv := root.get_node("Inventory")
	inv.call("add", &"perch", 1)
	_check(tut.call("is_done", &"fish") and tut.call("current_step") == &"move", "a fish ticks the fishing step early; still on moving")
	inv.call("add", &"birch", 2)
	_check(tut.call("is_done", &"chop"), "a log ticks chopping")
	inv.call("add", &"stone", 3)
	_check(not tut.call("is_done", &"mine"), "...plain stone doesn't tick mining")

	# in order: walking a few metres
	var player := get_first_node_in_group("player") as Node3D
	var start := player.global_position
	for i in 12:
		player.global_position = start + Vector3(0.6 * (i + 1), 0.0, 0.0)
		await physics_frame
	_check(tut.call("is_done", &"move"), "walking a few metres ticks moving")
	_check(tut.call("current_step") == &"mine", "...and the tour moves on past the done steps to mining")
	_check(elder.get("step") == &"mine" and _near_item(elder.get("target"), &"ore", 4.0), "the elder heads for a copper rock")
	elder.set("_stay", 0.0)  # (never mind reading hello)
	var d0 := _flat(elder.global_position, elder.get("target"))
	var at0 := elder.global_position
	for i in 90:
		await physics_frame
	_check(_flat(elder.global_position, at0) > 2.0, "...and sets off (%.1f m gone, %.1f m to the rock)" % [_flat(elder.global_position, at0), d0])
	inv.call("add", &"ore", 1)
	_check(tut.call("current_step") == &"tools", "copper ore ticks mining; next, the tools")
	_check(elder.get("step") == &"tools" and _near_building(elder.get("target"), &"smithy", 12.0), "the elder moves on to the smithy")
	await _all_the_way(elder)

	# save and load keep them
	var saved: Dictionary = JSON.parse_string(JSON.stringify(tut.call("to_dict")))
	tut.call("from_dict", {"active": true, "done": []})
	_check(tut.call("current_step") == &"move", "(loading another state resets)")
	tut.call("from_dict", saved)
	_check(tut.get("active") and tut.call("current_step") == &"tools"
			and tut.call("is_done", &"fish") and tut.call("is_done", &"chop"), "save and load keep the steps done")

	# hints: once each, saved, and the setting silences them
	var settings := root.get_node("Settings")
	settings.call("set_value", "game", "hints", true)
	var shown: Array[StringName] = []
	tut.connect("hint_shown", func(id: StringName) -> void: shown.append(id))
	(tut.get("_card_queue") as Array).clear()  # (the satchel hint may be up from the pickups above)
	var earlier: Node = tut.get("_card")
	if is_instance_valid(earlier):
		earlier.free()
	root.get_node("DayNight").emit_signal("night_fell")
	_check(shown == [&"night"], "nightfall shows the lantern hint")
	await process_frame
	var card := get_first_node_in_group("hint_card")
	_check(card != null and String(card.find_child("Text", true, false).get("text")).contains("L lights"), "...on a card at the bottom of the screen")
	root.get_node("DayNight").emit_signal("night_fell")
	_check(shown.size() == 1 and not tut.call("hint", &"night"), "...once only")
	var with_hints: Dictionary = JSON.parse_string(JSON.stringify(tut.call("to_dict")))
	tut.call("from_dict", with_hints)
	_check(not tut.call("hint", &"night") and tut.call("hint", &"level"), "...still seen after save and load (another hint still shows)")
	settings.call("set_value", "game", "hints", false)
	_check(not tut.call("hint", &"map") and shown.size() == 2, "with First-time hints off, nothing shows")
	settings.call("set_value", "game", "hints", true)
	_check(tut.call("hint", &"map"), "...and on again, it does")

	# the last steps: the elder says goodnight and walks off
	for s in [&"tools", &"board", &"market", &"sleep"]:
		tut.call("complete", s)
	_check(not tut.get("active") and elder.get("leaving"), "after the last step the tour's over and the elder leaves")
	for i in 1500:
		if not is_instance_valid(elder):
			break
		await physics_frame
	_check(not is_instance_valid(elder) and get_first_node_in_group("elder") == null, "...and is gone")

	# an old save: a file with no tutorial data counts as done
	root.get_node("SaveGame").call("save")
	tut.call("from_dict", {})
	_check(not tut.get("active") and tut.call("is_done", &"sleep") and tut.call("current_step") == &"", "an old save (no tutorial data) counts as done")
	screen.call("refresh")
	_check(not box.visible, "...and a world with a save isn't offered the tour")
	screen.queue_free()
	_finish()


## He walks up to you, and says hello.
func _comes_to_you(elder: Node3D) -> void:
	var player := get_first_node_in_group("player") as Node3D
	var from := _flat(elder.global_position, player.global_position)
	for i in 900:
		if elder.get("met"):
			break
		await physics_frame
	var now := _flat(elder.global_position, player.global_position)
	print("  the elder: %.1f m off, then %.1f m" % [from, now])
	_check(elder.get("met") and now < 3.2 and from > 5.0, "he comes over to you")
	_check(is_instance_valid(elder.get("_label")) and String(elder.get("_label").text).contains("Welcome"), "...and says hello")
	var stood := elder.global_position
	for i in 420:
		await physics_frame
	_check(_flat(elder.global_position, stood) < 0.5 and tut.call("current_step") == &"move", "...and stays with you till you've moved")


## To the smithy with you behind him, never through a wall; he waits when you stop, and comes back
## for you when you've gone.
func _all_the_way(elder: Node3D) -> void:
	var player := get_first_node_in_group("player") as Node3D
	player.process_mode = Node.PROCESS_MODE_DISABLED  # (put where he can see it, not walking)
	for from: Vector3 in [Vector3(97, 3, 46), Vector3(64, 3, -45), Vector3(84, 3, -52), Vector3(108, 3, 45)]:  # (behind the rows, among the houses)
		elder.global_position = from
		elder.set("_planned", Vector3.INF)
		elder.set("finding", false)
		var through := ""
		var walked := 0.0
		for i in 3600:
			player.global_position = elder.global_position + Vector3(0.0, 0.5, 1.5)
			var was := elder.global_position
			await physics_frame
			walked += _flat(was, elder.global_position)
			var hit := _between(was, elder.global_position)
			if hit != "":
				through = hit
			if i > 5 and (elder.get("_route") as PackedVector3Array).is_empty():
				break
		_check(through == "", "from (%.0f, %.0f) he goes through nothing (%s)" % [from.x, from.z, through])
		_check(_flat(elder.global_position, elder.get("target")) < 1.0, "...and gets to the smithy (%.0f m walked, %.1f m off)" % [walked, _flat(elder.global_position, elder.get("target"))])
	elder.global_position = Vector3(76, 3, 4)
	elder.set("_planned", Vector3.INF)
	player.global_position = Vector3(92, 3.5, 4 + 9.0)
	for i in 120:
		await physics_frame
	_check(_flat(elder.global_position, Vector3(76, 3, 4)) < 3.0, "he waits when you're not with him")
	player.global_position = Vector3(110, 3.5, 2)
	elder.set("_found_ago", 1000.0)
	for i in 1500:
		if _flat(elder.global_position, player.global_position) < 3.0:
			break
		await physics_frame
	_check(_flat(elder.global_position, player.global_position) < 3.0, "...and comes to find you when you've gone off")
	player.process_mode = Node.PROCESS_MODE_INHERIT


## What's solid between two places at chest height ("" for nothing).
func _between(a: Vector3, b: Vector3) -> String:
	if a.distance_to(b) < 0.001:
		return ""
	var up := Vector3.UP * 0.9
	var q := PhysicsRayQueryParameters3D.create(a + up, b + up, 1)
	q.hit_from_inside = true
	var hit := (current_scene as Node3D).get_world_3d().direct_space_state.intersect_ray(q)
	return "" if hit.is_empty() or hit["collider"].get_class().begins_with("Terrain") else String(hit["collider"].get_path())


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _near_item(p: Vector3, item: StringName, within: float) -> bool:
	for n in get_nodes_in_group("gatherable"):
		if n.get("item") == item and _flat((n as Node3D).global_position, p) < within:
			return true
	return false


func _near_building(p: Vector3, id: StringName, within: float) -> bool:
	for b in get_nodes_in_group("building"):
		if b.get("def").get("id") == id and _flat((b as Node3D).global_position, p) < within:
			return true
	return false


func _find_check(n: Node, text: String) -> CheckBox:
	for c in n.find_children("*", "CheckBox", true, false):
		if (c as CheckBox).text == text:
			return c
	return null


## A fresh valley world, the tour chosen or not.
func _fresh(show_around: bool) -> void:
	worlds.call("play_fresh", show_around)
	for i in 3:
		await process_frame
	while get_first_node_in_group("player") == null:
		await process_frame
	for i in 10:
		await physics_frame


func _check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		_fails += 1


func _finish() -> void:
	print("test_tutorial: %s" % ("PASS" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails else 0)
