class_name FarmPlots
extends Node3D
## Goldmeadow's farm (plans/goldmeadow-farm.md): the squares tilled in a FarmWood, and what grows in
## them. A square is a 1 x 1 m cell of the world grid (cell (x, z) covers x..x+1, z..z+1). You till
## it with the hoe (a furrowed soil tile is drawn and the ground under it painted dirt), plant a seed,
## water it; it grows only while it's watered, and watering lasts till the next sunrise (squares
## near water stay wet). Crops never die: a dry one just waits. Ripe, it's harvested (grain with the
## sickle, roots with the hoe) and the square stays tilled for the next seed.
## The rules live here, so tools/test_farm.gd can play the whole loop by calls; PlayerFarming is the
## hands. Saved under &"farm".

signal changed

## Each crop: its seed item, watered game days to ripen, the tool that harvests it (and the tier it
## needs), how many it gives, the harvest's XP.
const CROPS := {
	&"wheat": {"seed": &"wheat_seed", "days": 1.0, "tool": &"sickle", "tier": 0, "gives": 3, "xp": 8},
	&"carrot": {"seed": &"carrot_seed", "days": 1.5, "tool": &"hoe", "tier": 0, "gives": 3, "xp": 10},
	&"barley": {"seed": &"barley_seed", "days": 2.0, "tool": &"sickle", "tier": 1, "gives": 3, "xp": 14},
	&"potato": {"seed": &"seed_potato", "days": 3.0, "tool": &"hoe", "tier": 0, "gives": 4, "xp": 20},
}
## The order R cycles the seeds in.
const SEED_ORDER: Array[StringName] = [&"wheat", &"carrot", &"barley", &"potato"]
## The small jobs' Farming XP.
const XP := {&"stump": 6, &"till": 2, &"plant": 1, &"water": 1}
## The hoe won't till within this of a tree or a stump (m).
const TILL_CLEAR := 1.2
## Squares this near water stay wet (m).
const NEAR_WATER := 5.0
## A square no steeper than this (rise across it, m) can be tilled.
const MAX_RISE := 0.45
## Growth stages: sprout, leafy, tall, ripe. A crop is in stage k from STAGE_AT[k] of its days.
const STAGE_AT: Array[float] = [0.0, 0.25, 0.6, 1.0]
## The can holds this many waterings, by tier (little can, big can).
const CAN_SIZE: Array[int] = [8, 20]
## Hoe swings to dig a stump out.
const STUMP_HITS := 3
## Rosa's starter bag, and what the basket has again on a morning you've no seed and nothing planted.
const STARTER := {&"wheat_seed": 10, &"carrot_seed": 6}
const REFILL := {&"wheat_seed": 4}
## Green thumb (talent): watered crops grow this much faster.
const GREEN_THUMB := 1.5
## Painted under a tilled square (dirt).
const SOIL_TEX := WorldMap.TEX_PATH
## Ground the hoe won't touch: tracks, roads.
const NO_TILL: Array[int] = [WorldMap.TEX_PATH, WorldMap.TEX_ROAD, WorldMap.TEX_PACKED, WorldMap.TEX_COBBLE,
	WorldMap.TEX_QUARRY]
## The soil's tint, dry and wet, by look (the pick page: plans/goldmeadow-farm.md).
const SOILS := {
	"plain": [Color(0.36, 0.26, 0.18), Color(0.24, 0.17, 0.12)],
	"rich": [Color(0.27, 0.18, 0.12), Color(0.15, 0.1, 0.07)],
	"warm": [Color(0.46, 0.32, 0.2), Color(0.3, 0.2, 0.13)],
}
## Which looks are in use: "grain" blades / chunky, "soil"
## a SOILS key. Static, so the shots can switch them (relook()).
static var looks := {"grain": "blades", "soil": "plain"}

