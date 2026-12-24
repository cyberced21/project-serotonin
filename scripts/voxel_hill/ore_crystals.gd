extends RefCounted
## The ore as minerals (plans/canyon-look.md): each grows its own way, built here for the clusters on
## exposed vein faces and for the chunks you pry loose. Meshes are local with +Y out of the rock (the
## face's normal) and the base a little below 0 (sunk into the face). Drawn by ore_crystal.gdshader.
##   4 coal: broken glassy blocks, black
##   5 copper: rounded green malachite crusts with nuggets of bare copper
##   6 iron: dark steel cubes grown into each other, rusting at the foot
##   7 gold: white quartz points with gold nuggets between them
##   8 crystal: clear pale-blue quartz, a few tall points over a bed of small ones

const FIRST_ORE := 4
const VARIANTS := 4

static var _meshes: Dictionary = {}  # "ore:variant:chunk" -> Mesh
static var _mats: Dictionary = {}


## A cluster of `ore`'s crystals, variant `v` (0 to VARIANTS-1).
static func cluster(ore: int, v: int) -> Mesh:
	var key := "%d:%d" % [ore, v]
	if not _meshes.has(key):
		_meshes[key] = _build(ore, 9001 + ore * 31 + v * 7, 1.0)
	return _meshes[key]


## A pried-loose chunk of `ore`: a lump of its host rock with a small cluster on top.
static func chunk(ore: int, v: int) -> Mesh:
	var key := "%d:%d:chunk" % [ore, v]
	if not _meshes.has(key):
		var m := _build(ore, 4242 + ore * 13 + v, 0.9) as ArrayMesh
		_add_lump(m, 777 + ore * 5 + v, ore)
		_meshes[key] = m
	return _meshes[key]


static func _build(ore: int, seed_: int, size: float) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var parts: Dictionary = {}  # material name -> SurfaceTool
	match ore:
		4:  # coal: broken blocks
			for i in rng.randi_range(8, 12):
				_blob(_st(parts, "coal", true), rng, size, rng.randf_range(0.035, 0.085), 0.17, 0.35, 5, 3)
		5:  # copper: malachite's round crust, bare copper in it
			for i in rng.randi_range(12, 18):
				_blob(_st(parts, "malachite", false), rng, size, rng.randf_range(0.022, 0.055), 0.16, 0.1, 10, 6)
			for i in rng.randi_range(4, 6):
				_blob(_st(parts, "copper", false), rng, size, rng.randf_range(0.02, 0.042), 0.14, 0.4, 8, 5, 0.03)
		6:  # iron: intergrown cubes, rust at the foot
			for i in rng.randi_range(8, 12):
				var r := rng.randf_range(0.03, 0.075)
				_prism(_st(parts, "iron", true), rng, size, 4, r, r * rng.randf_range(0.8, 1.5), 0.0, 0.13, 1.2)
			for i in rng.randi_range(4, 6):
				_blob(_st(parts, "rust", false), rng, size, rng.randf_range(0.03, 0.06), 0.17, 0.35, 8, 5)
		7:  # gold: quartz points, nuggets between
			for i in rng.randi_range(9, 13):
				var r := rng.randf_range(0.016, 0.042)
				_prism(_st(parts, "quartz", true), rng, size, 6, r, r * rng.randf_range(1.6, 3.6), r * 1.2, 0.15, 0.6)
			for i in rng.randi_range(6, 9):
				_blob(_st(parts, "gold", false), rng, size, rng.randf_range(0.014, 0.034), 0.14, 0.45, 8, 5, 0.03)
		_:  # crystal: tall points over a bed of small ones
			for i in rng.randi_range(3, 4):
				var r := rng.randf_range(0.04, 0.065)
				_prism(_st(parts, "crystal", true), rng, size, 6, r, r * rng.randf_range(3.5, 5.5), r * 1.5, 0.06, 0.45)
			for i in rng.randi_range(5, 7):
				var r := rng.randf_range(0.022, 0.036)
				_prism(_st(parts, "crystal", true), rng, size, 6, r, r * rng.randf_range(2.5, 4.5), r * 1.4, 0.13, 0.8)
			for i in rng.randi_range(12, 18):
				var r := rng.randf_range(0.01, 0.018)
				_prism(_st(parts, "crystal", true), rng, size, 6, r, r * rng.randf_range(1.5, 3.0), r * 1.2, 0.17, 0.9)
	var mesh := ArrayMesh.new()
	for name: String in parts:
		var st: SurfaceTool = parts[name]
		st.generate_normals()
		st.set_material(material(name))
		st.commit(mesh)
	return mesh


## The builder for `name`'s part; `flat`: sharp facets (crystals, broken rock), not rounded off.
static func _st(parts: Dictionary, name: String, flat: bool) -> SurfaceTool:
	if not parts.has(name):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_smooth_group(-1 if flat else 0)
		parts[name] = st
	return parts[name]


