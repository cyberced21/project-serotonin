extends SceneTree
## The canyon's nine projects (plans/voxel-world.md, H2; CanyonWorks), all built, from spots worked
## out from where each one stands: by day, then the ramp, the hut and the cave at night.
##   godot --path . --audio-driver Dummy --screen 1 --resolution 1280x720 -s res://tools/canyon_works_shots.gd -- --save-root=user://canyon_shots
## Saves to docs/images/canyon_works/. --only=a,b: just those shots.
## (No game class names: an -s script compiles before the autoloads exist.)

const EYE := 1.6
const OUT := "res://docs/images/canyon_works"
const IDS := [&"canyon_winch", &"canyon_ramp_lamps", &"canyon_ramp_rail", &"canyon_hut", &"canyon_ladders",
	&"canyon_bridge", &"canyon_cave_frames", &"canyon_bench", &"canyon_cairns"]

var player: CharacterBody3D
var terrain: Terrain3D
var basin: Node3D
var works: Node3D
var only: PackedStringArray = []


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.trim_prefix("--only=").split(",")
	_run.call_deferred()


func _run() -> void:
	for autoload in ["GraphicsSettings", "Settings"]:
		root.get_node(autoload).set("persist", false)  # never write the player's settings.cfg
	root.get_node("Worlds").call("play_fresh")
	await process_frame
	while get_first_node_in_group("player") == null:
		await process_frame
	player = get_first_node_in_group("player") as CharacterBody3D
	terrain = get_first_node_in_group("terrain") as Terrain3D
	basin = current_scene.get_node_or_null("QuarryBasin") as Node3D
	works = basin.get("works")
	player.set_physics_process(false)
	var day_night := root.get_node("DayNight")
	day_night.set("frozen", true)
	day_night.set("time", 0.42)
	var projects := root.get_node("Projects")
	basin.set("cave_found", true)
	for id: StringName in IDS:
		projects.call("set_done", id, true)
	var t0 := Time.get_ticks_msec()
	await _wait(1.0)
	while _voxel_tasks() > 0 and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))

	var winch: Array = works.get("winch")
	var p: Vector2 = winch[0]
	var n: Vector2 = winch[1]
	var tip: Vector2 = winch[2]
	var side := Vector2(-n.y, n.x)
	var rim_y: float = winch[3]
	var floor_y: float = winch[4]
	var hut: Transform3D = works.call("hut_spot")
	var bench: Transform3D = works.call("bench_spot")
	var ladders: Array = works.get("ladders")
	var lad: Dictionary = ladders[2]
	var lad_pts: Array = lad["pts"]
	var lad_out: Vector2 = lad["out"]
	var ends: Array = works.call("bridge_ends")
	var mid: Vector3 = (ends[0] as Vector3).lerp(ends[1], 0.5)
	var cave: Array = load("res://scripts/quarry_basin/basin_generator.gd").BASIN_CAVE_FLOOR
	var c0: Vector4 = cave[0]
	var c2: Vector4 = cave[2]
	var cairns: Array = works.call("cairn_spots")
	var ramp: Array = load("res://scripts/quarry_basin/basin_generator.gd").RAMP
	var r1: Vector2 = ramp[1]
	var r2: Vector2 = ramp[2]
	var ramp_at := r1.lerp(r2, 0.15)
	var ramp_y: float = basin.get("_gen").call("ramp_at", ramp_at.x, ramp_at.y).y

	# [name, where you stand (world; y on the ground if it's below it), where you look]
	var day := [
		["winch_rim", _v(p + side * 9.0 - n * 1.0, rim_y), _v(tip, rim_y)],
		["winch_floor", _v(tip + n * 12.0 + side * 4.0, floor_y), _v(tip, floor_y + 10.0)],
		["ramp", Vector3(ramp_at.x, ramp_y, ramp_at.y), _v(r1.lerp(r2, 0.4), ramp_y - 12.0)],
		["hut", hut.origin + hut.basis.z * 13.0 + hut.basis.x * 4.0, hut.origin + hut.basis.z * 2.0 + Vector3.UP * 1.0],
		["ladder", (lad_pts[0] as Vector3) + _v3(lad_out * 14.0) + _v3(Vector2(-lad_out.y, lad_out.x) * 5.0),
			(lad_pts[2] as Vector3)],
		["bridge_end", (ends[0] as Vector3) - ((ends[1] as Vector3) - (ends[0] as Vector3)).normalized() * 4.0, (ends[1] as Vector3)],
		["bridge_below", Vector3(mid.x + 20.0, -15.0, mid.z + 6.0), mid],
		["cave", Vector3(c0.x, c0.y, c0.z) + (Vector3(c0.x, c0.y, c0.z) - Vector3(c2.x, c2.y, c2.z)).normalized() * 1.5,
			Vector3(c2.x, c2.y + 1.0, c2.z)],
		["bench", bench.origin - bench.basis.z * 2.5 + Vector3.UP * 0.4, bench.origin + bench.basis.z * 30.0 - Vector3.UP * 12.0],
		["cairns", (cairns[1] as Vector3) - ((cairns[2] as Vector3) - (cairns[1] as Vector3)).normalized() * 6.0 + Vector3(2, 0, 0),
			(cairns[2] as Vector3) + Vector3.UP * 0.5],
	]
	for s: Array in day:
		await _take(s)
	day_night.set("time", load("res://scripts/villager_day.gd").call("time_at", 22.0))
	await _wait(1.5)
	for s: Array in [
		["ramp_night", day[2][1], day[2][2]],
		["hut_night", day[3][1], day[3][2]],
		["cave_night", day[7][1], day[7][2]],
		["winch_night", day[0][1], day[0][2]],
	]:
		await _take(s)
	quit(0)


