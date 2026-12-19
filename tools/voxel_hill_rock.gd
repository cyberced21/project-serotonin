extends SceneTree
## Cave rock look candidates for the test hill (voxel_hill.gdshader's rock_style): lamps down the
## cave's passage and round its chamber, then every style shot from the same spots (the passage in
## the limestone, the chamber in the granite, a chamber wall close up, a limestone wall close up),
## for the user to pick on a page.
##   godot --path . --audio-driver Dummy --screen 1 --resolution 1280x720 -s res://tools/voxel_hill_rock.gd -- --save-root=user://rock --fresh-hill
## Saves to docs/images/voxel_hill/rock/<style>_<spot>.png.

const SCENE := "res://scenes/voxel_hill/hill.tscn"
const OUT := "res://docs/images/voxel_hill/rock"
const EYE := 1.6
const STYLES := 6

var player: CharacterBody3D
var hill: Node3D
var gen: Object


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
	gen = hill.get("_gen")
	while player.process_mode == Node.PROCESS_MODE_DISABLED:
		await physics_frame
	player.set_physics_process(false)
	var day_night := root.get_node("DayNight")
	day_night.set("frozen", true)
	day_night.set("time", 0.42)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	await _wait(3.0)

	# lamps down the passage and round the chamber (as in voxel_hill_veins_shots.gd)
	var cave: Array = gen.get("CAVE")
	for i in range(1, cave.size()):
		var c: Vector4 = cave[i]
		var floor := _floor_at(Vector3(c.x, c.y, c.z))
		await _pose(Vector3(c.x, floor + EYE, c.z), Vector3(c.x - 4.0, floor + EYE, c.z))
		if i < cave.size() - 2:
			var p := Vector3(c.x, floor + 0.3, c.z) + Vector3(0, 0, 0.9)
			var f := _ray(p + Vector3.UP * 0.5, Vector3.DOWN, 3.0)
			if not f.is_empty():
				hill.call("place_lamp", f["position"], f["normal"])
	var ch: Vector4 = cave[4]
	var chamber := Vector3(ch.x, _floor_at(Vector3(ch.x, ch.y, ch.z)), ch.z)
	var walls := {}
	for d: Vector3 in [Vector3.BACK, Vector3.FORWARD, Vector3.LEFT]:
		var w := _ray(chamber + Vector3.UP * 1.4, d, 8.0)
		if not w.is_empty():
			hill.call("place_lamp", w["position"], w["normal"])
			walls[d] = w["position"]
	var roof := _ray(chamber + Vector3(-2.0, 1.4, 0.0), Vector3.UP, 8.0)
	if not roof.is_empty():
		hill.call("place_lamp", roof["position"], roof["normal"])
	var c2: Vector4 = cave[2]
	var mid := Vector3(c2.x, _floor_at(Vector3(c2.x, c2.y, c2.z)), c2.z)
	print("chamber in ", hill.call("material_at", chamber + Vector3(0, -0.6, 0)), ", passage in ",
		hill.call("material_at", mid + Vector3(0, -0.6, 0)))

	# a close look at a chamber wall (beside its lamp, so it's lit but not under the lamp) and at the
	# passage's wall
	var cwall: Vector3 = walls.get(Vector3.FORWARD, chamber + Vector3(0, 1.4, -3.0))
	var pwall := _ray(mid + Vector3.UP * 1.2, Vector3.FORWARD, 6.0)
	var pw: Vector3 = pwall["position"] if not pwall.is_empty() else mid + Vector3(0, 1.2, -1.5)
	var spots := [
		["passage", mid + Vector3(1.5, EYE, 0.6), chamber + Vector3(0, 1.0, 0)],
		["chamber", chamber + Vector3(4.5, EYE + 0.3, 1.5), chamber + Vector3(-3.0, 0.8, -0.5)],
		["chamber_wall", cwall + Vector3(1.4, -0.1, 1.6), cwall + Vector3(0.9, -0.3, 0.0)],
		["passage_wall", pw + Vector3(-0.8, 0.2, 1.4), pw + Vector3(0.3, -0.1, 0.0)],
	]
	var mat: ShaderMaterial = hill.get("terrain").material_override
	for spot: Array in spots:
		spot[1] = _in_air(spot[1], spot[2])
	for dog in current_scene.find_children("*", "Node3D", true, false):
		if dog.get_script() != null and str(dog.get_script().resource_path).ends_with("dog.gd"):
			dog.visible = false  # (the rock's the subject; he wanders into the shots)
			dog.process_mode = Node.PROCESS_MODE_DISABLED
	for style in STYLES:
		mat.set_shader_parameter("rock_style", style)
		for spot: Array in spots:
			await _pose(spot[1], spot[2])
			await _wait(0.8)
			await _shot("%d_%s" % [style, spot[0]])
	print("ROCK done")
	quit(0)


func _floor_at(p: Vector3) -> float:
	var y: float = hill.call("_floor_below", p + Vector3.UP * 0.5)
	return y if not is_nan(y) else p.y


## `eye` moved toward `look` until it's in the open, with a little room round it.
func _in_air(eye: Vector3, look: Vector3) -> Vector3:
	var d := (look - eye).normalized()
	for i in 80:
		var free := true
		for o: Vector3 in [Vector3.ZERO, Vector3.UP * 0.3, Vector3.DOWN * 0.3, Vector3.LEFT * 0.3, Vector3.RIGHT * 0.3,
				Vector3.FORWARD * 0.3, Vector3.BACK * 0.3]:
			free = free and hill.call("material_at", eye + o) < 0
		if free:
			return eye
		eye += d * 0.2
	return eye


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
