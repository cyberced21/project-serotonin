class_name PlaygroundPond
extends WaterBody
## The playground's pond (plans/spear.md): fish to stab and throw at, without loading the valley.
## The playground has no Terrain3D for a WaterBody to ask how deep it is, so the pond knows its own
## bed: the generator digs the ground to bed_height() and depth_here() reads the same sum.
## West side: a gentle beach you can wade in from. East side: a bank half a metre over the water,
## a metre deep right off it. The middle is deep enough to dive in.

const CENTER := Vector2(26.0, 38.0)
const RADIUS := 8.5
const SURFACE := -0.5
const MIDDLE := -3.1
const SHELF := -1.3
const STOCK := ["perch", "perch", "trout", "salmon"]


static func make() -> PlaygroundPond:
	var pond := PlaygroundPond.new()
	pond.name = "Pond"
	pond.surface_height = SURFACE
	pond.position = Vector3(CENTER.x, SURFACE, CENTER.y)
	var volume := CollisionShape3D.new()
	volume.name = "Volume"
	var box := BoxShape3D.new()
	box.size = Vector3(RADIUS * 2.0, 4.0, RADIUS * 2.0)
	volume.shape = box
	pond.add_child(volume)
	var surface := MeshInstance3D.new()
	surface.name = "Surface"
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * (RADIUS * 2.0 + 1.0)
	plane.subdivide_width = 18
	plane.subdivide_depth = 18
	surface.mesh = plane
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/water.gdshader")
	surface.material_override = mat
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pond.add_child(surface)
	var weeds := LakeWeeds.new()
	weeds.name = "Weeds"
	weeds.cover = 0.45
	weeds.clearings = 1
	weeds.from_depth = 1.2
	pond.add_child(weeds)
	var fish := FishPond.new()
	fish.name = "Fish"
	for id: String in STOCK:
		fish.schools.append(load("res://data/fish/%s.tres" % id))
	fish.restock_time = 10.0
	pond.add_child(fish)
	return pond


## The ground's height (m) at (x, z): 0 (the meadow) outside the pond.
static func bed_height(x: float, z: float) -> float:
	var off := Vector2(x, z) - CENTER
	var r := off.length()
	var inside := RADIUS - r
	if inside <= 0.0:
		return 0.0
	var deep := smoothstep(4.0, RADIUS, inside)
	var beach := lerpf(-0.32 * minf(inside, 4.0), MIDDLE, deep)
	var bank := lerpf(SHELF * smoothstep(0.0, 0.5, inside), MIDDLE, deep)
	return lerpf(beach, bank, smoothstep(-0.25, 0.35, off.x / maxf(r, 0.01)))


func depth_here(pos: Vector3) -> float:
	return maxf(surface_height - bed_height(pos.x, pos.z), 0.0) if contains(pos) else 0.0
