extends SceneTree
## Checks the voxel test hill (plans/voxel-world.md, phase 1): the ground loads and the player is let
## go onto it; the voxels carry the generator's layers; the stone pick digs soil and sandstone but
## rings off limestone until you have a copper pick; digging gives XP and stone; the dug ground
## survives a save and a reload of the scene (the SQLite stream).
##   godot --headless --path . -s res://tools/test_voxel_hill.gd -- --save-root=user://tmp --fresh-hill
## (No game class names: an -s script compiles before the autoloads exist.)

const SCENE := "res://scenes/voxel_hill/hill.tscn"

var _fails := 0
var player: CharacterBody3D
var hill: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _load_scene()
	_check(player.process_mode != Node.PROCESS_MODE_DISABLED, "the player is let go once the ground has collision")
	await _settle(60)
	var ground: float = hill.call("height", player.global_position.x, player.global_position.z)
	_check(absf(player.global_position.y - ground) < 0.8,
		"standing on the voxel ground (y %.2f, ground %.2f)" % [player.global_position.y, ground])

	# the voxels carry the generator's layers
	var gen: Object = hill.get("_gen")
	var agree := 0
	var seen := {}
	var total := 0
	for x in range(-40, 40, 3):
		for y in range(-6, 28, 2):
			var p := Vector3(x, y, 0.3)
			var k: int = hill.call("material_at", p)
			if k < 0:
				continue
			total += 1
			var want: int = gen.call("material", p)
			agree += 1 if k == want else 0
			seen[k] = true
	print("layers seen through the hill: ", seen.keys(), " (%d of %d voxels agree)" % [agree, total])
	_check(total > 50 and agree >= total * 0.95, "the voxels carry the generator's layers")
	_check(seen.size() == 4, "all four layers are in the hill")

	# soil at your feet: the stone pick bites, XP and a hole
	root.get_node("Tools").call("set_tier", &"pickaxe", 0)
	var xp0: int = root.get_node("Skills").get("xp").get(&"mining", 0)
	var from := player.global_position + Vector3(0, 1.4, 0)
	var hit := _ray(from, Vector3(1, -1, 0).normalized(), 4.0)
	_check(not hit.is_empty(), "the crosshair finds the ground in front")
	if hit.is_empty():
		_finish()
		return
	var spot: Vector3 = hit["position"] - (hit["normal"] as Vector3) * 0.25
	_check(hill.call("layer_of", hill.call("material_at", spot)) == 0, "it's soil")
	_check(hill.call("dig", _info(hit, from)), "the stone pick digs soil")
	await _settle(3)
	_check(hill.call("material_at", spot) == -1, "and leaves a hole")
	_check(root.get_node("Skills").get("xp").get(&"mining", 0) > xp0, "digging gives mining XP")

	# tunnel west into the hill's east face with the stone pick until the rock gets too hard
	var far := AABB(Vector3(40, 0, -4), Vector3(28, 20, 8))  # (voxels: x 20–34 m, the east face)
	var tl := Time.get_ticks_msec()
	while not hill.get("_tool").is_area_editable(far) and Time.get_ticks_msec() - tl < 15000:
		await process_frame
	print("east face loaded (seen from the spawn): %s after %d ms; viewer distance %s, terrain stats %s" % [
		hill.get("_tool").is_area_editable(far), Time.get_ticks_msec() - tl, hill.get("_viewer").view_distance,
		hill.get("terrain").get_statistics()])
	var untouched := true  # (--fresh-hill: nothing dug in the hill yet)
	for px in range(20, 34, 2):
		untouched = untouched and (hill.call("material_at", Vector3(px, 4, 0)) >= 0) == (float(hill.call("height", float(px), 0.0)) > 4.5)
	_check(untouched, "the hill starts untouched (--fresh-hill wiped the last run's digging)")
	var surface := _face_spot(2)  # where the face starts, with limestone a few metres in
	_check(surface != Vector3.INF, "found a stretch of the east face with limestone a few metres in")
	if surface == Vector3.INF:
		_finish()
		return
	# walk over (the voxel viewer rides on the player: collision is built round it)
	var stand := surface + Vector3.RIGHT * 4.0
	var hold := Vector3(stand.x, hill.call("height", stand.x, stand.z) + 1.0, stand.z)
	player.global_position = hold
	var tw := Time.get_ticks_msec()
	while not hill.call("ground_ready", surface) and Time.get_ticks_msec() - tw < 10000:
		# held there till the ground has collision: falling through, the viewer went down with
		# the player and the face's ground never loaded (y -361426 once)
		player.global_position = hold
		player.set("velocity", Vector3.ZERO)
		await physics_frame
	await _settle(10)
	print("ground at the face ready after %d ms; face at %s, player at %s, a 10 m ray in hits %s" % [
		Time.get_ticks_msec() - tw, surface, player.global_position, _ray(surface + Vector3.RIGHT * 1.5, Vector3.LEFT, 10.0).get("position")])
	from = surface + Vector3.RIGHT * 1.5
	var rang := false
	var sand_bites := 0
	var face := Vector3.INF
	for i in 80:
		hit = _ray(from, Vector3.LEFT, 2.5)
		if hit.is_empty():
			from += Vector3.LEFT * 0.5
			continue
		if hill.call("dig", _info(hit, from)):
			sand_bites += 1
			await _settle(2)
			continue
		rang = true
		face = hit["position"] - (hit["normal"] as Vector3) * 0.2
		_check(String(hill.call("aim_text", hit["position"], hit["normal"])).contains("Copper"),
			"it rings off %s, needing a copper pick" % hill.call("layer_name", hit["position"], hit["normal"]))
		break
	print("stone pick: %d bites in before it rang off, %.1f m into the face" % [sand_bites, surface.x - from.x + 1.5])
	_check(rang and sand_bites >= 3, "the stone pick tunnels through soil and sandstone, then rings off")
	if not rang:
		_finish()
		return
	root.get_node("Tools").call("set_tier", &"pickaxe", 1)
	var bites := 0
	for i in 30:
		hit = _ray(from, Vector3.LEFT, 2.5)
		if hit.is_empty():
			from += Vector3.LEFT * 0.5
			continue
		if hill.call("dig", _info(hit, from)):
			bites += 1
		await _settle(2)
	print("copper pick: %d bites into the face, %d stone dropped in all" % [bites, int(hill.get("stones_dropped"))])
	_check(bites >= 10, "the copper pick digs it")
	_check(hill.call("material_at", face) == -1, "the limestone spot is dug out")
	_check(int(hill.get("stones_dropped")) > 0, "digging rock drops stone")

	# save, reload the scene: the hole is still there
	root.get_node("SaveGame").call("save")
	await _settle(10)
	await _load_scene()
	await _settle(30)
	for p: Vector3 in [face, spot]:  # (an unloaded block reads as air: wait for it)
		var t0 := Time.get_ticks_msec()
		while not hill.get("_tool").is_area_editable(AABB((p / 0.5).floor() - Vector3.ONE * 4, Vector3.ONE * 8)) \
				and Time.get_ticks_msec() - t0 < 10000:
			await process_frame
	_check(hill.call("material_at", surface + Vector3(-6.0, 0.0, 4.0)) >= 0, "beside the tunnel the hill is still solid (it loaded)")
	_check(hill.call("material_at", face) == -1, "after a save and reload the face is still dug")
	_check(hill.call("material_at", spot) == -1, "and so is the hole in the soil")
	_check(int(hill.get("digs")) >= 20, "the dig count came back (%d)" % int(hill.get("digs")))
	_finish()


