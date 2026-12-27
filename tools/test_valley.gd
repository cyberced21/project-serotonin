extends SceneTree
## Checks the long valley (plans/valley.md) in a fresh world on it: it's the map being played, its
## land is the finer one (a point every half metre) and has the valley's shape (the floor falling
## from the lake to the pass, the ridges either side, the gap in the west one), the village stands
## where the layout has it (every building on its own level ground, none overlapping, Hearthvale's
## left-out ones kept out), you start by the green, the side canyon is voxel ground with its ramp
## coming down from the gap, the lake has its water, and the Pinewood stand is on the east ridge.
## Prints how long the world took to come in.
##   godot --headless --path . -s res://tools/test_valley.gd -- --map=valley --save-root=user://tmp
## (No game class names: an -s script compiles before the autoloads exist.)

const GREEN := Vector2(175, 214)  # (the old town's square: tools/valley/old_town.py)
const OFF := Vector2(-86.0, -210.0)  # (tools/valley/make_layout.py: the design's frame to the world's)

var _fails := 0
var player: CharacterBody3D
var data: Object
var layout: Dictionary


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var maps: Script = load("res://scripts/maps.gd")  # (run with -- --map=valley: run_tests.py passes it)
	var t0 := Time.get_ticks_msec()
	var worlds := root.get_node("Worlds")
	worlds.call("play_fresh")
	await process_frame
	await process_frame
	while get_first_node_in_group("player") == null:
		await process_frame
	player = get_first_node_in_group("player") as CharacterBody3D
	while player.process_mode == Node.PROCESS_MODE_DISABLED and Time.get_ticks_msec() - t0 < 60000:
		await physics_frame
	print("valley in, player let go after %d ms" % (Time.get_ticks_msec() - t0))
	for i in 20:
		await physics_frame
	layout = maps.call("read_layout", "")
	var terrain: Node = get_first_node_in_group("terrain")
	data = terrain.get("data")
	_check(String(maps.call("current")) == "valley", "playing the valley")
	_check(is_equal_approx(float(terrain.get("vertex_spacing")), 0.5), "the land has a point every half metre (%s)" % terrain.get("vertex_spacing"))
	_land()
	_village()
	await _town()
	_canyon()
	await _water_and_wood()
	_finish()


func _h(local: Vector2) -> float:
	var p := local + OFF
	return float(data.call("get_height", Vector3(p.x, 0, p.y)))


func _land() -> void:
	var lake_end := _h(Vector2(150, 140))
	var green := _h(GREEN)
	var fields := _h(Vector2(120, 340))
	_check(lake_end > green and green > fields, "the floor falls from the lake to the pass (%.1f, %.1f, %.1f)" % [lake_end, green, fields])
	_check(absf(green - 3.0) < 0.6, "the green is at the village's height (%.2f)" % green)
	_check(_h(Vector2(84, 300)) > fields + 8.0, "the canyon ridge stands over the floor (%.1f)" % _h(Vector2(84, 300)))
	_check(_h(Vector2(84, 214)) < _h(Vector2(84, 300)) - 6.0, "with the gap cut through it by the village (%.1f)" % _h(Vector2(84, 214)))
	_check(_h(Vector2(266, 250)) > green + 15.0, "the wooded ridge is up the east side (%.1f)" % _h(Vector2(266, 250)))
	_check(_h(Vector2(64, 46)) > 30.0, "Frostpeak over the north end (%.1f)" % _h(Vector2(64, 46)))
	var pass_top := _h(Vector2(182, 446))
	_check(pass_top > fields + 5.0, "the pass is above the fields you look down on (%.1f)" % pass_top)


