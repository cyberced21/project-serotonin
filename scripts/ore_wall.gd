class_name OreWall
extends ResourceNode
## One panel of a quarry's ore wall (plans/ore-walls.md): a block of rock WIDTH across, HEIGHT
## tall and DEPTH deep, dug back over many visits. It's cut into LAYERS layers front to back, each
## a few dozen pieces (models/walls/panel_<n>.glb, from make_models.py's ore_walls). A hit knocks
## out the piece struck and a neighbour or two; what's dug stays dug (saved). Once a layer is gone
## the next one is the face, and after the last there's only bedrock.
##
## It's a ResourceNode so the player aims and swings at it like any rock, but it works its own
## way: it never breaks or grows back, and the piece struck decides what the hit needs.
## Panel space: x across (-WIDTH/2..WIDTH/2), y up from the foot, z out of the face (the face at
## 0, the back at -DEPTH).

const TEMPLATES := 4
const LAYERS := 8
const WIDTH := 3.0
const HEIGHT := 4.0
const DEPTH := 4.0
const LAYER_DEPTH := DEPTH / LAYERS
const WALL_MATERIAL := preload("res://materials/node_wall.tres")
## The pieces get their own collision (a hull each) while the player is this close (m); further
## off one box stands in for the whole panel.
const NEAR := 14.0
## The box standing in for the layers behind the ones drawn stops this far short of the back: in
## the mine another face is dug into the same rock from the far side, and a box flush with its
## front took every swing aimed at it.
const BACK_CLEAR := 0.3
## How far into the wall (m) from the hit point to look for the piece struck.
const AIM_DEPTH := 0.08

## The ores a vein can be (index = the shader's piece_ore; 0 is plain stone): the item a piece of
## it drops, the pickaxe tier that takes it out (Tools.LADDER), the Mining level it's rated at, the
## XP a piece gives, its palette swatch (art/palette.json) and the colour of its popups and chips.
const ORES := [
	{},
	{"item": &"ore", "tier": 0, "level": 1, "xp": 6, "uv": Vector2(0.1875, 0.1875), "color": Color(0.88, 0.54, 0.29)},
	{"item": &"coal", "tier": 1, "level": 20, "xp": 9, "uv": Vector2(0.6875, 0.1875), "color": Color(1.0, 0.35, 0.12)},
	{"item": &"iron", "tier": 1, "level": 15, "xp": 8, "uv": Vector2(0.4375, 0.1875), "color": Color(0.72, 0.74, 0.82)},
	{"item": &"gold", "tier": 2, "level": 30, "xp": 12, "uv": Vector2(0.5625, 0.1875), "color": Color(1.0, 0.82, 0.3)},
	{"item": &"crystal", "tier": 2, "level": 40, "xp": 16, "uv": Vector2(0.9375, 0.1875), "color": Color(0.62, 0.84, 1.0)},
]
enum { STONE, COPPER, COAL, IRON, GOLD, CRYSTAL }
## What a vein can be, by how deep it is: the layer, plus up to RING_BONUS more for a ring further
## down the pit. A vein is one ore through a layer and may change from one layer to the next.
const RICHNESS := [
	[COPPER], [COPPER, COPPER, COAL], [COPPER, COAL], [COAL, IRON, COPPER], [IRON, COAL],
	[IRON, IRON, GOLD], [IRON, GOLD], [GOLD, IRON, CRYSTAL], [GOLD, CRYSTAL], [CRYSTAL, GOLD],
]
const RING_BONUS := 3
## A piece carries a vein's ore when the vein's core passes within this share of its width.
const VEIN_CORE := 0.4

## Which of the baked panels (models/walls/panel_<n>) this one is cut like.
@export_range(0, 3) var template := 0
## Where its veins run (set by whoever places the panel, from the world's seed).
@export var vein_seed := 0
## The ring of the quarry it stands on (0 = the top) of how many: further down, richer ore.
@export var ring := 0
@export var rings := 1
@export_group("In the mine")
## The RICHNESS row its first layer reads (-1: worked out from its ring, as in the quarry).
@export var richness_base := -1
## The pick tier its plain stone needs (the mine's rock gets harder further down).
@export var stone_tier := 0
## A dig face (plans/mine.md): once GIVE_WAY_SHARE of the pieces of its first this-many layers
## are out (dug anywhere in them: a hole counts, not only whole layers) the rest gives way
## (gave_way), and whoever placed it opens what's behind. 0 = never.
@export var give_way_at := 0
## A seam along an open tunnel: once SPENT_SHARE of its first this-many layers are dug out it's
## spent (it takes no more hits), and regrow_time seconds later, once you're not watching, it's
## whole again. 0 = never.
@export var spent_at := 0
@export var regrow_time := 0.0

signal gave_way
signal spent

const GIVE_WAY_SHARE := 0.4
const SPENT_SHARE := 0.25

## The veins: [plane (normal, distance), wave (direction and tightness, how far it bows), width].
var _veins: Array = []
## Layer -> each piece's ore (ORES index), worked out when the layer is first needed.
var _ore := {}

## Layer -> {piece index: true} for the pieces dug out.
var _gone: Array[Dictionary] = []
## The first layer with anything left (LAYERS: down to bedrock).
var front := 0
## Layer -> its MeshInstance3D, made once it's needed (drawn from the face back to just past the
## deepest layer dug into).
var _layer_mesh: Array[MeshInstance3D] = []
## The piece under the crosshair: [layer, index], or [] for none.
var _aimed: Array = []
var _near := false
var _piece_shapes := {}  # layer * 1000 + index -> its CollisionShape3D, while near
var _check_in := 0.0
var _grit_in := 3.0
var _gave := false
## Seconds until a spent seam is whole again (0: not spent).
var regrow_left := 0.0
## Layer -> {crumb: true} for the crumbs dug out of pieces still there (plans/crumbs.md).
var _crumbs_out: Array[Dictionary] = []
## Layer -> its crumbs drawn (made once the player's near), and the texture hiding the dug ones.
var _crumb_meshes: Array[MeshInstance3D] = []
var _crumb_masks := {}  # layer -> [Image, ImageTexture]

static var _cache := {}  # template -> its pieces (see _template)


func _ready() -> void:
	add_to_group("ore_wall")
	visual.visible = true
	rubble.visible = false
	chips.color = chip_color
	_gone.resize(LAYERS)
	for k in LAYERS:
		_gone[k] = {}
	_layer_mesh.resize(LAYERS)
	_crumb_meshes.resize(LAYERS)
	_crumbs_out.resize(LAYERS)
	for k in LAYERS:
		_crumbs_out[k] = {}
	hits_left = 1
	_make_veins()
	_fit_box()
	_refresh_layers()
	for k in range(front, mini(front + 2, LAYERS)):  # (read now, while the world loads, not in a hitch when you walk up)
		_layer_crumbs(k)
	SaveGame.register(StringName("wall:" + String(save_id)) if not save_id.is_empty() else StringName("wall:%s" % get_path()), self)
	set_process(true)


