extends SceneTree
## Checks Frostveil (plans/frostveil.md, phase 8), in a fresh world:
##   - the switchback trail walks, uphill from the gorge floor to the peak path
##   - off the jump spot on the cliff top you drop into the pool and come up swimming
##   - every stretch of Veilwater below the falls is wading depth
##   - out of the pool whichever way you swim; on foot from the gorge floor over the stepping stones
##     into the Hollow, never swimming
##   - from the wet ledge you walk into the Veiled Hollow (its mood, found: on the map from then on)
##   - a frozen plug bounces the wrong pick, takes the right one, and gives way: the next chamber
##     opens (and stays open over a save)
##   - the small moments are there: three logs to sit on (one sits you down), the camp's note
##   godot --headless --path . -s res://tools/test_frostveil.gd -- --save-root=user://tool_worlds
## (No game class names: an -s script compiles before the autoloads exist.)

var _fails := 0
var player: CharacterBody3D
var water_script: GDScript
var hollow_script: GDScript


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		_fails += 1


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _run() -> void:
	root.get_node("Worlds").call("play_fresh")
	await process_frame
	while get_first_node_in_group("player") == null:
		await process_frame
	await _frames(10)
	player = get_first_node_in_group("player") as CharacterBody3D
	water_script = load("res://scripts/water_body.gd")
	hollow_script = load("res://scripts/veiled_hollow.gd")
	await _trail()
	await _jump()
	_wade()
	await _pool_ways_out()
	await _hollow()
	await _walk_to_the_cave()
	await _plug()
	await _moments()
	print("test_frostveil: %s" % ("all passed" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails > 0 else 0)


func _ground(x: float, z: float) -> float:
	return get_first_node_in_group("terrain").get("data").call("get_height", Vector3(x, 0, z))


## Holds forward along `pts`, turning toward the next point; true if it got to the end.
func _walk(pts: PackedVector2Array, limit_s: float) -> bool:
	var k := 1
	var stuck := 0.0
	var last := Vector2(player.global_position.x, player.global_position.z)
	Input.action_press("move_up")
	for i in int(limit_s * 60.0):
		var at := Vector2(player.global_position.x, player.global_position.z)
		while k < pts.size() - 1 and at.distance_to(pts[k]) < 1.5:
			k += 1
		if k == pts.size() - 1 and at.distance_to(pts[k]) < 1.2:
			break
		var d := pts[k] - at
		player.rotation.y = atan2(-d.x, -d.y)
		await physics_frame
		if i % 60 == 59:
			stuck = stuck + 1.0 if at.distance_to(last) < 0.5 else 0.0
			last = at
			if stuck >= 3.0:
				print("  stuck at (%.1f, %.1f) heading for (%.1f, %.1f)" % [at.x, at.y, pts[k].x, pts[k].y])
				break
	Input.action_release("move_up")
	await _frames(5)
	var end := Vector2(player.global_position.x, player.global_position.z)
	return end.distance_to(pts[pts.size() - 1]) < 2.5


func _trail() -> void:
	var road: Dictionary = load("res://scripts/world_map.gd").call("road", &"frostveil_trail")
	_check(not road.is_empty(), "the trail is a road on the map")
	if road.is_empty():
		return
	var pts: PackedVector2Array = road["pts"]
	if pts[0].distance_to(Vector2(-6, 24)) > pts[pts.size() - 1].distance_to(Vector2(-6, 24)):
		pts.reverse()  # (up it: from the gorge floor)
	var start := pts[0]
	player.call("teleport", Vector3(start.x, _ground(start.x, start.y) + 0.2, start.y), Vector3(pts[2].x, 0, pts[2].y))
	await _frames(10)
	var y0 := player.global_position.y
	var t0 := Time.get_ticks_msec()
	var up: bool = await _walk(pts, 150.0)
	print("  the trail: %.0f m of road, climbed %.1f m" % [_length(pts), player.global_position.y - y0])
	_check(up, "the trail walks all the way up from the gorge")
	_check(player.global_position.y - y0 > 9.0, "...and up the cliff's height")


static func _length(pts: PackedVector2Array) -> float:
	var l := 0.0
	for i in pts.size() - 1:
		l += pts[i].distance_to(pts[i + 1])
	return l


func _jump() -> void:
	var spot := Vector2(-37.4, 41.5)  # (the jump spot: frostveil_gorge's `jumps`)
	var from := spot + Vector2(-3.0, 0.0)
	player.call("teleport", Vector3(from.x, _ground(from.x, from.y) + 0.2, from.y), Vector3(-25, 20, 41.5))
	await _frames(10)
	var top := player.global_position.y
	Input.action_press("move_up")
	await _frames(40)
	Input.action_press("jump")
	await _frames(6)
	Input.action_release("jump")
	var swam := false
	for i in 60 * 6:
		await physics_frame
		if player.get("swimming"):
			swam = true
			break
	Input.action_release("move_up")
	var depth: float = water_script.call("depth_at", self, player.global_position)
	print("  the jump: from %.1f m, now at %.1f (%.2f m of water under)" % [top, player.global_position.y, depth])
	_check(swam, "off the jump spot into the pool: swimming")
	_check(depth > 1.5, "...in its deep water")
	await _frames(60)


func _wade() -> void:
	var river: Dictionary = {}
	for r in load("res://scripts/layout_water.gd").call("rivers"):
		if r["id"] == "veilwater":
			river = r
	_check(not river.is_empty(), "Veilwater is the layout's")
	if river.is_empty():
		return
	var pts: PackedVector2Array = river["pts"]
	var shallow := INF
	var deep := 0.0
	var dry := 0
	var n := 0
	var deep_at := Vector2.ZERO
	for k in pts.size() - 1:
		var mid := pts[k].lerp(pts[k + 1], 0.5)
		if mid.x < -16.0:  # (the pool and above it)
			continue
		if get_nodes_in_group("falls").any(func(f: Node3D) -> bool:
				var l: Vector3 = f.call("landing")
				return Vector2(l.x, l.z).distance_to(mid) < 2.5):
			continue  # (the deeper hollow a cascade has dug where it lands)
		var d: float = water_script.call("depth_at", self, Vector3(mid.x, _ground(mid.x, mid.y), mid.y))
		n += 1
		if d <= 0.05:
			dry += 1
			print("    dry at (%.1f, %.1f)" % [mid.x, mid.y])
			continue
		shallow = minf(shallow, d)
		if d > deep:
			deep = d
			deep_at = mid
	print("  Veilwater below the pool: %d samples, %.2f to %.2f m deep (deepest at %s), %d dry (cascade lips)" % [n, shallow, deep, deep_at, dry])
	_check(n > 20 and dry * 10 < n, "Veilwater has water all the way down from the pool")
	var swim := float(player.get("swim_depth"))
	_check(deep < swim, "...shallow enough to wade: never over %.2f m, where you'd swim (%.2f m)" % [swim, deep])


## From the middle of the pool, paddling (and jumping) any way you like, you get out onto dry land.
func _pool_ways_out() -> void:
	var mid := Vector2(-27.0, 36.0)
	var out := 0
	for a in 8:
		var d := Vector2.from_angle(a * TAU / 8.0)
		var from := mid + d * 2.0
		var to := mid + d * 20.0
		player.call("teleport", Vector3(from.x, 11.0, from.y), Vector3(to.x, 11.0, to.y))
		await _frames(20)
		Input.action_press("move_up")
		for i in 60 * 14:
			var at := Vector2(player.global_position.x, player.global_position.z)
			var to_go := to - at
			player.rotation.y = atan2(-to_go.x, -to_go.y)
			if i % 40 == 0:
				Input.action_press("jump")
			elif i % 40 == 6:
				Input.action_release("jump")
			await physics_frame
			if at.distance_to(mid) > 12.0 or at.distance_to(to) < 1.0:
				break
		Input.action_release("move_up")
		Input.action_release("jump")
		var at := Vector2(player.global_position.x, player.global_position.z)
		if not player.get("swimming") and at.distance_to(mid) > 9.0:
			out += 1
		else:
			print("    held in the pool heading %d°, at (%.1f, %.1f)" % [a * 45, at.x, at.y])
	_check(out == 8, "out of the pool every way you swim (%d of 8)" % out)


## From the gorge floor over the stepping stones and along the wet ledge into the Hollow, walking:
## never swimming (not even under the stream over the cave's roof).
func _walk_to_the_cave() -> void:
	var pts := PackedVector2Array([Vector2(-28, 25), Vector2(-32, 27.3), Vector2(-33.2, 29.4), Vector2(-33.75, 31.6),
			Vector2(-34.2, 33.6), Vector2(-35.4, 34.4), Vector2(-37.2, 35.6), Vector2(-44, 35.6), Vector2(-48.5, 35.0)])
	player.call("teleport", Vector3(pts[0].x, _ground(pts[0].x, pts[0].y) + 0.3, pts[0].y), Vector3(pts[1].x, 11.0, pts[1].y))
	await _frames(20)
	var swam := [false]
	var watch := func() -> void:
		if player.get("swimming"):
			swam[0] = true
	physics_frame.connect(watch)
	var got: bool = await _walk(pts, 40.0)
	physics_frame.disconnect(watch)
	_check(got, "from the gorge floor over the stones into the Hollow, on foot")
	_check(not swam[0], "...without swimming a stroke")


func _hollow() -> void:
	var cave: Node3D = null
	for n in root.find_children("*", "Node3D", true, false):
		if n.get_script() == hollow_script:
			cave = n
	_check(cave != null, "the Veiled Hollow is in the world")
	if cave == null:
		return
	var biome := root.get_node("Biome")
	_check(hollow_script.call("map_labels").is_empty(), "the Hollow isn't on the map before it's found")
	var m: Dictionary = cave.get("spec")["mouth"]
	var ledge := Vector3(float(m["x"]) + 2.4, float(m["ledge"]["top"]) + 0.2, float(m["z"]))
	player.call("teleport", ledge, ledge + Vector3.LEFT * 10.0)
	await _frames(10)
	var inside: bool = await _walk(PackedVector2Array([Vector2(ledge.x, ledge.z), Vector2(-44.0, 35.6), Vector2(-48.5, 35.0)]), 25.0)
	await _frames(60)
	print("  walked in to (%.1f, %.1f, %.1f), biome %s" % [player.global_position.x, player.global_position.y, player.global_position.z, biome.get("current")])
	_check(inside, "from the wet ledge you walk into the Hollow")
	_check(hollow_script.call("contains", player.global_position), "...and you're in it")
	_check(biome.get("current") == &"hollow", "...its own mood")
	_check(not hollow_script.call("map_labels").is_empty(), "...found: on the map now")


func _plug() -> void:
	var cave: Node3D = hollow_script.get("_live")
	if cave == null:
		return
	var tools := root.get_node("Tools")
	var first: int = cave.call("plug_tunnels")[0]
	var plug: Node = cave.call("plug", first)
	var stone := 0
	var kinds: PackedInt32Array = plug.call("_layer_ore", 0)
	for i in kinds.size():
		if kinds[i] == 0:
			stone = i
			break
	plug.call("_rate", [0, stone])
	tools.call("set_tier", &"pickaxe", 0)
	_check(not plug.call("can_gather"), "the first plug's ice bounces a stone pick")
	tools.call("set_tier", &"pickaxe", 1)
	_check(plug.call("can_gather"), "...a copper pick takes it")
	plug.call("dig_layers", int(plug.get("give_way_at")))
	await _frames(30)
	_check(cave.get("open")[first], "dug in: the ice gives way")
	_check(not is_instance_valid(plug) or not plug.is_inside_tree(), "...and the plug is gone")
	# the way on is open: nothing between this chamber and the next at chest height
	var space := player.get_world_3d().direct_space_state
	var a := Vector3(-50.0, 13.2, 35.2)
	var b := Vector3(-60.0, 13.4, 36.6)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1))
	_check(hit.is_empty(), "...the way through to the Melt Hall is clear%s" % ("" if hit.is_empty() else " (hit %s at %s)" % [hit["collider"].name, hit["position"]]))
	var saved: Dictionary = cave.call("to_dict")
	cave.call("from_dict", {})
	cave.call("from_dict", saved)
	_check(cave.get("open")[first], "...and stays open over a save")
	var second: Node = cave.call("plug", cave.call("plug_tunnels")[1])
	_check(second != null, "the second plug still holds")


func _moments() -> void:
	var spots: Node3D = null
	for n in root.find_children("Spots", "Node3D", true, false):
		spots = n
	_check(spots != null, "the valley's small moments are in the world")
	if spots == null:
		return
	var seats: Array[Node] = []
	for s in get_nodes_in_group("seat"):
		if spots.is_ancestor_of(s):
			seats.append(s)
	_check(seats.size() == 3, "three logs to sit on (%d)" % seats.size())
	var notes := spots.find_children("*", "LookObject", true, false)
	_check(notes.size() == 1 and String(notes[0].get("line")).contains("behind the falls"), "the camp's note points at the cave")
	if seats.is_empty():
		return
	var log_seat := seats[0] as Node3D
	player.call("teleport", log_seat.global_position + Vector3(1.5, 0.3, 0.0), log_seat.global_position)
	await _frames(10)
	player.call("sit", log_seat)
	await _frames(40)
	_check(player.get("seat") == log_seat, "the ford's log sits you down")
	_check(player.global_position.distance_to(log_seat.global_position) < 0.3, "...on it")
	player.call("stand")
	await _frames(20)
