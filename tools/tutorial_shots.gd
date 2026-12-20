extends SceneTree
## Screenshots of the tutorial (plans/tutorial.md) in a fresh valley: the elder greeting you, the
## elder at the chopping step, a hint card, and the Worlds screen's "Show me around".
##   godot --path . --audio-driver Dummy --screen 1 --resolution 1600x900 -s res://tools/tutorial_shots.gd -- --save-root=user://tutorial_shots --map=valley [--out=dir]
## (No game class names here: an -s script compiles before the autoloads exist.)

var out_dir := "user://tutorial_shots/images"


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.trim_prefix("--out=")
	_run.call_deferred()


func _run() -> void:
	for autoload in ["GraphicsSettings", "Settings"]:
		root.get_node(autoload).set("persist", false)  # never write the player's settings.cfg
	DirAccess.make_dir_recursive_absolute(_abs(out_dir))
	root.get_node("Worlds").call("play_fresh", true)
	while get_first_node_in_group("player") == null:
		await process_frame
	await _wait(4.0)
	root.get_node("DayNight").set("time", 0.4)
	var tut := root.get_node("Tutorial")
	var player := get_first_node_in_group("player") as Node3D
	var elder: Node3D = tut.call("elder")
	for i in 600:
		if elder != null:
			break
		await process_frame
		elder = tut.call("elder")
	if elder:
		await _wait(1.0)
		_look_at(player, elder)
		await _wait(1.5)
	await _shot("elder_hello")
	tut.call("complete", &"move")
	await _wait(14.0)  # the elder walks to the first birch
	elder = tut.call("elder")
	if elder:
		var to_player := Vector3(4, 0, 2)
		player.call("teleport", elder.global_position + to_player, elder.global_position + Vector3.UP * 1.4)
		await _wait(2.0)
	await _shot("elder_chop_step")
	tut.call("hint", &"map")
	await _wait(1.2)
	await _shot("hint_card")
	quit()


func _look_at(player: Node3D, target: Node3D) -> void:
	var from := target.global_position + (player.global_position - target.global_position).normalized() * 3.5
	from.y = player.global_position.y
	player.call("teleport", from, target.global_position + Vector3.UP * 1.4)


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