func _process(delta: float) -> void:
	if regrow_left > 0.0:
		regrow_left -= delta
		if regrow_left <= 0.0:
			if _near:  # not while you're looking: try again in a bit
				regrow_left = 5.0
			else:
				_regrow()
	if _near:
		_grit_in -= delta
		if _grit_in <= 0.0:
			_grit_in = randf_range(SLAB_SETTLE.x, SLAB_SETTLE.y)
			_settle_grit()
	_check_in -= delta
	if _check_in > 0.0:
		return
	_check_in = 0.4
	var cam := get_viewport().get_camera_3d()
	var near := cam != null and cam.global_position.distance_to(global_transform * Vector3(0, HEIGHT * 0.5, -DEPTH * 0.5)) < NEAR
	if near != _near:
		_near = near
		_rebuild_shapes()
		if _near:
			_refresh_layers()  # (up close the layers are drawn as their crumbs)


# --- the template ----------------------------------------------------------------------------

## The baked panel's pieces, loaded once: per layer, {"mesh": the layer merged into one ArrayMesh
## (piece index + 1 in UV2.x; null until _read_layer), "pieces": [{"name", "mesh" (centred), "xform", "seed", "centre",
## "points" (hull, panel space), "links": [indices]}]}.
static func _template(n: int) -> Array:
	if _cache.has(n):
		return _cache[n]
	var base := "res://models/walls/panel_%d" % n
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(base + ".pieces.json"))
	var inst := (load(base + ".glb") as PackedScene).instantiate()
	var by_name := {}
	for m in inst.find_children("*", "MeshInstance3D", true, false):
		var xform := Transform3D.IDENTITY
		var node: Node = m
		while node != inst:
			xform = (node as Node3D).transform * xform if node is Node3D else xform
			node = node.get_parent()
		by_name[String(m.name)] = [(m as MeshInstance3D).mesh, xform]
	var layers := []
	for names: Array in data["layers"]:
		var index := {}
		var pieces := []
		for nm: String in names:
			if not by_name.has(nm):
				continue
			index[nm] = pieces.size()
			var s: Array = data["seeds"][nm]
			var mesh: Mesh = by_name[nm][0]
			var xf: Transform3D = by_name[nm][1]
			pieces.append({"name": nm, "mesh": mesh, "xform": xf, "seed": Vector3(s[0], s[1], s[2]),
				"centre": xf * mesh.get_aabb().get_center(), "points": PackedVector3Array(), "links": PackedInt32Array()})
		for nm: String in index:
			var links := PackedInt32Array()
			for o: String in data["links"].get(nm, []):
				if index.has(o):
					links.append(index[o])
			pieces[index[nm]]["links"] = links
		layers.append({"mesh": null, "pieces": pieces})  # (its mesh and hulls: _read_layer)
	inst.free()
	_cache[n] = layers
	return layers


## Layer k of template n with its pieces' hull points and its merged mesh: read the first time the
## layer's wanted (the deep ones aren't until you dig there), or from the baked file (BAKED).
static func _read_layer(n: int, k: int) -> Dictionary:
	var layer: Dictionary = _template(n)[k]
	if layer["mesh"] != null:
		return layer
	var pieces: Array = layer["pieces"]
	var baked := _baked(n, k)
	if baked and (baked.points as Array).size() == pieces.size():
		for i in pieces.size():
			pieces[i]["points"] = baked.points[i]
		layer["mesh"] = baked.layer
		return layer
	for piece: Dictionary in pieces:
		var seen := {}
		var points := PackedVector3Array()
		for v in MeshReads.vertices(piece["mesh"]):
			var p := ((piece["xform"] as Transform3D) * v).snappedf(0.005)
			if not seen.has(p):
				seen[p] = true
				points.append(p)
		piece["points"] = points
	layer["mesh"] = _merge(pieces)
	return layer


## The layers you meet first (tools/bake_walls.gd), read from the panels' models ahead of time: their
## thousands of pieces took 5 s to read back while the world loaded. Null for a layer not baked.
const BAKED := "res://models/walls/panel_%d_L%d.baked.res"

static func _baked(n: int, k: int) -> WallBake:
	var path := BAKED % [n, k]
	return load(path) as WallBake if use_baked and ResourceLoader.exists(path) else null

## Off for the tool that bakes them, and its test.
static var use_baked := true


## One mesh of a layer's pieces (all of them, or just `only`), each vertex carrying its piece's
## index + 1 in UV2.x (the shader hides broken pieces by it, and finds each piece's ore).
static func _merge(pieces: Array, only := PackedInt32Array()) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	for i in (only if not only.is_empty() else PackedInt32Array(range(pieces.size()))):
		var mesh: Mesh = pieces[i]["mesh"]
		var xf: Transform3D = pieces[i]["xform"]
		for s in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(s)
			var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] else PackedVector2Array()
			var col: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] else PackedColorArray()
			var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] else PackedInt32Array(range(v.size()))
			var at := verts.size()
			for k in v.size():
				verts.append(xf * v[k])
				normals.append((xf.basis * n[k]).normalized())
				uvs.append(uv[k] if not uv.is_empty() else Vector2.ZERO)
				uv2s.append(Vector2(i + 1, 0))
				colours.append(col[k] if not col.is_empty() else Color.WHITE)
			for k in idx:
				indices.append(at + k)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = indices
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


# --- veins -----------------------------------------------------------------------------------

## One or two sheets of ore through the panel, standing roughly across the face so each runs
## on in from the face through every layer: follow one in and it keeps going.
func _make_veins() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([vein_seed, template])
	_veins.clear()
	for v in 1 + (1 if rng.randf() < 0.35 else 0):
		var a := rng.randf() * TAU
		var n := Vector3(cos(a), sin(a), rng.randf_range(-0.3, 0.3)).normalized()
		var through := Vector3(rng.randf_range(-1.1, 1.1), rng.randf_range(0.6, 3.4), rng.randf_range(-3.5, -0.5))
		var k := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized() * rng.randf_range(0.9, 2.0)
		_veins.append([Vector4(n.x, n.y, n.z, n.dot(through)), Vector4(k.x, k.y, k.z, rng.randf_range(0.12, 0.3)),
			rng.randf_range(0.12, 0.18)])


## How far `p` (panel space) is from vein i's middle sheet (signed, m): the shader's vein_distance.
func _vein_distance(i: int, p: Vector3) -> float:
	var pl: Vector4 = _veins[i][0]
	var wv: Vector4 = _veins[i][1]
	var k := Vector3(wv.x, wv.y, wv.z)
	var phase := pl.w * 3.1
	var bow := sin(p.dot(k) + phase) * 0.6 + sin(p.dot(Vector3(k.z, k.x, k.y) * 1.7) + phase * 1.3) * 0.4
	return p.dot(Vector3(pl.x, pl.y, pl.z)) - pl.w + bow * wv.w


