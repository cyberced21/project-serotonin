class_name Falls
extends Node3D
## Falling water where a stream steps down (plans/frostveil.md): Frostveil Falls and the little
## cascades on Veilwater, built by a River at each of its drops. Painterly and soft: a curved sheet
## (shaders/falls.gdshader) arcing out from the lip and down into the water below, spray puffing
## up where it lands, a ring of foam on the water there and, for a tall one, a cloud of mist that
## catches the light. Placed at the lip (this node's position), falling along `forward`.

const SHADER := preload("res://shaders/falls.gdshader")
## A drop at least this tall (m) is a waterfall: mist, more spray, a wider sheet.
const TALL := 5.0

## How far it drops (m), how wide it is at the lip (m), and the way it falls (flat, unit).
@export var drop := 2.0
@export var width := 3.0
@export var forward := Vector3.FORWARD
## Whether it hangs its own sheet: a waterfall does; a cascade's falling water is the river's own
## ribbon bending over the lip (Creek._curtain, plans/water-look.md).
@export var sheet := true

## Its sound (plans/frostveil.md, phase 6): a waterfall roars (audio/ambience/falls.mp3), heard far
## and muffled through the rock in the Veiled Hollow; a cascade babbles (cascade.mp3) close by.
const ROAR_UNIT := 9.0
const ROAR_REACH := 75.0
const BABBLE_UNIT := 2.0
const BABBLE_REACH := 16.0
## Heard from in the Hollow: the roar through the rock, low and dull.
const MUFFLED_LEVEL := 0.45
const MUFFLED_CUTOFF := 700.0
const MUFFLE_RATE := 1.5

## Where falling water lands the water below churns (plans/water-look.md): each Falls puts its
## landing in one of the water shader's global `churn_0..7` (x, y, z: the landing; w: how far round
## it the water churns, m). The first CHURN_SLOTS falls in the world get one.
const CHURN_SLOTS := 8
static var _churning: Array[Falls] = []

static var _streaks: NoiseTexture2D
static var _puff: GradientTexture2D

var _bed: LoopBed
var _muffle := 0.0
## The spray's process material (the wind leans it) and, for a tall fall, the drifting veil
## (plans/motion.md, phase 6: spray carried off downwind on the living wind).
var _spray_pm: ParticleProcessMaterial
var _drift_pm: ParticleProcessMaterial
## The pick page's look (`-- --spray=a|b|c`): a, the spray leaning with the wind; b, a veil of fine
## spray drifting off downwind too; c, a bigger veil and thicker mist.
static var _look := ""


static func spray_look() -> String:
	if _look == "":
		_look = "a"
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--spray=") and a.get_slice("=", 1) in ["a", "b", "c"]:
				_look = a.get_slice("=", 1)
	return _look


func _ready() -> void:
	add_to_group("falls")
	if sheet:
		_build_sheet()
	_build_spray()
	_churning.append(self)
	_push_churn()
	if drop >= TALL:
		_build_mist()
		if spray_look() != "a":
			_build_drift()
	_build_sound()


func _build_sound() -> void:
	var tall := drop >= TALL
	_bed = Ambience.water_bed(&"falls" if tall else &"cascade", ROAR_UNIT if tall else BABBLE_UNIT,
			ROAR_REACH if tall else BABBLE_REACH)
	add_child(_bed)
	_bed.position = forward * reach() + Vector3.DOWN * drop * 0.6  # (where the water lands, a bit up)
	set_process(tall)


## A waterfall heard from inside the Hollow, behind it: quieter, its brightness cut away.
func _process(delta: float) -> void:
	_wind()
	if not is_instance_valid(_bed):
		return
	var cam := get_viewport().get_camera_3d()
	var inside := cam != null and VeiledHollow.contains(cam.global_position)
	_muffle = move_toward(_muffle, 1.0 if inside else 0.0, delta * MUFFLE_RATE)
	_bed.level = lerpf(1.0, MUFFLED_LEVEL, _muffle)
	_bed.cutoff_hz = lerpf(9000.0, MUFFLED_CUTOFF, _muffle)


func _exit_tree() -> void:
	_churning.erase(self)
	_push_churn()


## How far round its landing (m) the water churns: a tall fall's wider.
func churn_radius() -> float:
	return (width * 0.8 + drop * 0.25) * 1.3


static func _push_churn() -> void:
	for i in CHURN_SLOTS:
		var spot := Vector4.ZERO
		if i < _churning.size() and _churning[i].is_inside_tree():
			var at := _churning[i].landing()
			spot = Vector4(at.x, at.y, at.z, _churning[i].churn_radius())
		RenderingServer.global_shader_parameter_set(StringName("churn_%d" % i), spot)


## How far out from the lip the water lands (m): a tall fall throws further.
func reach() -> float:
	return reach_for(drop)


static func reach_for(h: float) -> float:
	return 0.35 + h * 0.18


## How wide (m) the water falls at the lip, from a stream `half` m half-wide: a tall one fans wider.
static func width_for(half: float, h: float) -> float:
	return maxf(half * 2.0, 2.0 + h * 0.3)


## Where the water lands, in world space.
func landing() -> Vector3:
	return global_position + forward * reach() + Vector3.DOWN * drop


