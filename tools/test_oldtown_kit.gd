extends SceneTree
## Checks the old town's houses (tools/blender/oldtown_kit.py, plans/old-town.md phase 3) as Building
## shows them, in all three states: every surface wears a game material, the plaster carries its paint
## and wear, the glass can be lit, walls stop you but flowers and shutters don't, no state is over its
## triangle budget, and only the lived-in states smoke.
##   godot --headless --path . -s res://tools/test_oldtown_kit.gd -- --save-root=user://tool_worlds
## (No game class names: an -s script compiles before the autoloads exist.)

const DIR := "res://models/village/oldtown/"
const HOUSES := ["house_a", "house_b", "house_c", "house_d", "house_e", "house_f"]
const DEF := "res://data/buildings/baker_cottage.tres"
const BUDGET := 10000
const WEAR := {1: [0.9, 1.0], 2: [0.2, 0.4], 3: [0.05, 0.2]}
const DEPTH := 8.0

var _fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var player := Node3D.new()  # stands in for the player, for "are you inside"
	player.add_to_group("player")
	root.add_child(player)
	for i in HOUSES.size():
		var def: Resource = load(DEF).duplicate()
		def.set("town_model_path", "")  # (this house, on any map)
		def.set("model", load(DIR + HOUSES[i] + ".glb"))
		var b := Node3D.new()
		b.set_script(load("res://scripts/building.gd"))
		b.set("def", def)
		b.position = Vector3(400 + i * 30, 0, 400)
		root.add_child(b)
		await process_frame
		for t: int in [1, 2, 3]:
			b.call("_show_tier", t)
			for k in 3:
				await physics_frame
			_state(HOUSES[i], b, t)
	print("test_oldtown_kit: %s" % ("all passed" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails > 0 else 0)


func _state(house: String, b: Node3D, t: int) -> void:
	var at := "%s, state %d" % [house, t]
	var group := b.get_node("Tier%d" % t)
	var tris := 0
	var bare := 0
	var pieces := {}
	var smoke := 0
	var box := AABB()
	for m in group.get_children():
		if m is CPUParticles3D or m is GPUParticles3D:
			smoke += 1
		if not m is MeshInstance3D:
			continue
		pieces[String(m.name).substr(3)] = m
		box = box.merge(m.transform * m.get_aabb()) if box.size != Vector3.ZERO else m.transform * m.get_aabb()
		for s in m.mesh.get_surface_count():
			tris += m.mesh.surface_get_array_index_len(s) / 3
			if m.material_override == null and m.get_surface_override_material(s) == null:
				bare += 1
				print("  bare: ", m.name, " ", m.mesh.surface_get_material(s))
	print("%s: %d pieces, %d triangles, %.1f x %.1f x %.1f m" % [at, pieces.size(), tris, box.size.x, box.size.y, box.size.z])
	_check(pieces.has("KitWall") and pieces.has("KitRoof") and pieces.has("KitStone"), "%s has walls, a roof and stonework" % at)
	_check(bare == 0, "%s: every surface has its game material (%d bare)" % [at, bare])
	_check(tris <= BUDGET, "%s is within %d triangles (%d)" % [at, BUDGET, tris])
	_check(pieces.has("KitWindowGlassOld"), "%s has glass to light" % at)
	_check((smoke > 0) == (t > 1), "%s: %s" % [at, "its chimney smokes" if t > 1 else "nobody's lit a fire"])
	var wall: Mesh = pieces["KitWall"].mesh
	var a := wall.surface_get_arrays(0)
	var wear: float = a[Mesh.ARRAY_COLOR][0].a if a[Mesh.ARRAY_COLOR] != null else -1.0
	_check(wear >= WEAR[t][0] and wear <= WEAR[t][1], "%s: its plaster is as worn as it should be (%.2f)" % [at, wear])
	_check(a[Mesh.ARRAY_TEX_UV2] != null and a[Mesh.ARRAY_TEX_UV2][0].x > 5.0, "%s: its plaster knows the wall's height" % at)
	_check(a[Mesh.ARRAY_TANGENT] != null, "%s: its plaster has tangents (its bumps need them)" % at)
	# at hip height across the whole front: solid all along, and nothing in front of the wall but
	# the doorstep and the pots (shutters, flowers and weeds let you by)
	var half: float = box.size.x / 2 - 0.6
	var open := 0
	var x := -half
	while x <= half:
		var hit := _ray(b, Vector3(x, 2.0, DEPTH / 2 + 2.0), Vector3(x, 2.0, DEPTH / 2 - 1.0))
		if hit.is_empty():
			open += 1
		elif b.to_local(hit["position"]).z > DEPTH / 2 + 0.2:
			_check(false, "%s: something stands out from the wall at x %.1f" % [at, x])
		x += 0.25
	_check(open == 0, "%s: its front is closed, windows and door too (%d gaps)" % [at, open])


func _ray(b: Node3D, from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(b.to_global(from), b.to_global(to), 1)
	q.hit_back_faces = true
	return b.get_world_3d().direct_space_state.intersect_ray(q)


func _check(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
		printerr("  FAIL ", what)
