extends SceneTree
## Checks the mining half (plans/voxel-world.md, "The two halves") in a fresh Hearthvale: the voxel
## canyon is there with Terrain3D's hole over it (and none over Frostpeak or Frostveil); the ground
## meets the heightmap exactly at the outline, stays level a little way in, and the wall has dropped
## to the floor further in; you walk from the quarry road down the ramp to the canyon's floor and
## stand on voxel ground; Ground answers voxels inside and Terrain3D outside; what stood in the old
## quarry is put away; you dig, pry ore loose and put a lamp down; it all comes back after a save and a
## reload of the world; the map has the canyon's heights.
##   godot --headless --path . -s res://tools/test_quarry_basin.gd -- --save-root=user://tmp
## (No game class names: an -s script compiles before the autoloads exist.)

const ROAD := Vector3(-61.5, 0.0, 66.5)  # on the quarry road, by the ramp's top
const WALK := [Vector2(-66.0, 62.0), Vector2(-70.5, 69.0), Vector2(-74.5, 80.0), Vector2(-74.5, 200.0), Vector2(-74.5, 325.0),
	Vector2(-88.0, 341.0), Vector2(-100.0, 345.0)]

var _fails := 0
var player: CharacterBody3D
var basin: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _load_world(true)
	_check(basin != null, "the Quarry Basin is in Hearthvale")
	if basin == null:
		_finish()
		return
	var terrain: Node = get_first_node_in_group("terrain")
	var data: Object = terrain.get("data")
	_check(int(basin.get("holes")) > 120000, "Terrain3D has a hole over it (%d vertices)" % int(basin.get("holes")))
	_check(is_nan(data.call("get_height", Vector3(-150, 0, 50))), "no heightmap in the middle of it")
	for p: Vector2 in [Vector2(-51, 34), Vector2(-78, 38), Vector2(-70, 0), Vector2(-62, 70), Vector2(-98, -54), Vector2(-150, -40)]:
		_check(not is_nan(data.call("get_height", Vector3(p.x, 0, p.y))), "Terrain3D still at %s (Frostveil, the Hollow, the peak path, the road, Frostpeak)" % p)
	_check(int(basin.get("put_away")) > 0, "what stood in the old quarry is put away (%d)" % int(basin.get("put_away")))
	print(basin.get("terrain").call("get_statistics"))

	# the rim: exactly the heightmap's height at the outline, level a little way in, the floor far in
	var gen: Object = basin.get("_gen")
	var shape: Script = load("res://scripts/quarry_basin/quarry_basin_shape.gd")
	var outline: Array = shape.get("OUTLINE")
	var worst := 0.0
	var lip := 0.0
	var dropped := 0
	var deep_seen := 0
	var trench := 0.0
	var ramp_top: Vector2 = gen.get("RAMP")[0]
	for i in outline.size():
		var a: Vector2 = outline[i]
		var b: Vector2 = outline[(i + 1) % outline.size()]
		var samples := maxi(int(a.distance_to(b) / 4.0), 1)
		for s in samples:
			var p := a.lerp(b, (s + 0.5) / samples)
			worst = maxf(worst, absf(float(gen.call("height", p.x, p.y)) - float(gen.call("heightmap", p.x, p.y))))
			var n := Vector2(b.y - a.y, a.x - b.x).normalized()
			if float(shape.call("edge_distance", p.x + n.x * 2.0, p.y + n.y * 2.0)) < 0.0:
				n = -n  # (n: inward)
			if p.distance_to(ramp_top) < 8.0:
				continue  # (the ramp's top, cut into the rim)
			var q := p + n * 1.5
			lip = maxf(lip, absf(float(gen.call("height", q.x, q.y)) - float(gen.call("heightmap", q.x, q.y))))
			var f := p + n * 30.0
			if float(shape.call("edge_distance", f.x, f.y)) > 25.0 and float(gen.call("ramp_at", f.x, f.y).x) > 8.0:
				deep_seen += 1
				dropped += 1 if float(gen.call("height", f.x, f.y)) < float(gen.get("FLOOR_Y")) + 3.0 or _on_mesa(gen, f) else 0
			if shape.call("rimmed", q.x, q.y):
				# (1.2 m out Terrain3D's cells round its hole are gone: the voxels mustn't sink there yet)
				var o := p - n * 1.2
				trench = maxf(trench, float(gen.call("heightmap", o.x, o.y)) - float(gen.call("height", o.x, o.y)))
	_check(worst < 0.05, "the voxel ground meets the heightmap at the outline (worst %.3f m)" % worst)
	_check(lip < 0.05, "and stays level with it 1.5 m in (worst %.3f m)" % lip)
	_check(deep_seen > 100 and dropped == deep_seen, "30 m in it's the canyon's floor or a mesa (%d of %d)" % [dropped, deep_seen])
	_check(trench < 0.06, "no trench just outside the seam (deepest %.2f m under the heightmap)" % trench)
	var top_y: float = gen.call("height", -150.0, 175.0)
	_check(top_y > 15.0, "mesa M stands up from the floor (top %.1f m)" % top_y)
	var edge_h: float = data.call("get_height", Vector3(-65.8, 0, 120))  # (just outside, on the east side)
	_check(absf(edge_h - float(gen.call("heightmap", -65.8, 120.0))) < 0.05, "and the sampled heightmap is Terrain3D's (%.2f)" % edge_h)
	var beyond := -INF
	for p: Vector2 in [Vector2(-50, 30), Vector2(-0.1, 10.7), Vector2(-40, 100), Vector2(-20, -150), Vector2(30, -40), Vector2(-98, -54)]:
		beyond = maxf(beyond, float(gen.call("height", p.x, p.y)))
	_check(beyond < -500.0, "no voxel ground past the outline's skirt (the terrain's bounds reach further)")

	# Ground: voxels inside, Terrain3D outside
	var ground: Script = load("res://scripts/ground.gd")
	_check(ground.call("voxels_at", Vector3(-150, 20, 50)) == basin, "Ground: voxels in the basin")
	_check(ground.call("voxels_at", Vector3(-40, 20, 40)) == null, "Ground: Terrain3D at Frostveil")
	_check(is_equal_approx(float(ground.call("floor_or_nan", Vector3(-40, 30, 20))), float(data.call("get_height", Vector3(-40, 0, 20)))),
		"Ground's floor outside is the heightmap's")

	# walk in from the quarry road, down the ramp to the floor
	root.get_node("Tools").call("set_tier", &"pickaxe", 2)
	_teleport(ROAD)
	await _settle(30)
	_check(player.is_on_floor(), "standing on the quarry road by the mouth (y %.2f)" % player.global_position.y)
	var reached := true
	for w: Vector2 in WALK:
		reached = reached and await _walk_to(w)
		print("  at %s (floor %s, voxels %s)" % [player.global_position, player.is_on_floor(), ground.call("voxels_at", player.global_position) != null])
	Input.action_release("move_up")
	await _settle(30)
	_check(reached, "walked from the road down the ramp to the canyon's floor")
	_check(player.global_position.y < float(gen.get("FLOOR_Y")) + 3.0, "and it's the floor (y %.1f)" % player.global_position.y)
	_check(ground.call("voxels_at", player.global_position) == basin and player.is_on_floor(),
		"standing on the basin's voxel ground (%s)" % player.global_position)
	var fl: float = ground.call("floor_or_nan", player.global_position)
	_check(absf(fl - player.global_position.y) < 0.6, "Ground's floor is under you (%.2f, feet %.2f)" % [fl, player.global_position.y])

	# dig a hole in front of you
	var from := player.global_position + Vector3(0, 1.4, 0)
	var hit := _ray(from, (-player.global_basis.z + Vector3.DOWN).normalized(), 4.0)
	_check(not hit.is_empty() and hit["collider"] == basin.get("terrain"), "the crosshair finds the basin's ground")
	var spot := Vector3.INF
	if not hit.is_empty():
		spot = hit["position"] - (hit["normal"] as Vector3) * 0.25
		_check(basin.call("dig", _info(hit, from)), "the pick bites")
		await _settle(3)
		_check(basin.call("material_at", spot) == -1, "and leaves a hole")

	# the grass and stones on the floor (CanyonFloor): a bite takes what stood on it
	var bare := Vector3.INF
	var tf := Time.get_ticks_msec()
	while bare == Vector3.INF and Time.get_ticks_msec() - tf < 20000:
		await process_frame
		bare = _nearest_standing(player.global_position)
	_check(bare != Vector3.INF, "grass and stones lie on the canyon's floor (%d)" % int(basin.get("dressing").get("laid")))
	if bare != Vector3.INF:
		var over := bare + Vector3.UP * 1.5
		var down := _ray(over, Vector3.DOWN, 3.0)
		var stood := _standing_near(bare, 0.3)
		_check(not down.is_empty() and basin.call("dig", _info(down, over)), "a bite where one stands (%d there)" % stood)
		_check(stood > 0 and _standing_near(bare, 0.3) == 0, "and it's gone with the ground")

	# dig down onto a copper vein and pry it loose
	var chunks := await _pry_a_vein(gen)
	_check(chunks > 0, "dug down to a vein and pried ore loose (%d chunks, drops %s)" % [chunks, basin.get("drops")])

	# a lamp on the floor
	var at := player.global_position
	var lhit := _ray(at + Vector3(0, 1.0, 0), Vector3.DOWN, 4.0)
	if not lhit.is_empty():
		basin.call("place_lamp", lhit["position"], lhit["normal"])
	var lamps: Array = basin.get("lamps")
	_check(lamps.size() == 1, "a lamp put down on the basin's floor")
	var digs: int = basin.get("digs")

	# save, reload the world: the hole, the lamp and the tallies come back
	root.get_node("SaveGame").call("save")
	await _settle(10)
	await _load_world(false)
	if spot != Vector3.INF:
		var t0 := Time.get_ticks_msec()
		while not basin.get("_tool").call("is_area_editable", AABB((spot / 0.5).floor() - Vector3.ONE * 4, Vector3.ONE * 8)) \
				and Time.get_ticks_msec() - t0 < 15000:
			await process_frame
		_check(basin.call("material_at", spot) == -1, "after a save and reload the hole is still there")
	if bare != Vector3.INF:
		var cells: Dictionary = basin.get("dressing").get("_cells")
		var key := Vector2i(floori(bare.x / 8.0), floori(bare.z / 8.0))
		var tc := Time.get_ticks_msec()
		while not cells.has(key) and Time.get_ticks_msec() - tc < 20000:
			await process_frame
		var floating := 0
		var beside := 0
		for p in _standing():
			if p.distance_to(bare) < 1.5:
				beside += 1
				var foot := _ray(p + Vector3.UP * 0.5, Vector3.DOWN, 4.0)
				if foot.is_empty() or (foot["position"] as Vector3).y < p.y - 0.25:
					floating += 1
		_check(cells.has(key), "its square is laid again after the reload")
		_check(floating == 0, "with nothing floating over the hole (%d within 1.5 m, %d floating)" % [beside, floating])
	_check((basin.get("lamps") as Array).size() == 1, "and the lamp")
	_check(int(basin.get("digs")) == digs, "and the dig count (%d)" % int(basin.get("digs")))
	_check(ground.call("voxels_at", player.global_position) == basin, "you're back in the basin (%s)" % player.global_position)

	# the map: heights over the basin (not 'off the map')
	var map: Node = get_first_node_in_group("map_data")
	var tm := Time.get_ticks_msec()
	while map and not map.get("is_built") and Time.get_ticks_msec() - tm < 60000:
		await process_frame
	if map and map.get("is_built"):
		var img: Image = map.get("heights")
		var rect: Rect2 = map.get("rect")
		var step: float = map.get("step")
		var px := Vector2i(((Vector2(-150, 50) - rect.position) / step).floor())
		var mh := img.get_pixelv(px).r
		_check(mh > -100.0 and absf(mh - float(gen.call("height", -150.0, 50.0))) < 2.0, "the map has the canyon's height (%.1f)" % mh)
	else:
		_check(false, "the map got built")
	_finish()