func _build_sheet() -> void:
	var right := Vector3.UP.cross(forward).normalized()
	var rows := clampi(int(drop * 2.0), 6, 30)
	var cols := 6
	var spread := width * (0.15 + drop * 0.02)  # (it fans out a little as it falls)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in rows:
		for c in cols:
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var v := float(r + corner.y) / rows
				var u := float(c + corner.x) / cols
				var out := reach() * (1.0 - pow(1.0 - v, 2.0))  # (thrown out, then falling: it arcs)
				var w := width + spread * v
				var p := forward * out + right * (u - 0.5) * w + Vector3.DOWN * (drop + 0.25) * v
				st.set_uv(Vector2(u, v))
				st.set_normal(-forward)
				st.add_vertex(p)
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter(&"streaks", _streak_texture())
	mat.set_shader_parameter(&"across", maxf(width * 0.9, 1.5))
	var curtain := MeshInstance3D.new()
	curtain.name = "Sheet"
	curtain.mesh = st.commit()
	curtain.material_override = mat
	curtain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(curtain)


func _build_spray() -> void:
	var spray := GPUParticles3D.new()
	spray.name = "Spray"
	spray.amount = 70 if drop >= TALL else 14
	spray.lifetime = 1.8 if drop >= TALL else 1.1
	spray.position = forward * reach() + Vector3.DOWN * drop
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(width * 0.5, 0.1, 0.6)
	pm.direction = Vector3.UP
	pm.spread = 55.0
	pm.initial_velocity_min = 0.6 if drop < TALL else 1.4
	pm.initial_velocity_max = 1.6 if drop < TALL else 3.2
	pm.gravity = Vector3(0, -1.6, 0)
	_spray_pm = pm
	pm.damping_min = 0.8
	pm.damping_max = 1.6
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.4))
	grow.add_point(Vector2(1, 1.6))
	var grow_tex := CurveTexture.new()
	grow_tex.curve = grow
	pm.scale_curve = grow_tex
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.55))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	var fade_tex := GradientTexture1D.new()
	fade_tex.gradient = fade
	pm.color_ramp = fade_tex
	spray.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * (1.1 if drop >= TALL else 0.6)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _puff_texture()
	mat.albedo_color = Color(0.92, 0.95, 1.0)
	quad.material = mat
	spray.draw_pass_1 = quad
	spray.visibility_aabb = AABB(Vector3(-width - 3, -1, -4), Vector3(width * 2 + 6, 6, 8))
	add_child(spray)


## A tall fall's drifting veil: big soft puffs of fine spray lifting off the pool and carried away
## downwind (Wind), thinning as they go.
func _build_drift() -> void:
	var big := spray_look() == "c"
	var drift := GPUParticles3D.new()
	drift.name = "Drift"
	drift.amount = 28 if big else 18
	drift.lifetime = 7.0
	drift.position = forward * reach() + Vector3.DOWN * (drop - 0.6)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(width * 0.6, 0.4, 1.2)
	pm.direction = Vector3.UP
	pm.spread = 30.0
	pm.initial_velocity_min = 0.4
	pm.initial_velocity_max = 1.0
	pm.gravity = Vector3(0.6, 0.15, 0.45)
	pm.damping_min = 0.2
	pm.damping_max = 0.4
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.5))
	grow.add_point(Vector2(1, 2.2))
	var grow_tex := CurveTexture.new()
	grow_tex.curve = grow
	pm.scale_curve = grow_tex
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.32), Color(1, 1, 1, 0.0)])
	var fade_tex := GradientTexture1D.new()
	fade_tex.gradient = fade
	pm.color_ramp = fade_tex
	drift.process_material = pm
	_drift_pm = pm
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * (3.2 if big else 2.2)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _puff_texture()
	mat.albedo_color = Color(0.92, 0.95, 1.0)
	quad.material = mat
	drift.draw_pass_1 = quad
	drift.visibility_aabb = AABB(Vector3(-30, -3, -30), Vector3(60, 24, 60))
	add_child(drift)


## The wind on the spray and the veil (cheap: two vectors a frame).
func _wind() -> void:
	var w: Vector3 = Wind.at(global_position)
	if _spray_pm:
		_spray_pm.gravity = Vector3(w.x * 0.6, -1.6, w.z * 0.6)
	if _drift_pm:
		_drift_pm.gravity = Vector3(w.x * 1.1, 0.15, w.z * 1.1)


## A tall fall's mist: a soft cloud over its pool, thickest low down.
func _build_mist() -> void:
	var mist := FogVolume.new()
	mist.name = "Mist"
	mist.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	mist.size = Vector3(width + drop * 0.9, drop * 0.7, width + drop * 0.9)
	var mat := FogMaterial.new()
	mat.density = 0.55 if spray_look() == "c" else 0.35
	mat.albedo = Color(0.95, 0.97, 1.0)
	mat.height_falloff = 0.6
	mat.edge_fade = 0.8
	mist.material = mat
	mist.position = forward * reach() + Vector3.DOWN * (drop - drop * 0.3)
	add_child(mist)


static func _streak_texture() -> NoiseTexture2D:
	if _streaks == null:
		var noise := FastNoiseLite.new()
		noise.frequency = 0.02
		noise.fractal_octaves = 3
		_streaks = NoiseTexture2D.new()
		_streaks.width = 128
		_streaks.height = 512  # (stretched: streaks run down)
		_streaks.seamless = true
		_streaks.noise = noise
	return _streaks


static func _puff_texture() -> GradientTexture2D:
	if _puff == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		_puff = GradientTexture2D.new()
		_puff.gradient = g
		_puff.fill = GradientTexture2D.FILL_RADIAL
		_puff.fill_from = Vector2(0.5, 0.5)
		_puff.fill_to = Vector2(0.5, 0.0)
		_puff.width = 64
		_puff.height = 64
	return _puff
