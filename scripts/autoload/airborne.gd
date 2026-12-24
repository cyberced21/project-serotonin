extends Node
## Things drifting in the air near you (plans/motion.md, phases 3-5), riding the one wind (Wind):
## leaves falling from the broadleaf trees round you (more in a gust), seed fluff drifting over the
## meadows by day, and snow flurries up Frostpeak and round the tarn.
## Everything is near you only, so it costs the same wherever you are: one emitter per kind,
## pointed at what's near and moved along with you.
##
## The looks were picked on the motion page (2026-12-19): an autumn mix of leaves, seed fluff only
## (no glinting specks), a few soft flakes of snow.

## Trees that shed leaves are looked for within this far of you (m), this often (s).
const LEAF_REACH := 24.0
const LEAF_LOOK_EVERY := 1.0
## Crowns: how high a tree's leaves start over its foot (m) [min, max], and how wide (m).
const CROWN_HEIGHT := Vector2(3.2, 5.6)
const CROWN_SPREAD := 1.6
## Points round each crown leaves fall from, and how many trees at most (the nearest).
const POINTS_PER_TREE := 6
const MAX_TREES := 24

## The leaves: [how many in the air at once, lifetime (s), leaf length (m), how fast they sink,
## the colours they come in: greens, yellows, oranges and a few reds].
const LEAVES := [90, 10.0, 0.16, 0.9, [Color(0.5, 0.66, 0.22), Color(0.86, 0.74, 0.25), Color(0.9, 0.52, 0.18), Color(0.72, 0.3, 0.14)]]

## Seed fluff (phase 4): by day, over meadow, grass and crops near you: how many in the air at
## once, how big (m), how long each drifts (s).
const FLUFF := [34, 0.14, 14.0]
## Its colour with the sun low (white at noon).
const FLUFF_LOW_SUN := Color(0.62, 0.5, 0.42)
## The box round you they float in (m), and the hours they're about.
const POLLEN_BOX := Vector3(18.0, 3.0, 18.0)
const POLLEN_HOURS := Vector2(8.0, 19.5)

## Snow flurries (phase 5): up Frostpeak (above SNOW_FROM m) and round the tarn (within SNOW_TARN
## m of it): [flakes, flake size (m), how fast they fall].
const SNOW := [90, 0.1, 0.8]
const SNOW_FROM := 30.0
const SNOW_TARN := 34.0
const SNOW_BOX := Vector3(18.0, 8.0, 18.0)

var leaves: CPUParticles3D
var snow: CPUParticles3D
var snow_gust: CPUParticles3D
## Whether you're where it snows now.
var snowy := false
var _tarn := Vector3.INF
## The seed fluff.
var pollen: CPUParticles3D
## Whether the ground under you is open grass, meadow or crops (the fluff floats there).
var on_meadow := false
## More leaves while a gust passes you (CPUParticles3D can't change its count on the fly).
var leaves_gust: CPUParticles3D
var leaf_trees := 0  # how many trees are shedding now (tests)
var _look_in := 0.0
## What doesn't change between looks, worked out once (the second-by-second look was spiking a
## frame now and then): each node's broadleaf-ness by instance id, and each stand's broadleaf
## trees as [stand, index, foot].
var _broad := {}
var _stand_trees: Array = []
var _stands_for := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	leaves = _make_leaves(LEAVES, 1.0)
	add_child(leaves)
	leaves_gust = _make_leaves(LEAVES, 0.8)
	leaves_gust.name = "LeavesGust"
	add_child(leaves_gust)
	pollen = _make_pollen(int(FLUFF[0]), float(FLUFF[1]), Color(0.98, 0.98, 0.95), float(FLUFF[2]), false)
	pollen.name = "Fluff"
	add_child(pollen)
	snow = _make_pollen(int(SNOW[0]), float(SNOW[1]), Color(0.97, 0.98, 1.0), 9.0, false)
	snow.name = "Snow"
	snow.emission_box_extents = SNOW_BOX * 0.5
	add_child(snow)
	snow_gust = _make_pollen(int(int(SNOW[0]) * 0.8), float(SNOW[1]), Color(0.97, 0.98, 1.0), 6.0, false)
	snow_gust.name = "SnowGust"
	snow_gust.emission_box_extents = SNOW_BOX * 0.5
	add_child(snow_gust)


func _process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		leaves.emitting = false
		leaves_gust.emitting = false
		pollen.emitting = false
		snow.emitting = false
		snow_gust.emitting = false
		return
	_pollen(player.global_position)
	_snow(player.global_position)
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = LEAF_LOOK_EVERY
		_find_trees(player.global_position)
	# on the wind: they sink slowly and drift with it, and a gust shakes more of them loose
	var w: Vector3 = Wind.at(player.global_position)
	var sink: float = LEAVES[3]
	leaves.gravity = Vector3(w.x * 1.4, -sink, w.z * 1.4)
	leaves_gust.gravity = leaves.gravity
	var gust: float = Wind.gust_at(player.global_position) / Wind.GUST_AMOUNT
	leaves_gust.emitting = leaves.emitting and gust > 0.3