func _village() -> void:
	var main := current_scene
	var placed := 0
	var off_level := PackedStringArray()
	var pads: Array = []
	for a: Dictionary in layout.get("anchors", []):
		var path := String(a.get("node", "Village/" + String(a["id"])))  # (an added building's, as LayoutAnchors makes it)
		var n := main.get_node_or_null(NodePath(path)) as Node3D
		if n == null:
			_check(false, "anchor %s has its node %s" % [a["id"], path])
			continue
		var at := Vector2(float(a["at"][0]), float(a["at"][1]))
		if Vector2(n.global_position.x, n.global_position.z).distance_to(at) > 0.2 or not n.visible:
			_check(false, "%s stands where the layout has it (%s, not %s)" % [a["id"], at, n.global_position])
			continue
		placed += 1
		if a.has("pad"):
			var r := float(a["pad"]) * 0.6
			var lo := INF
			var hi := -INF
			for k in 8:
				var q := at + Vector2.from_angle(k * TAU / 8.0) * r
				var y := float(data.call("get_height", Vector3(q.x, 0, q.y)))
				lo = minf(lo, y)
				hi = maxf(hi, y)
			if hi - lo > (0.6 if a["id"] == "watermill" else 0.35):  # (the mill's wheel side is the river's bank)
				off_level.append("%s (%.2f m)" % [a["id"], hi - lo])
			pads.append([a["id"], at, float(a["pad"])])
	_check(placed == layout.get("anchors", []).size(), "every building and place is where the layout has it (%d)" % placed)
	_check(off_level.is_empty(), "each stands on level ground (%s)" % ", ".join(off_level))
	var overlaps := PackedStringArray()
	for i in pads.size():
		for j in range(i + 1, pads.size()):
			if pads[i][0] in ["pump"] or pads[j][0] in ["pump"]:
				continue
			if (pads[i][1] as Vector2).distance_to(pads[j][1]) < float(pads[i][2]) + float(pads[j][2]):
				overlaps.append("%s/%s" % [pads[i][0], pads[j][0]])
	_check(overlaps.is_empty(), "no two buildings' ground overlaps (%s)" % ", ".join(overlaps))
	for path in ["Places/ShepherdsHill", "Village/Fixtures/Dovecote", "Village/Fixtures/RuinedCottage", "Village/Fixtures/EmptyCottage4", "Village/Green/VillagePond"]:
		var n := main.get_node_or_null(path) as Node3D
		_check(n == null or not n.visible, "%s is left out" % path)
	var green := GREEN + OFF
	# the clock tower: the landmark on the green, standing from day one, over every roof
	var tower := main.get_node_or_null("Village/clock_tower") as Node3D
	_check(tower != null and tower.visible, "the clock tower stands in the village")
	if tower:
		var base := tower.global_position
		_check(Vector2(base.x, base.z).distance_to(green) < 30.0, "by the square (%.0f m off)" % Vector2(base.x, base.z).distance_to(green))
		var rise := _top(tower) - base.y
		var roof := -INF
		var tallest := ""
		for n: Node in get_nodes_in_group("building") + get_nodes_in_group("fixture"):
			if n != tower and n is Node3D and (n as Node3D).is_visible_in_tree():
				var r := _top(n) - (n as Node3D).global_position.y
				if r > roof:
					roof = r
					tallest = n.name
		_check(rise > 18.0 and rise > roof * 1.6, "it rises %.1f m, well over the tallest roof (%s, %.1f m)" % [rise, tallest, roof])
	var at := Vector2(player.global_position.x, player.global_position.z)
	_check(at.distance_to(green) < 25.0, "you start by the green (%.0f m off)" % at.distance_to(green))