## Each piece's ore in layer k: a vein's if its core runs through the piece, else stone.
func _layer_ore(k: int) -> PackedInt32Array:
	if _ore.has(k):
		return _ore[k]
	var kinds := PackedInt32Array()
	var bonus := richness_base if richness_base >= 0 else roundi(RING_BONUS * float(ring) / maxf(rings - 1, 1))
	var richness := mini(k + bonus, RICHNESS.size() - 1)
	var vein_ore := []
	for v in _veins.size():
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([vein_seed, v, k])
		var choices: Array = RICHNESS[richness]
		vein_ore.append(choices[rng.randi() % choices.size()])
	for piece in _layer_pieces(k):
		var kind := STONE
		var best := INF
		for v in _veins.size():
			var core: float = _veins[v][2] * VEIN_CORE
			var near := absf(_vein_distance(v, piece["centre"]))
			for p: Vector3 in piece["points"]:
				near = minf(near, absf(_vein_distance(v, p)))
			if near < core and near < best:
				best = near
				kind = vein_ore[v]
		kinds.append(kind)
	_ore[k] = kinds
	return kinds


func _ore_of(p: Array) -> int:
	return _layer_ore(p[0])[p[1]] if not p.is_empty() else STONE


## The hit's needs (tool tier, Mining rating) are the piece's: ResourceNode's checks read them.
func _rate(p: Array) -> void:
	var kind := _ore_of(p)
	tool_tier = _tier_of(kind)
	required_level = ORES[kind]["level"] if kind != STONE else 1


## The pick tier a piece of this kind needs here.
func _tier_of(kind: int) -> int:
	return maxi(stone_tier, ORES[kind]["tier"] if kind != STONE else 0)


func _layer_pieces(layer: int) -> Array:
	return _read_layer(template, layer)["pieces"]


func _piece(layer: int, i: int) -> Dictionary:
	return _layer_pieces(layer)[i]


func _is_gone(layer: int, i: int) -> bool:
	return _gone[layer].has(i)


# --- drawing ---------------------------------------------------------------------------------

## The layers drawn: the face back to one past the deepest layer dug into (a gap shows what's
## behind it), capped at the last.
func _drawn_layers() -> Vector2i:
	var last := mini(front + 1, LAYERS - 1)
	for k in range(front, LAYERS):
		if not _gone[k].is_empty():
			last = maxi(last, mini(k + 1, LAYERS - 1))
	return Vector2i(front, last)


func _refresh_layers() -> void:
	var drawn := _drawn_layers()
	for k in LAYERS:
		var want := k >= drawn.x and k <= drawn.y and front < LAYERS
		if want and _layer_mesh[k] == null:
			_layer_mesh[k] = _make_layer(k)
		if want and _near and _crumb_meshes[k] == null and not _layer_crumbs(k).is_empty():
			_crumb_meshes[k] = _make_crumb_layer(k)
		if _crumb_meshes[k]:
			_crumb_meshes[k].visible = want
			_crumb_meshes[k].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if k == front else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if _layer_mesh[k]:
			_layer_mesh[k].visible = want
			if want:
				_update_mask(k)
	_refresh_slabs()
	_light_alcove()


func _make_layer(k: int) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = "Layer%d" % k
	m.mesh = _read_layer(template, k)["mesh"]
	m.material_override = _layer_material(k)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if k == front else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if draw_distance > 0.0:
		m.visibility_range_end = draw_distance
		m.visibility_range_end_margin = 12.0
		m.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	visual.add_child(m)
	_surfaces.append(m)
	_dress(m)
	return m


## The layer's own copy of the wall material, told where the veins run and which pieces carry ore.
func _layer_material(k: int) -> ShaderMaterial:
	var m := WALL_MATERIAL.duplicate() as ShaderMaterial
	var planes := PackedVector4Array()
	var waves := PackedVector4Array()
	var widths := PackedFloat32Array()
	for v in _veins:
		planes.append(v[0])
		waves.append(v[1])
		widths.append(v[2])
	m.set_shader_parameter("vein_count", _veins.size())
	m.set_shader_parameter("vein_plane", planes)
	m.set_shader_parameter("vein_wave", waves)
	m.set_shader_parameter("vein_width", widths)
	var kinds := _layer_ore(k).duplicate()
	kinds.resize(96)
	m.set_shader_parameter("piece_ore", kinds)
	var uvs := PackedVector2Array()
	for o in ORES:
		uvs.append(o.get("uv", Vector2.ZERO))
	uvs.resize(8)
	m.set_shader_parameter("ore_uv", uvs)
	return m


func _update_mask(k: int) -> void:
	var words := [0, 0, 0, 0]
	var hidden := _gone[k].keys()
	for s in _layer_slabs(k):  # (a loose slab is drawn on its own, standing out of the face)
		if _slab_live(k, s):
			hidden.append_array(Array(s))
	for i: int in hidden:
		if i < 96:
			words[i / 24] |= 1 << (i % 24)
	_layer_mesh[k].set_instance_shader_parameter("pieces_gone", Vector4(words[0], words[1], words[2], words[3]))
	if _crumb_meshes[k]:
		var hide := {}
		for i: int in hidden:
			hide[i] = true
		var mask: Array = _crumb_masks[k]
		var img: Image = mask[0]
		var crumbs: Array = _layer_crumbs(k)["crumbs"]
		for c in crumbs.size():
			var out: bool = _crumbs_out[k].has(c) or hide.has(crumbs[c]["block"])
			img.set_pixel(c % CRUMB_ROW, c / CRUMB_ROW, Color(1, 0, 0) if out else Color(0, 0, 0))
		(mask[1] as ImageTexture).update(img)


# --- light -----------------------------------------------------------------------------------
# Dug in under the cap rock the back of an alcove would be too dark to read the veins, so a soft
# warm light (the daylight spilling in, and bouncing off the fresh stone) fills it, more the
# deeper it goes. No shadows: it's a fill, not a lamp.

const ALCOVE_LIGHT := Color(1.0, 0.86, 0.68)
## The alcove gets its light once it's this deep (m), and is lit at most this bright.
const ALCOVE_LIT_FROM := 1.0
const ALCOVE_ENERGY := Vector2(0.25, 0.7)
var _alcove: OmniLight3D


func _light_alcove() -> void:
	var depth := minf(front, LAYERS) * LAYER_DEPTH
	if depth < ALCOVE_LIT_FROM:
		if _alcove:
			_alcove.visible = false
		return
	if _alcove == null:
		_alcove = OmniLight3D.new()
		_alcove.name = "AlcoveLight"
		_alcove.light_color = ALCOVE_LIGHT
		_alcove.shadow_enabled = false
		_alcove.light_specular = 0.15
		_alcove.omni_attenuation = 1.2
		_alcove.distance_fade_enabled = true
		_alcove.distance_fade_begin = 35.0
		_alcove.distance_fade_length = 10.0
		add_child(_alcove)
	_alcove.visible = true
	var t := clampf((depth - ALCOVE_LIT_FROM) / (DEPTH - ALCOVE_LIT_FROM), 0.0, 1.0)
	_alcove.light_energy = lerpf(ALCOVE_ENERGY.x, ALCOVE_ENERGY.y, t)
	_alcove.omni_range = depth + 2.0
	_alcove.position = Vector3(0, HEIGHT * 0.55, -depth * 0.5 + 0.4)


