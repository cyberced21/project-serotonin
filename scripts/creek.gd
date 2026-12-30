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
const PERCH := preload("res://data/fish/perch.tres")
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
## Its surface eases into still water it runs into over this far (m) from that water's shore.
const STILL_RUN := 5.0
## It quickens and whitens (up to LIP_WHITE rapids) over this far (m) up to a lip.
const LIP_RUN := 4.0
const LIP_WHITE := 0.4
## At a cascade's lip it reaches only this far (m) past its channel; its curtain has this many rows.
const LIP_MARGIN := 0.3
const CURTAIN_ROWS := 8
## Its edges are trimmed to the land (_trim): sampled this often (m), tucked this far under a bank,
## stopped short of land this far below the water past its channel.
const TRIM_STEP := 0.25
const TUCK := 0.4
const HANG := 0.6

## Half the channel's width (m) and whether its stretches hold fish.
var half_width := WorldMap.CREEK_HALF_WIDTH
var fish := true
## Perch too, for a first spear, in the stretches this near a place: (x, z, how near), m. 0: none.
@export var perch_near := Vector3.ZERO
## Whether a footpath crossing it gets a footbridge too (the creek has fords instead).
var bridge_paths := false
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
		var road_kind: bool = r["kind"] == &"road"
		if not road_kind and not bridge_paths:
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
		bridge.width = float(r["width"]) if r.has("width") else Footbridge.ROAD_WIDTH if road_kind else Footbridge.WIDTH
		for end: float in [-1.0, 1.0]:
			var at := mid + along * reach * end
			var h: float = terrain.data.get_height(Vector3(at.x, 0, at.y)) if terrain and terrain.data else 0.0
			var p := Vector3(at.x, 0.0 if is_nan(h) else h, at.y)
			if end < 0.0:
				bridge.from = p
			else:
				bridge.to = p
		if terrain and terrain.data:  # (up clear of a bank that rises between its ends)
			var over := 0.0
			var side := Vector3(-along.y, 0.0, along.x) * bridge.width * 0.5
			for i in 21:
				for s: float in [-1.0, 0.0, 1.0]:
					var p := bridge.deck_at(i / 20.0) + side * s
					var h: float = terrain.data.get_height(p)
					if not is_nan(h):
						over = maxf(over, h + 0.03 - p.y)
			over = minf(over, 0.35)  # (a step you still walk up)
			bridge.from.y += over
			bridge.to.y += over
		bridge.name = "Bridge_%s" % r["id"]
		add_child(bridge)


## Whether `p` is in other water the creek runs into: the layout's ponds (the clearing's pond, the
## lake: LayoutWater).
static func in_other_water(p: Vector2) -> bool:
	return LayoutWater.in_pond(p, 1.0)


## One ribbon of water from its source to its mouth (plans/water-look.md), each vertex carrying how
## the water moves there (the shader reads them: shaders/water.gdshader):
##   COLOR.rb  the way downstream;            COLOR.g  across it, 0 (left) .. 1 (right);
##   UV.x      rapids, 0 smooth .. 1 white water tumbling down a step;  UV.y  metres along it;
##   UV2.x     its current's speed, a share of FLOW;                     UV2.y its waves.
## It eases into the still water it runs into (the same waves, no current: no seam where the two
## overlap) and quickens and whitens into each lip. Down a cascade it bends over the lip and falls
## to the water below as a curtain of white water; a waterfall (Falls.TALL) has its own sheet.
func _build_surface(pts: PackedVector2Array) -> void:
	var material := ShaderMaterial.new()
	material.shader = WATER_SHADER
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var along := PackedFloat32Array()  # (m from the source, at each point)
	along.resize(pts.size())
	for k in range(1, pts.size()):
		along[k] = along[k - 1] + pts[k - 1].distance_to(pts[k])
	var terrain := get_tree().get_first_node_in_group("terrain") as Terrain3D if is_inside_tree() else null
	var rows: Array[Dictionary] = []  # one per point: its row of the ribbon
	for k in pts.size():
		rows.append(_trim(_row(pts, k, along), terrain))
	for k in pts.size() - 1:
		if _covered(pts[k]) and _covered(pts[k + 1]):
			continue
		var b: Dictionary = rows[k + 1]
		if drops.has(k + 1):  # (the lip: the water above runs right up to it, narrowing to the falls)
			var drop := level_at(k) - level_at(k + 1)
			b = b.duplicate()
			b["p"] = lip_at(pts, k + 1, terrain)
			b["y"] = level_at(k)
			b["half"] = _lip_half(drop)
			b = _trim(b, terrain)
			_strip(st, rows[k], b)
			if drop > 0.05 and drop < Falls.TALL:
				_curtain(st, pts, k + 1, b, drop)
			continue
		_strip(st, rows[k], b)
	var surface := MeshInstance3D.new()
	surface.name = "Surface"
	surface.mesh = st.commit()
	surface.material_override = material
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	surface.set_instance_shader_parameter(&"waves", WAVES)
	surface.set_instance_shader_parameter(&"flow_speed", FLOW)
	add_child(surface)


