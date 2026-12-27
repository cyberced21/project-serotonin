extends SceneTree
## Pictures of the village people (plans/old-town.md phase 4) at work, at the tavern and up close, in
## the village as it is, and what they cost.
##   godot --path . --audio-driver Dummy --screen 1 --resolution 1920x1080 -s res://tools/people_shots.gd -- --save-root=user://people_shots --out=<folder>
## Windowed: ask first. (No game class names: an -s script compiles before the autoloads exist.)

const WHO := {&"smithy": "greta", &"baker_cottage": "rosa", &"woodcutter": "bram"}
const IDLE := 0
const WALK := 1
const WORK := 2
const TALK := 3

var out := ""
var only := PackedStringArray()  # --only=greta,sit
var trades := PackedStringArray()  # --trades=hammer,knead
var cam: Camera3D
var player: Node3D
var people := {}  # name: Villager
var _keep := {}  # villager: [target, state], held against the day's own plans


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	out = ProjectSettings.globalize_path("user://people_shots")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--only="):
			only = a.trim_prefix("--only=").split(",")
		elif a.begins_with("--trades="):
			trades = a.trim_prefix("--trades=").split(",")
	DirAccess.make_dir_recursive_absolute(out)
	for autoload in ["GraphicsSettings", "Settings"]:
		root.get_node(autoload).set("persist", false)  # never write the player's settings.cfg
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	root.get_node("Worlds").call("play_fresh")
	var t0 := Time.get_ticks_msec()
	while get_first_node_in_group("player") == null:
		await process_frame
	player = get_first_node_in_group("player")
	while player.process_mode == Node.PROCESS_MODE_DISABLED and Time.get_ticks_msec() - t0 < 90000:
		await process_frame
	await _wait(1.0)
	player.process_mode = Node.PROCESS_MODE_DISABLED
	root.get_node("DayNight").set("frozen", true)
	_time(10.5)
	for c in current_scene.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	var village := root.get_node("Village")
	for b in get_nodes_in_group("building"):
		village.call("set_tier", b.get("def").get("id"), 3)
	await _wait(5.0)
	for b in get_nodes_in_group("building"):
		var id: StringName = b.get("def").get("id")
		if WHO.has(id):
			people[WHO[id]] = b.get_node("Villager")
	cam = Camera3D.new()
	cam.fov = 42.0
	current_scene.add_child(cam)
	cam.make_current()

	print("READY at %.0f s" % (Time.get_ticks_msec() / 1000.0))
	for who: String in people:
		if not only.is_empty() and not who in only:
			continue
		var v: Node3D = people[who]
		var yard := (v.get("building") as Node).get_node("Yard")
		for m in yard.get_children():
			if not m.has_meta(&"motion"):
				continue
			var motion := String(m.get_meta(&"motion")).to_lower()
			if not trades.is_empty() and not motion in trades:
				continue
			_put(v, m, WORK)
			await _near(v)
			await _wait(1.0)
			await _frame(v, 38.0, 3.6, 0.95)
			await _until(v, motion)
			await _shot("%s_%s" % [who, motion])
			if motion in ["hammer", "knead", "chop"]:
				await _frame(v, 88.0, 3.6, 0.95)
				await _until(v, motion)
				await _shot("%s_%s_side" % [who, motion])
		# to your face
		_put(v, v.get("_target"), TALK)
		var sun := Vector3.BACK
		for l: DirectionalLight3D in current_scene.find_children("*", "DirectionalLight3D", true, false):
			if l.visible and l.light_energy > 0.2:
				sun = l.global_basis.z
		sun.y = 0.0
		var lit: Vector3 = (people["greta"].get("building") as Node3D).to_global(Vector3(10.8, 0, 3.5))  # (out of the houses' shade)
		v.call("script_place", lit, lit + sun.rotated(Vector3.UP, 0.7))
		player.global_position = v.global_position + v.global_basis.z * 2.0 + v.global_basis.x * 0.8
		await _wait(1.2)
		await _frame(v, 24.0, 1.15, 1.55 if who == "greta" else 1.36 if who == "rosa" else 1.68)
		await _shot(who + "_face")
	# sat down, and all three in a row
	if not only.is_empty() and not "sit" in only:
		quit()
		return
	var bench: Marker3D = null
	for s: Marker3D in get_nodes_in_group("seat"):
		var by := (people["greta"].get("building") as Node3D).global_position
		if s.get_meta(&"kind", &"") == &"bench" and (bench == null or s.global_position.distance_to(by) < bench.global_position.distance_to(by)):
			bench = s
	for who: String in people:
		_put(people[who], bench, IDLE)
		await _near(people[who])
		await _wait(1.0)
		await _frame(people[who], 40.0, 3.2, 0.8)
		await _shot(who + "_sit")
		_put(people[who], null, IDLE)
		(people[who] as Node3D).global_position += Vector3(0, 0, 12)
	# and asleep
	for who: String in people:
		var v: Node3D = people[who]
		var bed: Marker3D = (v.get("building") as Node).call("bed")
		if bed == null:
			continue
		_keep.clear()
		v.set("scripted", true)
		v.global_position = bed.global_position
		v.set("_yaw", bed.global_rotation.y)
		v.global_rotation.y = bed.global_rotation.y
		v.reset_physics_interpolation()
		v.call("_set_lying", true)
		v.call("_animate_sleep")
		player.global_position = v.global_position
		v.visible = true
		await _wait(1.0)
		var d := bed.global_basis.z
		cam.fov = 70.0
		cam.look_at_from_position(bed.global_position - d * 0.9 + Vector3.UP * 1.5 + bed.global_basis.x * 0.7, bed.global_position + d * 1.0)
		await _wait(0.6)
		await _shot(who + "_asleep")
	quit()