var wood: FarmWood
## cell -> {"crop": StringName (&"" for none), "grown": watered days so far, "wet": bool}
var _plots: Dictionary[Vector2i, Dictionary] = {}
## The squares near water (always wet), worked out as they're tilled.
var _by_water: Dictionary[Vector2i, bool] = {}
var _stage: Dictionary[Vector2i, int] = {}  # cell -> the stage drawn
var _last_time := -1.0
var _dirty := true
var _terrain: Terrain3D
var _soil: MultiMeshInstance3D
var _crops: Dictionary[int, MultiMeshInstance3D] = {}  # crop index * 4 + stage -> its MultiMesh
var _loaded := false
## Rosa's basket (FarmKit): whether the starter kit's been taken, and the day it was last refilled.
var kit_taken := false
var kit_day := -1
## Sunrises seen since the farm began (the basket refills at most once a day).
var day := 0
## Waterings left in the can.
var can_water := 0
var _stump_hits: Dictionary[int, int] = {}


func _ready() -> void:
	add_to_group("farm")
	_terrain = get_tree().get_first_node_in_group("terrain") as Terrain3D
	_soil = MultiMeshInstance3D.new()
	_soil.name = "Soil"
	_soil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_soil.multimesh = _new_multimesh(soil_mesh(), true)
	add_child(_soil)
	SaveGame.register(&"farm", self)
	_loaded = true
	_repaint_all()


# --- the rules ----------------------------------------------------------------------------------

static func cell_of(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x), floori(at.z))


static func centre_2d(c: Vector2i) -> Vector2:
	return Vector2(c.x + 0.5, c.y + 0.5)


## The middle of square `c` on the ground.
func centre(c: Vector2i) -> Vector3:
	return Vector3(c.x + 0.5, _height(Vector2(c.x + 0.5, c.y + 0.5)), c.y + 0.5)


func is_tilled(c: Vector2i) -> bool:
	return _plots.has(c)


func crop_at(c: Vector2i) -> StringName:
	return _plots[c]["crop"] if _plots.has(c) else &""


## Near water: always wet.
func is_by_water(c: Vector2i) -> bool:
	return _by_water.has(c)


func is_wet(c: Vector2i) -> bool:
	return _plots.has(c) and (_plots[c]["wet"] or _by_water.has(c))


## 0..1 of the way to ripe (0 with nothing planted).
func growth(c: Vector2i) -> float:
	var crop := crop_at(c)
	if crop == &"":
		return 0.0
	return clampf(float(_plots[c]["grown"]) / float(CROPS[crop]["days"]), 0.0, 1.0)


func is_ripe(c: Vector2i) -> bool:
	return crop_at(c) != &"" and growth(c) >= 1.0


## 0 sprout, 1 leafy, 2 tall, 3 ripe; -1 with nothing planted.
func stage(c: Vector2i) -> int:
	if crop_at(c) == &"":
		return -1
	var g := growth(c)
	for k in range(STAGE_AT.size() - 1, -1, -1):
		if g >= STAGE_AT[k]:
			return k
	return 0


func count() -> int:
	return _plots.size()


func cells() -> Array[Vector2i]:
	return _plots.keys()


## Whether any tilled square is within `radius` (m, flat) of `at`.
func any_near(at: Vector3, radius: float) -> bool:
	var c := cell_of(at)
	var r := ceili(radius) + 1
	for z in range(c.y - r, c.y + r + 1):
		for x in range(c.x - r, c.x + r + 1):
			var k := Vector2i(x, z)
			if _plots.has(k) and centre_2d(k).distance_to(Vector2(at.x, at.z)) < radius + 0.5:
				return true
	return false


## Why square `c` can't be tilled ("" if it can).
func till_problem(c: Vector2i) -> String:
	if _plots.has(c):
		return "Tilled"
	var p := centre_2d(c)
	if wood == null or not wood.in_zone(p):
		return "Only in the cleared wood"
	var at := Vector3(p.x, _height(p), p.y)
	if wood.blocked_at(at, TILL_CLEAR):
		return "Too near a tree"
	if _terrain and _terrain.data and _terrain.data.get_control_base_id(at) in NO_TILL:
		return "Not on the track"
	if WaterBody.surface_at(get_tree(), at + Vector3.UP * 0.05) != null:
		return "Too wet"
	var lo := INF
	var hi := -INF
	for o in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
		var h := _height(Vector2(c) + o)
		lo = minf(lo, h)
		hi = maxf(hi, h)
	if hi - lo > MAX_RISE:
		return "Too steep"
	return ""


