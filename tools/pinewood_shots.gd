extends SceneTree
## Pictures for the Pinewood picks (plans/pinewood-alive.md, phase 8), in a fresh world on the
## valley, on a throwaway save root:
##   godot --path . --audio-driver Dummy --screen 1 --resolution 1920x1080 -s res://tools/pinewood_shots.gd -- --map=valley --save-root=user://pinewood_shots --out=<folder>
## The heart, the oasis by day and night, the brook and a clearing; the floor at three densities
## (a share of each floor layer's copies shown); the great tree at three sizes; the snake in three
## coats, the owl in three, the squirrel on the floor and up a trunk, the fox at dusk. Creatures are
## stood in front of you and held still (ForestLife paused). Views in the design's frame
## (world = local + OFF). (No game class names: an -s script compiles before the autoloads exist.)

const OFF := Vector3(-86.0, 0.0, -210.0)
const HAVEN := Vector3(288, 0, 240)

var player: CharacterBody3D
var terrain: Node
var out := ""
var day_night: Node
var life: Node
var _spot := Vector3.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for autoload in ["GraphicsSettings", "Settings"]:
		root.get_node(autoload).set("persist", false)  # never write the player's settings.cfg
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	if out == "":
		out = ProjectSettings.globalize_path("user://pinewood_shots")
	DirAccess.make_dir_recursive_absolute(out)
	root.get_node("Worlds").call("play_fresh")
	await process_frame
	while get_first_node_in_group("player") == null:
		await process_frame
	player = get_first_node_in_group("player") as CharacterBody3D
	while player.process_mode == Node.PROCESS_MODE_DISABLED:
		await process_frame
	await _wait(2.0)
	terrain = get_first_node_in_group("terrain")
	player.set_physics_process(false)
	day_night = root.get_node("DayNight")
	day_night.set("frozen", true)
	life = root.get_node("ForestLife")
	_hour(12.0)

	var creatures_only := "--creatures" in OS.get_cmdline_user_args()  # (just the creatures: quicker)
	# the wood and its heart
	for v in [] if creatures_only else [["heart_walk", Vector3(262, 0, 270), Vector3(286, 3, 246)],
			["oasis_day", Vector3(302, 0, 254), Vector3(286, 3, 238)],
			["brook", Vector3(246, 0, 238), Vector3(268, 2, 232)],
			["clearing", Vector3(254, 0, 160), Vector3(266, 1, 148)],
			["edge_in", Vector3(228, 0, 300), Vector3(250, 2, 290)]]:
		_view(v[1], v[2])
		await _wait(2.0)
		await _shot(v[0])

	# the floor at three densities
	for d in [] if creatures_only else []:
		_floor_share(d[1])
		for v in [["dense", Vector3(276, 0, 262), Vector3(284, 0.3, 250)], ["open", Vector3(236, 0, 318), Vector3(246, 0.3, 306)]]:
			_view(v[1], v[2])
			await _wait(1.5)
			await _shot("%s_%s" % [d[0], v[0]])
	_floor_share(1.0)

	# the great tree at three sizes (now: 2.6-2.9x the old oak)
	var tree := _find("GreatTree")
	var was: Vector3 = tree.scale if tree else Vector3.ONE
	for g in [] if creatures_only else [["tree_a", 1.0], ["tree_b", 0.75], ["tree_c", 1.25]]:
		if tree:
			tree.scale = was * float(g[1])
		_view(Vector3(299, 0, 236), Vector3(282, 11, 235))
		await _wait(1.5)
		await _shot(g[0])
	if tree:
		tree.scale = was

	# the creatures, stood in front of you (deep in the wood: ForestLife wakes there)
	_view(Vector3(300, 0, 280), Vector3(300, 0, 272))
	await _wait(2.0)
	var spot := _clear(Vector3(300, 0, 280) + OFF) - OFF  # (the close looks from an open spot)
	spot.y = 0.0
	_spot = spot
	life.process_mode = Node.PROCESS_MODE_DISABLED
	for n in life.get_children():
		if n is Node3D:
			(n as Node3D).visible = false
	var snake: Dictionary = (life.get("snakes") as Array)[0]
	_lay_snake(snake, Color(0.32, 0.38, 0.18), Color(0.62, 0.58, 0.32), 3)
	_close(spot, spot + Vector3(0, 0, -1.8))
	await _wait(1.0)
	await _shot("snake_in_grass")  # (as you'd meet it: in the grass and ferns)
	_bare(true)
	for coat in [["snake_a", Color(0.32, 0.38, 0.18), Color(0.62, 0.58, 0.32), 3],  # olive, pale belly bands (now)
			["snake_b", Color(0.46, 0.4, 0.3), Color(0.12, 0.1, 0.08), 2],  # adder: grey-brown, dark zigzag
			["snake_c", Color(0.17, 0.25, 0.13), Color(0.86, 0.78, 0.36), 0]]:  # grass snake: dark green, a yellow collar
		_lay_snake(snake, coat[1], coat[2], coat[3])
		_close(spot, spot + Vector3(0, 0, -1.8))
		await _wait(1.0)
		await _shot(coat[0])
	(snake["root"] as Node3D).visible = false
	var sq: Node3D = (life.get("squirrels") as Array)[0]["node"]
	sq.visible = true
	var at := _w(spot + Vector3(0, 0, -1.4))
	sq.global_position = at
	sq.rotation = Vector3(0, 1.2, 0)
	_close(spot, spot + Vector3(0, 0, -1.4))
	await _wait(1.0)
	await _shot("squirrel_floor")
	var trunk := _nearest_tree(_w(spot))
	if trunk != Vector3.INF:
		sq.global_position = trunk + Vector3(0.32, 2.2, 0)
		sq.rotation = Vector3(-PI / 2.0, -PI / 2.0, 0)
		_close(spot, Vector3(trunk.x - OFF.x, trunk.y + 2.0, trunk.z - OFF.z), true)
		await _wait(1.0)
		await _shot("squirrel_trunk")
	sq.visible = false

	_hour(19.6)  # the fox at dusk
	var fox: Node3D = (life.get("fox") as Dictionary)["node"]
	fox.visible = true
	fox.global_position = _w(spot + Vector3(-2, 0, -5))
	fox.rotation = Vector3(0, PI / 2.0 + 0.3, 0)
	_close(spot, spot + Vector3(-2, 0, -5))
	await _wait(1.0)
	await _shot("fox_dusk")
	fox.visible = false
	_bare(false)

	_hour(22.0)  # the oasis at night, the owl in three coats
	_view(Vector3(302, 0, 254), Vector3(286, 3, 238))
	await _wait(2.0)
	await _shot("oasis_night")
	var owl: Node3D = (life.get("owl") as Dictionary)["node"]
	owl.visible = true
	for coat in [["owl_a", Color(0.42, 0.32, 0.22)], ["owl_b", Color(0.58, 0.57, 0.53)], ["owl_c", Color(0.66, 0.44, 0.24)]]:
		life.call("owl_coat", owl, coat[1])
		var eye := _w(spot)
		owl.global_position = eye + Vector3(0, 0.9, -1.8)
		owl.rotation = Vector3(0, PI + 0.3, 0)  # (facing you, about: its front is -Z)
		_close(spot, Vector3(spot.x, owl.global_position.y + 0.3, spot.z - 1.8), true)
		await _wait(1.0)
		await _shot(coat[0])
	quit()


