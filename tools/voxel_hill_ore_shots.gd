extends SceneTree
## Screenshots of the voxel hill's ore as crystals: the four deposits in the cave's walls (copper,
## iron, gold, crystal) lamp-lit and close, a coal vein left standing by digging round it, a chunk
## breaking loose, the chunks on the ground, and the XP tally while digging fast.
##   godot --path . --audio-driver Dummy --screen 1 --resolution 1280x720 -s res://tools/voxel_hill_ore_shots.gd -- --save-root=user://ore --fresh-hill
## Saves to docs/images/voxel_hill/ore/.

const SCENE := "res://scenes/voxel_hill/hill.tscn"
const OUT := "res://docs/images/voxel_hill/ore"
const EYE := 1.6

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
	root.get_node("Tools").call("set_tier", &"pickaxe", 3)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for dog in current_scene.find_children("*", "Node3D", true, false):
		if dog.get_script() != null and str(dog.get_script().resource_path).ends_with("dog.gd"):
			dog.visible = false
			dog.process_mode = Node.PROCESS_MODE_DISABLED
	await _wait(3.0)

	# a coal vein near the east face: dig the rock round it from outside, leaving it standing
	var vein := _shallow_vein(4)
	if vein != Vector3.INF:
		var out := vein
		while out.x < 90.0 and hill.call("material_at", out) >= 0:
			out.x += 0.25
		for i in 30:
			var from := out + Vector3(1.4, 0.4, 0.0)
			await _pose(from + Vector3(0.8, 0.0, 0.0), vein)
			var hit := _ray(from, (vein + Vector3(0.5, 0.6, 0) - from).normalized(), 5.0)
			if hit.is_empty():
				break
			hill.call("dig", _info(hit, from))
			if i == 8:
				await _wait(0.15)
				await _shot("tally_digging_fast")
			await _wait(0.12)
			out.x = minf(out.x, hit["position"].x + 0.3)
		await _wait(3.0)
		await _look_from(vein + Vector3(1.8, 0.7, 0.9), vein, "coal_left_standing")
		await _look_from(vein + Vector3(0.9, 0.3, 0.4), vein, "coal_close")
		# pry a chunk loose: crack, crack, then the shot the moment it breaks
		var from := vein + Vector3(1.0, 0.3, 0.3)
		await _pose(from, vein)
		var n0: int = hill.get("ore_chunks")
		for i in 8:
			var hit := _ray(from, (vein - from).normalized(), 3.0)
			if hit.is_empty():
				break
			hill.call("dig", _info(hit, from))
			if hill.get("ore_chunks") > n0:
				await _wait(0.12)
				await _shot("chunk_breaks_loose")
				break
			await _wait(0.3)
		await _wait(2.5)
		await _look_from(vein + Vector3(1.6, 0.4, 0.8), vein + Vector3(1.0, -0.9, 0.0), "chunks_on_the_ground")

	# the cave's deposits, lamp-lit: the last four vein segments are the ones in its walls
	var veins: Array = gen.call("veins")
	var shows := veins.slice(veins.size() - 4)
	var names := ["copper", "iron", "gold", "crystal"]
	for i in shows.size():
		var a: Vector3 = shows[i][0]
		var b: Vector3 = shows[i][1]
		var mid := (a + b) * 0.5
		var side := signf(mid.z - _cave_z(mid.x))
		var eye := mid + Vector3(0.6, -0.2, -side * 1.8)
		eye = _in_air(eye, mid)
		var lamp_hit := _ray(eye, (mid + Vector3(1.2, 0.6, 0) - eye).normalized(), 4.0)
		if not lamp_hit.is_empty():
			hill.call("place_lamp", lamp_hit["position"], lamp_hit["normal"])
		await _look_from(eye, mid, "cave_%s" % names[i])
	print("ORE SHOTS done: clusters %d, chunks %d, drops %s" % [hill.get("clusters").size(), hill.get("ore_chunks"), hill.get("drops")])
	quit(0)


## The cave passage's z at `x` (its points' z, in between).
func _cave_z(x: float) -> float:
	var cave: Array = gen.get("CAVE")
	for i in cave.size() - 1:
		var c0: Vector4 = cave[i]
		var c1: Vector4 = cave[i + 1]
		if x <= c0.x and x >= c1.x:
			return lerpf(c0.z, c1.z, (c0.x - x) / maxf(c0.x - c1.x, 0.01))
	return (cave[cave.size() - 1] as Vector4).z


func _shallow_vein(ore: int) -> Vector3:
	var best := Vector3.INF
	var best_d := INF
	for v: Array in gen.call("veins"):
		if v[3] != ore:
			continue
		var m: Vector3 = (v[0] + v[1]) * 0.5
		if m.x < 18.0 or absf(m.z) > 20.0 or hill.call("material_at", m) != ore:
			continue
		var out := m
		while out.x < 90.0 and hill.call("material_at", out) >= 0:
			out.x += 0.25
		var d := out.x - m.x
		if d > 1.0 and d < best_d:
			best_d = d
			best = m
	return best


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


func _look_from(eye: Vector3, look: Vector3, name: String) -> void:
	eye = _in_air(eye, look)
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