func can_till(c: Vector2i) -> bool:
	return till_problem(c) == ""


func till(c: Vector2i) -> bool:
	if not can_till(c):
		return false
	_plots[c] = {"crop": &"", "grown": 0.0, "wet": false}
	_by_water_check(c)
	_paint(c)
	_dirty = true
	Skills.add_xp(&"farming", XP[&"till"])
	SaveGame.mark_dirty()
	changed.emit()
	return true


func can_plant(c: Vector2i, crop: StringName) -> bool:
	return _plots.has(c) and crop_at(c) == &"" and CROPS.has(crop) \
		and Inventory.count(CROPS[crop]["seed"]) > 0


## Sows `crop` in square `c`, spending a seed.
func plant(c: Vector2i, crop: StringName) -> bool:
	if not can_plant(c, crop):
		return false
	Inventory.spend({CROPS[crop]["seed"]: 1})
	_plots[c]["crop"] = crop
	_plots[c]["grown"] = 0.0
	_dirty = true
	Skills.add_xp(&"farming", XP[&"plant"])
	SaveGame.mark_dirty()
	changed.emit()
	return true


## Whether square `c` would take water (tilled and dry).
func needs_water(c: Vector2i) -> bool:
	return _plots.has(c) and not is_wet(c)


func water(c: Vector2i) -> bool:
	if not needs_water(c):
		return false
	_plots[c]["wet"] = true
	_dirty = true
	if crop_at(c) != &"":
		Skills.add_xp(&"farming", XP[&"water"])
	SaveGame.mark_dirty()
	changed.emit()
	return true


## The tool that harvests `c`'s crop, and its tier.
func harvest_tool(c: Vector2i) -> Array:
	var crop := crop_at(c)
	return [CROPS[crop]["tool"], CROPS[crop]["tier"]] if crop != &"" else [&"", 0]


## Harvests ripe square `c`: what it gives ({item: count}: the crop and 1-2 seed), and its XP. The
## square stays tilled, empty, still as wet as it was. {} if it isn't ripe.
func harvest(c: Vector2i) -> Dictionary:
	if not is_ripe(c):
		return {}
	var crop := crop_at(c)
	var def: Dictionary = CROPS[crop]
	var gives := int(def["gives"])
	if Skills.talents.has(&"ripeness"):
		gives += 1
	if Skills.talents.has(&"bumper_crop") and randf() < 0.1:
		gives *= 3
	var out := {crop: gives, def["seed"]: 1 + (1 if randf() < 0.5 else 0)}
	_plots[c]["crop"] = &""
	_plots[c]["grown"] = 0.0
	_dirty = true
	Skills.add_xp(&"farming", int(def["xp"]))
	SaveGame.mark_dirty()
	changed.emit()
	return out


# --- the can, stumps, Rosa's basket -------------------------------------------------------------

func can_size() -> int:
	return CAN_SIZE[clampi(Tools.tier(&"can"), 0, CAN_SIZE.size() - 1)]


func fill_can() -> bool:
	if can_water >= can_size():
		return false
	can_water = can_size()
	SaveGame.mark_dirty()
	changed.emit()
	return true


## Waters `c` from the can (a watering spent). Whether it took.
func water_from_can(c: Vector2i) -> bool:
	if can_water <= 0 or not water(c):
		return false
	can_water -= 1
	return true


## A hoe swing at tree `i`'s stump: the swings it still needs (0: it's out, Farming XP).
func hit_stump(i: int) -> int:
	if wood == null or wood.stump_near(wood.spots[i], 0.01) != i:
		return -1
	var left: int = _stump_hits.get(i, STUMP_HITS) - 1
	if left > 0:
		_stump_hits[i] = left
		return left
	_stump_hits.erase(i)
	wood.dig_stump(i)
	Skills.add_xp(&"farming", XP[&"stump"])
	return 0


## What the basket has for you now ({} if nothing): the starter kit the first time, then a few seed
## on a new day when you've no seed at all and nothing planted.
func kit_offer() -> Dictionary:
	if not kit_taken:
		return STARTER
	if kit_day == day:
		return {}
	for crop in CROPS:
		if Inventory.count(CROPS[crop]["seed"]) > 0:
			return {}
	for c in _plots:
		if _plots[c]["crop"] != &"":
			return {}
	return REFILL