## One crystal: `sides` sides of radius `r` (m, before `size`), `length` up from a base sunk a little,
## a point `tip` long (0: a flat top), leaning off +Y by up to `lean`, its foot up to `spread` from
## the middle. `both`: pointed at the foot too (a loose nugget, half out of the face).
static func _prism(st: SurfaceTool, rng: RandomNumberGenerator, size: float, sides: int, r: float, length: float,
		tip: float, spread: float, lean: float, both := false) -> void:
	r *= size
	length *= size
	tip *= size
	var a := rng.randf() * TAU
	var foot := Vector3(cos(a), 0.0, sin(a)) * spread * size * sqrt(rng.randf())
	var axis := (Vector3.UP + Vector3(rng.randf_range(-1, 1), 0.0, rng.randf_range(-1, 1)) * lean).normalized()
	var basis := Basis(Quaternion(Vector3.UP, axis)) * Basis(Vector3.UP, rng.randf() * TAU)
	var lo: Array[Vector3] = []
	var hi: Array[Vector3] = []
	var base := -0.04 * size
	var taper := rng.randf_range(0.75, 1.0) if tip > 0.0 else 1.0
	for i in sides:
		var t := TAU * i / sides + (PI / sides if sides == 4 else 0.0)
		var j := rng.randf_range(0.85, 1.15)  # (a little uneven)
		lo.append(foot + basis * Vector3(cos(t) * r * j, base, sin(t) * r * j))
		hi.append(foot + basis * Vector3(cos(t) * r * j * taper, length, sin(t) * r * j * taper))
	# (a quartz point's tip is seldom in the middle)
	var top := foot + basis * Vector3(rng.randf_range(-0.35, 0.35) * r, length + tip, rng.randf_range(-0.35, 0.35) * r)
	var full := maxf(length + tip, 0.001)
	var bottom := foot + basis * Vector3(0, base - (tip if both else 0.0), 0)
	for i in sides:
		var n := (i + 1) % sides
		var u0 := (i + 0.05) / sides
		var u1 := (i + 0.95) / sides
		var v := length / full
		_tri(st, lo[i], hi[n], hi[i], Vector2(u0, 0), Vector2(u1, v), Vector2(u0, v))
		_tri(st, lo[i], lo[n], hi[n], Vector2(u0, 0), Vector2(u1, 0), Vector2(u1, v))
		if tip > 0.0:
			_tri(st, hi[i], hi[n], top, Vector2(u0, v), Vector2(u1, v), Vector2(u0, 1))
		else:
			_tri(st, hi[i], hi[n], foot + basis * Vector3(0, length, 0), Vector2(u0, v), Vector2(u1, v), Vector2(u0, 1))
		if both:
			_tri(st, lo[n], lo[i], bottom)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3,
		ua := Vector2.ZERO, ub := Vector2.ZERO, uc := Vector2.ZERO) -> void:
	# (callers wind each face clockwise seen from outside: Godot's front faces)
	st.set_uv(ua)
	st.add_vertex(a)
	st.set_uv(ub)
	st.add_vertex(b)
	st.set_uv(uc)
	st.add_vertex(c)


## A lump `r` across its half, up to `spread` from the middle, its corners knocked in and out by up
## to `rough`: broken rock if its part is flat, a nugget or a round crust if not. `up`: how far out.
static func _blob(st: SurfaceTool, rng: RandomNumberGenerator, size: float, r: float, spread: float,
		rough: float, segs: int, rings: int, up := 0.0) -> void:
	var a := rng.randf() * TAU
	var at := Vector3(cos(a), 0.0, sin(a)) * spread * sqrt(rng.randf())
	at.y = up + r * rng.randf_range(-0.1, 0.45)
	var squash := Vector3(rng.randf_range(0.75, 1.25), rng.randf_range(0.7, 1.05), rng.randf_range(0.75, 1.25)) * r
	var turn := Basis.from_euler(Vector3(rng.randf(), rng.randf(), rng.randf()) * TAU)
	var grid: Array = []
	for y in rings + 1:
		var row: Array[Vector3] = []
		for x in segs:
			var v := PI * y / rings
			var u := TAU * (x + 0.5 * (y % 2)) / segs
			if (y == 0 or y == rings) and x > 0:
				row.append(row[0])  # (a pole is one point)
				continue
			var dir := Vector3(sin(v) * cos(u), cos(v), sin(v) * sin(u)) * rng.randf_range(1.0 - rough, 1.0 + rough * 0.5)
			row.append((at + turn * (dir * squash)) * size)
		grid.append(row)
	for y in rings:
		for x in segs:
			var x1 := (x + 1) % segs
			var p00: Vector3 = grid[y][x]
			var p01: Vector3 = grid[y][x1]
			var p10: Vector3 = grid[y + 1][x]
			var p11: Vector3 = grid[y + 1][x1]
			if y > 0:
				_tri(st, p00, p11, p01, Vector2(0, 0.6), Vector2(0, 0.6), Vector2(0, 0.6))
			if y < rings - 1:
				_tri(st, p00, p10, p11, Vector2(0, 0.6), Vector2(0, 0.6), Vector2(0, 0.6))


