class_name TownLife
extends Node3D
## The old town's street life (plans/old-town.md, phase 8): the crowd (TownCrowd), café tables out on
## the square once the tavern and the bakery are mended, washing over the lanes (more as people move
## back), pigeons on the paving, market-day flags on the hall, and the hum of it all. Made by
## VillageDecor on old-town maps; offsets are on the green, metres.

const CAFE := preload("res://models/village/town_prop_cafe.gltf")
## [the building that opens it, from which tier, offset, facing]
const CAFES := [[&"tavern", 2, Vector2(12.6, -12.4), 0.35], [&"baker_cottage", 3, Vector2(-5.2, -13.6), 0.0]]
## Washing lines: both ends (world XZ) and how high over the lane; so many at first, one more for
## every LINES_EACH betterments.
const LINES := [
	[Vector3(58.87, 7.6, -0.20), Vector3(57.47, 7.6, 4.47)], [Vector3(83.40, 7.8, 38.35), Vector3(87.30, 7.8, 40.60)],
	[Vector3(47.25, 7.8, -1.44), Vector3(48.05, 7.8, 3.57)], [Vector3(86.58, 7.6, 24.97), Vector3(93.16, 7.6, 25.41)],
	[Vector3(64.50, 7.8, 0.12), Vector3(64.42, 7.8, 6.29)], [Vector3(52.69, 7.4, -1.67), Vector3(52.22, 7.4, 3.33)]]
const LINES_FIRST := 2
const LINES_EACH := 4
## Flocks: [offset, how many, how far they wander].
const FLOCKS := [[Vector2(0.6, 7.4), 9, 2.4], [Vector2(-14.4, -6.2), 6, 1.8]]
const MURMUR := preload("res://audio/tavern/murmur.wav")
const CLINK := preload("res://audio/tavern/clink.wav")
const MURMUR_DB := -24.0
const CLINK_DB := -22.0
const CLINK_GAP := Vector2(6.0, 18.0)
const POP := 0.35

var crowd: TownCrowd
var _cafes: Array[Prop] = []
var _open_now: Array[int] = []  # (which of CAFES)
var _lines: Array[WashingLine] = []
var _flags: Array[Bunting] = []
var _murmurs: Array[LoopBed] = []
var _clink: AudioStreamPlayer3D
var _clink_in := 5.0
var _set_up := false
var _look_in := 0.0


func _ready() -> void:
	add_to_group("town_life")
	crowd = TownCrowd.new()
	crowd.name = "Crowd"
	add_child(crowd)
	_clink = AudioStreamPlayer3D.new()
	_clink.stream = CLINK
	_clink.volume_db = CLINK_DB
	_clink.unit_size = 3.0
	_clink.max_distance = 22.0
	_clink.bus = &"Ambience"
	add_child(_clink)
	Village.tier_changed.connect(func(_id: StringName, _t: int) -> void: _open(true))


func _physics_process(_delta: float) -> void:
	if not _set_up:  # (once the houses are solid: the pigeons' roofs are found by feel)
		if crowd.paths == null:
			return
		_set_up = true
		_open(false)
		_flocks()
		set_physics_process(false)


func cafes() -> Array[Prop]:
	return _cafes


func lines() -> Array[WashingLine]:
	return _lines


func flags_out() -> bool:
	return not _flags.is_empty() and _flags[0].visible


func _open(pop: bool) -> void:
	var decor := get_parent() as VillageDecor
	var should: Array[int] = []
	for i in CAFES.size():
		if Village.tier(CAFES[i][0]) >= int(CAFES[i][1]):
			should.append(i)
	for k in range(_open_now.size() - 1, -1, -1):  # (the debug menu, or another world)
		if not _open_now[k] in should:
			_cafes[k].queue_free()
			for list: Array in [_cafes, _open_now, _murmurs]:
				list.remove_at(k)
	for i in should:
		if i in _open_now:
			continue
		var c: Array = CAFES[i]
		_open_now.append(i)
		var p := Prop.new()
		p.name = "Cafe%d" % (i + 1)
		p.model = CAFE
		p.snap_to_ground = true
		p.sink = 0.0
		p.collision_from_mesh = true
		var at := VillageDecor.spot("cafe/%d" % i, [c[2], c[3]])
		p.transform = decor.frame(at[0], at[1])
		add_child(p)
		_seats(p, i)
		_cafes.append(p)
		var bed := LoopBed.new()
		bed.stream = MURMUR
		bed.positional = true
		bed.unit_size = 3.0
		bed.max_distance = 20.0
		bed.trim_db = MURMUR_DB
		p.add_child(bed)
		bed.position = Vector3.UP
		_murmurs.append(bed)
		if pop:
			p.scale = Vector3.ONE * 0.01
			create_tween().tween_property(p, "scale", Vector3.ONE, POP).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var n := mini(LINES_FIRST + MarketRows.mended() / LINES_EACH, LINES.size())
	while _lines.size() > n:
		_lines.pop_back().queue_free()
	while _lines.size() < n:
		var l: Array = LINES[_lines.size()]
		var w := WashingLine.new()
		w.name = "Washing%d" % (_lines.size() + 1)
		w.from = l[0]
		w.to = l[1]
		add_child(w)
		_lines.append(w)
	crowd._dirty = true