## Everything CanyonFloor has standing, in the world.
func _standing() -> PackedVector3Array:
	return (basin.get("dressing") as Node).call("standing")


func _standing_near(at: Vector3, r: float) -> int:
	var n := 0
	for p in _standing():
		n += int(p.distance_to(at) < r)
	return n


## The one nearest `from`, within 12 m, else INF.
func _nearest_standing(from: Vector3) -> Vector3:
	var best := Vector3.INF
	var near := 12.0
	for p in _standing():
		if p.distance_to(from) < near:
			near = p.distance_to(from)
			best = p
	return best


func _load_world(fresh: bool) -> void:
	var worlds := root.get_node("Worlds")
	if fresh:
		worlds.call("play_fresh")
	else:
		worlds.call("play", worlds.get("current"))
	await process_frame
	await process_frame
	while get_first_node_in_group("player") == null:
		await process_frame
	player = get_first_node_in_group("player") as CharacterBody3D
	basin = current_scene.get_node_or_null("QuarryBasin") as Node3D
	var t0 := Time.get_ticks_msec()
	while player.process_mode == Node.PROCESS_MODE_DISABLED and Time.get_ticks_msec() - t0 < 30000:
		await physics_frame
	print("world in, player let go after %d ms" % (Time.get_ticks_msec() - t0))
	await _settle(20)