## The ribbon's row at point k: where (centre, across, height, half width), how far along, and how
## the water moves there (rapids, speed, waves).
func _row(pts: PackedVector2Array, k: int, along: PackedFloat32Array) -> Dictionary:
	var p := pts[k]
	# still water it runs into: its waves, no current (the same surface where they overlap)
	var still := 0.0
	var still_waves := WAVES
	for pond in LayoutWater.ponds():
		var d := LayoutWater.shore_distance(pond, p)
		var t := 1.0 - smoothstep(-0.5, STILL_RUN, d)
		if t > still:
			still = t
			still_waves = 1.0 if float(pond["reach"]) * 2.0 + 8.0 >= WaterBody.WIDE else 0.3
	# the run up to the next lip: quicker, whiter
	var to_lip := INF
	for d in drops:
		if d > k:
			to_lip = minf(to_lip, along[d] - along[k])
	var lip := 1.0 - smoothstep(0.0, LIP_RUN, to_lip)
	return {
		"p": p, "right": across(pts, k), "y": level_at(k), "half": half_width + SURFACE_MARGIN,
		"along": along[k], "rapids": LIP_WHITE * lip, "speed": (1.0 + 2.0 * lip) * (1.0 - still),
		"waves": lerpf(WAVES, still_waves, still), "n": Vector3.UP,
	}


## Row `r` with each side reaching only as far as the water can (`half_l`, `half_r`): a little
## under its bank where the land rises past the water, and not out over lower land beside it (by a
## step, a cliff, a dip in the bank) where it would hang in the air.
func _trim(r: Dictionary, terrain: Terrain3D) -> Dictionary:
	var most := float(r["half"])
	r["half_l"] = most
	r["half_r"] = most
	if terrain == null or terrain.data == null:
		return r
	var p: Vector2 = r["p"]
	var right: Vector2 = r["right"]
	var y := float(r["y"])
	for s: float in [-1.0, 1.0]:
		var edge := most
		var d := minf(half_width * 0.5, most)
		while d <= most:
			var w := p + right * s * d
			var h: float = terrain.data.get_height(Vector3(w.x, 0.0, w.y))
			if not is_nan(h) and h >= y:  # (the bank: tuck in under it)
				edge = minf(d + TUCK, most)
				break
			if (is_nan(h) or h < y - HANG) and d > half_width:  # (lower land past the channel)
				edge = maxf(d - TRIM_STEP, half_width)
				break
			d += TRIM_STEP
		r["half_r" if s > 0.0 else "half_l"] = edge
	return r


## Where the land actually drops away at drop d (its stretch's lip): along the line from the point
## before it, the first place its middle falls below halfway down the step; the drawn point if the
## land doesn't say (no terrain). Its water's lip and its Falls are put there, not out over the drop.
func lip_at(pts: PackedVector2Array, d: int, terrain: Terrain3D) -> Vector2:
	if terrain == null or terrain.data == null or d <= 0:
		return pts[d]
	var mid := (level_at(d - 1) + level_at(d)) * 0.5
	var a := pts[d - 1]
	var b := pts[mini(d + 1, pts.size() - 1)]
	var n := int(ceil(a.distance_to(b) / 0.1))
	var ha: float = terrain.data.get_height(Vector3(a.x, 0.0, a.y))
	var hb: float = terrain.data.get_height(Vector3(b.x, 0.0, b.y))
	if ha < mid and not is_nan(hb):  # (a bed deeper than half the step: go by the bed's own drop, not the water's)
		mid = (ha + hb) * 0.5
	for i in range(1, n + 1):
		var w := a.lerp(b, float(i) / n)
		var h: float = terrain.data.get_height(Vector3(w.x, 0.0, w.y))
		if is_nan(h) or h < mid:
			return a.lerp(b, maxf(float(i) - 1.5, 0.0) / n)
	return pts[d]