func _load_scene() -> void:
	change_scene_to_file(SCENE)
	await process_frame
	await process_frame
	hill = current_scene.get_node("Hill")
	player = current_scene.get_node("Player")
	var t0 := Time.get_ticks_msec()
	while player.process_mode == Node.PROCESS_MODE_DISABLED and Time.get_ticks_msec() - t0 < 30000:
		await physics_frame
	print("ground ready after %d ms" % (Time.get_ticks_msec() - t0))


## Where the east face starts at z = 0, at a height where layer `want` lies 2–6 m in.
func _face_spot(want: int) -> Vector3:
	for y in range(2, 24):
		# walk in from the east until the ground starts
		for x in range(70, -10, -1):
			var p := Vector3(x * 0.5, y + 1.0, 0.0)
			if hill.call("material_at", p) < 0:
				continue
			for d in range(4, 13):
				if hill.call("layer_of", hill.call("material_at", p + Vector3.LEFT * d * 0.5)) == want:
					return p
			break
	return Vector3.INF


func _stones() -> int:
	return int(root.get_node("Inventory").call("count", &"stone")) if root.get_node("Inventory").has_method("count") else -1


func _info(hit: Dictionary, from: Vector3) -> RefCounted:
	return load("res://scripts/hit_info.gd").new(hit["position"], hit["normal"], hit["collider"], from)


func _ray(from: Vector3, dir: Vector3, length: float) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * length, 1)
	q.exclude = [player.get_rid()]
	return player.get_world_3d().direct_space_state.intersect_ray(q)


func _settle(frames: int) -> void:
	for i in frames:
		await physics_frame


func _check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		_fails += 1


func _finish() -> void:
	print("%d failed" % _fails if _fails else "all passed")
	quit(1 if _fails else 0)