## The old town (plans/old-town.md): rows of houses on level ground with nothing in them, faded till
## the building nearest them is bettered.
func _town() -> void:
	var houses := get_nodes_in_group("town_house")
	var hall: Node3D = null
	var rows: Array[Node3D] = []
	for h: Node3D in houses:
		if h.name == &"market_hall":
			hall = h
		else:
			rows.append(h)
	_check(rows.size() >= 20, "rows of houses line the square and the lanes (%d)" % rows.size())
	_check(hall != null and load("res://scripts/world_map.gd").in_market(Vector2(hall.global_position.x, hall.global_position.z)), "the market hall stands on the square")
	var uneven := PackedStringArray()
	for h in rows:
		var lo := INF
		var hi := -INF
		for c in [Vector2(-3, -3.8), Vector2(3, -3.8), Vector2(-3, 4.4), Vector2(3, 4.4)]:
			var q := h.global_transform * Vector3(c.x, 0, c.y)
			var y := float(data.call("get_height", q)) - h.global_position.y
			lo = minf(lo, y)
			hi = maxf(hi, y)
		if lo < -0.15 or hi > 0.25:
			uneven.append("%s (%.2f to %.2f m)" % [h.name, lo, hi])
	_check(uneven.is_empty(), "each stands flat on its ground (%s)" % ", ".join(uneven))
	var inside := PackedStringArray()
	var things: Array[Node] = [player]
	for g in ["prop", "seat", "building"]:
		things.append_array(get_nodes_in_group(g))
	var folk: Array[Node] = []
	for b in get_nodes_in_group("building"):
		if b.has_node("Villager"):
			folk.append(b.get_node("Villager"))
	_check(folk.size() >= 6, "the villagers live in it (%d)" % folk.size())
	things.append_array(folk)
	for b in get_nodes_in_group("building"):
		things.append_array(b.find_children("*", "Marker3D", true, false))
	for n: Node3D in things:
		if n.is_visible_in_tree():
			for h in rows:
				if h.call("covers", Vector2(n.global_position.x, n.global_position.z)):
					inside.append("%s in %s" % [n.name, h.name])
	_check(inside.is_empty(), "nothing stands inside them (%s)" % ", ".join(inside))
	_check(houses.all(func(h: Node) -> bool: return h.call("state") == 1), "all faded in a new world")
	var village := root.get_node("Village")
	var by_baker := rows.filter(func(h: Node) -> bool: return h.get("follows") == &"baker_cottage")
	_check(not by_baker.is_empty(), "some go by the bakery (%d)" % by_baker.size())
	village.call("set_tier", &"baker_cottage", 2)
	await process_frame
	_check(rows.all(func(h: Node) -> bool: return h.call("state") == (2 if h in by_baker else 1)), "bettering it mends them, and only them")
	village.call("set_tier", &"baker_cottage", 3)
	_check(by_baker.all(func(h: Node) -> bool: return h.call("state") == 3), "...and again")
	village.call("set_tier", &"baker_cottage", 1)
	var solid := by_baker.is_empty()
	if not solid:
		await physics_frame
		await physics_frame
		var h := by_baker[0] as Node3D
		var from := h.global_transform * Vector3(0, 1.5, 9)
		var hit := h.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, h.global_transform * Vector3(0, 1.5, 0), 1))
		solid = not hit.is_empty() and h.is_ancestor_of(hit["collider"])
	_check(solid, "you can't walk through one")
	# over the stream to the woodcutter: the deck's clear of the banks, and they walk on it
	var bridge: Node3D = null
	for b: Node3D in get_nodes_in_group("footbridge"):
		if b.name == &"Bridge_lane_east":
			bridge = b
	_check(bridge != null, "a bridge crosses to the woodcutter's")
	if bridge:
		var over := -INF
		for k in 21:
			var q: Vector3 = bridge.call("deck_at", k / 20.0)
			over = maxf(over, float(data.call("get_height", q)) - q.y)
		_check(over < 0.0, "no ground pokes through its deck (%.2f m)" % over)
		var mid: Vector3 = bridge.call("deck_at", 0.5)
		_check(absf(float(folk[0].call("_ground_height", mid)) - mid.y) < 0.1, "villagers cross on it, not under it")