## Takes what the basket has (the first time, the hoe and can too: they're yours from then on).
func take_kit() -> Dictionary:
	var got := kit_offer()
	if got.is_empty():
		return {}
	var first := not kit_taken
	kit_taken = true
	kit_day = day
	for item in got:
		Inventory.add(item, got[item])
	if first:
		can_water = can_size()
	SaveGame.mark_dirty()
	changed.emit()
	return got


# --- time ---------------------------------------------------------------------------------------

func _process(_delta: float) -> void:
	var now := DayNight.time
	if _last_time >= 0.0:
		var d := fposmod(now - _last_time, 1.0)
		if d > 0.0:
			advance(d, _last_time)
	_last_time = now
	if _dirty:
		_dirty = false
		_redraw()


## `days` of game time pass from time of day `from` (0..1): watered crops grow; crossing sunrise,
## everything dries (but the squares near water).
func advance(days: float, from: float) -> void:
	var t := from
	var left := days
	var pace := GREEN_THUMB if Skills.talents.has(&"green_thumb") else 1.0
	while left > 0.0:
		var to_dawn := fposmod(DayNight.SUNRISE - t, 1.0)
		if to_dawn <= 0.000001:
			to_dawn = 1.0
		var step := minf(left, to_dawn)
		_grow(step * pace)
		left -= step
		if step >= to_dawn:
			_dry_all()
			day += 1
			t = DayNight.SUNRISE  # (exactly: rounding mustn't leave it a hair short of dawn)
		else:
			t = fposmod(t + step, 1.0)


func _grow(days: float) -> void:
	for c in _plots:
		var p: Dictionary = _plots[c]
		if p["crop"] == &"" or not is_wet(c):
			continue
		var before := stage(c)
		p["grown"] = minf(float(p["grown"]) + days, float(CROPS[p["crop"]]["days"]))
		if stage(c) != before:
			_dirty = true


func _dry_all() -> void:
	for c in _plots:
		if _plots[c]["wet"]:
			_plots[c]["wet"] = false
			_dirty = true


func _by_water_check(c: Vector2i) -> void:
	var p := centre(c)
	for k in 8:
		var o := Vector2.from_angle(TAU * k / 8.0) * NEAR_WATER
		var q := Vector3(p.x + o.x, _height(Vector2(p.x + o.x, p.z + o.y)) + 0.05, p.z + o.y)
		if WaterBody.surface_at(get_tree(), q) != null:
			_by_water[c] = true
			return


# --- saving -------------------------------------------------------------------------------------

func to_dict() -> Dictionary:
	var plots := {}
	for c in _plots:
		var p: Dictionary = _plots[c]
		plots["%d,%d" % [c.x, c.y]] = [String(p["crop"]), snappedf(float(p["grown"]), 0.0001), p["wet"]]
	return {"plots": plots, "kit_taken": kit_taken, "kit_day": kit_day, "day": day, "can": can_water}


func from_dict(d: Dictionary) -> void:
	_plots.clear()
	_by_water.clear()
	var plots: Dictionary = d.get("plots", {})
	for k in plots:
		var xy := (k as String).split(",")
		var c := Vector2i(int(xy[0]), int(xy[1]))
		var v: Array = plots[k]
		_plots[c] = {"crop": StringName(v[0]), "grown": float(v[1]), "wet": bool(v[2])}
	kit_taken = d.get("kit_taken", false)
	kit_day = int(d.get("kit_day", -1))
	day = int(d.get("day", 0))
	can_water = int(d.get("can", 0))
	if _loaded:
		_repaint_all()
	_dirty = true


func _repaint_all() -> void:
	for c in _plots:
		_by_water_check(c)
		_paint(c, false)
	if _terrain and _terrain.data and not _plots.is_empty():
		_terrain.data.update_maps(Terrain3DRegion.TYPE_CONTROL, true, false)


