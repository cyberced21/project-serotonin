extends SceneTree
## Checks the loading screen (scripts/menu/loading_screen.gd) from the real menu:
##   godot --headless --path . -s res://tools/test_loading_screen.gd -- --map=valley --save-root=user://test_loading
## Continue puts it up at once, it moves while the scenes load, keeps the keys to itself, stays until
## the player's standing in the world, and is gone after.

var _fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _screen() -> CanvasLayer:
	return root.get_node_or_null("LoadingScreen") as CanvasLayer


func _run() -> void:
	await process_frame
	var worlds := root.get_node("Worlds")
	worlds.call("reset", "classic")
	var script := load("res://scripts/menu/loading_screen.gd") as GDScript
	for p: String in script.get("PICTURES"):
		_check(ResourceLoader.exists("res://art/loading/%s.jpg" % p), "the picture's there: %s" % p)

	worlds.call("enter", "no_such_world")
	_check(_screen() == null and not worlds.get("entering"), "a world that isn't there puts nothing up")

	change_scene_to_file("res://scenes/menu/main_menu.tscn")
	while current_scene == null or current_scene.scene_file_path != "res://scenes/menu/main_menu.tscn":
		await process_frame
	await process_frame
	var menu := current_scene
	menu.call("_on_continue")
	var screen := _screen()
	_check(screen != null and worlds.get("entering"), "Continue puts it up at once")
	if screen == null:
		quit(1)
		return
	menu.call("_on_continue")
	var up := root.get_children().filter(func(n: Node) -> bool: return n is LoadingScreen).size()
	_check(up == 1, "a second press does nothing (%d up)" % up)

	var bar := screen.get("_bar") as ProgressBar
	var steps := {}
	var back := false
	var bare := false
	var esc_tried := false
	var last := 0.0
	var redraws := 0
	var began := Time.get_ticks_msec()
	while worlds.get("entering") and Time.get_ticks_msec() - began < 100000:
		await process_frame
		if not is_instance_valid(screen):
			bare = true
			break
		if not worlds.get("entering"):
			break
		back = back or bar.value < last
		last = bar.value
		redraws = screen.get("redraws")
		if current_scene == menu:
			steps[snappedf(bar.value, 0.01)] = true
		if get_first_node_in_group("player") != null and not esc_tried:
			esc_tried = true
			var esc := InputEventAction.new()
			esc.action = "ui_cancel"
			esc.pressed = true
			Input.parse_input_event(esc)
			Input.flush_buffered_events()
			_check(not paused, "Esc doesn't pause the world behind it")
	_check(not bare, "it stayed up the whole way")
	_check(not worlds.get("entering"), "it let go (%d ms)" % (Time.get_ticks_msec() - began))
	_check(steps.size() >= 4, "the bar moved while loading (%d places)" % steps.size())
	_check(not back, "and never went back")
	_check(redraws > 5, "it was drawn while the world was set up (%d times)" % redraws)
	_check(not root.disable_3d and not root.is_input_disabled(), "the world's drawn, and hears the keys again")
	_check(last > 0.95, "to the end (%.2f)" % last)
	_check(current_scene != null and current_scene.scene_file_path == "res://scenes/main.tscn", "the world's in")
	_check(worlds.get("current") == "classic", "and it's the one being played")
	var player := get_first_node_in_group("player") as Node
	_check(player != null and player.process_mode != Node.PROCESS_MODE_DISABLED, "the player's standing in it")
	_check(not paused, "nothing's paused")
	await create_timer(1.2).timeout
	_check(_screen() == null, "it's gone after the fade")
	print("test_loading_screen: %s" % ("all passed" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails else 0)


func _check(ok: bool, what: String) -> void:
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_fails += 1
