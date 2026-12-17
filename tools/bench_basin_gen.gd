extends SceneTree
## How long the Quarry Basin's generator takes per block (plans/voxel-world.md §4b, H1), at each
## level of detail, over the surface, deep down and in the air, from the committed heightmap.
##   godot --headless --path . -s res://tools/bench_basin_gen.gd

const GEN := "res://scripts/quarry_basin/basin_generator.gd"
const ORIGIN := Vector2i(-260, -124)
const SIZE := Vector2i(202, 300)


func _init() -> void:
	var regions := {}
	for rx in [-1, 0]:
		for rz in [-1, 0]:
			var path := "res://terrain_data/terrain3d%s%s.res" % [("-%02d" % -rx) if rx < 0 else ("_%02d" % rx), ("-%02d" % -rz) if rz < 0 else ("_%02d" % rz)]
			regions[Vector2i(rx, rz)] = (load(path) as Resource).call("get_height_map")
	var heights := PackedFloat32Array()
	heights.resize(SIZE.x * SIZE.y)
	for z in SIZE.y:
		for x in SIZE.x:
			var wx := ORIGIN.x + x
			var wz := ORIGIN.y + z
			var img: Image = regions.get(Vector2i(floori(wx / 256.0), floori(wz / 256.0)))
			heights[z * SIZE.x + x] = img.get_pixel(posmod(wx, 256), posmod(wz, 256)).r if img else 0.0
	var gen: Object = load(GEN).new()
	gen.set("heights", heights)
	gen.set("heights_origin", ORIGIN)
	gen.set("heights_size", SIZE)
	var t0 := Time.get_ticks_usec()
	gen.call("setup", 2027)
	gen.set("voxel_size", 0.5)
	print("setup %.1f ms, %d vein segments" % [(Time.get_ticks_usec() - t0) / 1000.0, (gen.call("veins") as Array).size()])
	var buf := VoxelBuffer.new()
	buf.create(16, 16, 16)
	for spot: Array in [["surface", Vector3(-150, 18, 40)], ["deep", Vector3(-150, -10, 40)], ["air", Vector3(-150, 70, 40)],
			["rim", Vector3(-70, 24, 120)], ["cave", Vector3(-146, 20, -31)], ["tunnel", Vector3(-70, 22, 68)]]:
		for lod in [0, 2, 4]:
			var p: Vector3 = spot[1]
			var origin: Vector3i = Vector3i((p / 0.5).floor()) / (16 << lod) * (16 << lod)
			var n := 4
			var t := Time.get_ticks_usec()
			for i in n:
				gen.call("_generate_block", buf, origin, lod)
			print("%-8s lod %d: %.2f ms a block" % [spot[0], lod, (Time.get_ticks_usec() - t) / 1000.0 / n])
	quit()
