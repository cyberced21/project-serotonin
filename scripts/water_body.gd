class_name WaterBody
extends Area3D
## A body of water: its surface height plus a volume (this Area3D's box CollisionShape3D) that
## covers it. Other systems ask it questions rather than tracking overlaps:
##   WaterBody.depth_at(pos)   — how deep the water is at a point (0 when not in any water)
##   WaterBody.surface_at(pos) — the WaterBody at a point, or null
## Used for wading speed, water footsteps / ripples, and (later) fish bounds and the spear.

## World height of the water surface. Keep the Surface mesh and terrain (WATER_LEVEL in
## tools/generate_test_terrain.gd) in sync with this.
@export var surface_height := -0.15
## The current (m/s, world space, downstream): rivers carry a float down it and station-holding
## fish face up into it. Zero for ponds and lakes.
@export var flow := Vector3.ZERO
## If set, the water's shore (world XZ, a little past it): only inside it is wet, not the whole box
## (a raised pond's box would reach over lower ground beside it: plans/frostveil.md).
@export var outline := PackedVector2Array()
## How big its waves are (Waves, plans/water.md): 1 is the lake's chop. Below 0: by its size (a
## wide water gets the chop, a pond a gentle ripple). Its Surface is told (the shader's `waves`).
@export var wave_scale := -1.0

## Water this wide (m, its box) or wider gets the full chop.
const WIDE := 36.0
## The morning mist over the water: how high it reaches above the surface.
const MIST_HEIGHT := 1.6
## A raised pond's surface rim past its shore (tools/bake_layout.gd's _shore_outline PAST, m), and
## how far below its water the land under that rim may lie before the rim would hang (_trim_surface).
const SHORE_RIM := 2.6
const HANG := 0.6

static var _mist_material: FogMaterial

@onready var _box: CollisionShape3D = $Volume


func _ready() -> void:
	add_to_group("water")
	monitoring = false  # nothing tracks overlaps; queries go through contains()
	monitorable = false
	_add_mist()
	_add_sound()
	if wave_scale < 0.0:
		var size := (_box.shape as BoxShape3D).size
		wave_scale = 1.0 if maxf(size.x, size.z) >= WIDE else 0.3
	var surface := get_node_or_null("Surface") as GeometryInstance3D
	if surface:
		surface.set_instance_shader_parameter(&"waves", wave_scale)
		if surface is MeshInstance3D:
			_trim_surface(surface)


## A raised pond's surface reaches a little past its shore (tools/bake_layout.gd: _shore_outline),
## under its banks. Where the land past its shore is lower (where its stream spills out over a step)
## that rim would hang in the air: those squares go (plans/water-look.md).
func _trim_surface(surface: MeshInstance3D) -> void:
	var mesh := surface.mesh as ArrayMesh
	var terrain := get_tree().get_first_node_in_group("terrain") as Terrain3D
	if outline.is_empty() or mesh == null or mesh.get_surface_count() != 1 or terrain == null or terrain.data == null:
		return
	var arrays := mesh.surface_get_arrays(0)
	if arrays[Mesh.ARRAY_INDEX] != null:
		return
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var keep := PackedInt32Array()
	var xf := surface.global_transform
	for t in range(0, verts.size(), 3):
		var c := xf * ((verts[t] + verts[t + 1] + verts[t + 2]) / 3.0)
		var h: float = terrain.data.get_height(c)
		if is_nan(h) or h >= surface_height - HANG or _from_outline(Vector2(c.x, c.z)) > SHORE_RIM:
			keep.append(t)
	if keep.size() * 3 == verts.size():
		return
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	for a in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV]:
		if arrays[a] == null:
			continue
		var src: Variant = arrays[a]
		var dst: Variant = src.duplicate()
		dst.resize(keep.size() * 3)
		for i in keep.size():
			for j in 3:
				dst[i * 3 + j] = src[keep[i] + j]
		out[a] = dst
	var trimmed := ArrayMesh.new()
	trimmed.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	trimmed.surface_set_material(0, mesh.surface_get_material(0))
	surface.mesh = trimmed


## How far `w` is from the outline's edge (m).
func _from_outline(w: Vector2) -> float:
	var d := INF
	for i in outline.size():
		d = minf(d, w.distance_to(Geometry2D.get_closest_point_to_segment(w, outline[i], outline[(i + 1) % outline.size()])))
	return d


## The wispy mist every body of water shares; DayNightSky sets its density (thick at dawn, gone
## by mid-morning). Volumetric: only shows with volumetric fog on.
static func mist_material() -> FogMaterial:
	if _mist_material == null:
		var noise := FastNoiseLite.new()
		noise.frequency = 0.08
		noise.fractal_octaves = 3
		var wisps := NoiseTexture3D.new()
		wisps.width = 48
		wisps.height = 16
		wisps.depth = 48
		wisps.seamless = true
		wisps.noise = noise
		_mist_material = FogMaterial.new()
		_mist_material.density = 0.0
		_mist_material.albedo = Color(0.96, 0.97, 1.0)
		_mist_material.height_falloff = 1.2
		_mist_material.edge_fade = 0.7
		_mist_material.density_texture = wisps
	return _mist_material


