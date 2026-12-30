extends SceneTree
## Checks the voxel test hill's phase 2 (plans/voxel-world.md: veins and depth): every ore has veins
## in its band and the voxels carry them; digging a vein drops its ore; rock struck near a vein rings
## and far from one doesn't; careful digging takes out a square block; the cave is open, from its
## mouth to its chamber in the granite; lamps go down on floors, walls and roofs, come back after a
## reload, and drop to the floor when the ground they hang on is dug away; the dog follows you into
## the cave and stays out of the rock.
##   godot --headless --path . -s res://tools/test_voxel_hill_veins.gd -- --save-root=user://tmp --fresh-hill
## (No game class names: an -s script compiles before the autoloads exist.)

const SCENE := "res://scenes/voxel_hill/hill.tscn"
const ORE_NAMES := {4: "coal", 5: "copper", 6: "iron", 7: "gold", 8: "crystal"}
const ITEMS := {4: &"coal", 5: &"ore", 6: &"iron", 7: &"gold", 8: &"crystal"}

var _fails := 0
var player: CharacterBody3D
var hill: Node3D
var gen: Object


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _load_scene()
	gen = hill.get("_gen")
	root.get_node("Tools").call("set_tier", &"pickaxe", 3)  # (every layer and ore bites)
	await _loaded(AABB(Vector3(-96, -24, -96), Vector3(192, 64, 192)))

	# veins: every ore has some, each in its band, and the voxels carry them
	var veins: Array = gen.call("veins")
	var by_ore := {}
	var carried := 0
	var mids := {}
	for v: Array in veins:
		var k: int = v[3]
		by_ore[k] = by_ore.get(k, 0) + 1
		var mid: Vector3 = (v[0] + v[1]) * 0.5
		if hill.call("material_at", mid) == k:
			carried += 1
			if not mids.has(k):
				mids[k] = mid
	print("vein segments: ", by_ore, ", %d of %d read as their ore in the voxels" % [carried, veins.size()])
	_check(by_ore.size() == 5, "all five ores have veins")
	_check(carried >= veins.size() * 0.7, "the voxels carry the veins (the rest are in the cave, or cut by the surface)")

	# ore is pried, not dug: striking a vein cracks it, and a few strikes on break a chunk loose
	for k: int in ORE_NAMES:
		if not mids.has(k):
			_check(false, "found a %s vein to pry" % ORE_NAMES[k])
			continue
		var at: Vector3 = mids[k]
		var before: int = hill.get("drops").get(ITEMS[k], 0)
		var p := at + Vector3.UP * 0.2  # (the hit's "inside" is 0.2 m in: the vein's middle)
		hill.call("dig", _hit(p, Vector3.UP, p + Vector3.UP * 2.0))
		var first: int = hill.get("drops").get(ITEMS[k], 0) - before
		var strikes := 1
		while hill.get("drops").get(ITEMS[k], 0) == before and strikes < 8:
			hill.call("dig", _hit(p, Vector3.UP, p + Vector3.UP * 2.0))
			strikes += 1
		var got: int = hill.get("drops").get(ITEMS[k], 0) - before
		_check(first == 0 and got >= 1 and strikes >= 2,
			"a %s vein takes %d strikes, then a chunk breaks loose (%d %s)" % [ORE_NAMES[k], strikes, got, ITEMS[k]])
		_check(hill.call("material_at", at) < 4, "and that ore is gone from the vein")

	# a bite in the rock beside a vein takes the rock and leaves the ore standing, crystals on it
	var beside := Vector3.INF
	var vein_v := Vector3.INF
	for v: Array in veins:
		var m: Vector3 = (v[0] + v[1]) * 0.5
		if int(v[3]) == 8 or hill.call("material_at", m) != int(v[3]):
			continue
		for off: Vector3 in [Vector3(0, 0.75, 0), Vector3(0, -0.75, 0), Vector3(0.75, 0, 0), Vector3(0, 0, 0.75)]:
			var q := m + off
			var mq: int = hill.call("material_at", q)
			if mq >= 0 and mq % 16 < 4:
				beside = q
				vein_v = m
				break
		if beside != Vector3.INF:
			break
	_check(beside != Vector3.INF, "found rock right beside a vein")
	if beside != Vector3.INF:
		var n0: int = hill.get("clusters").size()
		var dir := (beside - vein_v).normalized()
		hill.call("dig", _hit(beside + dir * 0.2, dir, beside + dir * 2.0))
		var ore_left: int = hill.call("material_at", vein_v)
		_check(ore_left >= 4 and ore_left % 16 >= 4, "a bite beside a vein leaves its ore standing (%d)" % ore_left)
		_check(hill.get("clusters").size() > n0, "and crystals grow where the ore meets the air (%d new)" % (hill.get("clusters").size() - n0))

	# the cave cuts through veins: crystals grow on them once it's loaded
	var t_cave := Time.get_ticks_msec()
	while not hill.get("_cave_grown") and Time.get_ticks_msec() - t_cave < 10000:
		await physics_frame
	var on_cave := 0
	var cave_box: AABB = gen.get("_cave_box")
	for mi: Node3D in hill.get("clusters").values():
		on_cave += 1 if cave_box.grow(0.5).has_point(mi.global_position) else 0
	print("clusters: %d, in the cave %d" % [hill.get("clusters").size(), on_cave])
	_check(on_cave > 0, "crystals grow on the veins the cave cuts through (%d)" % on_cave)
	var clusters_saved: int = hill.get("clusters").size()

	# the ore ring: near a vein the rock rings, far from every vein it doesn't
	var near := Vector3.INF
	var far := Vector3.INF
	for i in 4000:
		var p := Vector3(randf_range(-20, 40), randf_range(-12, 14), randf_range(-30, 30))
		if not gen.call("solid", p) or hill.call("material_at", p) < 0 or hill.call("material_at", p) >= 4:
			continue
		var d: Vector2 = gen.call("nearest_vein", p)
		if near == Vector3.INF and d.x > 0.5 and d.x < 1.3:
			near = p
		if far == Vector3.INF and d.x > 5.0:
			far = p
		if near != Vector3.INF and far != Vector3.INF:
			break
	hill.call("dig", _hit(near, Vector3.UP, near + Vector3.UP * 2.0))
	var ring: float = hill.get("last_ring")
	_check(ring > 0.3, "rock struck a metre from a vein rings (%.2f, %s)" % [ring, ORE_NAMES.get(hill.get("last_ring_ore"), "-")])
	_check(hill.get("last_chimed"), "...and chimes, as you come on it")
	hill.call("_ring", near + Vector3(0.2, 0.0, 0.2), 1)
	_check(not hill.get("last_chimed") and float(hill.get("last_ring")) > 0.0, "...once: not on the next swing at it")
	(hill.get("_heard") as Array).clear()
	hill.call("_ring", near, 5)
	_check(not hill.get("last_chimed"), "...nor on striking the ore itself")
	(hill.get("_heard") as Array).clear()
	var settings := root.get_node("Settings")
	settings.set("persist", false)
	settings.call("set_value", "game", "ore_chime", false)
	hill.call("_ring", near, 1)
	_check(not hill.get("last_chimed"), "...and not at all with the setting off")
	settings.call("set_value", "game", "ore_chime", true)
	hill.call("dig", _hit(far, Vector3.UP, far + Vector3.UP * 2.0))
	_check(float(hill.get("last_ring")) == 0.0, "far from every vein it doesn't")

	# careful digging: a square block, straight in
	var wall := _face_at(Vector3(60, 2.6, 8.0))
	_check(wall != Vector3.INF, "found the east face at z 8")
	Input.action_press("careful_dig")
	var from := wall + Vector3(3.0, 0.0, 0.0)
	var box: AABB = hill.call("careful_box", wall, from)
	var gb := AABB(hill.to_global(box.position), box.size)
	hill.call("dig", _hit(wall, Vector3.RIGHT, from))
	var ok_careful: bool = hill.get("last_careful")
	Input.action_release("careful_dig")
	var inside := 0
	var corners := 0
	for p: Vector3 in [gb.get_center(), gb.position + Vector3(0.1, 0.1, 0.1), gb.end - Vector3(0.1, 0.1, 0.1)]:
		inside += 1 if hill.call("material_at", p) == -1 else 0
	# (its far, low end, well inside the hill: the face slopes back, so higher up is open air anyway)
	var deep := Vector3(gb.position.x + 0.25, gb.position.y + 0.25, gb.get_center().z)
	for off: Vector3 in [Vector3(0, 0, -gb.size.z * 0.5 - 0.25), Vector3(0, -0.5, 0)]:
		corners += 1 if hill.call("material_at", deep + off) >= 0 else 0
	print("careful block ", gb, ": %d of 3 points inside are dug, %d of 2 just outside still solid" % [inside, corners])
	_check(ok_careful and inside == 3, "careful digging took out the whole block")
	_check(corners == 2, "and nothing beside or below it (a square hole, not a scoop)")

	# the cave: open from the mouth to the chamber, which is down in the granite
	var cave: Array = gen.get("CAVE")
	var open := 0
	for c: Vector4 in cave:
		open += 1 if hill.call("material_at", Vector3(c.x, c.y, c.z)) == -1 else 0
	_check(open == cave.size(), "the cave is open all along its passage (%d of %d)" % [open, cave.size()])
	var chamber := Vector3(cave[4].x, cave[4].y, cave[4].z)
	var rock_over: int = gen.call("layer", chamber)
	_check(rock_over == 3, "its chamber is in the granite (layer %d)" % rock_over)

	# into the cave with the dog: walk from the mouth to the chamber
	var mouth := Vector3(cave[0].x + 3.0, 0.0, cave[0].z)
	mouth.y = float(hill.call("height", mouth.x, mouth.z))
	await _walk_to(mouth + Vector3(0, 1.0, 0), 4.0)
	var dog: Node3D = hill.get("dog")
	_check(is_instance_valid(dog), "your dog is on the hill")
	for i in range(1, cave.size() - 1):
		var c: Vector4 = cave[i]
		await _walk_to(Vector3(c.x, c.y - c.w * 0.55, c.z), 2.5)
	await _settle(150)
	var pp := player.global_position
	var dp := dog.global_position
	print("in the chamber: you at %s, the dog at %s" % [pp, dp])
	_check(bool(dog.get("_waiting")) and dp.distance_to(mouth) < 14.0, "the dog waits outside the cave, by its mouth (%.1f m from it)" % dp.distance_to(mouth))
	_check(not hill.call("blocked", dp + Vector3.UP * 0.35), "and he isn't in the rock")

	# lamps: on the floor, on a wall, on the roof
	var floor_hit := _ray(pp + Vector3.UP * 0.5, Vector3.DOWN, 4.0)
	var wall_hit := _ray(pp + Vector3.UP * 1.0, Vector3.BACK, 8.0)
	var roof_hit := _ray(pp + Vector3.UP * 1.0, Vector3.UP, 8.0)
	var n0: int = hill.get("lamps").size()
	for h: Dictionary in [floor_hit, wall_hit, roof_hit]:
		if not h.is_empty():
			hill.call("place_lamp", h["position"], h["normal"])
	_check(hill.get("lamps").size() - n0 == 3, "lamps go down on the floor, a wall and the roof (%d)" % (hill.get("lamps").size() - n0))
	# dig away the wall under the wall lamp: it comes down to the floor
	var wl: Node3D = hill.get("lamps")[n0 + 1]
	var wy := wl.global_position.y
	var wa: Array = wl.get_meta("anchor")
	for i in 3:
		var p: Vector3 = wa[0] - (wa[1] as Vector3) * (i * 0.4)
		hill.call("dig", _hit(p, wa[1], p + (wa[1] as Vector3) * 2.0))
	await _settle(5)
	var lamps_now: Array = hill.get("lamps")
	var fallen: Node3D = lamps_now[lamps_now.size() - 1]
	_check(lamps_now.size() - n0 == 3 and fallen.global_position.y < wy - 0.3,
		"a lamp whose wall is dug away comes down to the floor (%.2f → %.2f)" % [wy, fallen.global_position.y])

	# save, reload: the lamps are back
	root.get_node("SaveGame").call("save")
	await _settle(10)
	await _load_scene()
	await _settle(20)
	_check(hill.get("lamps").size() == n0 + 3, "the lamps are back after a reload (%d)" % hill.get("lamps").size())
	_check(hill.get("clusters").size() >= clusters_saved, "and so are the crystals (%d of %d)" % [hill.get("clusters").size(), clusters_saved])
	_finish()


