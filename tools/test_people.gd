extends SceneTree
## Checks the village people (tools/blender/people_kit.py, plans/old-town.md phase 4) on the clips
## they share: everyone rests at the same pose, every trade has its clip and its tools, feet stay on
## the ground and don't slide, hammers come down on the anvil and mugs reach mouths, faces can blink
## and talk, and nobody is over their triangle budget.
##   godot --headless --path . -s res://tools/test_people.gd -- --save-root=user://tool_people
## (No game class names: an -s script compiles before the autoloads exist.)

const DIR := "res://models/people/"
const PEOPLE := ["greta", "rosa", "bram", "hartwell", "ollie", "edda", "maud", "rowan"]
const BUDGET := 33000
const HEIGHT := {"greta": 1.79, "rosa": 1.58, "bram": 2.0, "hartwell": 1.95, "ollie": 1.95, "edda": 1.65, "maud": 1.7, "rowan": 1.75}  # (hats and all)
const STANDING := ["idle", "talk", "hammer", "chop", "knead", "stoke", "fish", "saw", "sweep", "wipe", "grind", "sort", "orate", "fiddle", "drink", "fold_arms", "offer", "staff_idle"]

var _fails := 0
var _rests := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for who: String in PEOPLE:
		await _person(who)
	var villager: Script = load("res://scripts/villager.gd")
	var consts := villager.get_script_constant_map()
	var works: Dictionary = consts["Work"]
	for w: String in works:
		_check(consts["WORK_CLIPS"].has(works[w]), "the trade %s has a clip" % w)
	print("test_people: ", "PASS" if _fails == 0 else "FAIL (%d)" % _fails)
	quit(0 if _fails == 0 else 1)