## A flat ellipsoid of mist lying on the water, as wide as the water's box.
func _add_mist() -> void:
	var size := (_box.shape as BoxShape3D).size
	var mist := FogVolume.new()
	mist.name = "Mist"
	mist.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	mist.size = Vector3(size.x, MIST_HEIGHT * 2.0, size.z)
	mist.material = mist_material()
	add_child(mist)
	mist.position = Vector3(_box.position.x, surface_height - global_position.y, _box.position.z)
	mist.rotation = _box.rotation



## The water's own sound: lapping at a pond or lake, babbling on a river stretch (Ambience's beds,
## loudest near the middle, carrying a little past the shore).
func _add_sound() -> void:
	var half := (_box.shape as BoxShape3D).size / 2.0
	var r := maxf(half.x, half.z)
	var bed := Ambience.water_bed(&"stream" if flow != Vector3.ZERO else &"lapping", maxf(r * 0.6, 3.0), r + 25.0)
	bed.name = "Sound"
	add_child(bed)
	bed.position = Vector3(_box.position.x, surface_height - global_position.y, _box.position.z)


## The height of the water's surface at `pos` (XZ) right now, its waves and all.
func surface_y(pos: Vector3) -> float:
	return surface_height + Waves.height(Vector2(pos.x, pos.z), wave_scale)


## True if `pos` (XZ) is over this water's volume.
func contains(pos: Vector3) -> bool:
	var local := _box.global_transform.affine_inverse() * pos
	var half := (_box.shape as BoxShape3D).size / 2.0
	if absf(local.x) > half.x or absf(local.z) > half.z:
		return false
	return outline.is_empty() or Geometry2D.is_point_in_polygon(Vector2(pos.x, pos.z), outline)


## True if `pos` is under the land (a metre or more below the ground over it: in a cave), where the
## water over the cave's roof isn't yours to wade or swim in.
static func under_land(tree: SceneTree, pos: Vector3) -> bool:
	var terrain := tree.get_first_node_in_group("terrain") as Terrain3D
	if terrain == null or terrain.data == null:
		return false
	var h: float = terrain.data.get_height(pos)
	return not is_nan(h) and pos.y < h - 1.0


## Water depth at `pos`: surface height minus the terrain height there (0 if dry or outside).
func depth_here(pos: Vector3) -> float:
	if not contains(pos):
		return 0.0
	var terrain := get_tree().get_first_node_in_group("terrain") as Terrain3D
	var ground := pos.y
	if terrain and terrain.data:
		var h: float = terrain.data.get_height(pos)
		if is_nan(h):  # (a hole in the land, a cave's mouth: plans/frostveil.md, no water in it)
			return 0.0
		ground = h
	return maxf(surface_height - ground, 0.0)


## Where two waters' boxes overlap at a step (a stream's stretches either side of a cascade, a pool
## under a waterfall: plans/frostveil.md) the lower one is the water there: the higher one can't
## reach over ground below its surface.
static func surface_at(tree: SceneTree, pos: Vector3) -> WaterBody:
	var best: WaterBody = null
	for w in tree.get_nodes_in_group("water"):
		var body := w as WaterBody
		if body and (best == null or body.surface_height < best.surface_height) and body.depth_here(pos) > 0.0:
			best = body
	return best


static func depth_at(tree: SceneTree, pos: Vector3) -> float:
	var body := surface_at(tree, pos)
	return body.depth_here(pos) if body else 0.0


## The waters whose box could reach over `rect` (XZ): asked once for a patch of ground, then
## depth_among() for each spot in it, instead of depth_at() asking every water every time.
static func reaching(tree: SceneTree, rect: Rect2) -> Array[WaterBody]:
	var out: Array[WaterBody] = []
	for w in tree.get_nodes_in_group("water"):
		var body := w as WaterBody
		if body and body._reach().intersects(rect, true):
			out.append(body)
	return out


## depth_at(), among `bodies` only (from reaching()).
static func depth_among(bodies: Array[WaterBody], pos: Vector3) -> float:
	var best := 0.0
	var best_surface := INF
	for body in bodies:
		if body.surface_height < best_surface:
			var d := body.depth_here(pos)
			if d > 0.0:
				best = d
				best_surface = body.surface_height
	return best


## The box's footprint on the ground (XZ), as a world-aligned rectangle round its corners.
func _reach() -> Rect2:
	var half := (_box.shape as BoxShape3D).size / 2.0
	var r := Rect2()
	for i in 4:
		var c := _box.global_transform * Vector3(half.x * (1 if i & 1 else -1), 0.0, half.z * (1 if i & 2 else -1))
		r = Rect2(c.x, c.z, 0, 0) if i == 0 else r.expand(Vector2(c.x, c.z))
	return r
