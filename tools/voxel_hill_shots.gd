extends SceneTree
## Screenshots of the voxel test hill (plans/voxel-world.md, phase 1): the hill from the meadow, its
## east face, the view from the top, then digging: a pit in the meadow, a tunnel into the east face
## with the stone pick until limestone stops it, on with a copper pick, bits in the air.
##   godot --path . --audio-driver Dummy --screen 1 --resolution 1280x720 -s res://tools/voxel_hill_shots.gd -- --save-root=user://shots --fresh-hill
## Saves to docs/images/voxel_hill/. (No game class names: -s scripts compile before the autoloads.)

const SCENE := "res://scenes/voxel_hill/hill.tscn"
const OUT := "res://docs/images/voxel_hill"
const EYE := 1.6

var player: CharacterBody3D
var hill: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for autoload in ["GraphicsSettings", "Settings"]:
		root.get_node(autoload).set("persist", false)  # never write the player's settings.cfg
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
	await _wait(3.0)

	var top := Vector3(10, hill.call("height", 10.0, 0.0), 0)
	await _look("meadow", Vector3(-48, 0, 14), top + Vector3(0, -8, 0), 3.0)
	await _look("east_face", Vector3(52, 0, -12), Vector3(24, 6, 0), 1.0)
	await _look("from_the_top", top + Vector3(-2, 0, 2), Vector3(-60, 0, 40), 0.5)

	# a pit in the meadow
	var pit := Vector3(-30, 0, 20)
	pit.y = hill.call("height", pit.x, pit.z)
	for i in 16:
		var a := i * 0.9
		var target := pit + Vector3(cos(a), 0, sin(a)) * (0.5 if i < 8 else 0.15) + Vector3.DOWN * (i * 0.06)
		await _pose(target + Vector3(2.0, EYE, 0.6), target)
		await _dig_toward(target)
	await _wait(1.5)
	await _look("pit", pit + Vector3(2.6, 0.6, 2.2), pit + Vector3.DOWN * 0.6, 0.0)

	# a walkable tunnel into the east face at z = 0: stone pick until the rock rings it off, then
	# a copper pick on through the limestone
	root.get_node("Tools").call("set_tier", &"pickaxe", 0)
	var floor_y := 2.0
	var x := 60.0
	while x > 0.0 and hill.call("material_at", Vector3(x, floor_y + 1.0, 0)) < 0:
		x -= 0.5
	var mouth := Vector3(x, floor_y, 0)
	var rang_at := Vector3.INF
	var steps := 0
	var copper_from := -1
	for s in 22:
		var c := mouth + Vector3.LEFT * (s * 0.55)
		var rang := false
		for o: Vector2 in [Vector2(0, 1.0), Vector2(0, 1.7), Vector2(0, 0.35), Vector2(0.55, 1.0), Vector2(-0.55, 1.0),
				Vector2(0.5, 0.35), Vector2(-0.5, 0.35)]:
			var from := c + Vector3(1.6, o.y, o.x)
			await _pose(from + Vector3.RIGHT * 0.4, c + Vector3(-1.0, o.y, o.x))
			var hit := _ray(from, Vector3.LEFT, 2.2)
			if hit.is_empty():
				continue
			if not hill.call("dig", _info(hit, from)):
				rang = true
				rang_at = hit["position"]
			await _wait(0.06)
			if s == 3 and o == Vector2(0, 1.0):
				await _shot("dig_flying")
		steps = s
		if rang and copper_from < 0:
			print("stone pick rang off at ", rang_at, " (%.1f m in)" % (mouth.x - rang_at.x))
			await _wait(1.0)
			await _look("rang_off", c + Vector3(2.2, 1.6, 0.2), c + Vector3(-0.5, 1.0, 0), 0.0, true)
			root.get_node("Tools").call("set_tier", &"pickaxe", 1)
			copper_from = s
	print("tunnel %d steps (%.1f m), copper from step %d" % [steps, steps * 0.55, copper_from])
	await _wait(1.5)
	await _look("tunnel_mouth", mouth + Vector3(9, 0, 3.5), mouth + Vector3(-1, 1.0, 0), 0.0)
	var deep := mouth + Vector3.LEFT * (steps * 0.55)
	await _look("tunnel_inside", mouth + Vector3(0.5, 1.5, 0), deep + Vector3(0, 1.0, 0), 0.0, true)
	await _look("limestone", deep + Vector3(2.0, 1.5, 0.1), deep + Vector3(-1.0, 1.0, 0), 0.0, true)
	await _look("tunnel_from_inside_out", deep + Vector3(1.0, 1.5, 0), mouth + Vector3(12, 1.0, 0), 0.0, true)
	print("SHOTS done, digs ", hill.get("digs"), ", stone ", hill.get("stones_dropped"))
	quit(0)


## Stand at `at` (on the ground unless `eye_at` gives the eye height directly) and look at `look`.
func _look(name: String, at: Vector3, look: Vector3, up := 0.0, eye_at := false) -> void:
	var eye := at
	if not eye_at:
		eye.y = float(hill.call("height", at.x, at.z)) + EYE + up
	await _pose(eye, look)
	await _wait(1.0)
	await _shot(name)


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


func _dig_toward(target: Vector3) -> void:
	var from := player.global_position + Vector3.UP * EYE
	var hit := _ray(from, (target - from).normalized(), 4.0)
	if not hit.is_empty():
		hill.call("dig", _info(hit, from))
	await _wait(0.1)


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
