class_name GrassField
extends Node3D
## Dense grass round the player, Valheim-style: thousands of small clumps of blades in a ring
## round the camera, built in CHUNK-metre squares as you move and dropped behind you. Each clump
## is coloured like the ground it grows on (the terrain shader's grass, forest or meadow colour),
## sways in the shared wind and parts round the player (shaders/grass.gdshader).
## Grows where SceneryScatter's plants would: not on paths, roads, quarry stone, crops, sand,
## water, snow or steep ground, and clear of nodes, buildings and props.
## Density and reach follow GraphicsSettings (grass_density, foliage_distance).
## The tall meadow (plans/world-refine.md): near the camera each clump is many thin blades of mixed
## greens, some with straw tips, and one clump in BLOOM_SHARE also has wildflowers and clover;
## past NEAR m a chunk swaps to lighter clumps (fewer, wider blades) so the ring costs about what
## the old grass did.

const SHADER := preload("res://shaders/grass.gdshader")
const CHUNK := 8.0
## Chunks built per frame at most (keeps walking smooth).
const BUILD_PER_FRAME := 3
## ...and no more once this much of the frame has gone on them (one is always built).
const BUILD_BUDGET_MS := 3.0
const FOREST_IDS: Array[int] = [WorldMap.TEX_FOREST]
const FIELD_IDS: Array[int] = [WorldMap.TEX_FIELD]
## Within this (m) of the camera a chunk wears the full clumps; past it, the light ones.
const NEAR := 14.0
## The share of clumps with flowers and clover in them.
const BLOOM_SHARE := 0.14
## How far the blades' colours are calmed from the terrain palette's toward these natural greens.
const CALM := 0.55
const NATURAL := [Color(0.30, 0.40, 0.15), Color(0.40, 0.45, 0.18)]
## Terrain shader colours used when its material doesn't override them.
const DEFAULT_COLORS := {
	&"grass_color": Color(0.29, 0.55, 0.21), &"grass_color_2": Color(0.40, 0.63, 0.23),
	&"forest_color": Color(0.17, 0.37, 0.18), &"forest_color_2": Color(0.23, 0.43, 0.20),
	&"field_color": Color(0.49, 0.66, 0.24), &"field_color_2": Color(0.58, 0.70, 0.26),
}
## The terrain shader's colour push away from grey, applied to the blades too.
const DEFAULT_SATURATION := 1.1

## Ring radius (m) at full foliage distance.
@export var radius := 38.0
## Clumps per m² at full grass density.
@export var density := 7.0
@export var min_normal_y := 0.82
@export var clump_scale := Vector2(0.7, 1.25)

var _terrain: Terrain3D
var _meshes := {}  # [near: bool, bloom: bool] -> ArrayMesh
var _check := 0.0
var _material: ShaderMaterial
var _chunks: Dictionary[Vector2i, Node3D] = {}
var _keep_out: Dictionary[Vector2i, Array] = {}  # chunk -> [(x, z, r), ...] touching it
var _colors := {}
var _saturation := DEFAULT_SATURATION
var _radius := 0.0
var _density := 0.0


func _ready() -> void:
	add_to_group("grass_field")
	for near in [true, false]:
		for bloom in [false, true]:
			_meshes[[near, bloom]] = _make_clump(near, bloom)
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	GraphicsSettings.changed.connect(_on_settings)
	_setup.call_deferred()  # once the terrain, buildings and props are in place


func _setup() -> void:
	_terrain = get_tree().get_first_node_in_group("terrain") as Terrain3D
	if _terrain == null or _terrain.data == null:
		push_warning("GrassField: no terrain")
		return
	for key in DEFAULT_COLORS:
		var c: Variant = _terrain.material.get_shader_param(key) if _terrain.material else null
		_colors[key] = Color(c.x, c.y, c.z) if c is Vector3 else (c if c is Color else DEFAULT_COLORS[key])
	var sat: Variant = _terrain.material.get_shader_param(&"saturation") if _terrain.material else null
	_saturation = float(sat) if sat != null else DEFAULT_SATURATION
	_index_keep_out(SceneryScatter.keep_out_spots(get_tree(), 1.2, 0.8, 0.6))
	_on_settings()


