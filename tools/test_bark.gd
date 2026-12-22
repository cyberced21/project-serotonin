extends SceneTree
## Headless checks for the trees' bark (plans/bark.md): every choppable tree and its variants wear
## their own slice of the bark texture on the trunk (UVs past the palette, make_models.py bark_uv),
## which meets itself round the back; the trunk still has the axe's rings; and chopping leaves the
## bark where it was: whole bark keeps its UVs, the notch's faces show rings, the carved trunk has
## no crack along the bark's seam, and the stump and log both keep their bark.
##   godot --headless --path . -s res://tools/test_bark.gd -- --save-root=user://tmp
## (No game class names: an -s script compiles before the autoloads exist.)

const SLICE := {"tree": 0, "oak": 1, "pine": 2, "birch": 3}
const LOGS := {"wood": 0, "oak": 1, "pine": 2, "birch": 4}  # (4: birch with no dark foot, or a log on the ground is all foot)
const BAND := Vector2(0.6, 1.4)

var _fails := 0
var _carve_script: GDScript = load("res://scripts/trunk_carve.gd")


func _initialize() -> void:
	for tree: String in SLICE:
		_test_look("res://models/%s.glb" % tree, SLICE[tree])
		for v in range(1, 9):
			_test_look("res://models/variants/%s_v%d.glb" % [tree, v], SLICE[tree])
		_test_chop("res://models/%s.glb" % tree, SLICE[tree])
	for item: String in LOGS:
		_test_log(item, LOGS[item])
	for name: String in ["bark_albedo", "bark_normal"]:
		var tex := load("res://art/textures/%s.jpg" % name) as TextureLayered
		_check(tex != null and tex.get_layers() == 4, name, "has a slice a species")
		_check(ProjectSettings.has_setting("shader_globals/" + name), name, "is a shader global")
	print("test_bark: %s" % ("all passed" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails > 0 else 0)


func _check(ok: bool, what: String, why: String) -> void:
	if not ok:
		_fails += 1
		print("  FAIL %s: %s" % [what, why])


## A dropped log: its tree's bark all round it, sawn ends off the palette (the oak's leaves aren't its Item), and drawn by the plain
## palette material (a UV2 or colour layer would hand it to another).
func _test_log(item: String, slice: int) -> void:
	var scene := (load("res://models/items/%s.glb" % item) as PackedScene).instantiate()
	var mesh := (scene.find_child("Item", true, false) as MeshInstance3D).mesh as ArrayMesh
	scene.free()
	var barked := 0
	var ends := 0
	var other := 0
	for uv: Vector2 in mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]:
		if _slice(uv) == slice:
			barked += 1
		elif uv.x >= 42.0 and uv.x <= 43.0:  # (SAWN: the palette with no plank grain)
			ends += 1
		else:
			other += 1
	_check(barked > 50 and ends > 50 and other == 0, "log " + item, "bark %d, ends %d, another tree's bark %d" % [barked, ends, other])
	_check(load("res://scripts/palette_material.gd").call("for_mesh", mesh) == load("res://materials/node_palette.tres"),
			"log " + item, "isn't drawn by the palette material")


func _trunk(path: String) -> ArrayMesh:
	var scene := (load(path) as PackedScene).instantiate()
	var mesh := (scene.find_child("Body_Trunk", true, false) as MeshInstance3D).mesh as ArrayMesh
	scene.free()
	return mesh


## The slice a UV shows, or -1 on the palette.
func _slice(uv: Vector2) -> int:
	return floori((uv.x - 2.0) / 8.0) if uv.x > 1.5 else -1


func _test_look(path: String, slice: int) -> void:
	var a := _trunk(path).surface_get_arrays(0)
	var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var wrong := 0
	var rings := {}
	var at := {}  # place -> its tiles round, for the seam
	var seam_off := 0.0
	for i in verts.size():
		var v := verts[i]
		if v.y < BAND.x or v.y > BAND.y:
			continue
		rings[snappedf(v.y, 0.01)] = true
		if absf(normals[i].y) < 0.7 and _slice(uvs[i]) != slice:
			wrong += 1
		var key := Vector3i((v * 1000.0).round())
		var u := uvs[i].x - 2.5 - 8.0 * slice
		if at.has(key):
			var off := absf(u - at[key])
			seam_off = maxf(seam_off, absf(off - roundf(off)))
		at[key] = u
	_check(wrong == 0, path, "%d trunk corners off their bark" % wrong)
	_check(rings.size() >= 15, path, "only %d rings for the axe" % rings.size())
	_check(seam_off < 0.01, path, "the bark misses itself at the seam by %.3f tiles" % seam_off)


func _test_chop(path: String, slice: int) -> void:
	var mesh := _trunk(path)
	var before: PackedVector2Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
	var known := {}
	for uv in before:
		known[uv.snappedf(0.001)] = true
	# from every side in turn, so one notch crosses the seam
	for side in 8:
		var dir := Vector3.RIGHT.rotated(Vector3.UP, side * TAU / 8.0)
		var carve: RefCounted = _carve_script.new(mesh, BAND, 0.03, 0.65, 15)
		for i in 8:
			carve.hit(1.0 + (0.09 if i % 2 else -0.09), dir, 1.0)
		var cut := (carve.carved() as ArrayMesh).surface_get_arrays(0)
		var verts: PackedVector3Array = cut[Mesh.ARRAY_VERTEX]
		var uvs: PackedVector2Array = cut[Mesh.ARRAY_TEX_UV]
		var uv2s: PackedVector2Array = cut[Mesh.ARRAY_TEX_UV2]
		var rings := 0
		var strayed := 0
		var barked := 0
		for i in uvs.size():
			if uv2s[i].x < -1.5:
				rings += 1
			elif _slice(uvs[i]) == slice:
				barked += 1
				if not known.has(uvs[i].snappedf(0.001)):
					strayed += 1
		_check(rings > 0, path, "no rings show in the notch from side %d" % side)
		_check(barked > uvs.size() / 2, path, "most of the trunk lost its bark (side %d)" % side)
		_check(strayed == 0, path, "%d corners of whole bark moved on the texture" % strayed)
		_check(_open_edges(verts) <= _open_edges(mesh.get_faces()), path, "the notch cracked the trunk open (side %d)" % side)
		var parts: Dictionary = carve.split()
		for part: String in ["stump", "log"]:
			var count := 0
			for uv: Vector2 in (parts[part] as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]:
				count += int(_slice(uv) == slice)
			_check(count > 100, path, "the %s has no bark" % part)


## Edges only one triangle has (by where their ends are): a crack leaves some.
func _open_edges(tris: PackedVector3Array) -> int:
	var seen := {}
	for i in range(0, tris.size(), 3):
		for k in 3:
			var a := Vector3i((tris[i + k] * 1000.0).round())
			var b := Vector3i((tris[i + (k + 1) % 3] * 1000.0).round())
			if a == b:
				continue
			var key := [a, b] if a < b else [b, a]
			seen[key] = seen.get(key, 0) + 1
	var open := 0
	for n: int in seen.values():
		open += n % 2
	return open
