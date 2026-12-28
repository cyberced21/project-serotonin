extends SceneTree
## Checks the days before the Lantern Festival (plans/ending.md, phase 4; scripts/autoload/festival.gd,
## festival_square.gd, festival_place.gd):
##   - it waits for the bell in the tower and all eight buildings mended, then is announced the next morning
##   - the square gets a bit more each morning, the third day stays till you come
##   - each job takes what you bring, no more than it wants, and shows it; none is needed
##   - nothing of it stands in a walkway, on a door, or in anything else; people sit at its tables
##   - the lantern strings hang over your head, dark; the board and the townsfolk have the news
##   - a save made on any of the days loads back to it
##   godot --headless --fixed-fps 60 --path . -s res://tools/test_festival.gd -- --map=valley --save-root=user://tmp
## (No game class names: an -s script compiles before the autoloads exist.)

const TOWN: Array[StringName] = [&"town_hall", &"tavern", &"baker_cottage", &"home", &"smithy", &"woodcutter", &"fisher", &"prospector_cottage"]

var _fails := 0
var _festival: Node
var _village: Node
var _day: Node
var _inventory: Node
var _player: Node3D
var _square: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.get_node("Worlds").call("play_fresh")
	while get_first_node_in_group("player") == null:
		await process_frame
	_festival = root.get_node("Festival")
	_village = root.get_node("Village")
	_day = root.get_node("DayNight")
	_inventory = root.get_node("Inventory")
	_player = get_first_node_in_group("player")
	_player.process_mode = Node.PROCESS_MODE_DISABLED
	_player.global_position = Vector3(89, 30, 4)
	_square = get_first_node_in_group("festival_square")
	_check(_square != null, "the valley's square can be dressed for it")
	await _starting()
	await _first()
	await _second()
	await _third()
	await _saving()
	print("test_festival: ", "PASS" if _fails == 0 else "FAIL (%d)" % _fails)
	quit(0 if _fails == 0 else 1)


func _check(ok: bool, what: String) -> void:
	print("  ok: " if ok else "  FAIL: ", what)
	if not ok:
		_fails += 1


## A night goes by.
func _morning() -> void:
	_day.set("time", 0.08)
	_day.set("_was_night", true)
	await process_frame
	_day.set("time", 0.2)
	for i in 40:
		await physics_frame


func _props() -> Dictionary:
	return _square.call("props")


func _starting() -> void:
	print("before it")
	await _morning()
	_check(_festival.get("day") == 0, "no festival in a faded town")
	for id in TOWN:
		if id != &"fisher":
			_village.call("set_tier", id, 2)
	await _morning()
	_check(_festival.get("day") == 0, "none without the bell")
	root.get_node("Projects").call("set_done", &"bell_cast", true)
	root.get_node("Projects").call("set_done", &"bell_hang", true)
	await _morning()
	_check(_festival.get("day") == 0, "none with a building still to mend")
	var text: String = root.get_node("Bell").call("next_text")
	_check(text.to_lower().contains("still to mend") and not text.contains("tavern"), "the board says which: %s" % text)
	_village.call("set_tier", &"fisher", 2)
	_check(_festival.get("day") == 0, "not the same day")
	_check(_props().is_empty() and (_square.get("strings") as Array).is_empty(), "nothing on the square yet")