## Every floor layer's copies down to `share` of them.
var _full := {}  # MultiMeshInstance3D -> its full multimesh


func _floor_share(share: float) -> void:
	for n in current_scene.find_children("ForestFloor*", "", true, false):
		for mi: MultiMeshInstance3D in n.find_children("*", "MultiMeshInstance3D", true, false):
			if not _full.has(mi):
				_full[mi] = mi.multimesh
			var full: MultiMesh = _full[mi]
			if share >= 1.0:
				mi.multimesh = full
				continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = full.mesh
			var keep: Array[int] = []
			for i in full.instance_count:
				if fmod(i * 0.6180339, 1.0) < share:  # (an even spread of them, not the first few)
					keep.append(i)
			mm.instance_count = keep.size()
			for k in keep.size():
				mm.set_instance_transform(k, full.get_instance_transform(keep[k]))
			mi.multimesh = mm


## The snake in an S across the ground in front of you, in a coat: `body`, and `mark` on every
## `every`th segment (0: just a collar behind the head).
func _lay_snake(s: Dictionary, body: Color, mark: Color, every: int) -> void:
	var root_n: Node3D = s["root"]
	root_n.visible = true
	var segs: Array = s["segs"]
	var c := _w(_spot + Vector3(0, 0, -1.8))
	var trail: Array[Vector3] = []
	for i in segs.size() + 1:
		var x := 0.55 - i * 0.11
		var p := c + Vector3(x, 0, sin(i * 0.7) * 0.16)
		p.y = _h(p) + 0.04
		trail.append(p)
	var mb := StandardMaterial3D.new()
	mb.albedo_color = body
	mb.roughness = 0.6
	var mm := StandardMaterial3D.new()
	mm.albedo_color = mark
	for i in segs.size():
		var seg: MeshInstance3D = segs[i]
		seg.global_position = trail[i]
		seg.look_at(trail[i + 1], Vector3.UP)
		var marked := (i == 1) if every == 0 else (i % every == every - 1)
		seg.material_override = mm if marked else mb


