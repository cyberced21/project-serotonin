extends RefCounted
## The voxel hill's ore as crystals (plans/voxel-world.md, phase 2 follow-up): every ore has its own
## crystal habit, built here as low-poly flat-shaded meshes, for the clusters that grow on exposed
## vein faces and for the chunks you pry loose. Meshes are local with +Y out of the rock (the face's
## normal) and the base a little below 0 (sunk into the face).
##   4 coal: black, glassy, blocky stubs with flat tops
##   5 copper: a crust of small green (malachite) points with a few bright copper nubs
##   6 iron: dark metallic cubes grown into each other, some rusted
##   7 gold: white quartz points with gold nuggets in them
##   8 crystal: tall pale-blue quartz points that glow a little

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
		var m := _build(ore, 4242 + ore * 13 + v, 0.55) as ArrayMesh
		_add_lump(m, 777 + ore * 5 + v, ore)
		_meshes[key] = m
	return _meshes[key]


static func _build(ore: int, seed_: int, size: float) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var parts: Dictionary = {}  # material name -> SurfaceTool
	match ore:
		4:  # coal: blocky black stubs
			for i in rng.randi_range(6, 9):
				var r := rng.randf_range(0.04, 0.07)
				_prism(_st(parts, "coal"), rng, size, 4, r, r * rng.randf_range(1.0, 2.2), 0.0, 0.16, 0.5)
		5:  # copper: green points, copper nubs
			for i in rng.randi_range(10, 15):
				var r := rng.randf_range(0.022, 0.04)
				_prism(_st(parts, "malachite"), rng, size, 6, r, r * rng.randf_range(1.2, 2.6), r * 0.9, 0.17, 0.7)
			for i in rng.randi_range(2, 4):
				var r := rng.randf_range(0.022, 0.035)
				_prism(_st(parts, "copper"), rng, size, 5, r, r * 1.2, r * 0.6, 0.12, 0.6)
		6:  # iron: intergrown cubes
			for i in rng.randi_range(5, 8):
				var r := rng.randf_range(0.035, 0.065)
				_prism(_st(parts, "iron" if rng.randf() < 0.65 else "rust"), rng, size, 4, r, r * 1.5, 0.0, 0.13, 1.4)
		7:  # gold: quartz points, gold nuggets
			for i in rng.randi_range(4, 7):
				var r := rng.randf_range(0.022, 0.04)
				_prism(_st(parts, "quartz"), rng, size, 6, r, r * rng.randf_range(2.0, 4.0), r * 1.1, 0.14, 0.45)
			for i in rng.randi_range(3, 5):
				var r := rng.randf_range(0.022, 0.04)
				_prism(_st(parts, "gold"), rng, size, 4, r, r * 0.7, r * 0.9, 0.15, 1.2, true)
		_:  # crystal: tall pale-blue points
			for i in rng.randi_range(5, 8):
				var r := rng.randf_range(0.035, 0.07)
				_prism(_st(parts, "crystal"), rng, size, 6, r, r * rng.randf_range(2.5, 5.0), r * 1.3, 0.12, 0.55)
	var mesh := ArrayMesh.new()
	for name: String in parts:
		var st: SurfaceTool = parts[name]
		st.generate_normals()
		st.set_material(material(name))
		st.commit(mesh)
	return mesh


static func _st(parts: Dictionary, name: String) -> SurfaceTool:
	if not parts.has(name):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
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
	var top := foot + basis * Vector3(0, length + tip, 0)
	var bottom := foot + basis * Vector3(0, base - (tip if both else 0.0), 0)
	for i in sides:
		var n := (i + 1) % sides
		_tri(st, lo[i], hi[n], hi[i])
		_tri(st, lo[i], lo[n], hi[n])
		if tip > 0.0:
			_tri(st, hi[i], hi[n], top)
		else:
			_tri(st, hi[i], hi[n], foot + basis * Vector3(0, length, 0))
		if both:
			_tri(st, lo[n], lo[i], bottom)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	# (callers wind each face clockwise seen from outside: Godot's front faces)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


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
	for i: int in arrays[Mesh.ARRAY_INDEX]:
		out.add_vertex(verts[i])
	out.generate_normals()
	out.set_material(material("host_coal" if ore == 4 else ("host_granite" if ore >= 7 else "host")))
	out.commit(mesh)


static func material(name: String) -> Material:
	if _mats.has(name):
		return _mats[name]
	var m := StandardMaterial3D.new()
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT
	var spec: Array = {
		"coal": [Color(0.07, 0.07, 0.08), 0.3, 0.18, 0.0],
		"malachite": [Color(0.16, 0.6, 0.45), 0.0, 0.35, 0.06],
		"copper": [Color(0.86, 0.47, 0.27), 1.0, 0.35, 0.0],
		"iron": [Color(0.38, 0.36, 0.36), 0.9, 0.3, 0.0],
		"rust": [Color(0.58, 0.29, 0.14), 0.0, 0.85, 0.0],
		"quartz": [Color(0.93, 0.91, 0.86), 0.0, 0.2, 0.04],
		"gold": [Color(1.0, 0.77, 0.3), 1.0, 0.22, 0.12],
		"crystal": [Color(0.62, 0.84, 1.0), 0.0, 0.1, 0.3],
		"host": [Color(0.38, 0.35, 0.33), 0.0, 1.0, 0.0],
		"host_coal": [Color(0.2, 0.19, 0.18), 0.0, 1.0, 0.0],
		"host_granite": [Color(0.42, 0.42, 0.45), 0.0, 1.0, 0.0],
	}[name]
	m.albedo_color = spec[0]
	m.metallic = spec[1]
	m.roughness = spec[2]
	m.metallic_specular = 0.6
	if spec[3] > 0.0:
		m.emission_enabled = true
		m.emission = (spec[0] as Color) * spec[3]
	_mats[name] = m
	return m