# --- collision -------------------------------------------------------------------------------

## One box over what's left of the panel (the base scene's CollisionShape3D): all of it while the
## player is far off; behind the drawn layers while near, where the pieces have their own hulls.
func _fit_box() -> void:
	var from := front
	if _near:
		from = _drawn_layers().y + 1
	if from >= LAYERS:
		collision.set_deferred("disabled", true)
		return
	collision.set_deferred("disabled", false)
	var box := BoxShape3D.new()
	var front_z := -from * LAYER_DEPTH - (0.15 if _near else 0.0)  # (near: clear of the hulls in front)
	var back := DEPTH - BACK_CLEAR
	box.size = Vector3(WIDTH, HEIGHT, maxf(back + front_z, 0.05))
	collision.shape = box
	collision.position = Vector3(0, HEIGHT * 0.5, (front_z - back) * 0.5)


func _rebuild_shapes() -> void:
	for s: Node in _piece_shapes.values():
		s.queue_free()
	_piece_shapes.clear()
	if _near:
		var drawn := _drawn_layers()
		for k in range(drawn.x, drawn.y + 1):
			for i in _layer_pieces(k).size():
				if not _is_gone(k, i):
					_add_shape(k, i)
	_fit_box()


func _add_shape(k: int, i: int) -> void:
	var shape := CollisionShape3D.new()
	var hull := ConvexPolygonShape3D.new()
	hull.points = _piece(k, i)["points"]
	shape.shape = hull
	add_child(shape)
	_piece_shapes[k * 1000 + i] = shape


func _drop_shape(k: int, i: int) -> void:
	var s: Node = _piece_shapes.get(k * 1000 + i)
	if s:
		s.queue_free()
		_piece_shapes.erase(k * 1000 + i)


# --- aiming ----------------------------------------------------------------------------------

## The piece a point on the wall's surface belongs to (pieces are Voronoi cells: the one whose
## seed is nearest a point just inside the surface), among those still there in the drawn layers.
func _piece_at(point: Vector3, normal: Vector3) -> Array:
	var p := to_local(point - normal * AIM_DEPTH)
	var drawn := _drawn_layers()
	var best: Array = []
	var best_d := INF
	for k in range(drawn.x, drawn.y + 1):
		var pieces := _layer_pieces(k)
		for i in pieces.size():
			if _is_gone(k, i):
				continue
			var d := (pieces[i]["seed"] as Vector3).distance_squared_to(p)
			if d < best_d:
				best_d = d
				best = [k, i]
	return best


## Called by the player while the crosshair is on the wall: lights the piece it's on.
func aim_at(point: Vector3, normal: Vector3) -> void:
	_popup_at = point + normal * 0.3
	var aimed := _piece_at(point, normal)
	if aimed == _aimed:
		return
	_aimed = aimed
	_rate(_aimed)
	_show_aim()


## Popups (XP, "Needs Iron pick") come up by the piece being worked, not over the whole panel.
var _popup_at := Vector3.ZERO


func _popup_pos() -> Vector3:
	return _popup_at if _popup_at != Vector3.ZERO else global_position + Vector3.UP * popup_height


func _show_aim() -> void:
	for k in LAYERS:
		for m in [_layer_mesh[k], _crumb_meshes[k]]:
			if m:
				m.set_instance_shader_parameter("aim_piece", float(_aimed[1]) if not _aimed.is_empty() and _aimed[0] == k else -1.0)
	for key: int in _slab_mesh:  # (a loose slab's pieces are drawn there)
		_slab_mesh[key].set_instance_shader_parameter("aim_piece", float(_aimed[1]) if not _aimed.is_empty() and _aimed[0] == key / 100 else -1.0)


func is_available() -> bool:
	return front < LAYERS and not (spent_at > 0 and regrow_left > 0.0) and not _gave


func set_highlighted(on: bool) -> void:
	for s in _surfaces:
		s.set_instance_shader_parameter("highlight", 1.0 if on else 0.0)
	if not on:
		_aimed = []
		_show_aim()


# --- loose slabs -----------------------------------------------------------------------------
# A few clusters of pieces in each layer have worked loose (the rocks' fault, grown up): once
# their layer is the face, each stands a few cm proud of it and tips out at the top, a dark crack
# round it, and every so often lets a little grit fall. Strike one anywhere, or dig out what's
# under it, and the whole slab comes down at once. Your pick has to be able to take every piece
# in it, or it holds.

const SLAB_LAYERS := preload("res://audio/mining/slab.tres")
const SLABS_PER_LAYER := 2
const SLAB_SIZE := Vector2i(5, 7)
const SLAB_OUT := 0.04
const SLAB_TIP := 0.03
const SLAB_SETTLE := Vector2(3.0, 6.0)
## Once this share of a layer is dug out, the rest of it comes away.
const CRUMBLE_AT := 0.85

var _slabs := {}  # layer -> its slabs (each the indices of its pieces)
var _slab_mesh := {}  # layer * 100 + slab -> the slab drawn on its own, while it's loose
## How many slabs have come down (tools/wall_closeup.gd reports it).
var slabs_dropped := 0


## Layer k's slabs: grown out from pieces off the floor, through the pieces they touch.
func _layer_slabs(k: int) -> Array:
	if _slabs.has(k):
		return _slabs[k]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([vein_seed, template, k, "slab"])
	var pieces := _layer_pieces(k)
	var taken := {}
	var out := []
	for tries in 40:
		if out.size() >= SLABS_PER_LAYER:
			break
		var start := rng.randi() % pieces.size()
		var c: Vector3 = pieces[start]["centre"]
		if taken.has(start) or c.y < 1.0 or c.y > HEIGHT - 0.6 or absf(c.x) > WIDTH * 0.5 - 0.4:
			continue
		var want := rng.randi_range(SLAB_SIZE.x, SLAB_SIZE.y)
		var slab := PackedInt32Array([start])
		var edge := [start]
		while slab.size() < want and not edge.is_empty():
			var at: int = edge.pop_at(rng.randi() % edge.size())
			for o in pieces[at]["links"]:
				if slab.size() < want and not taken.has(o) and not o in slab:
					slab.append(o)
					edge.append(o)
		if slab.size() < SLAB_SIZE.x:
			continue
		for i in slab:
			taken[i] = true
		out.append(slab)
	_slabs[k] = out
	return out


## A slab is loose while it's whole and its layer is the face.
func _slab_live(k: int, slab: PackedInt32Array) -> bool:
	if k != front:
		return false
	for i in slab:
		if _is_gone(k, i):
			return false
	return true


## The loose slab piece p is in, or empty.
func _slab_holding(p: Array) -> PackedInt32Array:
	for s: PackedInt32Array in _layer_slabs(p[0]):
		if p[1] in s and _slab_live(p[0], s):
			return s
	return PackedInt32Array()


## The best pick any piece in the slab needs.
func _slab_hardest(k: int, slab: PackedInt32Array) -> int:
	var t := 0
	for i in slab:
		var kind := _ore_of([k, i])
		t = maxi(t, _tier_of(kind))
	return t


