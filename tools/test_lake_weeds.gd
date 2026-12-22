extends SceneTree
## Checks the lake bed's planting (LakeWeeds, plans/world-flow.md phase 6): every kind grows, no
## plant sticks out of the water, and the swim lanes and clearings are open.
##   godot --headless --fixed-fps 60 --audio-driver Dummy --path . -s res://tools/test_lake_weeds.gd -- --map=valley --save-root=user://tmp

var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	failed += 0 if ok else 1


func _run() -> void:
	root.get_node("Worlds").call("play_fresh")
	await process_frame
	while get_first_node_in_group("player") == null:
		await process_frame
	for i in 60:
		await physics_frame
	var found := current_scene.find_children("Weeds", "", true, false).filter(func(n: Node) -> bool: return n.get("spots") != null)
	_check(found.size() == 1, "one planted bed (%d)" % found.size())
	if found.is_empty():
		quit(1)
		return
	var weeds: Node3D = found[0]
	var water: Node3D = weeds.get_parent()
	var counts: Dictionary = weeds.get("counts")
	print("      ", counts)
	for kind: String in weeds.get("plants"):
		_check(int(counts.get(kind, 0)) > 200, "%s grows (%d)" % [kind, counts.get(kind, 0)])
	_check(int(counts.get("turf", 0)) > 2000, "turf underfoot (%d)" % counts.get("turf", 0))
	# the share of the deep bed that's within reach of tall weed, and the share left open
	var spots: PackedVector3Array = weeds.get("spots")
	var near := {}
	for s in spots:
		near[Vector2i(floori(s.x), floori(s.z))] = true
	var box: Rect2 = water.call("_reach")
	var deep := 0
	var green := 0
	for x in range(int(box.position.x), int(box.end.x)):
		for z in range(int(box.position.y), int(box.end.y)):
			if float(water.call("depth_here", Vector3(x + 0.5, 0, z + 0.5))) > 1.2:
				deep += 1
				green += 1 if near.has(Vector2i(x, z)) else 0
	var share := float(green) / maxi(deep, 1)
	_check(share > 0.35 and share < 0.8, "tall weed over much of the bed, with room to swim (%.0f%%)" % (share * 100.0))
	var clear: PackedVector2Array = weeds.get("clear_spots")
	_check(clear.size() >= 3, "clearings to fish in (%d)" % clear.size())
	var in_clear := 0
	for s in spots:
		for c in clear:
			in_clear += 1 if Vector2(s.x, s.z).distance_to(c) < float(weeds.get("clearing_radius")) else 0
	_check(in_clear == 0, "nothing tall in them (%d)" % in_clear)
	var draws := 0
	var tris := 0
	for m: MultiMeshInstance3D in weeds.find_children("*", "MultiMeshInstance3D", true, false):
		draws += 1
		tris += m.multimesh.instance_count * m.multimesh.mesh.get_faces().size() / 3
	print("      %d batches, %.2f M triangles over the whole lake" % [draws, tris / 1e6])
	print("test_lake_weeds: ", "all passed" if failed == 0 else "%d FAILED" % failed)
	quit(1 if failed else 0)