func _person(who: String) -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var model: Node3D = (load(DIR + who + ".glb") as PackedScene).instantiate()
	holder.add_child(model)
	var body: Node = load("res://scripts/person_body.gd").call("of", model)
	_check(body != null, who + " has a skeleton")
	await process_frame
	var s: Skeleton3D = body.get("skeleton")
	var anim: AnimationPlayer = body.get_node("Clips")
	anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL

	var tris := 0
	var top := 0.0
	for m: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false):
		if m.get_parent() != s:
			continue
		top = maxf(top, m.get_aabb().end.y)
		for i in m.mesh.get_surface_count():
			var a := m.mesh.surface_get_arrays(i)
			tris += (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			_check((m.mesh.surface_get_material(i) as BaseMaterial3D).albedo_texture != null, "%s's %s is painted" % [who, m.name])
		if m.name != &"Eyes":
			for shape in ["blink", "talk", "smile"]:
				_check(m.find_blend_shape_by_name(shape) >= 0, "%s's %s can %s" % [who, m.name, shape])
	_check(tris <= BUDGET, "%s is within budget (%d triangles)" % [who, tris])
	_check(absf(top - HEIGHT[who]) < 0.15, "%s is the right height (%.2f m)" % [who, top])
	print("PERSON %s: %d triangles, %.2f m" % [who, tris, top])

	for b in s.get_bone_count():
		var n := s.get_bone_name(b)
		var q := s.get_bone_global_rest(b).basis.get_rotation_quaternion()
		if _rests.has(n):
			_check((_rests[n] as Quaternion).angle_to(q) < 0.02, "%s's %s rests as everyone's (%.3f)" % [who, n, (_rests[n] as Quaternion).angle_to(q)])
		_rests[n] = q
	var clip := anim.get_animation("walk")
	for t in clip.get_track_count():
		var path := clip.track_get_path(t)
		_check(model.get_node_or_null(NodePath(path.get_concatenated_names())) == s and s.find_bone(path.get_concatenated_subnames()) >= 0, "%s has the clips' %s" % [who, path])

	var rest := minf(s.get_bone_global_rest(s.find_bone("ball_l")).origin.y, s.get_bone_global_rest(s.find_bone("ball_r")).origin.y)
	for c: String in STANDING:
		var low := INF
		for i in 12:
			_at(body, anim, s, c, i / 12.0)
			for b in ["ball_l", "ball_r"]:
				low = minf(low, s.get_bone_global_pose(s.find_bone(b)).origin.y - rest)
			_check(absf(low) < 0.08, "%s's feet are on the ground doing %s (%.3f m off)" % [who, c, low], i < 11)
	var tools: Dictionary = body.get_script().get_script_constant_map()["HELD"]
	for c: StringName in tools:
		_at(body, anim, s, c, 0.0)
		for t: StringName in tools[c]:
			_check(body.call("holding", t), "%s holds the %s for %s" % [who, t, c])
	_at(body, anim, s, "idle", 0.0)
	_check(not body.call("holding", &"hammer"), who + " puts the hammer down again")

	for gait: StringName in [&"walk", &"stroll", &"brisk", &"staff_walk", &"staff_brisk"]:
		_slide(who, body, anim, s, gait)

	# the blow: high at .55, on the anvil at .76
	var tall: float = s.motion_scale
	_at(body, anim, s, "hammer", 0.56)
	var up := _tool(body, &"hammer").y
	_at(body, anim, s, "hammer", 0.77)
	var down := _tool(body, &"hammer").y
	_check(up > down + 0.4, "%s swings the hammer (%.2f to %.2f m)" % [who, up, down])
	print("  hammer %.2f -> %.2f m (x%.2f)" % [up, down, tall])
	var mug: Array[StringName] = [&"mug"]
	body.call("also_hold", mug)
	for c in ["drink", "sit_drink"]:
		_at(body, anim, s, c, 0.45)
		var head := s.get_bone_global_pose(s.find_bone("head"))
		var from: Vector3 = _tool(body, &"mug") - head.origin
		print("  %s: mug from the head's root %s" % [c, from])
		_check(from.length() < 0.30 * tall + 0.05, "%s's mug reaches their mouth in %s (%.2f m)" % [who, c, from.length()])
	if who == "rowan":  # his crook stands on the ground, and lifts between steps
		for c: StringName in [&"staff_idle", &"staff_walk", &"staff_brisk"]:
			var low := INF
			var high := -INF
			for i in 24:
				_at(body, anim, s, c, i / 24.0)
				var tip := _crook(body)
				low = minf(low, tip)
				high = maxf(high, tip)
			print("  crook's foot in %s: %.2f to %.2f m" % [c, low, high])
			_check(absf(low) < 0.07 and (c == &"staff_idle" or high > low + 0.05), "Rowan's crook meets the ground in %s" % c)
	holder.free()


## Poses them at `at` (0..1) through a clip, with no blending.
func _at(body: Node, anim: AnimationPlayer, s: Skeleton3D, c: StringName, at: float) -> void:
	body.call("play", c, 1.0, 0.0)
	anim.seek(at * anim.get_animation(c).length, true)
	s.force_update_all_bone_transforms()


## The middle of what they hold, in the world.
func _tool(body: Node, what: StringName) -> Vector3:
	var m: MeshInstance3D = body.get("_held")[what]
	var s: Skeleton3D = body.get("skeleton")
	var bone := s.find_bone((m.get_parent() as BoneAttachment3D).bone_name)
	var box := m.get_aabb()
	var on := s.global_transform * s.get_bone_global_pose(bone) * m.transform
	if what == &"hammer":  # (its head)
		return on * Vector3(box.end.x if absf(box.end.x) > absf(box.position.x) else box.position.x, box.get_center().y, box.get_center().z)
	return on * box.get_center()


## How high the foot of the crook is.
func _crook(body: Node) -> float:
	var m: MeshInstance3D = body.get("_held")[&"staff"]
	var s: Skeleton3D = body.get("skeleton")
	var on := s.global_transform * s.get_bone_global_pose(s.find_bone("hand_r")) * m.transform
	var box := m.get_aabb()
	return minf((on * Vector3(box.position.x, 0, 0)).y, (on * Vector3(box.end.x, 0, 0)).y)


## Feet that are down should go back exactly as fast as the walk goes forward.
func _slide(who: String, body: Node, anim: AnimationPlayer, s: Skeleton3D, gait: StringName) -> void:
	var speed := 2.6 if String(gait).ends_with("brisk") else 1.3
	body.call("play", gait, 1.0, 0.0)
	body.call("walk", speed, &"stroll" if gait == &"stroll" else &"staff_walk" if String(gait).begins_with("staff") else &"walk")
	_check(body.get("clip") == gait, "%s goes over to the %s at %.1f m/s" % [who, gait, speed])
	var length := anim.get_animation(gait).length
	var rate := anim.speed_scale
	var off: Array[float] = []
	for b in ["ball_l", "ball_r"]:
		var bone := s.find_bone(b)
		var feet: Array[Vector3] = []
		for i in 48:
			_seek(anim, s, i / 48.0 * length)
			feet.append(s.get_bone_global_pose(bone).origin)
		var low := INF
		for f in feet:
			low = minf(low, f.y)
		for i in 48:
			if feet[i].y < low + 0.035:
				var back := -(feet[(i + 1) % 48].z - feet[i - 1].z) / (2.0 * length / 48.0) * rate
				off.append(absf(back - speed) / speed)
	off.sort()
	_check(off[off.size() / 2] < 0.15, "%s's feet don't slide in the %s (%.0f %% off)" % [who, gait, off[off.size() / 2] * 100.0])


func _seek(anim: AnimationPlayer, s: Skeleton3D, t: float) -> void:
	anim.seek(t, true)
	s.force_update_all_bone_transforms()


func _check(ok: bool, what: String, quiet := false) -> void:
	if not ok and not quiet:
		_fails += 1
		print("  FAIL ", what)