## Points round the crowns of the broadleaf trees near `at` (none: no leaves).
func _find_trees(at: Vector3) -> void:
	var crowns: Array = []  # [distance, foot]
	var reach2 := LEAF_REACH * LEAF_REACH
	for n in get_tree().get_nodes_in_group("gatherable"):
		var node := n as Node3D
		if node == null:
			continue
		var p := node.global_position
		var dx := p.x - at.x
		var dz := p.z - at.z
		if dx * dx + dz * dz >= reach2:
			continue
		var id := node.get_instance_id()
		if not _broad.has(id):
			_broad[id] = node.get("skill") == &"woodcutting" and _broadleaf(node.scene_file_path)
		if _broad[id] and node.is_visible_in_tree():
			crowns.append([sqrt(dx * dx + dz * dz), p])
	var stands := get_tree().get_nodes_in_group("forest_stand")
	if stands.size() != _stands_for:
		_list_stand_trees(stands)
	for t: Array in _stand_trees:
		var p: Vector3 = t[2]
		var dx := p.x - at.x
		var dz := p.z - at.z
		if dx * dx + dz * dz < reach2 and is_instance_valid(t[0]) and not t[0].call("is_felled", t[1]):
			crowns.append([sqrt(dx * dx + dz * dz), p])
	crowns.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	crowns = crowns.slice(0, MAX_TREES)
	leaf_trees = crowns.size()
	if crowns.is_empty():
		leaves.emitting = false
		return
	var pts := PackedVector3Array()
	var terrain := get_tree().get_first_node_in_group("terrain")
	var data: Object = terrain.get("data") if terrain else null
	for c: Array in crowns:
		var foot: Vector3 = c[1]
		if data:  # (a stand's tree spots keep no height of their own: stand them on the land)
			var ground := float(data.call("get_height", foot))
			if not is_nan(ground):
				foot.y = ground
		var h := hash(Vector2i(roundi(foot.x * 4.0), roundi(foot.z * 4.0)))
		var top := foot.y + lerpf(CROWN_HEIGHT.x, CROWN_HEIGHT.y, float(h % 1000) / 1000.0)
		for k in POINTS_PER_TREE:
			var a := TAU * (k + float(h % 7) * 0.13) / POINTS_PER_TREE
			var r := CROWN_SPREAD * (0.4 + 0.6 * float((h >> (k + 3)) % 100) / 100.0)
			pts.append(Vector3(foot.x + cos(a) * r, top - 0.6 * float(k % 3), foot.z + sin(a) * r))
	leaves.emission_points = pts
	leaves_gust.emission_points = pts
	leaves.emitting = true


## Pollen and fluff: on round you by day over open ground, riding the wind (slower than it).
func _pollen(at: Vector3) -> void:
	var hour := VillagerDay.hours(DayNight.time)
	if Engine.get_process_frames() % 30 == 0:
		var terrain := get_tree().get_first_node_in_group("terrain")
		var data: Object = terrain.get("data") if terrain else null
		on_meadow = false
		if data:
			var id := int(data.call("get_control_base_id", at))
			on_meadow = id in [WorldMap.TEX_DEFAULT, WorldMap.TEX_FIELD, WorldMap.TEX_CROP] \
					and not is_nan(float(data.call("get_height", at))) and at.y < 30.0  # (not the canyon's hole, not up the peak)
	var on := on_meadow and hour > POLLEN_HOURS.x and hour < POLLEN_HOURS.y
	var w: Vector3 = Wind.at(at)
	for p: CPUParticles3D in [pollen]:
		p.global_position = at + Vector3(0, POLLEN_BOX.y * 0.5 - 0.3, 0)
		p.emitting = on and p.amount > 1
		p.gravity = Vector3(w.x * 0.5, 0.02, w.z * 0.5)
		# unlit, so it's dimmed by hand as the sun gets low, or it glows like a lamp at sunset
		var mat := (p.mesh as QuadMesh).material as StandardMaterial3D
		mat.albedo_color = FLUFF_LOW_SUN.lerp(Color.WHITE, smoothstep(0.05, 0.6, DayNight.sun_height()))


