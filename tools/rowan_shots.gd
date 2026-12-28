extends "res://tools/bell_shots.gd"
## Pictures for Rowan's walk (plans/ending.md, phase 6):
##   --then   the town as it was when you came, bare of any screen text: what his drawings are made from
##            (tools/then_drawings.py)
##   --short  ...only the door, one drawing, the bench, a credit and the pegs (two minutes)
##   --walk   the whole walk, with you beside him: each place, the bench, the credits, the pegs at home
##   godot --path . --audio-driver Dummy --screen 1 --resolution 1600x900 -s res://tools/rowan_shots.gd -- --map=valley --save-root=user://valley_shots --then --out=<folder>

## The drawings' views: [name, eye, looking at] (x, height over the ground, z). A few of each to choose from.
const THEN := [
	["smithy", Vector3(31.0, 1.7, 4.6), Vector3(18.5, 2.9, -2.5)],
	["smithy_2", Vector3(31.5, 1.7, 1.2), Vector3(20.5, 2.9, -2.0)],
	["board", Vector3(77.0, 1.7, -3.0), Vector3(73.9, 2.7, -9.0)],
	["board_2", Vector3(75.6, 1.7, -1.6), Vector3(74.6, 3.4, -9.5)],
	["market", Vector3(80.2, 1.7, 8.0), Vector3(87.0, 2.2, 18.0)],
	["market_2", Vector3(90.5, 1.7, 9.0), Vector3(82.5, 2.2, 18.0)],
]


func _run() -> void:
	for autoload in ["GraphicsSettings", "Settings"]:
		root.get_node(autoload).set("persist", false)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out)
	root.get_node("Worlds").call("play_fresh")
	while get_first_node_in_group("rowan_place") == null or get_first_node_in_group("player") == null:
		await process_frame
	player = get_first_node_in_group("player") as CharacterBody3D
	while player.process_mode == Node.PROCESS_MODE_DISABLED:
		await process_frame
	await _wait(2.0)
	terrain = get_first_node_in_group("terrain")
	player.set_physics_process(false)
	root.get_node("Tutorial").set("active", false)
	var day := root.get_node("DayNight")
	day.set("time", (load("res://scripts/villager_day.gd") as GDScript).call("time_at", 9.5))
	if "--then" in OS.get_cmdline_user_args():
		day.set("frozen", true)
		await _then()
	else:
		await _walk()
	quit()


func _then() -> void:
	player.call("set_cutscene", true)
	(get_first_node_in_group("hud") as CanvasLayer).visible = false
	await _fly(Vector3(60, 6, 4))
	for m: MeshInstance3D in (get_first_node_in_group("noticeboard") as Node).find_children("*", "MeshInstance3D", true, false):
		print("BOARD ", m.name)
		if String(m.name).to_lower().contains("note") or String(m.name).to_lower().contains("paper"):
			m.visible = false
	for v: Array in THEN:
		await _view(v[1], v[2])
		await _wait(1.0)
		await _view(v[1], v[2])
		_empty()
		await _wait(0.3)
		await _shot_all("then_" + v[0])


## Nobody about, and no fires lit.
func _empty() -> void:
	for n in root.find_children("*", "Node3D", true, false):
		var s := n.get_script() as Script
		if s and s.get_global_name() in [&"Villager", &"Townsperson", &"Dog", &"Critters"] or n is GPUParticles3D or n is CPUParticles3D:
			(n as Node3D).visible = false


## Eyes at `eye`, looking at `to`, both so high over the ground.
func _view(eye: Vector3, to: Vector3) -> void:
	var ground: float = terrain.get("data").call("get_height", eye)
	player.global_position = Vector3(eye.x, ground, eye.z)
	await process_frame
	_aim(Vector3(to.x, float(terrain.get("data").call("get_height", to)) + to.y, to.z))


func _aim(to: Vector3) -> void:
	var cam: Camera3D = player.get("camera")
	var d := to - cam.global_position
	player.rotation.y = atan2(-d.x, -d.z)
	player.set("_pitch", atan2(d.y, Vector2(d.x, d.z).length()))


