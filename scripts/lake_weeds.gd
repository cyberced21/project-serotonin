class_name LakeWeeds
extends Node3D
## Plants the bed of the WaterBody it sits under (plans/world-flow.md phase 6): tall weed over most
## of it in stands, short turf under and between them, with open lanes to swim and clearings to
## spear fish in. Every plant is fitted to its water, its top kept under the surface. Seeded, so a
## lake looks the same every run. Drawn with MultiMeshes in CELL m squares, no collision.

const CELL := 12.0
## How far off a square is drawn (m): the water's murk hides anything further.
const SEEN := 42.0
const TALL := ["eelgrass", "pondweed", "milfoil"]
## Each plant's height at a scale of 1, and the metres between plants.
const HEIGHT := {"eelgrass": 1.7, "pondweed": 1.5, "milfoil": 1.4, "turf": 0.26}
const GAP := {"eelgrass": 0.72, "pondweed": 0.95, "milfoil": 0.85, "turf": 0.6}

## Which tall plants grow here (of TALL). With more than one, each keeps to its own stands.
@export var plants := PackedStringArray(TALL)
@export var seed := 11
## How much of the bed the tall weed takes, 0 to 1.
@export_range(0.0, 1.0) var cover := 0.68
## Open lanes across the water: metres from one to the next, and how wide.
@export var lane_every := 17.0
@export var lane_width := 2.6
@export var clearings := 5
@export var clearing_radius := 3.5
## Tall weed grows from this depth; turf from a third of it.
@export var from_depth := 0.9

## How many of each plant were planted, and where the tall ones stand (tests, and fish looking for cover).
var counts := {}
var spots := PackedVector3Array()
var clear_spots := PackedVector2Array()
var water: WaterBody
var _stands: Array[FastNoiseLite] = []
var _open := FastNoiseLite.new()
var _bend := FastNoiseLite.new()


func _ready() -> void:
	water = get_parent() as WaterBody
	assert(water, "LakeWeeds must be a child of a WaterBody")
	_plant.call_deferred()  # (after the terrain has loaded)


func _noise(offset: int, frequency: float) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed + offset
	n.frequency = frequency
	n.fractal_octaves = 2
	return n


func _plant() -> void:
	_open = _noise(100, 0.07)
	_bend = _noise(200, 0.03)
	for i in plants.size():
		_stands.append(_noise(i, 0.05))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var area := water._reach()
	_choose_clearings(rng, area)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/waterweed.gdshader")
	mat.set_shader_parameter("leaves", preload("res://art/textures/waterweed.png"))
	var kinds := Array(plants) + ["turf"]
	for kind: String in kinds:
		var tall := kind != "turf"
		var gap: float = GAP[kind]
		var cells := {}  # Vector3i(cell x, cell z, model) -> [Transform3D]
		var n := 0
		for i in int(area.size.x / gap):
			for j in int(area.size.y / gap):
				var p := area.position + Vector2(i + rng.randf(), j + rng.randf()) * gap
				var size := rng.randf_range(0.75, 1.15)
				var yaw := rng.randf() * TAU
				var model := rng.randi_range(1, 3)
				var room := _room(p)
				if tall and (_kind_at(p) != kind or room < 0.0):
					continue
				if not tall and _open.get_noise_2d(p.x * 1.7 + 300.0, p.y * 1.7) < -0.12:
					continue
				var at := Vector3(p.x, 0.0, p.y)
				var depth := water.depth_here(at)
				if depth < (from_depth if tall else from_depth / 3.0):
					continue
				at.y = water.surface_height - depth - 0.02
				if tall:
					# as tall as its water allows, and shorter toward the edge of its stand
					size = minf(size * lerpf(0.55, 1.35, clampf(room / 2.5, 0.0, 1.0)), (depth - 0.3) / HEIGHT[kind])
					if size < 0.25:
						continue
					spots.append(at)
				var key := Vector3i(floori(p.x / CELL), floori(p.y / CELL), model)
				if not cells.has(key):
					cells[key] = []
				cells[key].append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * size), at))
				n += 1
		counts[kind] = n
		for key: Vector3i in cells:
			_draw(kind, key, cells[key], mat)


## How far inside a stand of tall weed `p` is, in metres or so; under 0 in the open.
func _room(p: Vector2) -> float:
	var room := (_open.get_noise_2d(p.x, p.y) + cover - 0.5) * 9.0
	for c in clear_spots:
		room = minf(room, p.distance_to(c) - clearing_radius)
	# lanes wind across the lake, one every lane_every metres
	var across := p.x + _bend.get_noise_2d(p.x, p.y) * 14.0
	room = minf(room, absf(fposmod(across, lane_every) - lane_every * 0.5) - lane_width * 0.5)
	return room


func _kind_at(p: Vector2) -> String:
	var best := 0
	var most := -INF
	for i in plants.size():
		var v := _stands[i].get_noise_2d(p.x, p.y)
		if v > most:
			most = v
			best = i
	return plants[best]


func _choose_clearings(rng: RandomNumberGenerator, area: Rect2) -> void:
	for attempt in 400:
		if clear_spots.size() >= clearings:
			return
		var p := area.position + Vector2(rng.randf(), rng.randf()) * area.size
		if water.depth_here(Vector3(p.x, 0.0, p.y)) < 2.0:
			continue
		var apart := true
		for c in clear_spots:
			apart = apart and p.distance_to(c) > clearing_radius * 3.5
		if apart:
			clear_spots.append(p)


func _draw(kind: String, key: Vector3i, xforms: Array, mat: Material) -> void:
	var scene := load("res://models/water/%s_%d.glb" % [kind, key.z]) as PackedScene
	var inst := scene.instantiate()
	var mesh := (inst.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	inst.free()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	var middle := Vector3((key.x + 0.5) * CELL, water.surface_height, (key.y + 0.5) * CELL)
	for i in xforms.size():
		var t: Transform3D = xforms[i]
		t.origin -= middle
		mm.set_instance_transform(i, t)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "%s_%d_%d_%d" % [kind.capitalize(), key.x, key.y, key.z]
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = SEEN if kind != "turf" else SEEN * 0.6
	mmi.visibility_range_end_margin = 4.0
	add_child(mmi)
	mmi.global_transform = Transform3D(Basis.IDENTITY, middle)
