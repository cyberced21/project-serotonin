class_name FarmWood
extends ForestStand
## Goldmeadow's wood (plans/goldmeadow-farm.md): a stand of trees you clear to farm. A map editor
## stand patch with "farm" ticked; the bake makes it one of these and stores its outline (`zone`).
## Its own rules, on top of the stand's:
## - a felled tree grows back in REGROW_DAYS game days, not in seconds;
## - a stump can be dug out (dig_stump): nothing is drawn there and the tree stays asleep;
## - nothing grows back within PLOT_CLEAR of a tilled square (the farm, FarmPlots), nor while you're
##   within NEAR_PLAYER (it never pops up beside you);
## - the old crop squares under the wood are painted forest floor when it loads.
## The farm itself (the squares) is FarmPlots, made here as a child.

## A felled tree, or a dug-out stump's spot, grows back after this many game days.
const REGROW_DAYS := 2.0
## Nothing grows back this near a tilled square (m).
const PLOT_CLEAR := 2.0
## ... nor this near you (m).
const NEAR_PLAYER := 20.0

## Rosa's basket goes at the wood's corner nearest this (world x/z): the field road comes in there.
const KIT_NEAR := Vector2(268, 252)  # (Hearthvale's road in; a map's layout can give its own "kit")

## The wood's outline (the patch's polygon, world x/z): where you may till.
@export var zone := PackedVector2Array()
## Where the basket goes near (world x/z), from the layout's "kit"; NaN: KIT_NEAR.
@export var kit_near := Vector2(NAN, NAN)

var plots: FarmPlots


func _ready() -> void:
	add_to_group("farm_wood")
	_paint_floor()
	plots = FarmPlots.new()
	plots.name = "Plots"
	plots.wood = self
	add_child(plots)
	_place_kit()
	super._ready()


## Rosa's basket, just outside the wood's corner nearest KIT_NEAR (the road in).
func _place_kit() -> void:
	if zone.size() < 3:
		return
	var mid := Vector2.ZERO
	for q in zone:
		mid += q / zone.size()
	var near := KIT_NEAR if is_nan(kit_near.x) else kit_near
	var best := zone[0]
	for q in zone:
		if q.distance_to(near) < best.distance_to(near):
			best = q
	var at := best + (best - mid).normalized() * 2.5
	var terrain := get_tree().get_first_node_in_group("terrain") as Terrain3D
	var h := 0.0
	if terrain and terrain.data:
		h = terrain.data.get_height(Vector3(at.x, 0, at.y))
		h = 0.0 if is_nan(h) else h
	var kit := FarmKit.new()
	kit.name = "RosasBasket"
	kit.plots = plots
	add_child(kit)
	kit.global_position = Vector3(at.x, h, at.y)
	kit.rotation.y = (mid - at).angle_to(Vector2.UP)


## Whether `p` (world x/z) is inside the wood's outline.
func in_zone(p: Vector2) -> bool:
	return zone.size() >= 3 and Geometry2D.is_point_in_polygon(p, zone)


## The felled tree whose stump is nearest `at` within `radius` (m, flat), or -1. Dug-out ones aren't
## stumps any more.
func stump_near(at: Vector3, radius: float) -> int:
	var best := -1
	var best_d := radius
	for i in _trees_near(at, radius):
		if not _has_stump_now(i):
			continue
		var d := _flat_distance(i, at)
		if d <= best_d:
			best_d = d
			best = i
	return best


## Whether a tree or a stump stands within `radius` of `at` (flat): the hoe can't till there.
func blocked_at(at: Vector3, radius: float) -> bool:
	for i in _trees_near(at, radius):
		if is_dug(i):
			continue
		if _flat_distance(i, at) < radius:
			return true
	return false


func is_dug(i: int) -> bool:
	return _felled.has(i) and _felled[i].get("dug", false)


## Felled with its stump still in the ground (asleep, or awake and fallen and settled).
func _has_stump_now(i: int) -> bool:
	if _awake.has(i):
		var tree: ResourceNode = _awake[i]
		return not tree.is_available() and not tree.is_busy()
	return _felled.has(i) and not is_dug(i)


## Digs tree `i`'s stump out: gone, nothing drawn; it grows back REGROW_DAYS from now unless a
## square is tilled near it. Whether there was a stump to dig.
func dig_stump(i: int) -> bool:
	if not _has_stump_now(i):
		return false
	var d: Dictionary
	if _awake.has(i):
		var tree: ResourceNode = _awake[i]
		_awake.erase(i)
		d = tree.to_dict()
		tree.queue_free()
	else:
		d = _felled[i]
		_drop_stump(i)
	d["dug"] = true
	d["respawn_left"] = REGROW_DAYS * DayNight.DAY_LENGTH
	_felled[i] = d
	SaveGame.store(node_key(i), d)
	_show_copy(i, false)
	return true


## Debug and shots: every tree within `radius` of `at` felled and dug out at once (a clearing).
func clear_around(at: Vector3, radius: float) -> int:
	var n := 0
	for i in _trees_near(at, radius):
		if _flat_distance(i, at) > radius or is_dug(i):
			continue
		if _awake.has(i):
			_awake[i].queue_free()
			_awake.erase(i)
		_drop_stump(i)
		_felled[i] = {"respawn_left": REGROW_DAYS * DayNight.DAY_LENGTH * 50.0, "dug": true}
		SaveGame.store(node_key(i), _felled[i])
		_show_copy(i, false)
		n += 1
	return n


## The trees filed in the NEAR_CELL squares round `at` that could be within `radius`.
func _trees_near(at: Vector3, radius: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var c := _near_cell(at)
	var reach := ceili(radius / NEAR_CELL)
	for y in range(c.y - reach, c.y + reach + 1):
		for x in range(c.x - reach, c.x + reach + 1):
			out.append_array(_near.get(Vector2i(x, y), PackedInt32Array()))
	return out


# --- the stand's hooks ---------------------------------------------------------------------------

func _woken(tree: ResourceNode) -> void:
	tree.respawn_time = REGROW_DAYS * DayNight.DAY_LENGTH


func _may_regrow(i: int) -> bool:
	if is_instance_valid(_player) and _flat_distance(i, _player.global_position) < NEAR_PLAYER:
		return false
	return plots == null or not plots.any_near(spots[i], PLOT_CLEAR)


## The old crop squares under the wood become forest floor (the terrain's patchwork was painted for
## the fields that were here). Before the scenery scatters (deferred), so no wheat clumps under it.
func _paint_floor() -> void:
	var terrain := get_tree().get_first_node_in_group("terrain") as Terrain3D
	if terrain == null or terrain.data == null or zone.size() < 3:
		return
	var box := Rect2(zone[0], Vector2.ZERO)
	for q in zone:
		box = box.expand(q)
	var changed := 0
	for z in range(floori(box.position.y), ceili(box.end.y)):
		for x in range(floori(box.position.x), ceili(box.end.x)):
			var p := Vector2(x + 0.5, z + 0.5)
			if not Geometry2D.is_point_in_polygon(p, zone):
				continue
			var at := Vector3(p.x, 0, p.y)
			if terrain.data.get_control_base_id(at) == WorldMap.TEX_CROP:
				terrain.data.set_control_base_id(at, WorldMap.TEX_FOREST)
				changed += 1
	if changed > 0:
		terrain.data.update_maps(Terrain3DRegion.TYPE_CONTROL, true, false)