func _put(v: Node3D, m: Variant, state: int) -> void:
	_keep.clear()
	if m is Marker3D:
		v.call("script_place", m.global_position, m.global_position + m.global_basis.z)
	v.set("_inside", false)
	v.visible = true
	v.set("_seat", m if state == IDLE else null)
	v.set("_target", m)
	v.set("state", state)
	v.set("_timer", 9999.0)
	_keep[v] = [m, state]


func _process(_delta: float) -> bool:
	for v: Node in _keep:
		if v.get("state") != _keep[v][1]:
			v.set("_target", _keep[v][0])
			v.set("state", _keep[v][1])
			v.set("_timer", 9999.0)
	return false


## The land there has to be loaded and the trees grown in.
func _near(v: Node3D) -> void:
	player.global_position = v.global_position + Vector3(0, 0.2, 9)
	await _wait(0.6)


## The hammer about to land, and so on: the telling moment.
func _until(v: Node3D, motion: String) -> void:
	var want: float = {"hammer": 0.7, "chop": 0.5, "knead": 0.5, "stoke": 0.3, "saw": 0.2}.get(motion, 0.4)
	var body: Object = v.get("_body")
	var t0 := Time.get_ticks_msec()
	while absf(float(body.call("progress")) - want) > 0.05 and Time.get_ticks_msec() - t0 < 6000:
		await process_frame


## `angle` degrees round from straight in front of them.
func _frame(v: Node3D, angle: float, away: float, high: float) -> void:
	for o: Node3D in people.values():
		o.visible = o == v
	var at := v.global_position + Vector3.UP * high
	var d := v.global_basis.z.rotated(Vector3.UP, deg_to_rad(angle))
	cam.look_at_from_position(at + d * away + Vector3.UP * away * 0.12, at)
	await _wait(0.5)


func _time(hour: float) -> void:
	root.get_node("DayNight").set("time", load("res://scripts/villager_day.gd").call("time_at", hour))


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, n])
	print("SHOT %s at %.0f s, %.0f fps" % [n, Time.get_ticks_msec() / 1000.0, Engine.get_frames_per_second()])


func _wait(s: float) -> void:
	await create_timer(s).timeout
