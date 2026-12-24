extends SceneTree
## A fingerprint of the world just after it has loaded, to tell whether a change to how it's built
## changed what's built (plans/faster-load.md):
##   godot --headless --path . -s res://tools/world_print.gd -- --map=valley --save-root=user://world_print --out=<file>
## Every collision shape, scattered cell, crystal and mesh that stands still, a sorted line each.
## Two runs of the same code differ only in what's random or moving: compare against that.

const SETTLE := 14.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var out := "user://world_print.txt"
	var covered := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		if a == "--enter": covered = true
	var worlds := root.get_node("Worlds")
	worlds.call("reset", "classic")
	worlds.call("enter" if covered else "play", "classic")
	while get_first_node_in_group("player") == null or worlds.get("entering"):
		await process_frame
	await create_timer(SETTLE).timeout
	var lines := PackedStringArray()
	for n in current_scene.find_children("*", "CollisionShape3D", true, false):
		var c := n as CollisionShape3D
		if c.shape == null: continue
		var what := ""
		if c.shape is ConvexPolygonShape3D: what = str(hash((c.shape as ConvexPolygonShape3D).points))
		elif c.shape is ConcavePolygonShape3D: what = str(hash((c.shape as ConcavePolygonShape3D).get_faces()))
		elif c.shape is BoxShape3D: what = str((c.shape as BoxShape3D).size.snappedf(0.001))
		lines.append("shape %s %s %s %s" % [c.shape.get_class(), what, _at(c), c.disabled])
	for n in current_scene.find_children("*", "MultiMeshInstance3D", true, false):
		var m := n as MultiMeshInstance3D
		if m.multimesh: lines.append("many %d %s %s" % [m.multimesh.instance_count, _mesh(m.multimesh.mesh), _at(m)])
	for n in current_scene.find_children("*", "MeshInstance3D", true, false):
		var m := n as MeshInstance3D
		if m.mesh: lines.append("mesh %s %s %s" % [_mesh(m.mesh), _at(m), m.visible])
	for hill in current_scene.find_children("*", "", true, false):
		if hill.get_script() and hill.get("clusters") is Dictionary:
			for v in hill.get("clusters"): lines.append("crystal %s %s" % [v, hill.get("clusters")[v].get_meta("saved")])
	lines.sort()
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string("\n".join(lines) + "\n")
	f.close()
	print("world_print: %d lines" % lines.size())
	quit()


func _at(n: Node3D) -> String:
	return "%s %s" % [n.global_position.snappedf(0.01), n.global_basis.get_euler().snappedf(0.01)]


func _mesh(m: Mesh) -> String:
	if m == null: return "none"
	return "%d %s" % [m.get_surface_count(), m.get_aabb().size.snappedf(0.001)]