## Square `c`'s ground painted dirt (and its grass gone).
func _paint(c: Vector2i, update := true) -> void:
	if _terrain == null or _terrain.data == null:
		return
	var at := Vector3(c.x + 0.5, 0, c.y + 0.5)
	if _terrain.data.get_control_base_id(at) == SOIL_TEX:
		return
	_terrain.data.set_control_base_id(at, SOIL_TEX)
	if update:
		_terrain.data.update_maps(Terrain3DRegion.TYPE_CONTROL, true, false)
	var grass := get_tree().get_first_node_in_group("grass_field")
	if grass:
		grass.call("rebuild_at", at)


func _height(p: Vector2) -> float:
	if _terrain == null or _terrain.data == null:
		return 0.0
	var h := _terrain.data.get_height(Vector3(p.x, 0, p.y))
	return 0.0 if is_nan(h) else h


# --- drawing ------------------------------------------------------------------------------------

## Square `c`'s soil tile: on the ground, tilted to the plane through its corners.
func _tile_xform(c: Vector2i) -> Transform3D:
	var h00 := _height(Vector2(c.x, c.y))
	var h10 := _height(Vector2(c.x + 1, c.y))
	var h01 := _height(Vector2(c.x, c.y + 1))
	var h11 := _height(Vector2(c.x + 1, c.y + 1))
	var dx := ((h10 - h00) + (h11 - h01)) * 0.5
	var dz := ((h01 - h00) + (h11 - h10)) * 0.5
	var up := Vector3(-dx, 1.0, -dz).normalized()
	var x := Vector3(1, dx, 0).normalized()
	var z := x.cross(up).normalized()  # (right-handed: a mirrored basis turns the tile's face down)
	var mid := maxf((h00 + h10 + h01 + h11) * 0.25, _height(centre_2d(c)))
	return Transform3D(Basis(x, up, z), Vector3(c.x + 0.5, mid, c.y + 0.5))


func _redraw() -> void:
	var mm := _soil.multimesh
	mm.instance_count = _plots.size()
	var i := 0
	var groups := {}  # crop index * 4 + stage -> [Transform3D]
	for c in _plots:
		var t := _tile_xform(c)
		mm.set_instance_transform(i, t)
		var tint: Array = SOILS.get(looks["soil"], SOILS["plain"])
		mm.set_instance_color(i, tint[1] if is_wet(c) else tint[0])
		i += 1
		var s := stage(c)
		_stage[c] = s
		if s < 0:
			continue
		var key := SEED_ORDER.find(crop_at(c)) * 4 + s
		var h := absi(hash(c))
		var yaw := (h % 4) * PI * 0.5 + (h % 7 - 3) * 0.05
		var size := 0.9 + (h % 5) * 0.05
		var top := t.origin + t.basis.y * 0.04
		(groups.get_or_add(key, []) as Array).append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * size), top))
	for key in _crops:
		if not groups.has(key):
			_crops[key].multimesh.instance_count = 0
	for key in groups:
		if not _crops.has(key):
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "Crop_%s_%d" % [SEED_ORDER[key / 4], key % 4]
			mmi.multimesh = _new_multimesh(crop_mesh(SEED_ORDER[key / 4], key % 4), false)
			add_child(mmi)
			_crops[key] = mmi
		var list: Array = groups[key]
		# Ripeness (talent): ripe crops glow
		_crops[key].material_override = glow_material() if key % 4 == 3 and Skills.talents.has(&"ripeness") else null
		var m := _crops[key].multimesh
		m.instance_count = list.size()
		for k in list.size():
			m.set_instance_transform(k, list[k])


## The looks changed: the crops' meshes made again, everything redrawn.
func relook() -> void:
	_crop_meshes.clear()
	for key in _crops:
		_crops[key].queue_free()
	_crops.clear()
	_dirty = true


static func _new_multimesh(mesh: Mesh, colors: bool) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colors
	mm.mesh = mesh
	return mm


# --- the meshes (made here for now; plans/goldmeadow-farm.md "Left for later": picked art) --------

static var _soil_mesh: ArrayMesh
static var _crop_meshes := {}
static var _material: StandardMaterial3D


static func material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_material.roughness = 0.95
	return _material


static var _glow: StandardMaterial3D