func _first() -> void:
	print("the first morning")
	await _morning()
	_check(_festival.get("day") == 1, "announced the next morning")
	_check(_props().keys() == ["Grill", "Bread", "Bonfire"], "the grill, the bread table and the bonfire are out (%s)" % [_props().keys()])
	for i in 30:
		await physics_frame
	var strings: Array = _square.get("strings")
	_check(strings.size() >= 9, "the lantern strings are up (%d)" % strings.size())
	var lanterns := 0
	for s: Node in strings:
		lanterns += int(s.call("count"))
		var low := INF
		for i in 21:
			var p: Vector3 = s.call("at", i / 20.0)
			low = minf(low, p.y - float(_crowd().call("floor_at", Vector3(p.x, 0, p.z))))
		var span: float = (s.get("from") as Vector3).distance_to(s.get("to"))
		_check(low > 2.4 and span > 4.0 and span < 24.0, "%s: %.1f m long, %.1f m up at its lowest" % [s.name, span, low])
		_check(s.get("lit") == 0.0, "still dark")
	print("    %d lanterns" % lanterns)
	_stands_clear()
	for job: Array in [["Grill", &"fish", &"perch", 5, &"trout", 20, 8], ["Bread", &"wheat", &"wheat", 5, &"wheat", 20, 12], ["Bonfire", &"logs", &"wood", 11, &"oak", 50, 30]]:
		var place: Node = _props()[job[0]]
		_check(int(place.call("filled")) == 0 and _shown(place) == 0, "%s: empty (%s)" % [job[0], place.call("prompt")])
		place.call("interact")
		_check(int(_festival.call("amount", job[1])) == 0, "nothing to give, nothing given")
		_inventory.call("add", job[2], job[3])
		place.call("interact")
		_check(int(_festival.call("amount", job[1])) == job[3] and _shown(place) > 0, "%d given, and it shows (%s)" % [job[3], place.call("prompt")])
		_inventory.call("add", job[4], job[5])
		var had: int = (_inventory.get("items") as Dictionary)[job[4]]
		place.call("interact")
		var left: int = (_inventory.get("items") as Dictionary)[job[4]]
		_check(_festival.call("is_done", job[1]) and had - left == job[6] - job[3], "takes only what it still wants (%d)" % (had - left))
		_check(_shown(place) == (place.get("_pieces") as Array).size() and _shown(place) >= 3, "all of it there to see (%d pieces)" % _shown(place))
		place.call("interact")
		_check((_inventory.get("items") as Dictionary)[job[4]] == left, "and no more after that")
	_check(_festival.call("line_for", &"baker_cottage") != "" and _festival.call("line_for", &"baker_cottage") == "", "Rosa has her say, once a day")
	var cats: Array = root.get_node("Projects").call("categories")
	_check(cats.any(func(c: Dictionary) -> bool: return c["name"] == "The Lantern Festival"), "the board has its page")
	var board: Node = get_first_node_in_group("noticeboard")
	board.call("interact")
	await process_frame
	var panel: Node = get_first_node_in_group("noticeboard_panel")
	panel.call("show_category", &"bell")
	var words := ""
	for l: Label in panel.find_children("*", "Label", true, false):
		words += l.text + "\n"
	_check(words.contains("Day 1 of 3") and words.contains("✓  Fish for the grill"), "and it says how the jobs stand")
	panel.call("close")


func _second() -> void:
	print("the second")
	await _morning()
	_check(_festival.get("day") == 2 and _props().has("Table4") and not _props().has("Stage"), "the tables are out, the stage isn't")
	_stands_clear()
	_day.set("time", 0.45)
	for i in 60:
		await physics_frame
	_check(get_first_node_in_group("town_life").call("flags_out"), "flags too")
	var seats := (_crowd().get("spots") as Array).filter(func(s: Dictionary) -> bool:
		return s["seat"] != null and String((s["seat"] as Node).get_meta(&"table", &"")).begins_with("festival"))
	_check(seats.size() == 24, "24 seats people can take (%d)" % seats.size())
	_check((_festival.call("folk_lines") as Array).has(_crowd().call("line_for", _crowd().call("out")[0])), "the townsfolk talk of it")
	Engine.time_scale = 4.0
	var sat := 0
	for i in 60 * 45:
		await physics_frame
		if i % 60 == 0:
			sat = maxi(sat, seats.filter(func(s: Dictionary) -> bool: return s["by"] != null).size())
	Engine.time_scale = 1.0
	_check(sat > 0, "somebody's sat down (%d)" % sat)


