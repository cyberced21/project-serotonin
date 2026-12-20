extends SceneTree
## Screenshots of the V cut (plans/v-cut.md), in the Playground: a birch and an oak set down by you,
## cut with lip strokes in turn, shot close up after each few strokes; then a lopsided V (upper
## strokes only) for comparison. No HUD, no tool in hand.
##   godot --path . --audio-driver Dummy --screen 1 --resolution 1600x900 -s res://tools/vcut_shots.gd -- --save-root=user://vcut_shots [--out=dir]
## (No game class names here: an -s script compiles before the autoloads exist.)

var out_dir := "user://vcut_shots/images"
var _hit_info: GDScript = load("res://scripts/hit_info.gd")
var _n := 0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.trim_prefix("--out=")
	_run.call_deferred()


func _run() -> void:
	for autoload in ["GraphicsSettings", "Settings"]:
		root.get_node(autoload).set("persist", false)
	DirAccess.make_dir_recursive_absolute(_abs(out_dir))
	change_scene_to_file("res://scenes/playground/playground.tscn")
	await process_frame
	await process_frame
	var p := current_scene.get_node("Player") as Node3D
	var t0 := Time.get_ticks_msec()
	while p.process_mode == Node.PROCESS_MODE_DISABLED and Time.get_ticks_msec() - t0 < 30000:
		await physics_frame
	await _wait(1.5)
	root.get_node("DayNight").set("time", 0.42)
	for n in root.find_children("*", "", true, false):
		var sc: Script = n.get_script()
		if (n is CanvasLayer and n.name != "PauseMenu") or (sc and sc.resource_path.ends_with("viewmodel.gd")):
			n.set("visible", false)
	var player := get_first_node_in_group("player") as Node3D
	# the test grove from its south-west corner, looking up the rows
	var grove: Vector3 = load("res://scripts/playground/playground.gd").get("GROVE_AT")
	player.call("teleport", grove + Vector3(-9.0, 0.2, 24.0), grove + Vector3(5.0, 1.5, 6.0))
	await _wait(1.5)
	_hide_overlays()
	await _shot("grove")
	player.call("teleport", p.global_position, p.global_position + Vector3(10, 0, 0))
	await _wait(0.5)
	await _cut(player, "res://scenes/birch_tree.tscn", "birch", [0.09, -0.09], [0, 2, 4, 6, 30, "fall"])
	await _cut(player, "res://scenes/oak_tree.tscn", "oak", [0.09, -0.09], [3, 6, 9])
	await _cut(player, "res://scenes/birch_tree.tscn", "birch_lopsided", [0.09], [4, 8])
	quit()


func _hide_overlays() -> void:
	for n in root.find_children("*", "CanvasLayer", true, false):
		if n.name != "PauseMenu":
			n.set("visible", false)


## A tree of `path` set down 3 m ahead, cut from your side with strokes at `ys` (off the ring) in
## turn, a shot after each count in `shots_at`.
func _cut(player: Node3D, path: String, tag: String, ys: Array, shots_at: Array) -> void:
	var forward := -player.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var tree := (load(path) as PackedScene).instantiate() as Node3D
	tree.set("required_level", 0)
	tree.name = "VCutShot%d" % _n
	_n += 1
	player.get_parent().add_child(tree)
	tree.global_position = player.global_position + forward * 3.0
	tree.global_position.y = player.global_position.y
	(root.get_node("Tools").get("tiers") as Dictionary)[&"axe"] = tree.get("tool_tier")
	await physics_frame
	(tree.get("_knot") as Node3D).visible = false
	var dir := -forward  # from the tree toward where you stand
	var trunk := tree.get("_trunk") as Node3D
	var carve: RefCounted = tree.get("_carve")
	var swings := 0
	var popped_shot := false
	var start := player.global_position
	var last: int = shots_at.filter(func(x: Variant) -> bool: return x is int).max()
	if 0 in shots_at:  # before the first swing: the chalk line (the crosshair on the band)
		player.call("teleport", tree.global_position + dir * 1.35 + dir.cross(Vector3.UP) * 0.15, tree.global_position + Vector3.UP * 1.0)
		await _wait(0.8)
		_hide_overlays()
		await _shot("%s_0_chalk" % tag)
	while swings < last and int(tree.get("hits_left")) > 0:
		var y := 1.0
		if carve.is_started():
			y = (trunk.global_transform * Vector3(0.0, carve.ring, 0.0)).y - tree.global_position.y + float(ys[(swings - 1) % ys.size()])
		var at := tree.global_position + Vector3.UP * y + dir * 0.3
		var info: Object = _hit_info.new(at, dir, tree, at + dir * 1.4)
		tree.call("hit", info)
		swings += 1
		await _wait(0.15)
		var clean: bool = tree.get("_clean")
		if int(tree.get("hits_left")) > 0:
			tree.call("pull", info)
		if clean and not popped_shot and int(tree.get("hits_left")) > 0:  # a clean wedge, mid-air
			popped_shot = true
			var r := trunk.global_transform * Vector3(0.0, carve.ring, 0.0)
			player.call("teleport", tree.global_position + dir * 1.6 + dir.cross(Vector3.UP) * 0.6, r)
			await _wait(0.12)
			_hide_overlays()
			await _shot("%s_pop" % tag)
		await _wait(0.35)
		if int(tree.get("hits_left")) == 0 and "fall" in shots_at:  # the fall, from aside
			var side := dir.cross(Vector3.UP)
			player.call("teleport", tree.global_position + dir * 4.0 + side * 7.0, tree.global_position + Vector3.UP * 3.0)
			var waited := 0.0
			for t in [0.5, 1.0, 3.2]:
				await _wait(t - waited)
				waited = t
				_hide_overlays()
				await _shot("%s_fall_%.1f" % [tag, t])
			break
		if swings in shots_at and int(tree.get("hits_left")) >= 0:
			var ring := trunk.global_transform * Vector3(0.0, carve.ring, 0.0)
			var feet := tree.global_position + dir * 1.35 + dir.cross(Vector3.UP) * 0.15
			player.call("teleport", feet, ring)
			await _wait(0.6)
			_hide_overlays()
			await _shot("%s_%d" % [tag, swings])
	await _wait(3.0)
	if is_instance_valid(tree):
		tree.queue_free()
	player.call("teleport", start, start - dir * 5.0)
	await _wait(0.5)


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
