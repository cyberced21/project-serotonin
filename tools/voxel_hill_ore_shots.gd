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
		# a tunnel in from the face toward it (bites round it, a little above), until the pick meets coal
		var shot_tally := false
		for i in 40:
			var from := out + Vector3(1.4, 0.3, 0.0)
			await _pose(from + Vector3(0.8, 0.0, 0.0), vein)
			var aim := vein + Vector3(0.0, 0.35, (i % 3 - 1) * 0.5)
			var hit := _ray(from, (aim - from).normalized(), 5.0)
			if hit.is_empty():
				break
			var k: int = hill.call("material_at", hit["position"] - (hit["normal"] as Vector3) * 0.2)
			if k >= 0 and k % 16 >= 4 and i > 6:
				break  # (reached the vein: leave it standing)
			hill.call("dig", _info(hit, from))
			if i == 3 and not shot_tally:
				shot_tally = true
				await _wait(0.15)
				await _shot("tally_digging_fast")
			await _wait(0.12)
			out.x = minf(out.x, hit["position"].x + 0.4)
		await _wait(3.0)
		# pry a chunk loose: crack, crack, then the shot the moment it breaks
		var from := _tunnel_eye(vein, 1.0, 0.3)
		await _pose(from, vein)
		await _wait(0.8)
		await _shot("coal_in_the_tunnel")
		var n0: int = hill.get("ore_chunks")
		for i in 8:
			var hit := _ray(from, (vein - from).normalized(), 3.0)
			if hit.is_empty():
				break
			hill.call("dig", _info(hit, from))
			if hill.get("ore_chunks") > n0:
				for p in hill.find_children("*", "Node3D", false, false):  # (the drops stay put for the shots)
					if "magnet_radius" in p:
						p.set("magnet_radius", 0.0)
						p.set("_reach", 0.0)
						p.set("auto_pull_radius", 0.0)
						p.set("auto_pull_time", 9999.0)
				await _wait(0.12)
				await _shot("chunk_breaks_loose")
				await _pose(_tunnel_eye(vein, 6.0, 0.5), vein)  # (step back: they'd be picked up)
				break
			await _wait(0.3)
		await _wait(2.5)
		var near: Node3D = null
		for p in hill.find_children("*", "Node3D", false, false):
			if "magnet_radius" in p and p.get("item") == &"coal":
				near = p
		if near:
			await _pose(near.global_position + Vector3(0.7, 0.55, 0.3), near.global_position)
			await _wait(0.8)
			await _shot("chunks_on_the_ground")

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


## An eye in the tunnel dug in from the east toward `vein`: `back` m out from it, `up` above, slid
## further out until it's in the open (never through the rock past the vein).
func _tunnel_eye(vein: Vector3, back: float, up: float) -> Vector3:
	var eye := vein + Vector3(back, up, 0.0)
	for i in 40:
		if hill.call("material_at", eye) < 0 and hill.call("material_at", eye + Vector3.UP * 0.25) < 0:
			return eye
		eye.x += 0.2
	return eye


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
