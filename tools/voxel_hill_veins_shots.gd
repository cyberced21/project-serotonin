extends SceneTree
## Screenshots of the voxel test hill's phase 2 (plans/voxel-world.md: veins and depth): a copper
## vein dug open on the east face and close up, a careful-dug square tunnel, the cave's mouth, its
## passage and chamber lit with lamps (floor, wall, roof) with the dog down there with you, and a
## gold or crystal pocket dug open in the chamber's wall.
##   godot --path . --audio-driver Dummy --screen 1 --resolution 1280x720 -s res://tools/voxel_hill_veins_shots.gd -- --save-root=user://shots --fresh-hill
## Saves to docs/images/voxel_hill/veins/. (No game class names: -s scripts compile before the autoloads.)

const SCENE := "res://scenes/voxel_hill/hill.tscn"
const OUT := "res://docs/images/voxel_hill/veins"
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
	await _wait(3.0)

	# a copper vein near the east face, dug open from outside
	var vein := _shallow_vein(5)
	if vein != Vector3.INF:
		var out := vein
		while out.x < 90.0 and hill.call("material_at", out) >= 0:
			out.x += 0.25
		print("copper vein at ", vein, ", the face %.1f m east of it" % (out.x - vein.x))
		for i in 40:
			if hill.call("material_at", vein) == -1:
				break
			var from := out + Vector3(1.2, 0.3, 0.0)
			await _pose(from + Vector3(0.6, 0.0, 0.0), vein)
			var hit := _ray(from, (vein - from).normalized(), 6.0)
			if hit.is_empty():
				break
			hill.call("dig", _info(hit, from))
			await _wait(0.05)
			out.x = minf(out.x, hit["position"].x)
		await _wait(3.0)
		var drops: Dictionary = hill.get("drops")
		print("dug to it: ", drops)
		await _look("vein_dug_open", vein + Vector3(4.5, 0.8, 2.5), vein, true)
		await _look("vein_close", vein + Vector3(1.6, 0.3, 0.6), vein + Vector3(-0.6, -0.2, 0.0), true)

	# a careful tunnel: square, straight, at z = 8
	Input.action_press("careful_dig")
	var floor_y := 2.25
	var made := 0
	for step in 14:
		for row: float in [0.5, 1.5]:
			for i in 3:  # (a block can be part air on the sloping face: strike again until it's through)
				var from := Vector3(70.0, floor_y + row, 7.75)
				var hit := _ray(from, Vector3.LEFT, 60.0)
				if hit.is_empty() or (made > 0 and (hit["position"] as Vector3).x < _tunnel_end - 4.5):
					break  # (4.5 m in from where it started)
				var at: Vector3 = hit["position"]
				await _pose(at + Vector3(1.8, 0.0, 0.0), at)
				if hill.call("dig", _info(hit, at + Vector3(1.8, 0.0, 0.0))):
					made += 1
					if made == 1:
						_tunnel_end = at.x
				await _wait(0.04)
	Input.action_release("careful_dig")
	print("careful tunnel: %d blocks" % made)
	await _wait(2.5)
	var mouth := Vector3(_tunnel_end, floor_y, 7.75)
	await _look("careful_tunnel", mouth + Vector3(6.0, 1.6, 3.5), mouth + Vector3(-2.0, 1.0, 0.0), true)
	await _look("careful_inside", mouth + Vector3(1.4, 1.5, 0.0), mouth + Vector3(-5.0, 1.0, 0.0), true)

	# the cave: its mouth, then in with the dog, lamps down the passage and in the chamber
	var cave: Array = gen.get("CAVE")
	var c0: Vector4 = cave[0]
	var cave_mouth := Vector3(c0.x, c0.y, c0.z)
	var outside := cave_mouth + Vector3(9.0, 0.0, 3.0)
	outside.y = float(hill.call("height", outside.x, outside.z)) + EYE
	await _walk(outside)
	await _look_from(outside, cave_mouth + Vector3(-2.0, 0.0, 0.0), "cave_mouth_day")
	for i in range(1, cave.size()):
		var c: Vector4 = cave[i]
		var floor := _floor_at(Vector3(c.x, c.y, c.z))
		await _walk(Vector3(c.x, floor + EYE, c.z))
		if i < cave.size() - 2:
			var p := Vector3(c.x, floor + 0.3, c.z) + Vector3(0, 0, 0.9)
			var f := _ray(p + Vector3.UP * 0.5, Vector3.DOWN, 3.0)
			if not f.is_empty():
				hill.call("place_lamp", f["position"], f["normal"])
	var ch: Vector4 = cave[4]
	var chamber := Vector3(ch.x, _floor_at(Vector3(ch.x, ch.y, ch.z)), ch.z)
	for d: Vector3 in [Vector3.BACK, Vector3.FORWARD, Vector3.LEFT]:
		var w := _ray(chamber + Vector3.UP * 1.4, d, 8.0)
		if not w.is_empty():
			hill.call("place_lamp", w["position"], w["normal"])
	var roof := _ray(chamber + Vector3(-2.0, 1.4, 0.0), Vector3.UP, 8.0)
	if not roof.is_empty():
		hill.call("place_lamp", roof["position"], roof["normal"])
	print("lamps: ", hill.get("lamps").size())

	# a gold or crystal pocket in the chamber's wall, dug open
	var pocket := _nearest_vein([7, 8], chamber + Vector3.UP * 1.2)
	if pocket != Vector3.INF:
		print("pocket at ", pocket, " %.1f m from the chamber" % pocket.distance_to(chamber))
		for i in 40:
			if hill.call("material_at", pocket) == -1:
				break
			var from := chamber + Vector3.UP * 1.4 + (pocket - chamber - Vector3.UP * 1.4).normalized() * minf(i * 0.25, pocket.distance_to(chamber) - 1.5)
			await _pose(from, pocket)
			var hit := _ray(from, (pocket - from).normalized(), 6.0)
			if hit.is_empty():
				break
			hill.call("dig", _info(hit, from))
			await _wait(0.05)
		print("dug to it: ", hill.get("drops"))
		await _wait(3.0)
	await _walk(chamber + Vector3(3.5, EYE, 1.0))
	await _wait(4.0)  # (the dog catches up)
	await _look_from(chamber + Vector3(4.5, EYE + 0.3, 1.5), chamber + Vector3(-3.0, 0.8, -0.5), "cave_chamber")
	if pocket != Vector3.INF:
		await _look_from(pocket + (chamber + Vector3.UP * 1.4 - pocket).normalized() * 2.2, pocket, "pocket_dug_open")
	var c2: Vector4 = cave[2]
	var mid := Vector3(c2.x, _floor_at(Vector3(c2.x, c2.y, c2.z)), c2.z)
	await _walk(mid + Vector3(0, EYE, 0))
	await _wait(3.0)
	await _look_from(chamber + Vector3(2.0, EYE, 0.0), mid + Vector3(4.0, 1.2, 0.0), "cave_looking_out")
	await _look_from(mid + Vector3(1.5, EYE, 0.6), chamber + Vector3(0, 1.0, 0), "cave_passage")
	print("SHOTS done, digs ", hill.get("digs"), ", drops ", hill.get("drops"))
	quit(0)