func _on_settings() -> void:
	_radius = radius * float(GraphicsSettings.get_value(&"foliage_distance"))
	_density = density * float(GraphicsSettings.get_value(&"grass_density"))
	_material.set_shader_parameter("fade_end", _radius - 1.0)
	_material.set_shader_parameter("fade_start", _radius - 9.0)
	for c in _chunks.values():
		c.queue_free()
	_chunks.clear()


func _process(_delta: float) -> void:
	if _terrain == null:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var player := get_tree().get_first_node_in_group("player") as Node3D
	RenderingServer.global_shader_parameter_set(&"grass_pusher",
			player.global_position if player else Vector3(0, -1000, 0))
	var at := cam.global_position
	var centre := Vector2i(floori(at.x / CHUNK), floori(at.z / CHUNK))
	var reach := ceili(_radius / CHUNK)
	# drop chunks that fell out of the ring
	for key in _chunks.keys():
		if _chunk_dist(key, at) > _radius + CHUNK:
			_chunks[key].queue_free()
			_chunks.erase(key)
	# near chunks wear the full clumps, far ones the light
	_check -= _delta
	if _check <= 0.0:
		_check = 0.25
		for key in _chunks:
			var near := _chunk_dist(key, at) < NEAR
			var c := _chunks[key]
			if c.get_meta(&"near", false) != near:
				c.set_meta(&"near", near)
				for mmi: MultiMeshInstance3D in c.get_children():
					mmi.multimesh.mesh = _meshes[[near, mmi.get_meta(&"bloom")]]
	if _density <= 0.0:
		return
	# build the nearest missing ones first
	var missing: Array[Vector2i] = []
	for x in range(centre.x - reach, centre.x + reach + 1):
		for z in range(centre.y - reach, centre.y + reach + 1):
			var key := Vector2i(x, z)
			if not _chunks.has(key) and _chunk_dist(key, at) < _radius:
				missing.append(key)
	missing.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _chunk_dist(a, at) < _chunk_dist(b, at))
	# (the nearest first, then more while there's time: a run across new ground mustn't stall a frame)
	var until := Time.get_ticks_usec() + int(BUILD_BUDGET_MS * 1000.0)
	for i in mini(BUILD_PER_FRAME, missing.size()):
		if i > 0 and Time.get_ticks_usec() > until:
			break
		_chunks[missing[i]] = _build(missing[i], _chunk_dist(missing[i], at) < NEAR)


## The ground under `at` was repainted (a tilled square: FarmPlots): its chunk grows again from the
## new paint next frame.
func rebuild_at(at: Vector3) -> void:
	var key := Vector2i(floori(at.x / CHUNK), floori(at.z / CHUNK))
	if _chunks.has(key):
		_chunks[key].queue_free()
		_chunks.erase(key)


## Distance from `at` to the nearest point of chunk `key` (XZ).
static func _chunk_dist(key: Vector2i, at: Vector3) -> float:
	var lo := Vector2(key) * CHUNK
	var p := Vector2(at.x, at.z)
	return p.distance_to(p.clamp(lo, lo + Vector2.ONE * CHUNK))


