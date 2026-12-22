class_name Cord
extends MultiMeshInstance3D
## A thin cord hanging between two points in the world (the thrown spear's: plans/spear.md): a few
## short lengths of cylinder, so nothing is rebuilt as it moves. Call lay() every frame.

const PIECES := 14
const THICK := 0.004
const COLOR := Color(0.78, 0.7, 0.54)


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var cyl := CylinderMesh.new()
	cyl.top_radius = THICK
	cyl.bottom_radius = THICK
	cyl.height = 1.0
	cyl.radial_segments = 5
	cyl.rings = 1
	var mat := StandardMaterial3D.new()
	mat.albedo_color = COLOR
	mat.roughness = 1.0
	cyl.material = mat
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = cyl
	multimesh.instance_count = PIECES
	custom_aabb = AABB(Vector3.ONE * -2000.0, Vector3.ONE * 4000.0)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


## From `a` to `b`, sagging `slack` m in the middle; `thrum` (m) shakes a taut one.
func lay(a: Vector3, b: Vector3, slack: float, thrum := 0.0) -> void:
	global_transform = Transform3D.IDENTITY
	visible = true
	var last := a
	var now := Time.get_ticks_msec() / 1000.0
	for i in PIECES:
		var k := (i + 1.0) / PIECES
		var p := a.lerp(b, k) + Vector3.DOWN * slack * 4.0 * k * (1.0 - k)
		p.y += sin(now * 70.0 + k * 9.0) * thrum * sin(k * PI)
		var along := p - last
		var long := along.length()
		if long < 0.0001:
			multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), last))
			continue
		var y := along / long
		var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
		multimesh.set_instance_transform(i, Transform3D(Basis(x, along, x.cross(y)), (last + p) / 2.0))
		last = p