## Ripe crops with Ripeness: their colours, glowing softly gold.
static func glow_material() -> StandardMaterial3D:
	if _glow == null:
		_glow = material().duplicate() as StandardMaterial3D
		_glow.emission_enabled = true
		_glow.emission = Color(1.0, 0.82, 0.4)
		_glow.emission_energy_multiplier = 0.35
	return _glow


## A furrowed soil tile, 1 m square: three ridges along x, its edges easing down into the ground.
static func soil_mesh() -> ArrayMesh:
	if _soil_mesh:
		return _soil_mesh
	const N := 12
	const SIZE := 1.04
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := []
	for j in N + 1:
		for i in N + 1:
			var u := float(i) / N
			var v := float(j) / N
			var ridge := 0.5 + 0.5 * cos(TAU * 3.0 * (v - 1.0 / 6.0))
			var edge := smoothstep(0.0, 0.14, minf(minf(u, 1.0 - u), minf(v, 1.0 - v)))
			var h := (0.025 + 0.06 * ridge) * edge - 0.02
			var shade := lerpf(0.72, 1.08, ridge) * lerpf(0.85, 1.0, edge)
			pts.append([Vector3((u - 0.5) * SIZE, h, (v - 0.5) * SIZE), Color(shade, shade, shade)])
	for j in N:
		for i in N:
			var a := j * (N + 1) + i
			for k in [a, a + 1, a + N + 1, a + 1, a + N + 2, a + N + 1]:  # (wound to face up)
				st.set_color(pts[k][1])
				st.add_vertex(pts[k][0])
	st.generate_normals()
	st.set_material(material())
	_soil_mesh = st.commit()
	return _soil_mesh


## Crop `crop` at stage `s` (0 sprout .. 3 ripe), about a square's worth, standing at the origin.
static func crop_mesh(crop: StringName, s: int) -> ArrayMesh:
	var key := "%s_%d" % [crop, s]
	if _crop_meshes.has(key):
		return _crop_meshes[key]
	var grain_look: String = looks["grain"]
	var chunky := grain_look == "chunky"
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var grow: float = [0.3, 0.6, 0.85, 1.0][s]
	match crop:
		&"wheat", &"barley":
			var green := Color(0.42, 0.62, 0.24)
			var ripe := Color(0.86, 0.6, 0.2) if crop == &"wheat" else Color(0.78, 0.66, 0.32)
			var col: Color = green.lerp(ripe, [0.0, 0.05, 0.35, 1.0][s])
			var tall: float = 0.78 * grow
			var per := 2 if chunky else 3
			var gap := 0.4 if chunky else 0.28
			for row in per:
				for k in per:
					var base := Vector3((k - (per - 1) * 0.5) * gap + rng.randf_range(-0.05, 0.05), 0,
						(row - (per - 1) * 0.5) * gap + rng.randf_range(-0.05, 0.05))
					for b in (2 + s if chunky else 3 + s):
						var lean: Vector3 = Vector3(rng.randf_range(-0.12, 0.12), 0, rng.randf_range(-0.12, 0.12)) * grow
						var h: float = tall * rng.randf_range(0.8, 1.1)
						_blade(st, base, lean, h, 0.07 if chunky else 0.035, col.darkened(rng.randf_range(0.0, 0.15)))
						if s >= 2:  # the ear
							var ear := col.lerp(ripe, 0.5) if s == 2 else ripe
							_ear(st, base + lean + Vector3.UP * h, lean.normalized() * 0.3 + Vector3.UP,
								(0.12 if crop == &"wheat" else 0.09) * (1.5 if chunky else 1.0),
								0.022 * (1.8 if chunky else 1.0), ear, crop == &"barley")
		&"carrot":
			var col := Color(0.32, 0.6, 0.24)
			for k in 4:
				var base := Vector3((k % 2 - 0.5) * 0.4, 0, (k / 2 - 0.5) * 0.4)
				for b in 5:
					var a := TAU * b / 5.0 + rng.randf() * 0.5
					var lean: Vector3 = Vector3(cos(a), 0, sin(a)) * 0.1 * grow
					_blade(st, base, lean, 0.32 * grow * rng.randf_range(0.8, 1.1), 0.05, col.darkened(rng.randf() * 0.2))
				if s == 3:  # the orange shoulder showing
					_dome(st, base + Vector3.UP * 0.01, 0.045, 0.03, Color(0.92, 0.48, 0.14))
		&"potato":
			var col := Color(0.34, 0.56, 0.26).lerp(Color(0.62, 0.62, 0.3), 0.6 if s == 3 else 0.0)
			for b in 9:
				var a := TAU * b / 9.0 + rng.randf() * 0.4
				var lean: Vector3 = Vector3(cos(a), 0, sin(a)) * 0.28 * grow
				_blade(st, Vector3(cos(a), 0, sin(a)) * 0.05, lean, 0.42 * grow * rng.randf_range(0.8, 1.1), 0.12,
					col.darkened(rng.randf() * 0.2))
			if s >= 2:
				for f in 4:
					var a := rng.randf() * TAU
					_dome(st, Vector3(cos(a) * 0.15, 0.38 * grow, sin(a) * 0.15), 0.03, 0.02, Color(0.96, 0.94, 0.86))
			if s == 3:
				for k in 3:
					var a := rng.randf() * TAU
					_dome(st, Vector3(cos(a) * 0.28, 0.0, sin(a) * 0.28), 0.06, 0.04, Color(0.72, 0.56, 0.36))
	st.generate_normals()
	st.set_material(material())
	var mesh := st.commit()
	_crop_meshes[key] = mesh
	return mesh