func _build(key: Vector2i, near: bool) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)  # the same grass every time you come back
	var xforms := [[] as Array[Transform3D], [] as Array[Transform3D]]  # plain clumps, blooming ones
	var colors := [PackedColorArray(), PackedColorArray()]
	var keep: Array = _keep_out.get(key, [])
	var origin := Vector3(key.x * CHUNK, 0.0, key.y * CHUNK)
	var waters := WaterBody.reaching(get_tree(), Rect2(origin.x, origin.z, CHUNK, CHUNK))
	for i in int(CHUNK * CHUNK * _density):
		var p := Vector3(origin.x + rng.randf() * CHUNK, 0.0, origin.z + rng.randf() * CHUNK)
		var yaw := rng.randf() * TAU
		var s := rng.randf_range(clump_scale.x, clump_scale.y)
		var tint := rng.randf()
		var h: float = _terrain.data.get_height(p)
		if is_nan(h) or h < SceneryScatter.SAND_HEIGHT or h > SceneryScatter.SNOW_HEIGHT:
			continue
		p.y = h
		var n: Vector3 = _terrain.data.get_normal(p)
		if not n.is_finite() or n.y < min_normal_y:  # (beside a hole in the land, a cave's mouth: no normal)
			continue
		var id: int = _terrain.data.get_control_base_id(p)
		if id in SceneryScatter.BARE_TEXTURES:
			continue
		var blocked := false
		for k: Vector3 in keep:
			if (p.x - k.x) * (p.x - k.x) + (p.z - k.y) * (p.z - k.y) < k.z * k.z:
				blocked = true
				break
		if blocked or (not waters.is_empty() and WaterBody.depth_among(waters, p) > 0.0):
			continue
		var basis := Basis(Quaternion(Vector3.UP, n)) * Basis(Vector3.UP, yaw)
		var k := 1 if rng.randf() < BLOOM_SHARE else 0
		xforms[k].append(Transform3D(basis.scaled(Vector3(s, s * rng.randf_range(0.8, 1.2), s)), p - origin))
		colors[k].append(_color_for(id, tint))
	var chunk := Node3D.new()
	chunk.set_meta(&"near", near)
	add_child(chunk)
	chunk.global_position = origin
	for k in 2:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _meshes[[near, k == 1]]
		mm.instance_count = xforms[k].size()
		for i in xforms[k].size():
			mm.set_instance_transform(i, xforms[k][i])
			mm.set_instance_color(i, colors[k][i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = _material
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.set_meta(&"bloom", k == 1)
		chunk.add_child(mmi)
	return chunk


func _color_for(id: int, tint: float) -> Color:
	var a: Color
	var b: Color
	if id in FOREST_IDS:
		a = _colors[&"forest_color"]
		b = _colors[&"forest_color_2"]
	elif id in FIELD_IDS:
		a = _colors[&"field_color"]
		b = _colors[&"field_color_2"]
	else:
		a = _colors[&"grass_color"]
		b = _colors[&"grass_color_2"]
	# instance colours reach the shader as they are: convert, like a source_color uniform would be
	var c: Color = a.lerp(b, tint).lerp((NATURAL[0] as Color).lerp(NATURAL[1], tint), CALM)
	c = (c * (0.9 + tint * 0.16)).srgb_to_linear()
	var luma := c.r * 0.299 + c.g * 0.587 + c.b * 0.114
	return Color(luma, luma, luma).lerp(c, _saturation)


## Files each keep-out circle under every chunk it touches.
func _index_keep_out(spots: Array[Vector3]) -> void:
	_keep_out.clear()
	for k in spots:
		var lo := Vector2i(floori((k.x - k.z) / CHUNK), floori((k.y - k.z) / CHUNK))
		var hi := Vector2i(floori((k.x + k.z) / CHUNK), floori((k.y + k.z) / CHUNK))
		for x in range(lo.x, hi.x + 1):
			for z in range(lo.y, hi.y + 1):
				var key := Vector2i(x, z)
				if not _keep_out.has(key):
					_keep_out[key] = []
				_keep_out[key].append(k)


## One clump. Near (`near`): 16 thin blades of 4 segments; far: 8 wider, coarser ones.
## `bloom`: with a few wildflowers (and, near, clover leaves) among them.
## UV.x = the blade's own random (its shade, and straw tips past 0.72), UV.y = 0 at the root, 1 at
## the tip. UV2.x = the part: 0 blade, 1 flower head, 2 flower stalk, 3 clover; UV2.y = the
## flower's colour (shaders/grass.gdshader FLOWER_COLORS).
static func _make_clump(near: bool, bloom: bool) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242 + int(bloom)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var blades := 16 if near else 8
	var segs := 4 if near else 3
	for b in blades:
		var yaw := rng.randf() * TAU
		var dir := Vector3(cos(yaw), 0.0, sin(yaw))
		var side := Vector3(-dir.z, 0.0, dir.x).rotated(Vector3.UP, rng.randf_range(-0.6, 0.6))
		var base := dir * rng.randf_range(0.0, 0.13)
		var height := rng.randf_range(0.2, 0.66) * (1.0 if rng.randf() > 0.2 else 0.55)
		var width := rng.randf_range(0.011, 0.02) * (1.0 if near else 1.8)
		var lean := rng.randf_range(0.06, 0.32) * height / 0.4
		_strip(st, base, dir, side, height, width, lean, segs, rng.randf(), 0.0)
	if bloom:
		for f in 3:
			var at := Vector3(rng.randf_range(-0.12, 0.12), 0.0, rng.randf_range(-0.12, 0.12))
			var h := rng.randf_range(0.2, 0.42)
			var colour := float(rng.randi() % 4)
			var dir := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized()
			_strip(st, at, dir, Vector3(-dir.z, 0, dir.x), h, 0.004, 0.03, 2, 0.3, 2.0)
			var top := at + dir * 0.03 + Vector3.UP * h
			var r := rng.randf_range(0.026, 0.04)
			for i in 8:
				var a0 := TAU * i / 8.0
				var a1 := TAU * (i + 1) / 8.0
				var r0 := r if i % 2 == 0 else r * 0.55
				var r1 := r if (i + 1) % 2 == 0 else r * 0.55
				for v: Vector3 in [top, top + Vector3(cos(a0) * r0, 0.004, sin(a0) * r0), top + Vector3(cos(a1) * r1, 0.004, sin(a1) * r1)]:
					st.set_normal(Vector3.UP)
					st.set_uv(Vector2(0.5, 1.0))
					st.set_uv2(Vector2(1.0, colour))
					st.add_vertex(v)
		if near:
			for c in 4:
				var at := Vector3(rng.randf_range(-0.16, 0.16), rng.randf_range(0.03, 0.08), rng.randf_range(-0.16, 0.16))
				for l in 3:
					var a := TAU * l / 3.0 + rng.randf()
					var fwd := Vector3(cos(a), 0.12, sin(a))
					var sd := Vector3(-sin(a), 0, cos(a))
					var pts := [at, at + fwd * 0.022 + sd * 0.02, at + fwd * 0.045, at + fwd * 0.022 - sd * 0.02]
					for idx in [0, 1, 2, 0, 2, 3]:
						st.set_normal(Vector3.UP)
						st.set_uv(Vector2(0.5, 0.15))
						st.set_uv2(Vector2(3.0, 0.0))
						st.add_vertex(pts[idx])
	return st.commit()


## A tapered strip from `base` up `height`, leaning `lean` along `dir`, `width` across `side`.
static func _strip(st: SurfaceTool, base: Vector3, dir: Vector3, side: Vector3, height: float, width: float,
		lean: float, segs: int, own: float, part: float) -> void:
	var rows: Array[Vector3] = []
	for i in segs + 1:
		var t := float(i) / segs
		var c := base + dir * lean * t * t + Vector3.UP * height * t
		var w := width * (1.0 - t * 0.9)
		rows.append(c - side * w)
		rows.append(c + side * w)
	var n := dir.cross(side).normalized() * -1.0
	for i in segs:
		var t0 := float(i) / segs
		var t1 := float(i + 1) / segs
		var quad := [[rows[i * 2], t0], [rows[i * 2 + 1], t0], [rows[i * 2 + 3], t1], [rows[i * 2 + 2], t1]]
		for idx in [0, 1, 2, 0, 2, 3]:
			st.set_normal(n)
			st.set_uv(Vector2(own, quad[idx][1]))
			st.set_uv2(Vector2(part, 0.0))
			st.add_vertex(quad[idx][0])
