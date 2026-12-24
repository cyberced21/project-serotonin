extends SceneTree
## Bakes the ore walls' first layers (models/walls/panel_<n>_L<k>.baked.res), so loading the world
## doesn't read them back piece by piece. Run it after the panels are made again
## (tools/blender/make_crumbs.py); tools/test_mesh_reads.gd fails if they no longer match.
##   godot --headless --path . -s res://tools/bake_walls.gd -- --save-root=user://bake_walls

const LAYERS := 2  # (the front one and the one behind it: what a fresh wall draws)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var walls := load("res://scripts/ore_wall.gd") as GDScript
	walls.set("use_baked", false)
	for n in int(walls.get("TEMPLATES")):
		for k in LAYERS:
			var bake := make(walls, n, k)
			var path: String = walls.get("BAKED") % [n, k]
			var err := ResourceSaver.save(bake, path, ResourceSaver.FLAG_COMPRESS)
			print("bake_walls: %s %s, %d pieces, %d crumbs" % [path, error_string(err), bake.get("points").size(), bake.get("crumb_count")])
	quit()


static func make(walls: GDScript, n: int, k: int) -> Resource:
	var bake := (load("res://scripts/wall_bake.gd") as GDScript).new() as Resource
	var read: Dictionary = walls.call("_read_layer", n, k)
	bake.set("layer", read["mesh"])
	var points: Array[PackedVector3Array] = []
	for p: Dictionary in read["pieces"]:
		points.append(p["points"])
	bake.set("points", points)
	var wall := walls.new() as Node
	wall.set("template", n)
	var crumbs: Dictionary = wall.call("_layer_crumbs", k)
	wall.free()
	if not crumbs.is_empty():
		bake.set("crumbs", crumbs["mesh"])
		bake.set("crumb_count", crumbs["crumbs"].size())
	return bake