## A low lump of the vein's host rock under a chunk's crystals.
static func _add_lump(mesh: ArrayMesh, seed_: int, ore: int) -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 6
	sphere.rings = 4
	var st := SurfaceTool.new()
	st.create_from(sphere, 0)
	var arrays := st.commit_to_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var moved: Dictionary[Vector3, Vector3] = {}
	for i in verts.size():
		var key := verts[i].snapped(Vector3.ONE * 0.001)
		if not moved.has(key):
			moved[key] = verts[i] * Vector3(0.12, 0.07, 0.1) * rng.randf_range(0.75, 1.25) + Vector3(0, -0.04, 0)
		verts[i] = moved[key]
	var out := SurfaceTool.new()
	out.begin(Mesh.PRIMITIVE_TRIANGLES)
	out.set_smooth_group(-1)
	for i: int in arrays[Mesh.ARRAY_INDEX]:
		out.add_vertex(verts[i])
	out.generate_normals()
	out.set_material(material("host_coal" if ore == 4 else ("host_granite" if ore >= 7 else "host")))
	out.commit(mesh)


## [colour, patches' colour, patches (0..1), patch size (per m), metal, roughness, patches'
## roughness, growth lines, bumps, clear, glow]
const MINERALS := {
	"coal": [Color(0.035, 0.035, 0.042), Color(0.09, 0.085, 0.085), 0.4, 18.0, 0.0, 0.16, 0.7, 0.0, 0.25, 0.0, 0.0],
	"malachite": [Color(0.05, 0.42, 0.3), Color(0.28, 0.66, 0.5), 0.5, 48.0, 0.0, 0.38, 0.65, 0.0, 0.3, 0.0, 0.03],
	"copper": [Color(0.86, 0.45, 0.27), Color(0.2, 0.46, 0.38), 0.32, 45.0, 1.0, 0.3, 0.8, 0.0, 0.5, 0.0, 0.0],
	"iron": [Color(0.3, 0.29, 0.3), Color(0.34, 0.16, 0.09), 0.4, 38.0, 0.75, 0.38, 0.9, 0.5, 0.15, 0.0, 0.0],
	"rust": [Color(0.4, 0.18, 0.09), Color(0.62, 0.34, 0.14), 0.5, 20.0, 0.0, 0.9, 0.95, 0.0, 0.8, 0.0, 0.0],
	"quartz": [Color(0.72, 0.7, 0.66), Color(0.93, 0.91, 0.87), 0.5, 34.0, 0.0, 0.16, 0.3, 0.35, 0.08, 0.7, 0.02],
	"gold": [Color(1.0, 0.76, 0.3), Color(0.8, 0.52, 0.16), 0.0, 20.0, 1.0, 0.24, 0.4, 0.0, 0.6, 0.0, 0.06],
	"crystal": [Color(0.4, 0.68, 0.88), Color(0.84, 0.93, 0.98), 0.4, 24.0, 0.0, 0.07, 0.14, 0.3, 0.04, 0.9, 0.16],
	"host": [Color(0.2, 0.18, 0.17), Color(0.32, 0.29, 0.26), 0.5, 16.0, 0.0, 0.95, 0.95, 0.0, 0.9, 0.0, 0.0],
	"host_coal": [Color(0.1, 0.095, 0.095), Color(0.18, 0.17, 0.165), 0.4, 16.0, 0.0, 0.9, 0.95, 0.0, 0.9, 0.0, 0.0],
	"host_granite": [Color(0.32, 0.32, 0.35), Color(0.5, 0.49, 0.5), 0.5, 24.0, 0.0, 0.9, 0.95, 0.0, 0.8, 0.0, 0.0],
}
const MINERAL_SHADER := preload("res://shaders/ore_crystal.gdshader")


static func material(name: String) -> Material:
	if _mats.has(name):
		return _mats[name]
	var m := ShaderMaterial.new()
	m.shader = MINERAL_SHADER
	var spec: Array = MINERALS[name]
	var keys := ["color", "color_2", "patches", "patch_size", "metal", "rough", "rough_2", "lines", "bumps", "clear", "glow"]
	for i in keys.size():
		m.set_shader_parameter(keys[i], spec[i])
	_mats[name] = m
	return m
