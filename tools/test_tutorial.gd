extends SceneTree
## Checks the new-game tour (plans/tutorial.md) on the valley: with "Show me around" off a fresh
## world starts nothing; with it on the tour starts at the first step; steps tick in and out of
## order (walking, the first log / fish / ore, the noticeboard); save and load keep them; a world
## from an old save (no tutorial data) counts as done.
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
	inv.call("add", &"ore", 1)
	_check(tut.call("current_step") == &"tools", "copper ore ticks mining; next, the tools")

	# save and load keep them
	var saved: Dictionary = JSON.parse_string(JSON.stringify(tut.call("to_dict")))
	tut.call("from_dict", {"active": true, "done": []})
	_check(tut.call("current_step") == &"move", "(loading another state resets)")
	tut.call("from_dict", saved)
	_check(tut.get("active") and tut.call("current_step") == &"tools"
			and tut.call("is_done", &"fish") and tut.call("is_done", &"chop"), "save and load keep the steps done")

	# an old save: a file with no tutorial data counts as done
	root.get_node("SaveGame").call("save")
	tut.call("from_dict", {})
	_check(not tut.get("active") and tut.call("is_done", &"sleep") and tut.call("current_step") == &"", "an old save (no tutorial data) counts as done")
	screen.call("refresh")
	_check(not box.visible, "...and a world with a save isn't offered the tour")
	screen.queue_free()
	_finish()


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