## The grass and forest floor hidden (true) or back, for the close looks at a coat.
func _bare(on: bool) -> void:
	for g in get_nodes_in_group("grass_field"):
		(g as Node3D).visible = not on
	for n in current_scene.find_children("ForestFloor*", "", true, false):
		(n as Node3D).visible = not on


func _hour(h: float) -> void:
	day_night.set("time", load("res://scripts/villager_day.gd").call("time_at", h))


func _find(n: String) -> Node3D:
	var found := current_scene.find_children(n, "", true, false)
	return found[0] as Node3D if not found.is_empty() else null


func _nearest_tree(p: Vector3) -> Vector3:
	var best := Vector3.INF
	for s in get_nodes_in_group("forest_stand"):
		for t: Vector3 in s.get("spots"):
			if Vector2(t.x - p.x, t.z - p.z).length() < Vector2(best.x - p.x, best.z - p.z).length():
				best = t
	if best != Vector3.INF:
		best.y = _h(best)
	return best


## The spot within 4 m of `p` farthest from any stand tree (a pine's crown hangs low: an eye too
## near a trunk looks out through its needles).
func _clear(p: Vector3) -> Vector3:
	var near: Array[Vector3] = []
	for s in get_nodes_in_group("forest_stand"):
		for t: Vector3 in s.get("spots"):
			if absf(t.x - p.x) < 10.0 and absf(t.z - p.z) < 10.0:
				near.append(t)
	var best := p
	var best_gap := -1.0
	for dx in range(-8, 9):
		for dz in range(-8, 9):
			var q := p + Vector3(dx * 0.5, 0, dz * 0.5)
			var gap := 99.0
			for t in near:
				gap = minf(gap, Vector2(t.x - q.x, t.z - q.z).length())
			gap -= q.distance_to(p) * 0.15  # (as near the asked spot as will do)
			if gap > best_gap:
				best_gap = gap
				best = q
	return best


## A world point from a design one, on the ground.
func _w(p: Vector3) -> Vector3:
	var at := p + OFF
	at.y = _h(at) + p.y
	return at


## A close look, crouched (the eye ~0.9 m over the ground): `look` is a design point (on the
## ground, or at world height y when `world_y`).
func _close(at: Vector3, look: Vector3, world_y := false) -> void:
	var eye := at + OFF
	eye.y = _h(eye) - 0.7
	var to := look + OFF
	to.y = look.y if world_y else _h(to) + 0.05
	player.global_position = eye
	var d := to - eye
	player.rotation.y = atan2(-d.x, -d.z)
	var pitch := atan2(to.y - (eye.y + 1.6), Vector2(d.x, d.z).length())
	player.set("_pitch", pitch)
	(player.get("head") as Node3D).rotation.x = pitch
	player.call("reset_physics_interpolation")


func _view(at: Vector3, look: Vector3) -> void:
	var eye := _clear(at + OFF)
	eye.y = at.y if at.y < 0.0 else _h(eye) + at.y
	var to := look + OFF
	if look.y == 0.0:
		to.y = _h(to) + 1.0
	else:
		to.y = _h(to) + look.y
	player.global_position = eye
	var d := to - eye
	player.rotation.y = atan2(-d.x, -d.z)
	var pitch := atan2(to.y - (eye.y + 1.6), Vector2(d.x, d.z).length())
	player.set("_pitch", pitch)
	(player.get("head") as Node3D).rotation.x = pitch
	player.call("reset_physics_interpolation")


func _h(p: Vector3) -> float:
	var h: float = terrain.get("data").call("get_height", p)
	return 0.0 if is_nan(h) else h


func _shot(name: String) -> void:
	var hidden: Array[CanvasLayer] = []
	for layer in root.find_children("*", "CanvasLayer", true, false):
		if layer.visible:
			layer.visible = false
			hidden.append(layer)
	await process_frame
	await process_frame
	root.get_texture().get_image().save_jpg("%s/%s.jpg" % [out, name], 0.85)
	print("SHOT ", name)
	for layer in hidden:
		layer.visible = true


func _wait(seconds: float) -> void:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < seconds * 1000.0:
		await process_frame