var _tunnel_end := INF


## A spot in the middle of a vein of `ore` close under the east face (the first found, nearest the
## surface), or INF.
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


func _nearest_vein(ores: Array, near: Vector3) -> Vector3:
	var best := Vector3.INF
	for v: Array in gen.call("veins"):
		if not (v[3] in ores):
			continue
		var m: Vector3 = (v[0] + v[1]) * 0.5
		if hill.call("material_at", m) < 0:
			continue
		if best == Vector3.INF or m.distance_to(near) < best.distance_to(near):
			best = m
	return best if best != Vector3.INF and best.distance_to(near) < 9.0 else Vector3.INF


func _floor_at(p: Vector3) -> float:
	var y: float = hill.call("_floor_below", p + Vector3.UP * 0.5)
	return y if not is_nan(y) else p.y


## Walks the player to `eye` in steps (the dog follows), facing along the way.
func _walk(eye: Vector3) -> void:
	var from := player.global_position + Vector3.UP * EYE
	var n := maxi(int(from.distance_to(eye) / 1.5), 1)
	for i in range(1, n + 1):
		var at := from.lerp(eye, float(i) / n)
		player.velocity = (eye - from).normalized() * 3.0
		await _pose(at, at + (eye - from).normalized() * 4.0)
		await _wait(0.25)
	player.velocity = Vector3.ZERO


## Stand at `at` on the ground (or with the eye at `at` given `eye_at`) and look at `look`.
func _look(name: String, at: Vector3, look: Vector3, eye_at := false) -> void:
	var eye := at
	if not eye_at:
		eye.y = float(hill.call("height", at.x, at.z)) + EYE
	eye = _in_air(eye, look)
	await _pose(eye, look)
	await _wait(1.0)
	await _shot(name)


## `eye` moved toward `look` until it's in the open, with a little room round it (a camera in the
## rock sees through the ground's back faces).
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