func _walk() -> void:
	for a in InputMap.get_actions():  # (a key meant for another window mustn't play the game)
		InputMap.action_erase_events(a)
	var walk := root.get_node("RowanWalk")
	for id: StringName in root.get_node("Festival").get("TOWN"):
		root.get_node("Village").call("set_tier", id, 4)
	for p: StringName in [&"bell_cast", &"bell_hang", &"benches", &"well", &"fountain", &"market", &"flower_boxes"]:
		root.get_node("Projects").call("set_done", p, true)
	await _fly(Vector3(84, 6, -30))
	root.get_node("Festival").set("held", 1)
	await _wait(2.0)
	var place := get_first_node_in_group("rowan_place")
	if get_first_node_in_group("rowan") == null:
		place.call("put_at", place.call("door"))
	var him: Node3D = get_first_node_in_group("rowan")
	var home: Node3D = get_first_node_in_group("home")
	player.global_position = home.call("door_point").global_position
	player.get_node("Viewmodel").set("visible", false)
	await _wait(0.5)
	_aim(him.global_position + Vector3.UP * 1.4)
	await _wait(1.5)
	await _shot_all("a_door")
	him.call("interact")
	await _wait(0.4)
	await _shot_all("a_door_asks")
	get_first_node_in_group("rowan_panel").call("answer", true)
	var short := "--short" in OS.get_cmdline_user_args()
	if short:
		walk.set("stops", 2)
		await _fly(Vector3(30, 6, 5))
		him.global_position = Vector3(33, 3, 3)
		him.call("go")
	var stops := [&"grove", &"rocks", &"smithy", &"board", &"market", &"river"]
	for i in [2] if short else range(stops.size()):
		var on_the_way := false
		while him.get("doing") != 2:  # (till he talks)
			_beside(him, 2.4, 1.0, 1.0)
			if not on_the_way and (him.get("_way") as PackedVector3Array).size() < 4:
				on_the_way = true
				await _shot_all("%d_way_%s" % [i, stops[i]])
			await process_frame
		await _face_place(him, stops[i])
		await _wait(1.3)
		await _shot_all("%d_%s" % [i, stops[i]])
		if stops[i] in [&"smithy", &"board", &"market"]:
			_aim(him.global_position + Vector3.UP * 1.2)
			await _wait(0.6)
			await _shot_all("%d_%s_him" % [i, stops[i]])
		while him.get("doing") == 2:
			await process_frame
	if short:
		walk.set("stops", 6)
		await _fly(Vector3(172, 29, -40))
		him.global_position = Vector3(172, 24, -46)
		him.call("go")
		(him.get("_way") as PackedVector3Array).clear()
		him.set("_way", PackedVector3Array([Vector3(174, 0, -18), (get_first_node_in_group("rowan_place").get("_bench") as Node3D).global_transform * Vector3(1.8, 0, 0.8), get_first_node_in_group("rowan_place").call("spot", &"bench")]))
	var shot := 0
	while him.get("doing") != 3:
		_beside(him, 2.4, 1.0, 1.2)
		if shot < 3 and him.global_position.y > [6.0, 15.0, 23.0][shot]:
			await _shot_all("7_climb_%d" % shot)
			shot += 1
		await process_frame
	var seat: Node3D = place.get("your_seat")
	var bench := seat.get_parent() as Node3D
	await _wait(1.0)
	await _view_at(bench.global_transform * Vector3(2.6, 0, 2.6), bench.global_position + Vector3.UP * 0.8, "8_bench_front")
	await _view_at(bench.global_transform * Vector3(0.6, 0, -3.4), bench.global_position + bench.global_basis.z * 30.0 - Vector3.UP * 3.0, "8_bench_behind")
	player.global_position = bench.global_transform * Vector3(0.45, 0.1, 1.5)
	player.call("sit", seat)
	player.set_physics_process(true)
	await _wait(2.5)
	await _shot_all("9_sat_a")
	_aim(him.global_position + Vector3.UP * 1.1)
	await _wait(1.0)
	await _shot_all("9_sat_him")
	while not walk.get("done"):
		await process_frame
	var crook: Node3D = place.get("crook")
	_aim(crook.global_position + Vector3.UP * 0.6)
	await _wait(1.0)
	await _shot_all("9_crook")
	_aim(bench.global_transform * Vector3(0, -12, 60))
	while not place.call("are_credits_on"):
		await process_frame
	for i in 1 if short else 8:
		await _wait(2.4 if i == 0 else 5.0)
		await _shot_all("c_credits_%d" % i)
	crook.call("interact")
	player.call("stand")
	player.set_physics_process(false)
	for p in get_nodes_in_group("trophies_listener"):
		if p.get("place") == "CrookPegs" and (p as Node3D).is_visible_in_tree():
			for q: String in ["TrophySlot2", "TrophySlot6"]:  # (company for it)
				(load("res://scripts/trophies.gd") as GDScript).call("hang", q, {"kind": "geode", "species": "", "where": "Hearthvale", "day": 9})
			await _fly((p as Node3D).global_transform * Vector3(0, -1.0, 3.0))
			p.call("interact")
			player.global_position = (p as Node3D).global_transform * Vector3(-0.2, -2.6, 3.4)
			await process_frame
			_aim((p as Node3D).global_position - Vector3.UP * 0.1)
			await _wait(1.5)
			await _shot_all("d_pegs")
			break


## You, `back` metres behind him and `side` to one side, looking past him the way he goes.
func _beside(him: Node3D, back: float, side: float, ahead: float) -> void:
	var b := him.global_basis
	var at := him.global_position - b.z * back + b.x * side
	at.y = him.global_position.y
	player.global_position = player.global_position.lerp(at, 0.12) if player.global_position.distance_to(at) < 8.0 else at
	_aim(him.global_position + b.z * ahead + Vector3.UP * 1.3)


## You beside him, both the place and him in sight.
func _face_place(him: Node3D, stop: StringName) -> void:
	var see: Vector3 = {&"grove": Vector3(54.0, 5.0, 38.0), &"rocks": Vector3(-30, -6, 0), &"smithy": Vector3(20.5, 5.0, -3.5), &"board": Vector3(74, 4.6, -8.6),
			&"market": Vector3(84.6, 4.4, 17.0), &"river": Vector3(128, 1.0, 6.0)}[stop]
	var to := see - him.global_position
	to.y = 0.0
	to = to.normalized()
	var at := him.global_position - to * 2.6 - to.cross(Vector3.UP) * 1.5
	var step := 0
	while step < 30:
		step += 1
		player.global_position = player.global_position.lerp(at, 0.15)
		_aim(see)
		await process_frame


func _view_at(eye: Vector3, to: Vector3, name: String) -> void:
	player.global_position = Vector3(eye.x, float(terrain.get("data").call("get_height", eye)), eye.z)
	await _wait(0.4)
	_aim(to)
	await _wait(1.0)
	await _shot_all(name)


## (Run --headless it goes through the motions without the pictures, to find mistakes in here first.)
func _shot_all(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		print("SHOT ", name, " you ", player.global_position.round())
		return
	await super(name)