## Snow: up the peak and round the tarn, falling and blowing hard on the wind, thicker in a gust.
func _snow(at: Vector3) -> void:
	if _tarn == Vector3.INF:
		_tarn = Vector3(0, -1000, 0)
		for pond in LayoutWater.ponds():
			if String(pond.get("id", "")) == "snowcup_tarn":
				var c: Vector2 = pond["centre"]
				_tarn = Vector3(c.x, float(pond.get("level", 0.0)), c.y)
	snowy = at.y > SNOW_FROM or Vector2(at.x - _tarn.x, at.z - _tarn.z).length() < SNOW_TARN
	var w: Vector3 = Wind.at(at)
	var fall: float = SNOW[2]
	var gust: float = Wind.gust_at(at) / Wind.GUST_AMOUNT
	for p: CPUParticles3D in [snow, snow_gust]:
		p.global_position = at + Vector3(0, SNOW_BOX.y * 0.35, 0)
		p.gravity = Vector3(w.x * 2.2, -fall, w.z * 2.2)
	snow.emitting = snowy
	snow_gust.emitting = snowy and gust > 0.3


func _make_pollen(amount: int, size: float, colour: Color, life: float, glint: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = maxi(amount, 1)
	p.lifetime = life
	p.preprocess = life
	p.local_coords = false
	p.emitting = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = POLLEN_BOX * 0.5
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 0.02
	p.initial_velocity_max = 0.12
	p.damping_min = 0.3
	p.damping_max = 0.6
	var q := QuadMesh.new()
	q.size = Vector2.ONE * size
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _soft_dot()  # (round and soft, not a square)
	# (one drifting right past your eyes isn't a white ball in your face: it fades out close up)
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = 0.8
	mat.distance_fade_max_distance = 3.0
	if glint:  # (a warm speck catching the sun: a soft round glow)
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	q.material = mat
	p.mesh = q
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.15, 0.5, 0.85, 1.0])
	var c0 := Color(colour, 0.0)
	fade.colors = PackedColorArray([c0, Color(colour, 0.9), Color(colour, 0.5 if glint else 0.9), Color(colour, 0.85), c0])
	p.color_ramp = fade
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


## A soft round dot: white in the middle fading to nothing at the edge (pollen, fluff, flakes).
static func _soft_dot() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.8), Color(1, 1, 1, 0.0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 32
	t.height = 32
	return t


## The stands' broadleaf trees, once per world: [stand, index, foot].
func _list_stand_trees(stands: Array) -> void:
	_stands_for = stands.size()
	_stand_trees.clear()
	for s in stands:
		var spots: PackedVector3Array = s.get("spots")
		var kinds: PackedInt32Array = s.get("kinds")
		var entries: Array = s.get("entries")
		var broad := {}
		for k in entries.size():
			var e: Resource = entries[k]
			broad[k] = e != null and e.get("scene") != null and _broadleaf((e.get("scene") as PackedScene).resource_path)
		for i in spots.size():
			if broad.get(kinds[i], false):
				_stand_trees.append([s, i, (s as Node3D).global_transform * spots[i]])


static func _broadleaf(path: String) -> bool:
	var p := path.to_lower()
	return p != "" and not p.contains("pine") and not p.contains("rock") and not p.contains("stump")


func _make_leaves(spec: Array, share: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "Leaves"
	p.amount = maxi(int(int(spec[0]) * share), 1)
	p.lifetime = float(spec[1])
	p.local_coords = false
	p.emitting = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	p.emission_points = PackedVector3Array([Vector3.ZERO])
	p.direction = Vector3.DOWN
	p.spread = 40.0
	p.initial_velocity_min = 0.1
	p.initial_velocity_max = 0.35
	p.damping_min = 0.8  # (the air holds them: they settle into a slow drift)
	p.damping_max = 1.4
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.angular_velocity_min = -120.0
	p.angular_velocity_max = 120.0
	p.particle_flag_rotate_y = true
	p.mesh = _leaf_mesh(float(spec[2]))
	var colours := Gradient.new()  # each leaf one of the look's colours
	var cs: Array = spec[4]
	var offs := PackedFloat32Array()
	var cols := PackedColorArray()
	for i in cs.size():
		offs.append(float(i) / cs.size())
		cols.append(cs[i])
	colours.offsets = offs
	colours.colors = cols
	colours.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	p.color_initial_ramp = colours
	var fade := Gradient.new()  # in and out, so none pops
	fade.offsets = PackedFloat32Array([0.0, 0.08, 0.85, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
	p.color_ramp = fade
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


## A leaf: a pointed oval of two triangles, tipped 45 degrees so its spin shows its face.
static func _leaf_mesh(length: float) -> ArrayMesh:
	var w := length * 0.55
	var tip := Basis(Vector3.RIGHT, PI / 4.0)
	var v := PackedVector3Array([tip * Vector3(0, 0, -length * 0.5), tip * Vector3(w * 0.5, 0, 0),
			tip * Vector3(0, 0, length * 0.5), tip * Vector3(-w * 0.5, 0, 0)])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([tip * Vector3.UP, tip * Vector3.UP, tip * Vector3.UP, tip * Vector3.UP])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	mat.roughness = 1.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.surface_set_material(0, mat)
	return m