func _canyon() -> void:
	var basin := current_scene.get_node_or_null("QuarryBasin") as Node3D
	_check(basin != null, "the side canyon is in the valley")
	if basin == null:
		return
	var gen: Object = basin.get("_gen")
	var mid := Vector2(38, 200) + OFF  # (its middle: the walls step in and out by several metres)
	_check(float(gen.call("height", mid.x, mid.y)) < -3.0, "its floor is down in the canyon (%.1f)" % float(gen.call("height", mid.x, mid.y)))
	# the walls' bays keep clear of the mesas: a way past each, 4 m of floor at least, east or west
	var floor_y := float(gen.get("FLOOR_Y"))
	var shut := PackedStringArray()
	for m: Vector4 in gen.get("MESAS"):
		var best := 0.0
		for dir in [-1.0, 1.0]:
			var run := 0.0
			var most := 0.0
			var x := m.z + 2.0
			while x < m.z + 40.0:
				var y := float(gen.call("height", m.x + dir * x, m.y))
				if y < floor_y + 1.5:
					run += 0.5
					most = maxf(most, run)
				elif run > 0.0:
					break
				x += 0.5
			best = maxf(best, most)
		if best < 4.0:
			shut.append("(%.0f, %.0f): %.1f m" % [m.x - OFF.x, m.y - OFF.y, best])
	_check(shut.is_empty(), "a way past every mesa (%s)" % ", ".join(shut))
	_check(is_nan(float(data.call("get_height", Vector3(mid.x, 0, mid.y)))), "with the land's hole over it")
	var ramp: Array = gen.get("RAMP")
	var top: Vector2 = ramp[0]
	var bottom: Vector2 = ramp[-1]
	var drop := float(gen.call("ramp_at", top.x, top.y).y) - float(gen.call("ramp_at", bottom.x, bottom.y).y)
	_check(drop > 5.0, "the ramp comes down from the gap to the floor (%.1f m)" % drop)
	var cave: Array = gen.get("BASIN_CAVE_FLOOR")
	_check(cave.size() > 3, "the cave runs into a mesa")
	# the marked seams (picked 2026-12-19): each shows on its wall as the ore it says, richer inside
	var faces: Array = gen.get("seam_faces")
	var seams: Array = gen.get("SEAMS")
	var bad := PackedStringArray()
	for i in faces.size():
		var rows: Array = faces[i]
		if rows.is_empty():
			bad.append("%d: no face found" % i)
			continue
		var a: Vector3 = rows[0][0]
		var b: Vector3 = rows[0][1]
		var near: Vector2 = gen.call("nearest_vein", a.lerp(b, 0.5))
		if near.x > 0.0 or int(near.y) != int(seams[i][1]):
			bad.append("%d: %s" % [i, near])
	_check(faces.size() == 8 and bad.is_empty(), "eight marked seams, each its ore on the wall (%s)" % ", ".join(bad))
	var lines: Dictionary = load("res://data/maps/valley/roads.gd").LINES
	var laid := []
	for id in [&"lookout_path", &"rim_walk_south", &"rim_walk_north", &"shoulder_path"]:
		if lines.has(id):
			laid.append(id)
	_check(laid.size() == 4, "the paths up the ridges are laid (%s)" % [laid])
	var benches := []
	for id in ["LookoutBench", "RimBenchSouth", "RimBenchNorth", "TarnBench"]:
		if current_scene.find_child(id, true, false):
			benches.append(id)
	_check(benches.size() == 4, "a bench at the end of each (%s)" % [benches])


