class_name Creek
extends Node3D
## Hearthvale's creek (plans/world.md), built along WorldMap.creek(): one water surface following
## its bends (a strip; the water shader works from world position), and a WaterBody every SEGMENT
## metres along it, its box turned along the creek, so wading, splashes and footsteps work in it
## like in a pond. Each stretch carries the current (WaterBody.flow, downstream) and some hold
## fish: grayling every few stretches, holding station in the current, and a salmon in each deep
## pool (WorldMap.creek_pools()). Where it runs through the clearing's pond and into the lake their
## own water takes over. The terrain generator carves its bed along the same line.
## The map editor's rivers (River, plans/terrain-editing.md) are built the same way.

const WATER_SHADER := preload("res://shaders/water.gdshader")
const GRAYLING := preload("res://data/fish/grayling.tres")
const SALMON := preload("res://data/fish/salmon.tres")
## Keep in sync with tools/generate_test_terrain.gd's WATER_LEVEL.
const WATER_LEVEL := -0.15
const SEGMENT := 10
## Grayling in every GRAYLING_EVERY-th stretch.
const GRAYLING_EVERY := 3
## How fast the current runs (m/s): it carries a float down to the grayling.
const FLOW := 0.45
## The surface reaches this far past the channel's edge, under the soft banks.
const SURFACE_MARGIN := 1.5
## Its waves (WaterBody.wave_scale): barely any, the current's ripples are what shows.
const WAVES := 0.06

## Half the channel's width (m) and whether its stretches hold fish.
var half_width := WorldMap.CREEK_HALF_WIDTH
var fish := true
## The height of its water (a river may sit at its own: LayoutWater `level`, plans/frostveil.md).
var level := WATER_LEVEL
## A stream that steps down: its water height at each point of its line (empty: `level` all the way)
## and the points where it drops (the first point of each lower stretch: LayoutWater.stretch_levels).
var point_levels := PackedFloat32Array()
var drops := PackedInt32Array()


## The water's height at point k of its line.
func level_at(k: int) -> float:
	return level if point_levels.is_empty() else point_levels[clampi(k, 0, point_levels.size() - 1)]


func _ready() -> void:
	add_to_group("creek")
	if WorldMap.creek().size() >= 2:  # (a map without a creek: no water)
		_build(WorldMap.creek())


func _build(pts: PackedVector2Array) -> void:
	_build_surface(pts)
	_build_stretches(pts)
	_build_falls(pts)
	_build_road_bridges.call_deferred(pts)


## The deep pools along it, where a salmon holds (none on a river).
func _pools() -> Array[Vector2]:
	return WorldMap.creek_pools()


## Whether the water at `p` is some other water's (where this one's surface is left out).
func _covered(p: Vector2) -> bool:
	return in_other_water(p)


## A bridge wherever a road crosses (the village path's footbridge is a project: VillageDecor):
## the road's width, over the channel and its banks.
func _build_road_bridges(pts: PackedVector2Array) -> void:
	var reach := half_width + 3.0  # past the channel's middle, each side, along the road
	var terrain := get_tree().get_first_node_in_group("terrain") as Terrain3D
	for r in WorldMap.roads():
		if r["kind"] != &"road":
			continue
		var road: PackedVector2Array = r["pts"]
		var best := [-1, -1]
		var best_d := 4.0  # (within 2 m)
		for i in road.size():
			for k in range(0, pts.size(), 2):
				var d := road[i].distance_squared_to(pts[k])
				if d < best_d:
					best_d = d
					best = [i, k]
		if best[0] < 0:
			continue
		var along := (road[mini(best[0] + 3, road.size() - 1)] - road[maxi(best[0] - 3, 0)]).normalized()
		var mid: Vector2 = pts[best[1]]
		var bridge := Footbridge.new()
		bridge.width = Footbridge.ROAD_WIDTH
		for end: float in [-1.0, 1.0]:
			var at := mid + along * reach * end
			var h: float = terrain.data.get_height(Vector3(at.x, 0, at.y)) if terrain and terrain.data else 0.0
			var p := Vector3(at.x, 0.0 if is_nan(h) else h, at.y)
			if end < 0.0:
				bridge.from = p
			else:
				bridge.to = p
		bridge.name = "Bridge_%s" % r["id"]
		add_child(bridge)


## Whether `p` is in other water the creek runs into: the layout's ponds (the clearing's pond, the
## lake: LayoutWater).
static func in_other_water(p: Vector2) -> bool:
	return LayoutWater.in_pond(p, 1.0)


