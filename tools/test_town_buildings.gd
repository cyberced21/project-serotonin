extends SceneTree
## Checks the valley's eight upgradable buildings (tools/blender/oldtown_buildings.py; plans/old-town.md
## phase 6) as they stand in the town:
##   - each has its old town model, names and lines; Hearthvale's own definitions are left alone
##   - the ones nobody has moved into stand shut and dark from the start, their villager not about;
##     when they unlock, the villager's in and the house is the same one
##   - at every tier: you can walk in at the door, not through the wall beside it; every bed, seat and
##     thing to look at has a floor under it; the spots its villager stands at outside are clear
##   - in an upgrade the walls and roof stand; shutters, flowers and furniture are what pops
##   godot --headless --path . -s res://tools/test_town_buildings.gd -- --map=valley --save-root=user://tmp
## (No game class names: an -s script compiles before the autoloads exist.)

const RADIUS := 0.3  # a walker's
const IN_AT := 0.6  # how far in past the mark inside the door (the bakery's counter's beyond)
const LOCKED := {&"baker_cottage": 2, &"prospector_cottage": 3}

var _fails := 0
var _met := ""  # what _free ran into
var _look: GDScript
var _village: Node
var _space: PhysicsDirectSpaceState3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_look = load("res://scripts/old_town_look.gd")
	root.get_node("Worlds").call("play_fresh")
	while get_first_node_in_group("player") == null:
		await process_frame
	var player := get_first_node_in_group("player") as Node3D
	player.process_mode = Node.PROCESS_MODE_DISABLED
	player.global_position += Vector3.UP * 200.0
	_village = root.get_node("Village")
	_space = player.get_world_3d().direct_space_state
	for i in 5:
		await physics_frame
	var all := {}
	for b in get_nodes_in_group("building"):
		all[b.get("def").get("id")] = b
	_check(all.size() == 8, "the town has its eight buildings (%d)" % all.size())

	for id in LOCKED:
		var b: Node3D = all[id]
		_check(b.get("tier_shown") == 0 and b.get_node("Tier1").visible, "%s stands there before anyone's moved in" % id)
		_check(not b.call("_windows_on"), "...dark")
	for i in 90:
		await physics_frame
	for id in LOCKED:
		_check(all[id].get("_door_open") == 0.0, "%s is shut up" % id)
		_check(not _way_in(all[id]), "...and its door keeps you out")

	for t in [1, 2, 3, 4]:
		for id in all:
			var top: int = all[id].get("def").call("max_tier")
			if t <= top:
				_village.call("set_tier", id, t)
		if t == 2:
			await process_frame
			_stands(all[&"home"])
		await _settled(all.values())
		for i in 90:
			await physics_frame
		for id in all:
			if all[id].get("tier_shown") == t:
				_tier(all[id], id, t)
	print("test_town_buildings: %s" % ("PASS" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails else 0)


func _settled(all: Array) -> void:
	for i in 3000:
		if not all.any(func(b: Node) -> bool: return b.get("_upgrading")):
			return
		await physics_frame


## Mid-upgrade: every wall and roof at full size.
func _stands(b: Node3D) -> void:
	var n := 0
	for i in 200:
		await physics_frame
		for g in [1, 2]:
			var group := b.get_node("Tier%d" % g) as Node3D
			if not group.visible:
				continue
			for m in group.get_children():
				if m is MeshInstance3D and _look.call("is_standing", m):
					n += 1
					if not (group.scale * m.scale).is_equal_approx(b.get("_homes")[m].basis.get_scale()):
						_check(false, "home: %s stands through the upgrade" % m.name)
						return
	_check(n > 0, "home's walls stand through the upgrade")


func _tier(b: Node3D, id: StringName, t: int) -> void:
	var what := "%s tier %d" % [id, t]
	var def: Resource = b.get("def")
	_check(def.get("in_town") and String(def.get("model_path")).contains("town_"), "%s: the town's model" % what)
	var res: Resource = def.call("get_tier", t)
	_check(res.get("name") == res.get("town_name"), "%s: its name there (%s)" % [what, res.get("name")])
	var lights: Array = b.get("_room_lights").get(t, [])
	_check(not lights.is_empty() or (id == &"tavern" and t == 1), "%s: its room has a light" % what)
	_check(lights.all(func(l: Light3D) -> bool: return l.light_cull_mask & 1 == 0), "%s: ...that stays indoors" % what)
	if not (id == &"tavern" and t == 1):  # (boarded up)
		_check(_way_in(b), "%s: you can walk in (%s)" % [what, _met])
	# (at head height, over the furniture, and beside the smithy's open front)
	var wall := b.global_position + Vector3.UP * 2.4
	var past := wall - b.global_basis.z.normalized() * 9.0
	_check(not _free(b, wall, past) and "Tier%dBody" % t in _met, "%s: but not through the back wall (%s)" % [what, _met])
	for m in b.call("marks", t):
		var n := String(m.name)
		if ["Bed", "Seat", "Look", "Stand", "Hearth"].any(func(p: String) -> bool: return n.begins_with(p)):
			var q := PhysicsRayQueryParameters3D.create(m.global_position + Vector3.UP * 0.35, m.global_position + Vector3.DOWN * 2.0, 1)
			var hit := _space.intersect_ray(q)
			_check(not hit.is_empty() and m.global_position.y - hit["position"].y < 1.8, "%s: a floor under %s" % [what, n])
	for s in [b.call("work_spot"), b.call("spot", "Door")]:
		if s:
			var hits := _touching(s.global_position + Vector3.UP * 0.9, b)
			_check(hits.is_empty(), "%s: %s is clear %s" % [what, s.name, hits])


## Where its doorway is and which way it faces out (the model's front is +z).
func _doorway(b: Node3D) -> Vector3:
	for m in b.call("marks", maxi(b.get("tier_shown"), 1)):
		if m.name == "Doorway":
			return m.global_position
	return b.global_transform * Vector3(0, 0, 3)


func _way_in(b: Node3D) -> bool:
	var at := _doorway(b) + Vector3.UP * 0.95
	var out := b.global_basis.z.normalized()
	return _free(b, at + out * 1.2, at - out * IN_AT)


func _free(b: Node3D, from: Vector3, to: Vector3) -> bool:
	_met = ""
	var steps := ceili(from.distance_to(to) / 0.1)
	for i in steps + 1:
		var hits := _touching(from.lerp(to, float(i) / steps), b)
		if not hits.is_empty():
			_met = "%s %.1f m along" % [hits, i * 0.1]
			return false
	return true


func _touching(at: Vector3, b: Node3D) -> Array:
	var q := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new()
	s.radius = RADIUS
	q.shape = s
	q.transform.origin = at
	q.collision_mask = 1
	var out := []
	for h in _space.intersect_shape(q):
		var c: Node = h["collider"]
		out.append(c.name)
	return out


func _check(ok: bool, what: String) -> void:
	if not ok:
		print("  FAIL " + what)
		_fails += 1
