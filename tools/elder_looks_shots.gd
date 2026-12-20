extends SceneTree
## The elder's looks (scripts/elder.gd LOOKS) for the pick page: all of them in a row on the
## valley green, then each one close up, facing you.
##   godot --path . --audio-driver Dummy --screen 1 --resolution 1600x900 -s res://tools/elder_looks_shots.gd -- --save-root=user://elder_shots --map=valley [--out=dir]
## (No game class names here: an -s script compiles before the autoloads exist.)

var out_dir := "user://elder_shots/images"


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.trim_prefix("--out=")
	_run.call_deferred()


func _run() -> void:
	for autoload in ["GraphicsSettings", "Settings"]:
		root.get_node(autoload).set("persist", false)
	DirAccess.make_dir_recursive_absolute(_abs(out_dir))
	root.get_node("Worlds").call("play_fresh", false)
	while get_first_node_in_group("player") == null:
		await process_frame
	await _wait(4.0)
	root.get_node("DayNight").set("time", 0.38)
	var player := get_first_node_in_group("player") as Node3D
	var script: GDScript = load("res://scripts/elder.gd")
	var looks: Array = (script.get_script_constant_map()["LOOKS"] as Dictionary).keys()
	var forward := -player.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var side := forward.cross(Vector3.UP)
	var centre := player.global_position + forward * 4.0
	var elders: Array[Node3D] = []
	for i in looks.size():
		script.call("set_look", looks[i])
		var e: Node3D = script.new()
		player.get_parent().add_child(e)
		e.global_position = centre + side * (float(i) - (looks.size() - 1) / 2.0) * 1.3
		e.rotation.y = atan2(-forward.x, -forward.z)
		elders.append(e)
	script.call("set_look", &"shepherd")
	await _wait(2.5)
	if "--debug" in OS.get_cmdline_user_args():
		for m in elders[0].find_children("*", "GeometryInstance3D", true, false):
			var g := m as GeometryInstance3D
			print("PART %s %s y=%.2f vis=%s" % [g.name, g.get_class(), g.global_position.y - elders[0].global_position.y, g.is_visible_in_tree()])
		quit()
		return
	player.call("teleport", player.global_position, centre + Vector3.UP * 0.9)
	await _wait(1.5)
	await _shot("elder_all")
	# close-ups: no HUD and no tool in hand
	for n in root.find_children("*", "", true, false):
		var sc: Script = n.get_script()
		if (n is CanvasLayer and n.name != "PauseMenu") or (sc and sc.resource_path.ends_with("viewmodel.gd")):
			n.set("visible", false)
	for i in elders.size():
		var e := elders[i]
		var from := e.global_position + (player.global_position - e.global_position).normalized() * 2.6
		player.call("teleport", from, e.global_position + Vector3.UP * 1.0)
		await _wait(1.5)
		await _shot("elder_%s" % looks[i])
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
