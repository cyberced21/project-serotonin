extends SceneTree
## Checks the forged tools' models (models/tools/<tool>_<tier>.glb, tools/blender/make_tools.py):
## one for every tier in Tools.LADDER, each with its hand, sized and placed the way the swings and
## the fishing expect (plans/tool-models.md); then in a world, that forging a tier swaps the held
## model and the rod is still rigged to bend.
##   godot --headless --path . -s res://tools/test_tool_models.gd -- --save-root=user://tool_worlds

var _fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var tools := root.get_node("Tools")
	var ladder: Dictionary = tools.get("LADDER")
	for tool: StringName in ladder:
		if tool == &"hoe" or tool == &"can":
			continue  # (the farm's, made in code: PlayerFarming.make_tool)
		for tier in ladder[tool].size():
			_check_model(tool, tier)
	await _in_world(tools)
	print("test_tool_models: %s" % ("PASS" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails else 0)


## The model's meshes' bounds, in the model's own space (Godot: +Y up the haft, -Z forward).
func _bounds(node: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for m in node.find_children("*", "MeshInstance3D", true, false):
		var mesh := m as MeshInstance3D
		if String(mesh.name).begins_with("Hand") and not String(mesh.name).begins_with("Handle"):
			continue
		var xf := Transform3D.IDENTITY
		var n: Node = mesh
		while n != node:
			xf = (n as Node3D).transform * xf
			n = n.get_parent()
		var b := xf * mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


func _check_model(tool: StringName, tier: int) -> void:
	var path := "res://models/tools/%s_%d.glb" % [tool, tier]
	var name := "%s %d" % [tool, tier]
	if not ResourceLoader.exists(path):
		_check(false, "%s: %s exists" % [name, path])
		return
	var model := (load(path) as PackedScene).instantiate() as Node3D
	var hands := model.find_children("Hand*", "MeshInstance3D", true, false).filter(
		func(n: Node) -> bool: return not String(n.name).begins_with("Handle"))
	var b := _bounds(model)
	var top := b.end.y
	var front := -b.position.z
	match tool:
		&"pickaxe", &"axe", &"sickle":
			print("%s: top %.2f, reaches %.2f forward, %.2f back" % [name, top, front, b.end.z])
			var want_top := {&"pickaxe": Vector2(0.44, 0.56), &"axe": Vector2(0.52, 0.66), &"sickle": Vector2(0.36, 0.48)}[tool] as Vector2
			_check(top > want_top.x and top < want_top.y, "%s: the head sits where the swing expects (top %.2f)" % [name, top])
			_check(front > 0.1 and front < 0.32, "%s: the working end points forward (%.2f)" % [name, front])
			_check(b.position.y > -0.1 and b.position.y < 0.0, "%s: the haft ends just behind the grip" % name)
		&"spear":
			print("%s: point at %.2f, butt at %.2f" % [name, front, b.end.z])
			_check(front > 1.8 and front < 2.4, "%s: the point is where the thrust expects (%.2f)" % [name, front])
			_check(absf(b.end.z - 0.45) < 0.09, "%s: the butt is behind the hand" % name)
		&"rod":
			var butt := model.find_child("Butt", true, false) as Node3D
			var mid := model.find_child("Mid", true, false) as Node3D
			var tip := model.find_child("Tip", true, false) as Node3D
			_check(butt != null and mid != null and tip != null, "%s: Butt, Mid and Tip to bend" % name)
			if tip and mid:
				_check(absf(mid.position.z + 0.83) < 0.01 and absf(tip.position.z + 1.38) < 0.01,
						"%s: Mid and Tip each turn about their own base" % name)
				var tip_end := -(tip as MeshInstance3D).get_aabb().position.z - tip.position.z
				_check(absf(tip_end - 1.83) < 0.03, "%s: the tip ends ROD_TIP_LENGTH past its base (%.2f)" % [name, tip_end])
			_check(model.find_children("Guide*", "MeshInstance3D", true, false).size() >= 1, "%s: has line guides" % name)
	_check(hands.size() >= 2, "%s: has the hand" % name)
	model.free()


func _in_world(tools: Node) -> void:
	var worlds := root.get_node("Worlds")
	worlds.call("_ensure_classic")
	worlds.call("reset", worlds.get("CLASSIC"))
	worlds.call("play", worlds.get("CLASSIC"))
	for i in 3:
		await process_frame
	while get_first_node_in_group("player") == null:
		await process_frame
	await _frames(5)
	var player := get_first_node_in_group("player")
	var slots: Dictionary = player.get("tools")
	for tool: StringName in [&"pickaxe", &"axe", &"spear"]:
		tools.call("set_tier", tool, 3)
		await _frames(2)
		var slot := slots[tool] as Node3D
		var meshes := slot.find_children("*", "MeshInstance3D", true, false)
		var crystal := slot.find_child("Spike*", true, false) != null or slot.find_child("Jaw*", true, false) != null \
			or slot.find_child("Prong*", true, false) != null
		_check(crystal, "forging the crystal %s swaps the held model" % tool)
		var layer := 1 if tool == &"spear" else 2  # (the spear's held in the world: plans/spear.md)
		_check(meshes.all(func(m: Node) -> bool: return (m as MeshInstance3D).layers == layer),
				"the %s's meshes are only on layer %d" % [tool, layer])
	tools.call("set_tier", &"rod", 2)
	var rodfishing := player.get("rodfishing") as Node
	rodfishing.call("_load_rod_model")
	await _frames(2)
	var rod := rodfishing.get("rod") as Node3D
	_check(rod.find_child("ReelSpoke*", true, false) != null, "the iron rod is the one held")
	_check(rod.find_child("TipBend", true, false) != null and rod.find_child("MidBend", true, false) != null,
			"the rod is rigged to bend")
	var tip_world: Vector3 = rodfishing.call("_tip_world")
	_check(tip_world.is_finite(), "the line leaves from the rod tip")


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		_fails += 1
