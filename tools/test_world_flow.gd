extends SceneTree
## Checks that the map's water and paths make sense as a place (plans/world-flow.md, "Rules"), in a
## fresh world on it:
##   WATER  every stream starts in other water, or at snowmelt (its layout `source`: "snow", up in the
##          snow); it ends in other water or off the map; it never climbs; it meets still water at
##          that water's height; it has water in it the whole way. Every pond has water in and out.
##   PATHS  no road or path is under water except beneath a bridge or stepping stones, and none tilts
##          more than TILT degrees from side to side for more than TILT_SHARE of its length.
##   godot --headless --path . -s res://tools/test_world_flow.gd -- --map=valley --save-root=user://tmp
## (No game class names: an -s script compiles before the autoloads exist.)

const TILT := 5.0
const TILT_SHARE := 0.05
const SNOW := 38.0
const NEAR := 2.0

var _fails := 0
var _data: Object
var _water: GDScript
var _lw: GDScript


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.get_node("Worlds").call("play_fresh")
	await process_frame
	while get_first_node_in_group("player") == null:
		await process_frame
	for i in 240:
		await physics_frame
	_data = get_first_node_in_group("terrain").get("data")
	_water = load("res://scripts/water_body.gd")
	_lw = load("res://scripts/layout_water.gd")
	_streams()
	_paths()
	print("test_world_flow: %s" % ("all passed" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails else 0)


func _check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	if not ok:
		_fails += 1


func _h(p: Vector2) -> float:
	return float(_data.call("get_height", Vector3(p.x, 0.0, p.y)))


func _streams() -> void:
	var maps: GDScript = load("res://scripts/maps.gd")
	var lo: Vector2 = maps.call("origin")
	var hi: Vector2 = lo + Vector2(maps.call("size"))
	var rivers: Array = _lw.call("rivers")
	var ponds: Array = _lw.call("ponds")
	var fed := {}
	var drained := {}
	for r: Dictionary in rivers:
		var id := String(r["id"])
		var pts: PackedVector2Array = r["pts"]
		var lv: PackedFloat32Array = r["levels_pts"]
		var start := _meets(r, pts[0], rivers, ponds)
		var end := _meets(r, pts[-1], rivers, ponds)
		var snow: bool = r.get("source", "") == "snow" and _h(pts[0]) > SNOW
		_check(snow or not start.is_empty(), "%s starts somewhere (%s)" % [id, "snowmelt" if snow else start.get("id", "nothing there")])
		if not start.is_empty():
			drained[start["id"]] = true
			_check(absf(float(start["level"]) - lv[0]) < 0.25, "%s leaves %s at its height (%.2f, %.2f)" % [id, start["id"], lv[0], start["level"]])
		var q := pts[-1]
		var off := minf(minf(q.x - lo.x, hi.x - q.x), minf(q.y - lo.y, hi.y - q.y)) < 3.0
		_check(off or not end.is_empty(), "%s ends somewhere (%s)" % [id, "off the map" if off else end.get("id", "nothing there")])
		if not end.is_empty():
			fed[end["id"]] = true
			_check(absf(float(end["level"]) - lv[-1]) < 0.25, "%s runs into %s at its height (%.2f, %.2f)" % [id, end["id"], lv[-1], end["level"]])
		for p: Dictionary in ponds:  # (one it runs right through: in one side, out the other)
			for k in range(1, pts.size() - 1):
				if p["id"] not in [start.get("id", ""), end.get("id", "")] and float(_lw.call("shore_distance", p, pts[k])) < -1.0:
					fed[p["id"]] = true
					drained[p["id"]] = true
					break
		var climbs := false
		var dry := PackedStringArray()
		var drops: PackedInt32Array = r["drops"]
		for k in pts.size():
			climbs = climbs or (k > 0 and lv[k] > lv[k - 1] + 0.001)
			var by_drop := false
			for d in drops:
				by_drop = by_drop or absi(k - d) <= 2
			var g := _h(pts[k])
			if not by_drop and not is_nan(g) and g > lv[k] - 0.1:
				dry.append("(%.0f, %.0f)" % [pts[k].x, pts[k].y])
		_check(not climbs, "%s never climbs" % id)
		_steps_join(id)
		_check(dry.is_empty(), "%s has water all the way (dry: %d m, %s)" % [id, dry.size(), ", ".join(dry.slice(0, 4))])
	for p: Dictionary in ponds:
		_check(fed.has(p["id"]), "%s has water running in" % p["id"])
		_check(drained.has(p["id"]), "%s has water running out" % p["id"])


## At each step of stream `id`, the falling water lands on the water below, whose surface starts at
## the step's point: no bare bed between.
func _steps_join(id: String) -> void:
	var land := get_first_node_in_group("terrain")
	for n: Node in get_nodes_in_group("river"):
		if String(n.name).to_lower() != id.replace("_", "").to_lower():
			continue
		var pts: PackedVector2Array = load("res://scripts/world_map.gd").call("spline", Array(n.get("points")), false)
		for d: int in n.get("drops"):
			var drop: float = n.call("level_at", d - 1) - n.call("level_at", d)
			var lip: Vector2 = n.call("lip_at", pts, d, land)
			var gap := lip.distance_to(pts[d]) - float(load("res://scripts/falls.gd").call("reach_for", drop))
			_check(gap <= 0.0, "%s's step at %s lands on the water below (%.2f m short)" % [id, pts[d] + Vector2(86, 210), maxf(gap, 0.0)])


## The other water at `at`: a pond of the layout, another stream, or a WaterBody placed by hand (a
## spring's pool): {id, level}, or {}.
func _meets(me: Dictionary, at: Vector2, rivers: Array, ponds: Array) -> Dictionary:
	for p: Dictionary in ponds:
		if float(_lw.call("shore_distance", p, at)) <= 0.5:
			return {"id": p["id"], "level": _lw.call("level_of", p)}
	for r: Dictionary in rivers:
		if r["id"] == me["id"]:
			continue
		var pts: PackedVector2Array = r["pts"]
		for k in pts.size():
			if pts[k].distance_to(at) < float(r["half"]) + 0.5:
				return {"id": r["id"], "level": r["levels_pts"][k]}
	for w: Node3D in get_nodes_in_group("water"):
		if w.get_parent().is_in_group("river") or not w.is_visible_in_tree():
			continue
		var box := (w.get_node("Volume") as CollisionShape3D).shape as BoxShape3D
		var local := w.to_local(Vector3(at.x, w.global_position.y, at.y))
		if absf(local.x) < box.size.x * 0.5 + NEAR * 0.5 and absf(local.z) < box.size.z * 0.5 + NEAR * 0.5:
			return {"id": String(w.name), "level": w.get("surface_height")}
	return {}


func _paths() -> void:
	var world: GDScript = load("res://scripts/world_map.gd")
	var spans: Array = []  # (each crossing's two ends, on the ground)
	for n in root.find_children("Bridge_*", "", true, false):
		var a: Vector3 = n.get("from")
		var b: Vector3 = n.get("to")
		spans.append([Vector2(a.x, a.z), Vector2(b.x, b.z)])
	for r: Dictionary in world.call("roads"):
		var pts: PackedVector2Array = r["pts"]
		var half := float(r["half_width"]) * 0.8
		var wet := 0
		var tilted := 0
		var most := 0.0
		var worst := 0.0
		var where := Vector2.ZERO
		for i in pts.size():
			var p := pts[i]
			var over := false
			for s: Array in spans:
				over = over or Geometry2D.get_closest_point_to_segment(p, s[0], s[1]).distance_to(p) < 2.0
			if over:
				continue
			var y := _h(p)
			var d := float(_water.call("depth_at", self, Vector3(p.x, y, p.y)))
			if d > 0.05:
				wet += 1
				if d > most:
					most = d
					where = p
			var t := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
			var side := Vector2(-t.y, t.x) * half
			var tilt := rad_to_deg(atan2(absf(_h(p + side) - _h(p - side)), half * 2.0))
			if tilt > TILT:
				tilted += 1
			worst = maxf(worst, tilt)
		_check(wet == 0, "%s keeps out of the water (%d m under, %.2f m deep at %s)" % [r["id"], wet, most, where])
		_check(tilted <= ceili(pts.size() * TILT_SHARE), "%s is level across (%d of %d m tilted, %.0f degrees at worst)" % [r["id"], tilted, pts.size(), worst])