## Walks (holding forward, turned toward it) until within 0.7 m of `to` (x, z), or gives up.
func _walk_to(to: Vector2) -> bool:
	Input.action_press("move_up")
	for i in 2400:
		var d := to - Vector2(player.global_position.x, player.global_position.z)
		if d.length() < 0.7:
			return true
		player.rotation.y = atan2(-d.x, -d.y)
		await physics_frame
	print("  stuck at %s on the way to %s" % [player.global_position, to])
	return false


## Finds a copper or coal vein near the middle of the basin, stands over it and digs straight down
## until a strike pries ore loose: how many chunks came away.
func _pry_a_vein(gen: Object) -> int:
	var best: Array = []
	for v: Array in gen.call("veins"):
		var mid: Vector3 = (v[0] as Vector3).lerp(v[1], 0.5)
		var depth: float = float(gen.call("height", mid.x, mid.z)) - mid.y
		if int(v[3]) in [4, 5] and mid.distance_to(Vector3(-120, mid.y, 300)) < 60.0 and depth > 2.0 and depth < 8.0 \
				and not _on_mesa(gen, Vector2(mid.x, mid.z)):
			best = v
			break
	if best.is_empty():
		print("  no copper or coal vein near (-120, 300)")
		return 0
	var m: Vector3 = (best[0] as Vector3).lerp(best[1], 0.5)
	var top: float = gen.call("height", m.x, m.z)
	await _glide_to(Vector3(m.x + 1.2, top + 0.2, m.z), gen)
	var t0 := Time.get_ticks_msec()
	while not basin.call("ground_ready", player.global_position) and Time.get_ticks_msec() - t0 < 15000:
		await physics_frame
	await _settle(10)
	print("  vein %s at %s, %.1f m down" % [best[3], m, top - m.y])
	var before: int = basin.get("ore_chunks")
	for i in 120:
		var hit := _ray(Vector3(m.x, top + 1.5, m.z), Vector3.DOWN, top - m.y + 4.0)
		if hit.is_empty():
			if i % 20 == 0:
				print("  no ground under the ray yet (held %s, player %s, terrain %s)" % [basin.get("_held"), player.global_position, basin.get("terrain").call("get_statistics")])
			await _settle(2)
			continue
		basin.call("dig", _info(hit, Vector3(m.x, top + 1.5, m.z)))
		await _settle(2)
		if int(basin.get("ore_chunks")) > before:
			break
	return int(basin.get("ore_chunks")) - before