## A tapered blade from `base`, its tip at base + lean + up * height (two segments, bending).
static func _blade(st: SurfaceTool, base: Vector3, lean: Vector3, height: float, width: float, col: Color) -> void:
	var side := Vector3(-lean.z, 0, lean.x).normalized() if lean.length() > 0.001 else Vector3.RIGHT
	var mid := base + lean * 0.35 + Vector3.UP * height * 0.55
	var tip := base + lean + Vector3.UP * height
	var a0 := base - side * width * 0.5
	var a1 := base + side * width * 0.5
	var b0 := mid - side * width * 0.3
	var b1 := mid + side * width * 0.3
	var dark := col.darkened(0.25)
	for v in [[a0, dark], [a1, dark], [b1, col], [a0, dark], [b1, col], [b0, col], [b0, col], [b1, col], [tip, col.lightened(0.1)]]:
		st.set_color(v[1])
		st.add_vertex(v[0])


## A grain ear: a slim spindle along `dir` from `at` (barley's droops and gets whiskers).
static func _ear(st: SurfaceTool, at: Vector3, dir: Vector3, length: float, r: float, col: Color, awns: bool) -> void:
	dir = dir.normalized()
	if awns:
		dir = (dir + Vector3.DOWN * 0.6).normalized()
	var side := dir.cross(Vector3.FORWARD if absf(dir.z) < 0.9 else Vector3.RIGHT).normalized()
	var up := side.cross(dir).normalized()
	var tip := at + dir * length
	for k in 4:
		var a := TAU * k / 4.0
		var b := TAU * (k + 1) / 4.0
		var pa := at + dir * length * 0.4 + (side * cos(a) + up * sin(a)) * r
		var pb := at + dir * length * 0.4 + (side * cos(b) + up * sin(b)) * r
		for v in [at, pa, pb, pa, tip, pb]:
			st.set_color(col)
			st.add_vertex(v)
	if awns:
		for k in 3:
			var p := at + dir * length * (0.3 + 0.3 * k)
			for v in [p, p + side * 0.004, p + dir * 0.12 + up * 0.03]:
				st.set_color(col.lightened(0.1))
				st.add_vertex(v)


## A low dome (a carrot's shoulder, a potato, a flower), radius `r`, `h` high.
static func _dome(st: SurfaceTool, at: Vector3, r: float, h: float, col: Color) -> void:
	const K := 6
	var top := at + Vector3.UP * h
	for k in K:
		var a := TAU * k / K
		var b := TAU * (k + 1) / K
		var pa := at + Vector3(cos(a), 0, sin(a)) * r
		var pb := at + Vector3(cos(b), 0, sin(b)) * r
		for v in [pa, top, pb]:
			st.set_color(col)
			st.add_vertex(v)
