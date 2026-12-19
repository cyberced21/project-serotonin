extends SceneTree
## An overview of the quarry corner from the heightmap (plans/voxel-world.md §4b, H1): shaded
## heights over x -280…0, z -140…200, the roads, the Veiled Hollow's rooms, the tarn, the quarry's
## rings and the basin's outline (QuarryBasin.inside). 2 px a metre.
##   godot --headless --path . -s res://tools/basin_overview.gd -- --out=res://docs/images/quarry_basin/overview.png

static var X0 := -280
static var Z0 := -140
static var W := 280
static var H := 340
static var PX := 2
static var PLAIN := false  # (--plain: no basin tint, no quarry rings or markers)


func _init() -> void:
	var out := "res://docs/images/quarry_basin/overview.png"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--rect="):  # x0,z0,w,h,px
			var r := a.substr(7).split(",")
			X0 = int(r[0]); Z0 = int(r[1]); W = int(r[2]); H = int(r[3]); PX = int(r[4])
		elif a == "--plain":
			PLAIN = true
		elif a.begins_with("--probe="):  # x,z;x,z…: print heights
			for pr in a.substr(8).split(";"):
				var xz := pr.split(",")
				print("h(%s, %s) = %.2f" % [xz[0], xz[1], _h(_heights(), float(xz[0]), float(xz[1]))])
	var heights := _heights()
	var lo := INF
	var hi := -INF
	for z in range(Z0, Z0 + H, 2):
		for x in range(X0, X0 + W, 2):
			lo = minf(lo, _h(heights, x, z))
			hi = maxf(hi, _h(heights, x, z))
	print("heights %.1f … %.1f" % [lo, hi])
	var img := Image.create(W * PX, H * PX, false, Image.FORMAT_RGB8)
	for pz in H * PX:
		for px in W * PX:
			var x := X0 + px / float(PX)
			var z := Z0 + pz / float(PX)
			var h := _h(heights, x, z)
			var dx := _h(heights, x + 1, z) - _h(heights, x - 1, z)
			var dz := _h(heights, x, z + 1) - _h(heights, x, z - 1)
			var shade := clampf(0.75 - (dx - dz) * 0.12, 0.2, 1.2)
			var t := (h - lo) / maxf(hi - lo, 1.0)
			var c := Color(0.35, 0.55, 0.3).lerp(Color(0.85, 0.82, 0.78), t) * shade
			if int(floor(h)) % 5 == 0 and absf(h - floor(h)) < 0.18:
				c = c.darkened(0.25)  # contour every 5 m
			if not PLAIN and QuarryBasinShape.inside(x, z):
				c = c.lerp(Color(0.9, 0.5, 0.2), 0.18)
			img.set_pixel(px, pz, c)
	# roads
	var roads: Script = load("res://scripts/world_roads.gd")
	var consts := roads.get_script_constant_map()
	for id in consts["LINES"]:
		for p: Vector2 in consts["LINES"][id]:
			_dot(img, p, Color(0.95, 0.9, 0.5), 1)
	# features
	var layout := JSON.parse_string(FileAccess.get_file_as_string("res://data/layout/hearthvale.json")) as Dictionary
	for cave: Dictionary in layout["caves"]:
		for r: Dictionary in cave["rooms"]:
			var at := Vector2(r["at"][0], r["at"][1])
			_ring(img, at, float(r["radii"][0]), Color(0.3, 0.6, 1.0))
	_ring(img, Vector2(-51, 34), 7, Color(0.3, 0.5, 1.0))
	for rr in ([] if PLAIN else [63, 55, 45, 35, 25, 15]):
		_ring(img, Vector2(-118, 88), rr, Color(0.5, 0.3, 0.2))
	_dot(img, Vector2(-65, 61), Color.RED, 3)
	_dot(img, Vector2(-128.6, 98.6), Color.MAGENTA, 3)
	for z in range(Z0 - posmod(Z0, 10), Z0 + H, 10):
		for x in range(X0, X0 + W):
			if z % 50 == 0 or PX >= 4:
				_dot(img, Vector2(x, z), Color(1, 1, 1, 1) if z % 50 == 0 else Color(1, 1, 1, 0.4), 0)
	for x in range(X0 - posmod(X0, 10), X0 + W, 10):
		for z in range(Z0, Z0 + H):
			if x % 50 == 0 or PX >= 4:
				_dot(img, Vector2(x, z), Color(1, 1, 1, 1), 0)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out.get_base_dir()))
	img.save_png(out)
	print("wrote ", out, " (grid lines every 50 m from x ", X0, ", z ", Z0, ")")
	quit()


static func _heights() -> Dictionary:
	var out := {}
	for rx in [-1, 0, 1]:
		for rz in [-1, 0, 1]:
			var path := "res://terrain_data/terrain3d%s%s.res" % [("-%02d" % -rx) if rx < 0 else ("_%02d" % rx), ("-%02d" % -rz) if rz < 0 else ("_%02d" % rz)]
			var reg: Resource = load(path)
			var img: Image = reg.call("get_height_map")
			out[Vector2i(rx, rz)] = img
	return out


static func _h(heights: Dictionary, x: float, z: float) -> float:
	var xi := floori(x)
	var zi := floori(z)
	var r := Vector2i(floori(xi / 256.0), floori(zi / 256.0))
	var img: Image = heights.get(r)
	if img == null:
		return 0.0
	return img.get_pixel(posmod(xi, 256), posmod(zi, 256)).r


static func _dot(img: Image, p: Vector2, c: Color, r: int) -> void:
	var cx := int((p.x - X0) * PX)
	var cz := int((p.y - Z0) * PX)
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var x := cx + dx
			var z := cz + dz
			if x >= 0 and z >= 0 and x < img.get_width() and z < img.get_height():
				img.set_pixel(x, z, c)


static func _ring(img: Image, at: Vector2, r: float, c: Color) -> void:
	for i in 360:
		_dot(img, at + Vector2.from_angle(deg_to_rad(i)) * r, c, 0)