## Walks the player to `to` (sets them there in steps, like the shots), waiting for the ground.
func _walk_to(to: Vector3, step: float) -> void:
	var from := player.global_position
	var n := maxi(int(from.distance_to(to) / step), 1)
	for i in range(1, n + 1):
		player.global_position = from.lerp(to, float(i) / n)
		player.velocity = (to - from).normalized() * 3.0
		var t0 := Time.get_ticks_msec()
		while not hill.call("ground_ready", player.global_position) and Time.get_ticks_msec() - t0 < 5000:
			await physics_frame
		await _settle(20)


## The first solid voxel walking west from `p` (where the face starts), or INF.
func _face_at(p: Vector3) -> Vector3:
	for i in 200:
		var q := p + Vector3.LEFT * i * 0.25
		if hill.call("material_at", q) >= 0:
			return q + Vector3.RIGHT * 0.2
	return Vector3.INF


func _loaded(box: AABB) -> void:
	var t0 := Time.get_ticks_msec()
	var vbox := AABB(box.position / 0.5, box.size / 0.5)
	while not hill.get("_tool").is_area_editable(vbox) and Time.get_ticks_msec() - t0 < 20000:
		await process_frame
	print("hill loaded after %d ms" % (Time.get_ticks_msec() - t0))


func _load_scene() -> void:
	change_scene_to_file(SCENE)
	await process_frame
	await process_frame
	hill = current_scene.get_node("Hill")
	player = current_scene.get_node("Player")
	var t0 := Time.get_ticks_msec()
	while player.process_mode == Node.PROCESS_MODE_DISABLED and Time.get_ticks_msec() - t0 < 30000:
		await physics_frame


func _hit(at: Vector3, normal: Vector3, from: Vector3) -> RefCounted:
	return load("res://scripts/hit_info.gd").new(at, normal, hill.get("terrain"), from)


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