func _slab_centre(k: int, slab: PackedInt32Array) -> Vector3:
	var c := Vector3.ZERO
	for i in slab:
		c += _piece(k, i)["centre"]
	return c / slab.size()


## The loose slabs drawn on their own, standing out and tipped; the rest back in their layer.
func _refresh_slabs() -> void:
	var live := {}
	if front < LAYERS:
		var slabs := _layer_slabs(front)
		for s in slabs.size():
			if _slab_live(front, slabs[s]):
				live[front * 100 + s] = slabs[s]
	for key in _slab_mesh.keys():
		if not live.has(key):
			_surfaces.erase(_slab_mesh[key])
			_slab_mesh[key].queue_free()
			_slab_mesh.erase(key)
	var shadow := Vector4.ZERO
	for key: int in live:
		var slab: PackedInt32Array = live[key]
		var c := _slab_centre(front, slab)
		var across := 0.0
		var foot := INF
		for i in slab:
			across = maxf(across, (_piece(front, i)["centre"] as Vector3).distance_to(c))
			for p: Vector3 in _piece(front, i)["points"]:
				foot = minf(foot, p.y)
		if not _slab_mesh.has(key):
			var m := MeshInstance3D.new()
			m.name = "Slab%d" % key
			m.mesh = _merge(_layer_pieces(front), slab)
			m.material_override = _layer_mesh[front].material_override
			m.visibility_range_end = draw_distance
			# out from the face, and tipped out at the top about its foot
			var pivot := Vector3(c.x, foot, c.z)
			var tip := Transform3D(Basis(Vector3.RIGHT, SLAB_TIP), pivot) * Transform3D(Basis.IDENTITY, -pivot)
			m.transform = Transform3D(Basis.IDENTITY, Vector3(0, 0, SLAB_OUT)) * tip
			visual.add_child(m)
			_surfaces.append(m)
			_dress(m)
			_slab_mesh[key] = m
		var w := global_transform * c
		var gap := Vector4(w.x, w.y, w.z, across + 0.6)
		_slab_mesh[key].set_instance_shader_parameter("fault_shadow", gap)
		if shadow == Vector4.ZERO:
			shadow = gap  # (the layer takes one: the first slab's)
	if front < LAYERS and _layer_mesh[front]:
		_layer_mesh[front].set_instance_shader_parameter("fault_shadow", shadow)


## The loose slab nothing holds up any more (every piece under it in its layer dug out, and it's
## off the floor), as [layer, slab], or empty.
func _undercut() -> Array:
	if front >= LAYERS:
		return []
	for slab: PackedInt32Array in _layer_slabs(front):
		if not _slab_live(front, slab) or not Tools.can_work(tool_type, _slab_hardest(front, slab)):
			continue
		var held := false
		for i in slab:
			var me: Dictionary = _piece(front, i)
			for p: Vector3 in me["points"]:
				held = held or p.y < 0.15  # (on the floor)
			for o in me["links"]:
				if not o in slab and not _is_gone(front, o) \
						and (_piece(front, o)["centre"] as Vector3).y < (me["centre"] as Vector3).y - 0.05:
					held = true
		if not held:
			return [front, slab]
	return []


## The whole slab comes away: every piece of it thrown, its ore spilled, a deep crack and rumble.
func _drop_slab(k: int, slab: PackedInt32Array, info: HitInfo) -> void:
	var c := global_transform * _slab_centre(k, slab)
	slabs_dropped += 1
	var xp := 0
	var drawn: MeshInstance3D = null  # (a loose slab is drawn on its own: it slumps out as one)
	for key: int in _slab_mesh:
		if key / 100 == k and _layer_slabs(k)[key % 100] == slab:
			drawn = _slab_mesh[key]
	if drawn:
		var whole := drawn.duplicate() as MeshInstance3D
		whole.set_instance_shader_parameter("aim_piece", -1.0)
		Crumble.slump(get_parent(), whole, drawn.global_transform, global_basis.z, hit_fx, chip_color, Color(0, 0, 0, 0), [get_rid()])
		_gravel(c, 8)
	for i in slab:
		if _is_gone(k, i):
			continue
		var kind := _ore_of([k, i])
		xp += ORES[kind]["xp"] if kind != STONE else xp_per_hit
		_pop_piece(k, i, info, drawn != null)
	_popup_at = c + global_basis.z * 0.6
	PopupText.spawn(get_parent(), _popup_at + Vector3.UP * 0.5, "Slab!", ore_color, 13)
	_award_xp(xp * 2, true)
	Sfx.play_at(SLAB_LAYERS, c)
	_play(break_audio, break_sfx, 0.8)
	Juice.shake(shake_break)
	HitFx.star(get_parent(), info.position + info.normal * 0.1, STAR_TIP, 2.5)
	last_impact = 2.0
	_dug(info)  # (and anything it was holding up in turn)


## A piece of the face left on its own (nothing beside it in its layer) crumbles out, and once
## most of a layer is gone so does the rest of it: no hunting round the corners for the last few.
func _crumble(info: HitInfo) -> void:
	if front >= LAYERS:
		return
	var all := float(_gone[front].size()) / _layer_pieces(front).size() >= CRUMBLE_AT
	for i in _layer_pieces(front).size():
		if _is_gone(front, i):
			continue
		var alone := true
		for o in _piece(front, i)["links"]:
			alone = alone and _is_gone(front, o)
		var kind := _ore_of([front, i])
		if (alone or all) and Tools.can_work(tool_type, _tier_of(kind)):
			_award_xp(ORES[kind]["xp"] if kind != STONE else xp_per_hit)
			_pop_piece(front, i, info)


## Now and then a loose slab lets a pinch of grit fall from the crack under it.
func _settle_grit() -> void:
	if front >= LAYERS or _slab_mesh.is_empty():
		return
	var key: int = _slab_mesh.keys().pick_random()
	var slab: PackedInt32Array = _layer_slabs(front)[key % 100]
	var under := _slab_centre(front, slab)
	var foot := INF
	for i in slab:
		for p: Vector3 in _piece(front, i)["points"]:
			foot = minf(foot, p.y)
	under.y = foot
	var grit := chips.duplicate() as CPUParticles3D
	grit.one_shot = true
	grit.explosiveness = 0.4
	grit.amount = randi_range(4, 8)
	grit.lifetime = 1.0
	grit.direction = Vector3.DOWN
	grit.spread = 30.0
	grit.initial_velocity_min = 0.1
	grit.initial_velocity_max = 0.5
	grit.scale_amount_min = 0.2
	grit.scale_amount_max = 0.45
	grit.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	grit.emission_box_extents = Vector3(0.3, 0.02, 0.05)
	grit.color = chip_color.lightened(0.1)
	add_child(grit)
	grit.position = under + Vector3(0, 0, SLAB_OUT + 0.03)
	grit.emitting = true
	grit.finished.connect(grit.queue_free)


# --- digging ---------------------------------------------------------------------------------

