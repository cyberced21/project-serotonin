extends SceneTree
## Checks what's read from models once and shared (scripts/mesh_reads.gd), and that the ore walls'
## baked layers (tools/bake_walls.gd) are still what reading the panels gives:
##   godot --headless --path . -s res://tools/test_mesh_reads.gd -- --save-root=user://test_mesh_reads

var _fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var box := BoxMesh.new()
	_check(MeshReads.vertices(box) == box.surface_get_arrays(0)[Mesh.ARRAY_VERTEX], "a mesh's vertices")
	_check((MeshReads.hull(box) as ConvexPolygonShape3D).points == (box.create_convex_shape(true, false) as ConvexPolygonShape3D).points, "its hull")
	_check((MeshReads.trimesh(box) as ConcavePolygonShape3D).get_faces() == box.create_trimesh_shape().get_faces(), "its triangles")
	_check(MeshReads.hull(box) == MeshReads.hull(box) and MeshReads.trimesh(box) == MeshReads.trimesh(box), "read once")

	var walls := load("res://scripts/ore_wall.gd") as GDScript
	var baker := load("res://tools/bake_walls.gd") as GDScript
	walls.set("use_baked", false)
	for n in int(walls.get("TEMPLATES")):
		for k in int(baker.get("LAYERS")):
			var path: String = walls.get("BAKED") % [n, k]
			var had := load(path) as Resource if ResourceLoader.exists(path) else null
			if had == null:
				_check(false, "%s is there (run tools/bake_walls.gd)" % path)
				continue
			var now: Resource = baker.call("make", walls, n, k)
			_check(had.get("points") == now.get("points") and had.get("crumb_count") == now.get("crumb_count")
				and _same(had.get("layer"), now.get("layer")) and _same(had.get("crumbs"), now.get("crumbs")),
				"panel %d layer %d is as baked (else run tools/bake_walls.gd)" % [n, k])
	print("test_mesh_reads: %s" % ("all passed" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails else 0)


func _same(a: ArrayMesh, b: ArrayMesh) -> bool:
	if a.get_surface_count() != b.get_surface_count():
		return false
	for s in a.get_surface_count():
		var x := a.surface_get_arrays(s)
		var y := b.surface_get_arrays(s)
		for part in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_COLOR, Mesh.ARRAY_INDEX]:
			if x[part] != y[part]:
				return false
	return true


func _check(ok: bool, what: String) -> void:
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_fails += 1
