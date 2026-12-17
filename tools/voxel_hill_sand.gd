extends SceneTree
## Sandstone look candidates for the test hill (voxel_hill.gdshader's sand_style): digs one short
## tunnel into the east face's sandstone, then shoots every style from the same three spots (the
## face from afar, the tunnel mouth, the tunnel wall close up), for the user to pick on a page.
##   godot --path . --audio-driver Dummy --screen 1 --resolution 1280x720 -s res://tools/voxel_hill_sand.gd -- --save-root=user://sand --fresh-hill
## Saves to docs/images/voxel_hill/sand/<style>_<spot>.png.

const SCENE := "res://scenes/voxel_hill/hill.tscn"
const OUT := "res://docs/images/voxel_hill/sand"
const EYE := 1.6
const STYLES := 6

var player: CharacterBody3D
var hill: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for autoload in ["GraphicsSettings", "Settings"]:
		root.get_node(autoload).set("persist", false)
	change_scene_to_file(SCENE)
	await process_frame
	await process_frame
	hill = current_scene.get_node("Hill")
	player = current_scene.get_node("Player")
	while player.process_mode == Node.PROCESS_MODE_DISABLED:
		await physics_frame
	player.set_physics_process(false)
	var day_night := root.get_node("DayNight")
	day_night.set("frozen", true)
	day_night.set("time", 0.42)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	await _wait(2.0)

	# a short tunnel into the sandstone at z = 0 (stone pick: it stops at the limestone)
	var floor_y := 2.0
	var x := 60.0
	while x > 0.0 and hill.call("material_at", Vector3(x, floor_y + 1.0, 0)) < 0:
		x -= 0.5
	var mouth := Vector3(x, floor_y, 0)
	for s in 7:
		var c := mouth + Vector3.LEFT * (s * 0.55)
		for o: Vector2 in [Vector2(0, 1.0), Vector2(0, 1.7), Vector2(0, 0.35), Vector2(0.55, 1.0), Vector2(-0.55, 1.0),
				Vector2(0.5, 0.35), Vector2(-0.5, 0.35)]:
			var from := c + Vector3(1.6, o.y, o.x)
			await _pose(from + Vector3.RIGHT * 0.4, c + Vector3(-1.0, o.y, o.x))
			var hit := _ray(from, Vector3.LEFT, 2.2)
			if not hit.is_empty():
				hill.call("dig", _info(hit, from))
			await _wait(0.03)
	await _wait(4.0)  # (bits and dust settle and go)

	# the bare sandstone higher up the face, close up in daylight
	var cx := 60.0
	while cx > 0.0 and hill.call("material_at", Vector3(cx, 14.0, -3.0)) < 0:
		cx -= 0.25
	var close := Vector3(cx, 14.0, -3.0)
	var mat: ShaderMaterial = hill.get("terrain").material_override
	var far_eye := Vector3(50, 0, -14)
	far_eye.y = float(hill.call("height", far_eye.x, far_eye.z)) + EYE + 1.0
	var spots := [
		["far", far_eye, Vector3(22, 8, 0)],
		["mouth", mouth + Vector3(5.5, 1.4, 2.8), mouth + Vector3(-1, 1.2, -0.5)],
		["close", close + Vector3(2.8, 0.6, 1.2), close + Vector3(0, -0.2, -0.3)],
	]
	for style in STYLES:
		mat.set_shader_parameter("sand_style", style)
		for spot: Array in spots:
			await _pose(spot[1], spot[2])
			await _wait(0.6)
			await _shot("%d_%s" % [style, spot[0]])
	print("SAND done")
	quit(0)


func _pose(eye: Vector3, look: Vector3) -> void:
	player.global_position = eye - Vector3.UP * EYE
	var d := look - eye
	player.rotation.y = atan2(-d.x, -d.z)
	player.set("_pitch", atan2(d.y, Vector2(d.x, d.z).length()))
	player.call("reset_physics_interpolation")
	var t0 := Time.get_ticks_msec()
	while not hill.call("ground_ready", eye) and Time.get_ticks_msec() - t0 < 8000:
		await physics_frame
	await physics_frame


func _info(hit: Dictionary, from: Vector3) -> RefCounted:
	return load("res://scripts/hit_info.gd").new(hit["position"], hit["normal"], hit["collider"], from)


func _ray(from: Vector3, dir: Vector3, length: float) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * length, 1)
	q.exclude = [player.get_rid()]
	return player.get_world_3d().direct_space_state.intersect_ray(q)


func _shot(name: String) -> void:
	var hidden: Array[CanvasLayer] = []
	for layer in root.find_children("*", "CanvasLayer", true, false):
		if layer.visible:
			layer.visible = false
			hidden.append(layer)
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png("%s/%s.png" % [ProjectSettings.globalize_path(OUT), name])
	print("SHOT ", name)
	for layer in hidden:
		layer.visible = true


func _wait(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await process_frame