func hit(info: HitInfo) -> bool:
	if not is_available():
		return false
	var crumb := _crumb_at(info.position)  # (a layer of crumbs: the crumb struck says which piece)
	var struck := [crumb[0], _layer_crumbs(crumb[0])["crumbs"][crumb[1]]["block"]] if not crumb.is_empty() \
		else _piece_at(info.position, info.normal)
	if struck.is_empty():
		return false
	_popup_at = info.position + info.normal * 0.3
	_rate(struck)
	var slab := _slab_holding(struck)
	if not slab.is_empty():  # a loose slab: struck anywhere, it all comes down
		var hardest := _slab_hardest(struck[0], slab)
		if not Tools.can_work(tool_type, hardest):
			tool_tier = hardest
			_deflect(info)
			return false
		_drop_slab(struck[0], slab, info)
		return true
	if not can_gather():  # a vein your pick can't take yet: it rings off it
		_deflect(info)
		return false
	_cut += (1.0 + Tools.tiers_above(tool_type, tool_tier)) * _power_scale() * _dig_scale()
	var cuts := int(_cut)
	_cut -= cuts
	var double := cuts > 0 and randf() < Village.stat(&"double_hit_chance")
	_hit_effects(info, 1.0)
	last_impact = 1.0
	if cuts == 0:  # under-levelled: a hit that falls short of knocking anything out
		PopupText.spawn(get_parent(), info.position + Vector3.UP * 0.4, under_text(), UNDER_COLOR, 7)
		Sfx.play_at(hit_layers, info.position)
		return true
	if double:
		PopupText.spawn(get_parent(), info.position + Vector3.UP * 0.5, "Sharp!", SHARP_COLOR, 9)
	# a piece and maybe a neighbour; a better pick takes a neighbour or two more
	var out := _dig_crumbs_from(crumb, info, mini(cuts - 1, 2) + (1 if double else 0)) if not crumb.is_empty() \
		else _knock_out_from(struck, info, randi_range(0, 1) + mini(cuts - 1, 2) + (1 if double else 0))
	Sfx.play_at(hit_layers, info.position, randf_range(0.95, 1.05) - TIER_PITCH * _tool_tier(),
		(2.0 if out.size() > 2 else 0.0) + TIER_DB * _tool_tier())
	var xp := 0
	var ore := false
	for p in out:
		var kind := _ore_of(p)
		xp += ORES[kind]["xp"] if kind != STONE else xp_per_hit
		ore = ore or kind != STONE
	_award_xp(xp, ore)
	last_impact = 1.5 if out.size() > 2 or ore else 1.0
	_dug(info)
	return true


## Knocks out the piece struck and up to `extra` of its neighbours nearest the hit. The pieces
## that came out, as [layer, index].
func _knock_out_from(struck: Array, info: HitInfo, extra: int) -> Array:
	var k: int = struck[0]
	var at := to_local(info.position)
	var near: Array = []
	for o in _piece(k, struck[1])["links"]:  # (not a vein your pick can't take: it stays put)
		var kind := _ore_of([k, o])
		if not _is_gone(k, o) and Tools.can_work(tool_type, _tier_of(kind)) 				and _slab_holding([k, o]).is_empty():  # (a loose slab comes down whole, or not at all)
			near.append(o)
	near.sort_custom(func(a: int, b: int) -> bool:
		return (_piece(k, a)["centre"] as Vector3).distance_squared_to(at) < (_piece(k, b)["centre"] as Vector3).distance_squared_to(at))
	var out: Array = [struck]
	for o in near.slice(0, maxi(extra, 0)):
		out.append([k, o])
	for p in out:
		_pop_piece(p[0], p[1], info)
	return out


## Takes a piece out of the wall: it falls out of the face and crumbles to dust at the foot
## (Crumble), leaving a little gravel. `quiet`: just gone (a slab slumps as one).
func _pop_piece(k: int, i: int, info: HitInfo, quiet := false, by_crumbs := false) -> void:
	_gone[k][i] = true
	_drop_shape(k, i)
	var kind := _ore_of([k, i])
	var c := global_transform * (_piece(k, i)["centre"] as Vector3)
	var ore_tint: Color = ORES[kind]["color"] if kind != STONE else Color(0, 0, 0, 0)
	if by_crumbs:  # dug at crumb by crumb: what's left of it crumbles the same way
		var puffs := 1
		for n: int in _layer_crumbs(k)["by_block"].get(i, []):
			if not _crumbs_out[k].has(n):
				_wall_crumb_out(k, n, info, 0.5 if puffs > 0 else 0.0)
				puffs -= 1
		_gravel(c, 2)
	elif not quiet:
		var piece := MeshInstance3D.new()
		piece.mesh = _piece(k, i)["mesh"]
		piece.material_override = ROCK_MATERIAL
		if kind != STONE:  # (on its own it's drawn without its vein: tinted the ore's colour instead)
			piece.set_instance_shader_parameter("albedo", Color.WHITE.lerp(ORES[kind]["color"], 0.45))
		var xf: Transform3D = global_transform * (_piece(k, i)["xform"] as Transform3D)
		var out := (global_basis * Vector3(0, 0.3, 1)).normalized()
		Crumble.bit(get_parent(), piece, xf.orthonormalized(), (out + (info.from - info.position).normalized() * 0.3).normalized(),
			hit_fx, chip_color, ore_tint, 0.5, [get_rid()])
		_gravel(c, 2)
	if hit_fx:
		HitFx.spawn(hit_fx, get_parent(), c, info.normal, -info.normal, chip_color, ore_tint, 0.6)
	if kind != STONE:  # a piece of vein: its ore spills out toward you
		var toward := -info.away()
		var vel := toward * randf_range(1.0, 2.0) + Vector3.UP * randf_range(2.5, 3.5) \
			+ Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * 0.6
		var p := PICKUP_SCENE.instantiate()
		p.item = ORES[kind]["item"]
		p.skill = &"mining"
		p.icon = Items.icon(p.item)
		get_parent().add_child(p)
		p.launch(c + global_basis.z * 0.3, vel, 0.05)
		if spent_at > 0 and randf() < Village.stat(&"mine_ore"):  # (the smithy's ore sorter: a bit more)
			var extra := PICKUP_SCENE.instantiate()
			extra.item = ORES[kind]["item"]
			extra.skill = &"mining"
			extra.icon = Items.icon(extra.item)
			get_parent().add_child(extra)
			extra.launch(c + global_basis.z * 0.3, vel * 0.9 + Vector3(0.4, 0, 0), 0.05)


## After pieces come out: any loose slab they undercut falls, the layers drawn, the face moving
## back once a layer's gone, the hulls and box, the save.
func _dug(info: HitInfo) -> void:
	var fell := _undercut()
	if not fell.is_empty():
		_drop_slab(fell[0], fell[1], info)
		return
	_crumble(info)
	while front < LAYERS and _gone[front].size() >= _template(template)[front]["pieces"].size():
		front += 1
		_layer_cleared()
	_check_depth()
	_aimed = []
	_refresh_layers()
	if _near:
		_rebuild_shapes()
	else:
		_fit_box()
	SaveGame.mark_dirty()


