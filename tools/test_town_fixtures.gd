extends SceneTree
## Checks the valley's barns, stores, chapel, clock tower, props and market stalls in the old town's
## style (tools/blender/oldtown_fixtures.py; plans/old-town.md phase 7):
##   - each wears its town model; one with no project goes by the building nearest it (the clock tower
##     by the town hall), one with a project by the project; only the state shown is solid, with seats
##   - you can walk in at the open ones' doors and the closed rooms are lit
##   - the props wear theirs, the lamps still have their glow, the terrace its seats
##   - no stalls in the faded town, eight in the restored one, none of them in the hall's piers
##   godot --headless --path . -s res://tools/test_town_fixtures.gd -- --map=valley --save-root=user://tmp
## (No game class names: an -s script compiles before the autoloads exist.)

const RADIUS := 0.3  # a walker's
const FOLLOW := ["Chapel", "Stable", "Storehouse", "CartShed", "Washhouse", "OreStore", "Woodshed", "TimberYard", "Pump"]
const WALK_IN := ["Barn", "Chapel", "Stable", "Storehouse", "Washhouse"]

var _fails := 0
var _village: Node
var _projects: Node
var _space: PhysicsDirectSpaceState3D
var _hit := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.get_node("Worlds").call("play_fresh")
	while get_first_node_in_group("player") == null:
		await process_frame
	var player := get_first_node_in_group("player") as Node3D
	player.process_mode = Node.PROCESS_MODE_DISABLED
	player.global_position += Vector3.UP * 200.0
	_village = root.get_node("Village")
	_projects = root.get_node("Projects")
	_space = player.get_world_3d().direct_space_state
	for i in 5:
		await physics_frame
	var main := current_scene
	var fixtures := {}
	for n in FOLLOW + ["Barn", "Granary", "EmptyCottage"]:
		fixtures[n] = main.get_node_or_null("Village/Fixtures/" + n)
	fixtures["ClockTower"] = main.get_node_or_null("Village/clock_tower")
	var rows: Node = get_first_node_in_group("village_decor").get_node_or_null("MarketRows")
	_check(rows != null and (rows.call("stalls") as Array).is_empty(), "the faded town's market has no stalls")
	for n in fixtures:
		var f: Node3D = fixtures[n]
		_check(f != null, "%s stands in the valley" % n)
		if f == null:
			continue
		_check(String(f.get("model").resource_path).contains("/town_fx_"), "%s wears the town's model" % n)
		_check(f.call("state") == 1, "%s is faded at first" % n)
	_check(fixtures["ClockTower"].get("follows") == &"town_hall", "the clock tower goes by the town hall")
	_rooms(fixtures, "faded")
	for t in [2, 3]:
		for b in get_nodes_in_group("building"):
			_village.call("set_tier", b.get("def").get("id"), t)
		for i in 60:
			await physics_frame
		for n in FOLLOW + ["ClockTower"]:
			var top: Array = fixtures[n].get("_has")
			_check(fixtures[n].call("state") == mini(t, top[-1]), "%s follows to its state %d" % [n, t])
		_check(fixtures["Barn"].call("state") == 1, "the barn waits for its project")
	_check((rows.call("stalls") as Array).size() == 8, "all eight stalls are open in the restored town (%d)" % (rows.call("stalls") as Array).size())
	for p in _projects.call("all"):
		_projects.call("set_done", p["id"], true)
	for id in [&"deco_baskets", &"deco_weathervane", &"deco_cart"]:  # (the trader's, not on the board)
		_projects.call("set_done", id, true)
	for i in 60:
		await physics_frame
	for n in ["Barn", "Granary", "EmptyCottage"]:
		_check(fixtures[n].call("state") == 2, "%s is put right by its project" % n)
	_rooms(fixtures, "restored")
	for n in fixtures:
		_one_state(fixtures[n], n)
	_props()
	_stalls(rows)
	print("test_town_fixtures: %s" % ("PASS" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails else 0)


func _rooms(fixtures: Dictionary, when: String) -> void:
	for n in WALK_IN:
		var f: Node3D = fixtures[n]
		var door := f.get_node("State%d" % f.call("state")).get_node_or_null("Doorway") as Node3D
		_check(door != null, "%s, %s: has its doorway" % [n, when])
		if door == null:
			continue
		var into := door.global_basis.z  # (its front, the way in)
		var clear := true
		for i in 9:
			clear = clear and _free(door.global_position + into * (0.6 - i * 0.35))
		_check(clear, "%s, %s: you can walk in at the door%s" % [n, when, "" if clear else " (%s)" % _hit])
		_check((f.get("_lights") as Dictionary).has(f.call("state")), "%s, %s: its room is lit" % [n, when])


func _one_state(f: Node3D, n: String) -> void:
	var on: int = f.call("state")
	var states: Dictionary = f.get("_states")
	for t in states:
		_check(states[t].visible == (t == on), "%s: state %d %s" % [n, t, "shows" if t == on else "is hidden"])
		for m in states[t].get_children():
			if m is Marker3D and String(m.name).begins_with("Seat"):
				_check(m.is_in_group("seat") == (t == on), "%s: %s of state %d is a seat only while it shows" % [n, m.name, t])
		for s in f.get_node("State%dBody" % t).get_children():
			if (s as CollisionShape3D).disabled == (t == on):
				_check(false, "%s: state %d's walls" % [n, t])
				break


func _props() -> void:
	var worn := {}
	var glows := 0
	for p in get_nodes_in_group("prop"):
		var path := String(p.get("model").resource_path)
		if path.begins_with("res://models/village/"):
			worn[path.get_file().get_basename()] = true
		if path.contains("town_prop_lamp_post"):
			var lamp := (p as Node).find_child("Lamp*", true, false)
			glows += 1 if lamp is MeshInstance3D else 0
			if lamp == null:
				_check(false, "%s has its lamp" % p.name)
	for want in ["bench", "planter", "well", "fountain", "lamp_post", "noticeboard", "terrace", "market_stall", "barrel", "crates", "flower_basket"]:
		_check(worn.has("town_prop_" + want), "the %s is the town's" % want)
		_check(not worn.has(want), "...and no old %s is left" % want)
	_check(glows > 0, "the lamp posts have their lamps (%d)" % glows)
	var decor := get_first_node_in_group("village_decor")
	var terrace: Array = decor.call("props_of", &"terrace")
	_check(terrace.size() == 1 and (terrace[0] as Node).find_child("Seat4*", true, false) != null, "Rosa's terrace has its seats")


## Every stall stands clear: nothing solid but the ground, its hall's floor and itself in its box.
func _stalls(rows: Node) -> void:
	for s: Node3D in rows.call("stalls"):
		var bounds := AABB()
		for m: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false):
			var own := s.global_transform.affine_inverse() * m.global_transform * m.get_aabb()
			bounds = own if bounds.size == Vector3.ZERO else bounds.merge(own)
		var q := PhysicsShapeQueryParameters3D.new()
		var box := BoxShape3D.new()
		box.size = bounds.size - Vector3(0.05, 0.5, 0.05)
		q.shape = box
		q.transform = Transform3D(s.global_basis, s.global_transform * bounds.get_center()).translated(Vector3.UP * 0.2)
		q.collision_mask = 1
		q.exclude = [(s as CollisionObject3D).get_rid()]
		var met := _space.intersect_shape(q)
		_check(met.is_empty(), "%s stands clear%s" % [s.name, "" if met.is_empty() else " (%s)" % (met[0]["collider"] as Node).get_path()])


func _free(at: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var c := CapsuleShape3D.new()
	c.radius = RADIUS
	c.height = 1.4
	q.shape = c
	q.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 1.05)
	q.collision_mask = 1
	var met := _space.intersect_shape(q)
	if not met.is_empty():
		_hit = String((met[0]["collider"] as Node).get_path())
	return met.is_empty()


func _check(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
		print("FAIL: ", what)
	else:
		print("ok: ", what)
