class_name FishShadows
extends Node3D
## A soft shadow on the bed under each fish near you (plans/spear.md): how far it lies below the
## fish is how high the fish swims, so you can judge its depth from the bank, wading or diving.
## Right under a fish on the bed it's small and dark; the higher the fish, the wider and fainter.
## Lost in deep water. Straight down, not slanted with the sun: it's there to read, not to be exact.
## Decals, since what's under the water has to be drawn before it (the water looks at the finished
## picture behind it). A child of the player.

const MOST := 24
const SEEN := 14.0  # m from your eye
const DARK := 0.62
## From this deep it fades, and is gone by this deep (m).
const DEEP := Vector2(2.6, 5.5)
const LOOK_EVERY := 0.2  # s between choosing which fish have one

static var _blob: GradientTexture2D

var _decals: Array[Decal] = []
var _fish: Array[Fish] = []
var _look := 0.0


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if _blob == null:
		var g := Gradient.new()
		g.set_color(0, Color(0, 0, 0, 1))
		g.set_color(1, Color(0, 0, 0, 0))
		g.add_point(0.45, Color(0, 0, 0, 0.75))
		_blob = GradientTexture2D.new()
		_blob.gradient = g
		_blob.fill = GradientTexture2D.FILL_RADIAL
		_blob.fill_from = Vector2(0.5, 0.5)
		_blob.fill_to = Vector2(0.5, 0.0)
	for i in MOST:
		var d := Decal.new()
		d.texture_albedo = _blob
		d.visible = false
		d.upper_fade = 0.02
		d.lower_fade = 0.02
		add_child(d)
		_decals.append(d)


func _process(delta: float) -> void:
	_look -= delta
	if _look <= 0.0:
		_look = LOOK_EVERY
		_choose()
	for i in MOST:
		var f: Variant = _fish[i] if i < _fish.size() else null
		_decals[i].visible = is_instance_valid(f) and _lay(_decals[i], f)


## The nearest fish to your eye, up to MOST of them.
func _choose() -> void:
	_fish.clear()
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var eye := cam.global_position
	var near := []
	for node in get_tree().get_nodes_in_group("fish_school"):
		for f in (node as FishSchool).fish:
			var d := f.global_position.distance_squared_to(eye)
			if d < SEEN * SEEN:
				near.append([d, f])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for n in near.slice(0, MOST):
		_fish.append(n[1])


## Lays `d` on the bed under `f`. False if there's none to see (too deep, or on the bank).
func _lay(d: Decal, f: Fish) -> bool:
	if not is_instance_valid(f.school) or f.school.water == null:
		return false
	var p := f.get_global_transform_interpolated().origin
	var depth := f.school.water.depth_here(p)
	var fade := 1.0 - smoothstep(DEEP.x, DEEP.y, depth)
	if depth <= 0.0 or fade <= 0.01:
		return false
	var bed := f.school.water.surface_height - depth
	var up := maxf(p.y - bed, 0.0)
	var long := f.length * FishSize.scale_for(f.size) * (1.0 + up * 0.35)
	# (a box round the bed, its top under the fish's belly: the fish isn't in its own shadow)
	d.size = Vector3(long * 0.55 + up * 0.08, minf(0.5, maxf(up * 1.4, 0.1)), long * 1.15)
	d.global_transform = Transform3D(Basis(Vector3.UP, f.global_rotation.y), Vector3(p.x, bed, p.z))
	d.modulate = Color(0, 0, 0, DARK * fade / (1.0 + up * 0.5))
	return true