func _layer_cleared() -> void:
	if _layer_mesh[front - 1]:
		_layer_mesh[front - 1].visible = false
	if _crumb_meshes[front - 1]:
		_crumb_meshes[front - 1].visible = false
	var at := global_transform * Vector3(0, HEIGHT * 0.6, -front * LAYER_DEPTH)
	if front >= LAYERS:
		PopupText.spawn(get_parent(), at, "Bedrock!", ore_color, 12)
		_award_xp(xp_on_break * 2, true)
	else:
		PopupText.spawn(get_parent(), at, "Layer %d of %d" % [front + 1, LAYERS], ore_color, 11)
		_award_xp(xp_on_break, true)
	Juice.shake(shake_break * 0.5)


func pull(info: HitInfo) -> void:
	Sfx.play_at(pull_layers, info.position)
	var piece := MeshInstance3D.new()
	piece.mesh = BoxMesh.new()
	piece.material_override = NODE_SURFACE
	piece.set_instance_shader_parameter("albedo", chip_color)
	var rot := Basis.from_euler(Vector3(randf(), randf(), randf()) * TAU)
	Crumble.bit(get_parent(), piece, Transform3D(rot.scaled(Vector3.ONE * 0.12), info.position + info.normal * 0.06),
		(info.normal - info.away() * 0.6).normalized(), hit_fx, chip_color, Color(0, 0, 0, 0), 0.0, [get_rid()])


var _gravel_mm: Crumble.Gravel


## A few specks of gravel on the ground under `at` (world), fading after a while.
func _gravel(at: Vector3, count: int) -> void:
	if _gravel_mm == null:
		_gravel_mm = Crumble.Gravel.new()
		add_child(_gravel_mm)
	_gravel_mm.add(at, count, chip_color, [get_rid()])


## Debug and tools: the first `n` layers dug out at once.
func dig_layers(n: int) -> void:
	for k in mini(n, LAYERS):
		for i in _layer_pieces(k).size():
			_gone[k][i] = true
	front = 0
	while front < LAYERS and _gone[front].size() >= _template(template)[front]["pieces"].size():
		front += 1
	_refresh_layers()
	_rebuild_shapes()
	SaveGame.mark_dirty()
	_check_depth()


## A dig face (the Veiled Hollow's plugs) goes faster with the smithy's tool rack (dig_speed).
func _dig_scale() -> float:
	if give_way_at <= 0:
		return 1.0
	return 1.0 + Village.stat(&"dig_speed")


## Dug back far enough: a dig face gives way, a seam is spent (and starts growing back).
func _check_depth() -> void:
	if give_way_at > 0 and not _gave and _dug_share(give_way_at) >= GIVE_WAY_SHARE:
		_gave = true
		gave_way.emit()
	if spent_at > 0 and regrow_left <= 0.0 and _dug_share(spent_at) >= SPENT_SHARE:
		regrow_left = maxf(regrow_time * (1.0 - Village.stat(&"rock_regrow")), 1.0)
		spent.emit()


## The share of the pieces in the first `layers` layers that are dug out.
func _dug_share(layers: int) -> float:
	var gone := 0
	var all := 0
	for k in mini(layers, LAYERS):
		gone += _gone[k].size()
		all += _layer_pieces(k).size()
	return float(gone) / maxf(all, 1.0)


## A spent seam whole again: every piece back, its veins as they were.
func _regrow() -> void:
	regrow_left = 0.0
	for k in LAYERS:
		_gone[k].clear()
		_crumbs_out[k].clear()
	front = 0
	for k in LAYERS:
		if _layer_mesh[k]:
			_layer_mesh[k].visible = true
	_refresh_layers()
	_fit_box()
	SaveGame.mark_dirty()


## Tools: how many pieces of each ore (ORES index -> count) layer k holds.
func ore_count(k: int) -> Dictionary:
	var out := {}
	for kind in _layer_ore(k):
		out[kind] = out.get(kind, 0) + 1
	return out


# --- crumbs ----------------------------------------------------------------------------------
# (plans/crumbs.md) Every piece is baked into crumbs (tools/blender/make_crumbs.py, a glb a layer:
# models/walls/panel_<n>_L<k>_crumbs.glb): a skin of ~13 cm crumbs on the face side and a core
# behind. A swing takes the crumb nearest the hit and a couple of its neighbours; once a piece has
# lost WALL_SPENT of its skin, or its core, the rest of it crumbles. Pieces are still what's
# saved, held up, gated by ore and paid for. Up close (CRUMB_NEAR) a layer is drawn as its crumbs.

## Neighbours a swing takes besides the crumb struck (a better pick, a Sharp! hit: more).
const WALL_KNOCK := 2
## A piece crumbles once this share of its skin is dug out.
const WALL_SPENT := 0.25

static var _crumb_layers := {}  # template * 100 + layer -> {"crumbs", "mesh", "by_block"} ({}: none)
static var _crumb_data := {}  # template -> the crumbs table of its .pieces.json


## Layer k's crumbs (shared by every panel cut like this one): [{"block" (piece index), "mesh",
## "xform" and "centre" (panel space), "core", "links"}], their merged mesh, and piece -> crumbs.
func _layer_crumbs(k: int) -> Dictionary:
	var key := template * 100 + k
	if _crumb_layers.has(key):
		return _crumb_layers[key]
	var base := "res://models/walls/panel_%d" % template
	var path := "%s_L%d_crumbs.glb" % [base, k]
	if not ResourceLoader.exists(path):
		_crumb_layers[key] = {}
		return {}
	if not _crumb_data.has(template):
		_crumb_data[template] = JSON.parse_string(FileAccess.get_file_as_string(base + ".pieces.json")).get("crumbs", {})
	var data: Dictionary = _crumb_data[template]
	var meshes := ResourceNode.crumb_meshes(path)
	var block_of := {}
	var pieces := _layer_pieces(k)
	for i in pieces.size():
		block_of[pieces[i]["name"]] = i
	var names: Array = meshes.keys().filter(func(n: String) -> bool:
		return data.has(n) and block_of.has(data[n]["block"]))
	names.sort()
	var index := {}
	for i in names.size():
		index[names[i]] = i
	var crumbs := []
	var by_block := {}
	for i in names.size():
		var d: Dictionary = data[names[i]]
		var mesh: Mesh = meshes[names[i]][0]
		var xf: Transform3D = meshes[names[i]][1]
		var links := PackedInt32Array()
		for l: String in d["links"]:
			if index.has(l):
				links.append(index[l])
		var block: int = block_of[d["block"]]
		crumbs.append({"block": block, "mesh": mesh, "xform": xf, "centre": xf * mesh.get_aabb().get_center(),
			"core": bool(d["core"]), "links": links})
		(by_block.get_or_add(block, []) as Array).append(i)
	var baked := _baked(template, k)
	var whole := baked != null and baked.crumb_count == crumbs.size()
	var out := {"crumbs": crumbs, "mesh": baked.crumbs if whole else ResourceNode.merge_crumbs(crumbs), "by_block": by_block}
	_crumb_layers[key] = out
	return out