func _seats(p: Prop, i: int) -> void:
	for n in p.find_children("Seat*", "Node3D", true, false):
		if n is MeshInstance3D or n is Marker3D:
			continue
		var m := Marker3D.new()
		m.name = n.name
		m.set_meta(&"kind", &"cafe")
		m.set_meta(&"table", StringName("%d/%d" % [i, (int(String(n.name).trim_prefix("Seat")) - 1) / 4]))
		p.add_child(m)
		m.global_transform = (n as Node3D).global_transform
		m.add_to_group("seat")


## The flocks, and the ridges they fly up to: the highest points over the hall and the nearest houses.
func _flocks() -> void:
	var decor := get_parent() as VillageDecor
	var ridges := PackedVector3Array()
	var space := get_world_3d().direct_space_state
	var mid := Vector3(decor.center.x, 0.0, decor.center.y)
	for h: TownHouse in get_tree().get_nodes_in_group("town_house"):
		if Vector2(h.global_position.x - mid.x, h.global_position.z - mid.z).length() > 30.0:
			continue
		for k: float in [-0.3, 0.0, 0.3]:
			var p := h.global_transform * Vector3(h.box.get_center().x + h.box.size.x * k, 0.0, h.box.get_center().y)
			var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 25.0, p, VillagePaths.WORLD_LAYER)
			var hit := space.intersect_ray(q)
			if not hit.is_empty() and (hit["position"] as Vector3).y > p.y + 3.0:
				ridges.append(hit["position"])
	for i in FLOCKS.size():
		var f: Array = FLOCKS[i]
		var birds := Pigeons.new()
		birds.name = "Pigeons%d" % (i + 1)
		birds.count = f[1]
		birds.radius = f[2]
		birds.perches = ridges
		birds.crowd = crowd
		var at := decor.frame(f[0], 0.0).origin
		at.y = crowd.floor_at(at)
		birds.position = at
		add_child(birds)


func _process(delta: float) -> void:
	_look_in -= delta
	if _look_in > 0.0:
		return
	_look_in = 0.5
	_market_day()
	var clinks: Array[Vector3] = []
	for i in _cafes.size():
		var sat := 0
		for p in crowd.out():
			if p.state == Townsperson.State.STAY and p.spot.get("kind") == &"cafe" and p.global_position.distance_to(_cafes[i].global_position) < 4.0:
				sat += 1
				clinks.append(p.global_position)
		_murmurs[i].level = move_toward(_murmurs[i].level, clampf((sat - 1) / 4.0, 0.0, 1.0), 0.12)
	_clink_in -= 0.5
	if _clink_in <= 0.0:
		_clink_in = randf_range(CLINK_GAP.x, CLINK_GAP.y)
		if clinks.size() > 1:
			_clink.global_position = clinks.pick_random() + Vector3.UP
			_clink.pitch_scale = randf_range(0.95, 1.1)
			_clink.play()


## Flags from the hall's corners to the lamps on market day, and from the festival's second morning.
func _market_day() -> void:
	var on := Festival.is_on() and Festival.day >= 2 or TownCrowd.market_day(get_tree()) and not DayNight.is_night()
	if on and _flags.is_empty() and crowd._hall:
		var decor := get_parent() as VillageDecor
		var b := crowd._hall.box
		for i in 4:
			var lamp := decor.frame(VillageDecor.lamp(i), 0.0).origin
			var best := Vector3.INF
			for c: Vector2 in [b.position, b.end, Vector2(b.position.x, b.end.y), Vector2(b.end.x, b.position.y)]:
				var w := crowd._hall.global_transform * Vector3(c.x, 0.0, c.y)
				if best == Vector3.INF or w.distance_to(lamp) < best.distance_to(lamp):
					best = w
			var f := Bunting.new()
			f.from = Vector3(lamp.x, crowd.floor_at(lamp) + VillageDecor.BUNTING_HEIGHT, lamp.z)
			f.to = Vector3(best.x, crowd.floor_at(best) + VillageDecor.BUNTING_HEIGHT + 0.5, best.z)
			add_child(f)
			_flags.append(f)
	for f in _flags:
		f.visible = on