func _third() -> void:
	print("the third")
	await _morning()
	_check(_festival.get("day") == 3 and _props().has("Stage"), "the stage is up")
	_stands_clear()
	await _morning()
	await _morning()
	_check(_festival.get("day") == 3, "and it waits for you")


func _saving() -> void:
	print("saving")
	for d in 4:
		_festival.call("set_day", d)
		var kept: Dictionary = JSON.parse_string(JSON.stringify(_festival.call("to_dict")))
		_festival.call("from_dict", {})
		_check(_festival.get("day") == 0 and _props().is_empty(), "another world: none of it")
		_festival.call("from_dict", kept)
		_check(_festival.get("day") == d and int(_festival.call("amount", &"logs")) == 30, "day %d comes back" % d)
		_check(_props().size() == [0, 3, 7, 8][d], "with its square (%d)" % _props().size())


func _crowd() -> Node:
	return get_first_node_in_group("town_crowd")


func _shown(place: Node) -> int:
	return (place.get("_pieces") as Array).filter(func(m: Node3D) -> bool: return m.visible).size()


## Every walkway leg near the square can be walked past it, and it doesn't stand in anything.
func _stands_clear() -> void:
	var paths: Node = get_first_node_in_group("village_paths")
	var g: Dictionary = paths.call("dump")
	var mine: Array[RID] = []
	for p: CollisionObject3D in _props().values():
		mine.append(p.get_rid())
	var space := _player.get_world_3d().direct_space_state
	var ball := SphereShape3D.new()
	ball.radius = 0.35
	var blocked := 0
	var legs := 0
	var pts: Dictionary = g["points"]
	for l: Array in g["links"]:
		var a := _flat(pts[l[0]])
		var b := _flat(pts[l[1]])
		if a.distance_to(Vector2(89, 4)) > 40.0 and b.distance_to(Vector2(89, 4)) > 40.0:
			continue
		legs += 1
		var n := ceili(a.distance_to(b) / 0.3)
		for i in n + 1:
			var at := a.lerp(b, float(i) / n)
			var q := PhysicsShapeQueryParameters3D.new()
			q.shape = ball
			q.transform.origin = Vector3(at.x, float(_crowd().call("floor_at", Vector3(at.x, 0, at.y))) + 0.7, at.y)
			q.collision_mask = 1
			var hits := space.intersect_shape(q, 8).filter(func(h: Dictionary) -> bool: return h["rid"] in mine)
			if not hits.is_empty():
				blocked += 1
				print("    %s in the way at %s" % [(hits[0]["collider"] as Node).name, at - Vector2(89, 4)])
				break
	_check(legs > 10 and blocked == 0, "the walkways are clear (%d legs)" % legs)
	for name: String in _props():
		var p: Node3D = _props()[name]
		var box := AABB()
		var first := true
		for m: MeshInstance3D in p.find_children("*", "MeshInstance3D", true, false):
			var b := p.global_transform.affine_inverse() * m.global_transform * m.get_aabb()
			box = b if first else box.merge(b)
			first = false
		var shape := BoxShape3D.new()
		shape.size = Vector3(box.size.x, 1.2, box.size.z)
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = shape
		q.transform = Transform3D(p.global_basis.orthonormalized(), p.global_transform * Vector3(box.get_center().x, 1.0, box.get_center().z))
		q.collision_mask = 1
		var hits := space.intersect_shape(q, 8).filter(func(h: Dictionary) -> bool: return not h["rid"] in mine and not (h["collider"] as Node).is_class("Terrain3D"))
		_check(hits.is_empty(), "%s has its own ground %s" % [name, hits.map(func(h: Dictionary) -> String: return str((h["collider"] as Node).get_path()))])


func _flat(p: Variant) -> Vector2:
	if p is Array:
		return Vector2(p[0], p[p.size() - 1])
	return p if p is Vector2 else Vector2(p.x, p.z)