## Layer k drawn as its crumbs, up close; the layer's pieces take over further off.
func _make_crumb_layer(k: int) -> MeshInstance3D:
	var crumbs: Dictionary = _layer_crumbs(k)
	var img := Image.create_empty(CRUMB_ROW, ceili(float(crumbs["crumbs"].size()) / CRUMB_ROW), false, Image.FORMAT_R8)
	var tex := ImageTexture.create_from_image(img)
	_crumb_masks[k] = [img, tex]
	var mat := _layer_mesh[k].material_override.duplicate() as ShaderMaterial
	mat.set_shader_parameter("use_crumbs", true)
	mat.set_shader_parameter("crumbs_gone", tex)
	var m := MeshInstance3D.new()
	m.name = "Crumbs%d" % k
	m.mesh = crumbs["mesh"]
	m.material_override = mat
	m.layers = _layer_mesh[k].layers
	m.visibility_range_end = CRUMB_NEAR
	m.visibility_range_end_margin = 1.0
	visual.add_child(m)
	_surfaces.append(m)
	_dress(m)
	_layer_mesh[k].visibility_range_begin = CRUMB_NEAR
	_layer_mesh[k].visibility_range_begin_margin = 1.0
	return m


## The crumb still there nearest a point on the wall (world), in the layers drawn, as [layer,
## crumb]; the skin before a core. Empty when the layers have no crumbs.
func _crumb_at(point: Vector3) -> Array:
	var p := to_local(point)
	var drawn := _drawn_layers()
	var best: Array = []
	var best_d := INF
	for k in range(drawn.x, drawn.y + 1):
		var layer := _layer_crumbs(k)
		if layer.is_empty():
			return []
		var crumbs: Array = layer["crumbs"]
		for c in crumbs.size():
			if _crumbs_out[k].has(c) or _is_gone(k, crumbs[c]["block"]):
				continue
			var d := (crumbs[c]["centre"] as Vector3).distance_to(p) + (CORE_SHY if crumbs[c]["core"] else 0.0)
			if d < best_d:
				best_d = d
				best = [k, c]
	return best


## A swing on a wall of crumbs: the crumb struck and WALL_KNOCK + `extra` of its neighbours come
## out (not a vein your pick can't take, nor a loose slab's); a piece that's lost enough crumbles.
## The pieces that came out, as [layer, index].
func _dig_crumbs_from(struck: Array, info: HitInfo, extra: int) -> Array:
	var k: int = struck[0]
	var crumbs: Array = _layer_crumbs(k)["crumbs"]
	var at := to_local(info.position)
	var take: Array = [struck[1]]
	if not crumbs[struck[1]]["core"]:
		var near: Array = Array(crumbs[struck[1]]["links"]).filter(func(o: int) -> bool:
			var b: int = crumbs[o]["block"]
			return not _crumbs_out[k].has(o) and not crumbs[o]["core"] and not _is_gone(k, b) \
				and Tools.can_work(tool_type, _tier_of(_ore_of([k, b]))) and _slab_holding([k, b]).is_empty())
		var own: int = crumbs[struck[1]]["block"]  # (the piece struck first: the dent goes into it)
		near.sort_custom(func(a: int, b: int) -> bool:
			var da := (crumbs[a]["centre"] as Vector3).distance_to(at) + (0.0 if crumbs[a]["block"] == own else 0.25)
			var db := (crumbs[b]["centre"] as Vector3).distance_to(at) + (0.0 if crumbs[b]["block"] == own else 0.25)
			return da < db)
		take.append_array(near.slice(0, WALL_KNOCK + maxi(extra, 0)))
	var touched := {}
	for c: int in take:
		_wall_crumb_out(k, c, info, 0.4 if c == struck[1] else 0.0)
		touched[crumbs[c]["block"]] = true
	var out: Array = []
	for b: int in touched:
		if not _is_gone(k, b) and _wall_spent(k, b):
			_pop_piece(k, b, info, false, true)
			out.append([k, b])
	return out


## Piece i of layer k has lost its core, or WALL_SPENT of its skin.
func _wall_spent(k: int, i: int) -> bool:
	var crumbs: Array = _layer_crumbs(k)["crumbs"]
	var skin := 0
	var dug := 0
	for c: int in _layer_crumbs(k)["by_block"].get(i, []):
		if crumbs[c]["core"]:
			if _crumbs_out[k].has(c):
				return true
			continue
		skin += 1
		dug += 1 if _crumbs_out[k].has(c) else 0
	return skin == 0 or float(dug) / skin >= WALL_SPENT


## Crumb c of layer k comes out of the face and crumbles to dust at the foot (Crumble).
func _wall_crumb_out(k: int, c: int, info: HitInfo, puff: float) -> void:
	_crumbs_out[k][c] = true
	var crumb: Dictionary = _layer_crumbs(k)["crumbs"][c]
	var kind := _ore_of([k, crumb["block"]])
	var piece := MeshInstance3D.new()
	piece.mesh = crumb["mesh"]
	piece.material_override = ROCK_MATERIAL
	if kind != STONE:  # (on its own it's drawn without its vein: tinted the ore's colour instead)
		piece.set_instance_shader_parameter("albedo", Color.WHITE.lerp(ORES[kind]["color"], 0.45))
	var out := (global_basis * Vector3(0, 0.3, 1)).normalized()
	Crumble.bit(get_parent(), piece, global_transform * (crumb["xform"] as Transform3D),
		(out + (info.from - info.position).normalized() * 0.3).normalized(), hit_fx, chip_color,
		ORES[kind]["color"] if kind != STONE else Color(0, 0, 0, 0), puff, [get_rid()])
	if puff > 0.0:
		_gravel(global_transform * (crumb["centre"] as Vector3), 1)


# --- saving ----------------------------------------------------------------------------------

func to_dict() -> Dictionary:
	var gone := []
	var crumbs := []
	for k in LAYERS:
		gone.append(_gone[k].keys())
		crumbs.append(_crumbs_out[k].keys())
	var d := {"gone": gone}
	if crumbs.any(func(l: Array) -> bool: return not l.is_empty()):
		d["crumbs"] = crumbs
	if regrow_left > 0.0:
		d["regrow"] = regrow_left
	return d


func from_dict(d: Dictionary) -> void:
	var gone: Array = d.get("gone", [])
	regrow_left = float(d.get("regrow", 0.0))
	_check_depth.call_deferred()  # (a face dug far enough in an older version gives way now)
	for k in mini(gone.size(), LAYERS):
		_gone[k].clear()
		for i in gone[k]:
			if int(i) < _template(template)[k]["pieces"].size():
				_gone[k][int(i)] = true
	var crumbs: Array = d.get("crumbs", [])
	for k in mini(crumbs.size(), LAYERS):
		_crumbs_out[k].clear()
		for c in crumbs[k]:
			_crumbs_out[k][int(c)] = true
	front = 0
	while front < LAYERS and _gone[front].size() >= _template(template)[front]["pieces"].size():
		front += 1
	_refresh_layers()
	_rebuild_shapes()