func _build_surface(pts: PackedVector2Array) -> void:
	var material := ShaderMaterial.new()
	material.shader = WATER_SHADER
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in pts.size() - 1:
		var a := pts[k]
		var b := pts[k + 1]
		if (_covered(a) and _covered(b)) or drops.has(k + 1):  # (no surface across a drop: the falls are there)
			continue
		var na := across(pts, k) * (half_width + SURFACE_MARGIN)
		var nb := across(pts, k + 1) * (half_width + SURFACE_MARGIN)
		var ya := level_at(k)
		var yb := level_at(k + 1)
		var al := Vector3(a.x - na.x, ya, a.y - na.y)
		var ar := Vector3(a.x + na.x, ya, a.y + na.y)
		var bl := Vector3(b.x - nb.x, yb, b.y - nb.y)
		var br := Vector3(b.x + nb.x, yb, b.y + nb.y)
		# the way downstream at each end, in the vertex colour (the shader runs its ripples and
		# streaks along it)
		var down_a := _flow_color(across(pts, k))
		var down_b := _flow_color(across(pts, k + 1))
		for v: Array in [[al, down_a], [bl, down_b], [ar, down_a], [ar, down_a], [bl, down_b], [br, down_b]]:
			st.set_normal(Vector3.UP)
			st.set_color(v[1])
			st.add_vertex(v[0])
	var surface := MeshInstance3D.new()
	surface.name = "Surface"
	surface.mesh = st.commit()
	surface.material_override = material
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	surface.set_instance_shader_parameter(&"waves", WAVES)
	surface.set_instance_shader_parameter(&"flow_speed", FLOW)
	add_child(surface)


## The way downstream (from the unit vector across, to its right), as the shader reads it.
static func _flow_color(right: Vector2) -> Color:
	var down := Vector2(right.y, -right.x)
	return Color(down.x * 0.5 + 0.5, 0.5, down.y * 0.5 + 0.5)


func _build_stretches(pts: PackedVector2Array) -> void:
	var n := 0
	# (a stretch never spans a drop: each sits at its own height)
	var starts: Array[int] = []
	var bounds := [0]
	for d in drops:
		bounds.append(d)
	bounds.append(pts.size() - 1)
	for j in bounds.size() - 1:
		for k in range(bounds[j], bounds[j + 1], SEGMENT):
			starts.append(k)
	for si in starts.size():
		var k := starts[si]
		var a := pts[k]
		var end := mini(k + SEGMENT, pts.size() - 1)
		for d in drops:
			if d > k and d < end:
				end = d
		var b := pts[end]
		if _covered(a) and _covered(b):
			continue
		n += 1
		var body := WaterBody.new()
		body.name = "Stretch%d" % n
		var here := level_at(k)
		# (its box reaches half a metre past each end, but not past a lip: over the drop is the water below)
		var past := 0.0 if drops.has(end) else 0.5
		var down := (b - a).normalized()
		var mid := (a + b) * 0.5 + down * (past - 0.5) * 0.5
		body.position = Vector3(mid.x, here - WATER_LEVEL, mid.y)
		body.rotation.y = atan2(b.x - a.x, b.y - a.y)  # its box's length (Z) along the creek
		body.collision_layer = 0
		body.collision_mask = 0
		body.surface_height = here
		body.flow = Vector3(down.x, 0.0, down.y) * FLOW
		body.wave_scale = WAVES
		if not drops.is_empty():  # (a stepped stream runs by cliffs: wet only along its own channel, not its whole box)
			var line := pts.slice(k, end + 1)
			if drops.has(end):  # (stopping just short of the lip)
				line[line.size() - 1] -= down * 0.3
			var corridor := Geometry2D.offset_polyline(line, half_width + 1.5, Geometry2D.JOIN_ROUND, Geometry2D.END_BUTT)
			if not corridor.is_empty():
				body.outline = corridor[0]
		var volume := CollisionShape3D.new()
		volume.name = "Volume"
		volume.position.y = -1.75
		var box := BoxShape3D.new()
		box.size = Vector3(half_width * 2.0 + 4.0, 4.5, a.distance_to(b) + 0.5 + past)  # (down past the pools' 3 m)
		volume.shape = box
		body.add_child(volume)
		var schools: Array[FishSpecies] = []
		for pool in _pools():
			if Geometry2D.get_closest_point_to_segment(pool, a, b).distance_to(pool) < WorldMap.CREEK_POOL_RADIUS:
				schools.append(SALMON)
		if fish and n % GRAYLING_EVERY == 2:
			schools.append(GRAYLING)
		if not schools.is_empty():
			var fish := FishPond.new()
			fish.name = "Fish"
			fish.schools = schools
			body.add_child(fish)
		add_child(body)


## The unit vector across the creek at point k (to its right, looking downstream).
static func across(pts: PackedVector2Array, k: int) -> Vector2:
	var along := (pts[mini(k + 1, pts.size() - 1)] - pts[maxi(k - 1, 0)]).normalized()
	return Vector2(-along.y, along.x)


## Falling water at each drop (Falls, plans/frostveil.md): from the end of the stretch above, as
## wide as the stream (a tall one fans wider).
func _build_falls(pts: PackedVector2Array) -> void:
	for j in drops.size():
		var d := drops[j]
		if d <= 0 or d >= pts.size():
			continue
		var top := level_at(d - 1)
		var drop := top - level_at(d)
		if drop <= 0.05:
			continue
		var dir := pts[mini(d + 2, pts.size() - 1)] - pts[maxi(d - 2, 0)]
		var falls := Falls.new()
		falls.name = "Falls%d" % (j + 1)
		falls.drop = drop
		falls.width = maxf(half_width * 2.0, 2.0 + drop * 0.3)
		falls.forward = Vector3(dir.x, 0.0, dir.y).normalized()
		falls.position = Vector3(pts[d].x, top, pts[d].y)
		add_child(falls)