## The half width of the water at a lip: the falls' own for a waterfall, else just past the channel
## (it mustn't hang out past the rock either side of the drop).
func _lip_half(drop: float) -> float:
	return Falls.width_for(half_width, drop) * 0.5 if drop >= Falls.TALL else half_width + LIP_MARGIN


## A quad of the ribbon from row a to row b (two triangles, upward from the top side).
func _strip(st: SurfaceTool, a: Dictionary, b: Dictionary) -> void:
	var corners := []
	for r: Dictionary in [a, b]:
		var p: Vector2 = r["p"]
		var dir: Vector2 = r["right"]
		var nl := dir * float(r.get("half_l", r["half"]))
		var nr := dir * float(r.get("half_r", r["half"]))
		var left := Vector3(p.x - nl.x, r["y"], p.y - nl.y)
		var right := Vector3(p.x + nr.x, r["y"], p.y + nr.y)
		if r.has("at"):  # (a curtain's row: placed in 3D)
			left = r["at"] - r["side"] * float(r["half"])
			right = r["at"] + r["side"] * float(r["half"])
		corners.append([left, right, r])
	var al: Vector3 = corners[0][0]
	var ar: Vector3 = corners[0][1]
	var bl: Vector3 = corners[1][0]
	var br: Vector3 = corners[1][1]
	for v: Array in [[al, a, 0.0], [bl, b, 0.0], [ar, a, 1.0], [ar, a, 1.0], [bl, b, 0.0], [br, b, 1.0]]:
		var r: Dictionary = v[1]
		var c := _flow_color(r["right"])
		c.g = v[2]
		st.set_color(c)
		st.set_normal(r["n"])
		st.set_uv(Vector2(r["rapids"], r["along"]))
		st.set_uv2(Vector2(r["speed"], r["waves"]))
		st.add_vertex(v[0])


## Down a cascade at drop d: the water bends over the lip (`lip`, its row) and falls, arcing out, to
## the water below, white all the way (as Falls' sheet would: it lands where Falls puts its spray).
func _curtain(st: SurfaceTool, pts: PackedVector2Array, d: int, lip: Dictionary, drop: float) -> void:
	var dir := pts[mini(d + 2, pts.size() - 1)] - pts[maxi(d - 2, 0)]
	var fwd := Vector3(dir.x, 0.0, dir.y).normalized()
	var side := Vector3.UP.cross(fwd).normalized() * -1.0  # (to the right, looking downstream, as `across`)
	var right := Vector2(side.x, side.z)
	var reach := Falls.reach_for(drop)
	var top := Vector3(float(lip["p"].x), float(lip["y"]), float(lip["p"].y))
	var prev := lip.duplicate()
	prev["rapids"] = maxf(float(prev["rapids"]), LIP_WHITE)
	var dist := float(lip["along"])
	var last := top
	for i in range(1, CURTAIN_ROWS + 1):
		var v := float(i) / CURTAIN_ROWS
		var at := top + fwd * reach * (1.0 - pow(1.0 - v, 2.0)) + Vector3.DOWN * (drop + 0.12) * v
		dist += at.distance_to(last)
		var slope := (at - last).normalized()
		var n := slope.cross(side).normalized()
		if n.y + n.dot(fwd) < 0.0:
			n = -n
		var row := {
			"p": Vector2(at.x, at.z), "at": at, "side": side, "right": right, "y": at.y,
			"half": float(lip["half"]) + 0.12 * drop * v, "along": dist, "rapids": 1.0,
			"speed": 3.0, "waves": 0.0, "n": n,
		}
		if i == 1:
			prev["n"] = n.lerp(Vector3.UP, 0.5).normalized()
		_strip(st, prev, row)
		prev = row
		last = at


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
		if fish and n % 2 == 0 and mid.distance_to(Vector2(perch_near.x, perch_near.y)) < perch_near.z:
			schools.append(PERCH)  # (every other stretch: early on perch are wanted for half of everything)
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
	var terrain := get_tree().get_first_node_in_group("terrain") as Terrain3D if is_inside_tree() else null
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
		falls.width = Falls.width_for(half_width, drop)
		falls.sheet = drop >= Falls.TALL  # (a cascade's falling water is the ribbon's curtain)
		falls.forward = Vector3(dir.x, 0.0, dir.y).normalized()
		var lip := lip_at(pts, d, terrain)
		falls.position = Vector3(lip.x, top, lip.y)
		add_child(falls)