func _water_and_wood() -> void:
	var lake: Dictionary = {}
	for s: Dictionary in layout.get("terrain", []):
		if s.get("id", "") == "lake":
			lake = s
	var c: Vector2 = load("res://scripts/world_map.gd").call("lake_center")
	var bed := float(data.call("get_height", Vector3(c.x, 0, c.y)))
	_check(bed < float(lake["level"]) - 2.0, "Stillwater's bed is under its water (%.1f under %.1f)" % [bed, float(lake["level"])])
	var trees := 0
	for n in get_nodes_in_group("forest_stand"):
		trees += int(n.call("size"))
	_check(trees > 1200 or get_nodes_in_group("forest_stand").is_empty(), "the Pinewood stand has its trees (%d)" % trees)
	# thicker toward its heart (plans/pinewood-alive.md): the mean gap to the nearest tree there and out by the edge
	for n in get_nodes_in_group("forest_stand"):
		if String(n.name) != "Forest":
			continue
		var spots: PackedVector3Array = n.get("spots")
		var heart_gap := _mean_gap(spots, Vector2(288, 240) + OFF, 20.0)
		var edge_gap := _mean_gap(spots, Vector2(240, 300) + OFF, 20.0)
		_check(heart_gap < edge_gap * 0.8, "it's thicker at its heart (%.1f m between trees) than at its edge (%.1f m)" % [heart_gap, edge_gap])
	# the forest floor carpeted (ferns, undergrowth, mushrooms, logs; flowers in the clearings)
	var ferns := 0
	var flowers := 0
	for n in current_scene.find_children("ForestFloor*", "", true, false):
		var count := 0
		for mi in n.find_children("*", "MultiMeshInstance3D", true, false):
			count += (mi as MultiMeshInstance3D).multimesh.instance_count
		var layers: Array = n.get("layers")
		var path := String((layers[0] as Resource).get("model").resource_path) if not layers.is_empty() else ""
		if path.contains("fern"):
			ferns += count
		elif path.contains("flowers"):
			flowers += count
	_check(ferns > 2000 and flowers > 50, "the forest floor is carpeted: %d ferns, %d flowers in the clearings" % [ferns, flowers])
	# the haven at the forest's heart, its brook running from it down to the river
	var haven := current_scene.get_node_or_null("Places/Haven") as Node3D
	var heart := Vector2(288, 240) + OFF
	_check(haven != null and Vector2(haven.global_position.x, haven.global_position.z).distance_to(heart) < 2.0,
			"the haven is at the Pinewood's heart (%s)" % (haven.global_position if haven else Vector3.ZERO))
	var wb: GDScript = load("res://scripts/water_body.gd")
	var dry := PackedStringArray()
	for p: Vector2 in [Vector2(272, 234), Vector2(255, 228.5), Vector2(240, 226.5), Vector2(226, 226), Vector2(216, 229)]:
		var q := p + OFF
		if float(wb.depth_at(self, Vector3(q.x, 0, q.y))) <= 0.05:
			dry.append(str(p))
	_check(dry.is_empty(), "its brook has water all the way down to the river (dry at %s)" % ", ".join(dry))
	# the oasis dressed: the great tree over the old oaks, the spring, flowers, butterflies, glow
	if haven:
		var great := haven.get_node_or_null("GreatTree") as Node3D
		var oak := haven.get_node_or_null("OldOak1") as Node3D
		var tall := great != null and oak != null and _top(great) - great.global_position.y > (_top(oak) - oak.global_position.y) * 1.8
		_check(tall, "a great old tree stands over the haven's old oaks (%.1f m to their %.1f)" % [_top(great) - great.global_position.y if great else 0.0, _top(oak) - oak.global_position.y if oak else 0.0])
		var caps := 0
		for kid in haven.get_children():
			if String(kid.name).begins_with("GlowCap"):
				caps += 1
		_check(haven.get_node_or_null("Spring") is Node3D and haven.find_child("Wildflowers*", false, false) != null
				and haven.get_node_or_null("Butterflies") != null and caps >= 10,
				"...a spring trickling into its pool, wildflowers, butterflies and glowing mushrooms (%d)" % caps)
		var ff := root.get_node("Fireflies")
		var dn := root.get_node("DayNight")  # (fireflies find their clusters once it's dark enough for them)
		var was: float = dn.get("time")
		dn.set("frozen", true)
		dn.set("time", load("res://scripts/villager_day.gd").call("time_at", 23.0))
		for i in 10:
			await process_frame
		var near := false
		for cl: Array in ff.get("_clusters"):
			if Vector2((cl[0] as Vector3).x, (cl[0] as Vector3).z).distance_to(heart) < 2.0:
				near = true
		_check(near, "...and its own fireflies after dark")
		dn.set("time", was)


## The mean distance from each tree within `r` m of `c` to its nearest neighbour (m).
func _mean_gap(spots: PackedVector3Array, c: Vector2, r: float) -> float:
	var near: Array[Vector2] = []
	for p in spots:
		var q := Vector2(p.x, p.z)
		if q.distance_to(c) < r + 6.0:
			near.append(q)
	var sum := 0.0
	var n := 0
	for a in near:
		if a.distance_to(c) >= r:
			continue
		var best := INF
		for b in near:
			if b != a:
				best = minf(best, a.distance_to(b))
		if best < INF:
			sum += best
			n += 1
	return sum / maxf(n, 1)


## The highest point of what `n` shows (its meshes' world boxes).
func _top(n: Node) -> float:
	var top := -INF
	for m: Node in n.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.is_visible_in_tree() and mi.mesh:
			top = maxf(top, (mi.global_transform * mi.get_aabb()).end.y)
	return top


func _check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		_fails += 1


func _finish() -> void:
	print("test_valley: %s" % ("all passed" if _fails == 0 else "%d FAILED" % _fails))
	quit(0 if _fails == 0 else 1)
