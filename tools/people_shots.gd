extends SceneTree
## Pictures of the village people (plans/old-town.md phase 4) at work, at the tavern and up close, in
## the village as it is, and what they cost.
##   godot --path . --audio-driver Dummy --screen 1 --resolution 1920x1080 -s res://tools/people_shots.gd -- --save-root=user://people_shots --out=<folder>
## Windowed: ask first. (No game class names: an -s script compiles before the autoloads exist.)

const WHO := {&"smithy": "greta", &"baker_cottage": "rosa", &"woodcutter": "bram", &"town_hall": "hartwell", &"fisher": "ollie", &"prospector_cottage": "edda", &"tavern": "maud"}
const HIGH := {"greta": 1.55, "rosa": 1.36, "bram": 1.68, "hartwell": 1.60, "ollie": 1.68, "edda": 1.44, "maud": 1.50}
const IDLE := 0
const WALK := 1
const WORK := 2
const TALK := 3

var out := ""
var only := PackedStringArray()  # --only=greta,rowan,sit,asleep,tavern,forge,cost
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
		await _frame(v, 24.0, 1.15, HIGH[who])
		await _shot(who + "_face")
	if "rowan" in only:
		await _rowan()
	if "tavern" in only:
		await _tavern()
	if "forge" in only:
		await _forge()
	if "cost" in only:
		await _cost()
	if not only.is_empty() and not "asleep" in only:
		quit()
		return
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


## Old Rowan on the green: stood talking, then on his way with his crook.
func _rowan() -> void:
	var e := AnimatableBody3D.new()
	e.set_script(load("res://scripts/elder.gd"))
	var spot: Vector3 = (people["hartwell"].get("building") as Node3D).to_global(Vector3(2.0, 0, 15.0))
	player.global_position = spot + Vector3(1.2, 0, 2.2)
	current_scene.add_child(e)
	e.global_position = spot
	e.set("target", Vector3.INF)
	people["rowan"] = e
	await _wait(1.5)
	await _frame(e, 26.0, 1.2, 1.50)
	await _shot("rowan_face")
	await _frame(e, 32.0, 3.4, 0.95)
	await _shot("rowan_stood")
	for i in 2:
		e.set("target", e.global_position + e.global_basis.x * 14.0)
		await _wait(1.6)
		await _frame(e, 80.0, 3.4, 0.95, 0.0)
		await _shot("rowan_walk%d" % i)


## An evening in the tavern: four at the tables, one on the fiddle, one dancing.
func _tavern() -> void:
	_time(21.6)
	_keep.clear()
	root.get_node("Village").call("set_tier", &"tavern", 4)
	await _wait(1.0)
	var seats := get_nodes_in_group("seat").filter(func(m: Node) -> bool: return m.get_meta(&"kind", &"") == &"tavern")
	var at := {}
	for who in ["greta", "bram", "edda", "ollie"]:
		if not seats.is_empty():
			at[who] = seats.pop_front()
	at["hartwell"] = get_first_node_in_group("dance_spot")
	at["rosa"] = get_first_node_in_group("stage")
	for who: String in at:
		_put(people[who], at[who], IDLE, false)
	player.global_position = at["greta"].global_position
	await _wait(3.0)
	cam.fov = 62.0
	for who: String in at:
		await _frame(people[who], 0.0 if who == "rosa" else 35.0, 2.1, 1.0, 0.4, false)
		await _shot("tavern_" + who)
	_time(10.5)
	cam.fov = 42.0


## The forge scene, as the player sees it.
func _forge() -> void:
	_keep.clear()
	var greta: Node3D = people["greta"]
	greta.visible = true
	greta.set("_inside", false)
	player.process_mode = Node.PROCESS_MODE_INHERIT
	player.global_position = (greta.get("building") as Node3D).call("door_point").global_position + Vector3(0, 0.3, 0)
	await _wait(1.0)
	(player.find_children("*", "Camera3D", true, false)[0] as Camera3D).make_current()
	load("res://scripts/forge_cutscene.gd").call("play", greta, &"pickaxe")
	for i in 9:
		await _wait(0.7)
		await _shot("forge_%d" % i)


## Seven of them a few steps away, against the same view without them.
func _cost() -> void:
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	_keep.clear()
	var hall := people["hartwell"].get("building") as Node3D
	var i := 0
	for who: String in WHO.values():
		var m := Marker3D.new()
		current_scene.add_child(m)
		m.global_transform = Transform3D(hall.global_basis, hall.to_global(Vector3(-4.0 + i * 1.3, 0, 15.0 + (i % 2) * 2.0)))
		_put(people[who], m, IDLE, false)
		i += 1
	var mid := hall.to_global(Vector3(0, 0.8, 16.0))
	player.global_position = mid
	cam.look_at_from_position(hall.to_global(Vector3(0.5, 1.8, 23.0)), mid)
	await _wait(3.0)
	await _shot("everyone")
	for turn in 3:
		for shown: bool in [true, false]:
			for who: String in WHO.values():
				(people[who] as Node3D).visible = shown
			await _wait(0.6)
			var n := 0
			var gpu := 0.0
			var cpu := 0.0
			var t0 := Time.get_ticks_usec()
			while Time.get_ticks_usec() - t0 < 3000000:
				await process_frame
				n += 1
				gpu += RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
				cpu += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
			print("COST %-7s %.2f ms a frame, gpu %.2f, script %.2f, %d triangles" % ["seven" if shown else "nobody", (Time.get_ticks_usec() - t0) / 1000.0 / n, gpu / n, cpu / n, Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])


func _put(v: Node3D, m: Variant, state: int, alone := true) -> void:
	if alone:
		_keep.clear()
	if m is Marker3D:
		v.call("script_place", m.global_position, m.global_position + m.global_basis.z)
	_keep[v] = [m, state]
	_hold(v)


func _hold(v: Node3D) -> void:
	var m: Variant = _keep[v][0]
	var state: int = _keep[v][1]
	v.set("_inside", false)
	v.set("_seat", m if state == IDLE else null)
	v.set("_target", m)
	v.set("state", state)
	v.set("_timer", 9999.0)
	if state == IDLE and m is Marker3D and (m.is_in_group("stage") or m.is_in_group("dance_spot") or m.get_meta(&"kind", &"") == &"tavern"):
		v.set("_part", load("res://scripts/villager_day.gd").get_script_constant_map()["Part"]["TAVERN"])


func _process(_delta: float) -> bool:
	for v: Node3D in _keep:
		_hold(v)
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
func _frame(v: Node3D, angle: float, away: float, high: float, settle := 0.5, alone := true) -> void:
	for o: Node3D in people.values():
		o.visible = o == v or not alone
	var at := v.global_position + Vector3.UP * high
	var d := v.global_basis.z.rotated(Vector3.UP, deg_to_rad(angle))
	cam.look_at_from_position(at + d * away + Vector3.UP * away * 0.12, at)
	if settle > 0.0:
		await _wait(settle)


func _time(hour: float) -> void:
	root.get_node("DayNight").set("time", load("res://scripts/villager_day.gd").call("time_at", hour))


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, n])
	print("SHOT %s at %.0f s, %.0f fps" % [n, Time.get_ticks_msec() / 1000.0, Engine.get_frames_per_second()])


func _wait(s: float) -> void:
	await create_timer(s).timeout