func _take(s: Array) -> void:
	if not only.is_empty() and not s[0] in only:
		return
	_eye(s[1], s[2])
	var t0 := Time.get_ticks_msec()
	await _wait(0.5)
	while _voxel_tasks() > 0 and Time.get_ticks_msec() - t0 < 20000:
		await process_frame
	await _wait(1.5)
	await _shot(s[0])


static func _v(q: Vector2, y: float) -> Vector3:
	return Vector3(q.x, y, q.y)


static func _v3(q: Vector2) -> Vector3:
	return Vector3(q.x, 0.0, q.y)


## Stands the player at `at` (raised onto the ground if it's below it) looking at `look`.
func _eye(at: Vector3, look: Vector3) -> void:
	var ground := _h(at)
	var q := PhysicsRayQueryParameters3D.create(Vector3(at.x, at.y + 1.2, at.z), Vector3(at.x, at.y - 60.0, at.z))
	q.exclude = [player.get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		ground = (hit["position"] as Vector3).y
	var feet := at.y if at.y > ground - 0.3 else ground
	var eye := Vector3(at.x, feet + EYE, at.z)
	player.global_position = eye - Vector3.UP * EYE
	var d := look - eye
	player.rotation.y = atan2(-d.x, -d.z)
	player.set("_pitch", atan2(d.y, Vector2(d.x, d.z).length()))
	player.call("reset_physics_interpolation")


func _h(p: Vector3) -> float:
	var h: float = load("res://scripts/ground.gd").call("untouched_height", p, terrain)
	return -INF if is_nan(h) else h


func _voxel_tasks() -> int:
	var stats: Dictionary = Engine.get_singleton("VoxelEngine").call("get_stats") if Engine.has_singleton("VoxelEngine") else {}
	var t: Dictionary = stats.get("tasks", {})
	var n := 0
	for k in t:
		n += int(t[k])
	return n


func _shot(name: String) -> void:
	var hidden: Array[CanvasLayer] = []
	for layer in root.find_children("*", "CanvasLayer", true, false):
		if layer.visible:
			layer.visible = false
			hidden.append(layer)
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png("%s/%s.png" % [OUT, name])
	print("SHOT ", name)
	for layer in hidden:
		layer.visible = true


func _wait(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await process_frame