## Moves the player over the ground to `at`, half a metre a frame.
func _glide_to(at: Vector3, gen: Object) -> void:
	var from := player.global_position
	var steps := ceili(Vector2(at.x - from.x, at.z - from.z).length() / 0.5)
	for i in range(1, steps + 1):
		var p := from.lerp(at, float(i) / steps)
		_teleport(Vector3(p.x, float(gen.call("height", p.x, p.z)) + 1.5, p.z))
		await physics_frame
	_teleport(at)


func _teleport(at: Vector3) -> void:
	var y := at.y
	if y == 0.0:
		var g: float = load("res://scripts/ground.gd").call("floor_or_nan", at + Vector3.UP * 60.0)
		y = g if not is_nan(g) else 30.0
	player.global_position = Vector3(at.x, y + 0.3, at.z)
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()


func _info(hit: Dictionary, from: Vector3) -> RefCounted:
	return load("res://scripts/hit_info.gd").new(hit["position"], hit["normal"], hit["collider"], from)


func _ray(from: Vector3, dir: Vector3, length: float) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * length, 1)
	q.exclude = [player.get_rid()]
	return player.get_world_3d().direct_space_state.intersect_ray(q)


func _settle(frames: int) -> void:
	for i in frames:
		await physics_frame


func _on_mesa(gen: Object, p: Vector2) -> bool:
	for m: Vector4 in gen.get("MESAS"):
		if p.distance_to(Vector2(m.x, m.y)) < m.z * 1.3 + 6.0:
			return true
	return false


func _check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		_fails += 1


func _finish() -> void:
	print("%d failed" % _fails if _fails else "all passed")
	quit(1 if _fails else 0)
