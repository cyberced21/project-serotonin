extends SceneTree
## Screenshots of the satchel (plans/satchel.md) in a fresh valley: the calm HUD with pins and a
## pickup toast, the satchel open on a held item and on an unfound one, and the noticeboard's
## Track button.
##   godot --path . --audio-driver Dummy --screen 1 --resolution 1600x900 -s res://tools/satchel_shots.gd -- --save-root=user://satchel_shots --map=valley [--out=dir]
## (No game class names here: an -s script compiles before the autoloads exist.)

var out_dir := "user://satchel_shots/images"


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.trim_prefix("--out=")
	_run.call_deferred()


func _run() -> void:
	for autoload in ["GraphicsSettings", "Settings"]:
		root.get_node(autoload).set("persist", false)  # never write the player's settings.cfg
	DirAccess.make_dir_recursive_absolute(_abs(out_dir))
	root.get_node("Worlds").call("play_fresh")
	while get_first_node_in_group("player") == null or get_first_node_in_group("noticeboard") == null:
		await process_frame
	await _wait(4.0)
	root.get_node("DayNight").set("time", 0.42)
	var inv := root.get_node("Inventory")
	var satchel := root.get_node("Satchel")
	var board := get_first_node_in_group("noticeboard") as Node3D
	var player := get_first_node_in_group("player") as Node3D
	player.call("teleport", board.global_position + board.global_basis.z * 6.0 + Vector3.UP * 0.1,
			board.global_position + board.global_basis.z * 20.0)
	for item in [&"wood", &"birch", &"ore", &"stone", &"perch", &"trout", &"wheat_seed", &"carrot_seed", &"coal"]:
		inv.call("add", item, randi_range(3, 28))
	await _wait(5.0)  # the start-up toasts fade
	# a tracked project and a hand pin
	for p in root.get_node("Projects").call("all"):
		if not p["done"] and not root.get_node("Projects").call("is_locked", p["id"]):
			satchel.call("track", p["id"])
			break
	satchel.call("set_pinned", &"perch", true)
	await _wait(0.5)
	inv.call("add", &"birch", 3)
	await _wait(0.4)
	await _shot("hud_pins_and_toast")
	var pause := root.get_node("PauseMenu")
	pause.call("open")
	pause.call("_show_satchel")
	await _wait(0.5)
	var screen: Node = pause.get("_satchel")
	screen.call("select", &"birch")
	await _wait(0.3)
	await _shot("satchel_birch")
	screen.call("select", &"ore")
	await _wait(0.3)
	await _shot("satchel_copper")
	screen.call("select", &"gold")
	await _wait(0.3)
	await _shot("satchel_unfound")
	pause.call("resume")
	await _wait(0.5)
	player.call("teleport", board.global_position + board.global_basis.z * 2.2 + Vector3.UP * 0.1,
			board.global_position + Vector3.UP * 1.2)
	await _wait(1.0)
	board.call("interact")
	await _wait(0.8)
	await _shot("noticeboard_track")
	quit()


func _abs(p: String) -> String:
	return ProjectSettings.globalize_path(p) if p.begins_with("res://") or p.begins_with("user://") else p


func _wait(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await process_frame


func _shot(name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var path := _abs(out_dir.path_join(name + ".png"))
	root.get_texture().get_image().save_png(path)
	print("SHOT ", path)
