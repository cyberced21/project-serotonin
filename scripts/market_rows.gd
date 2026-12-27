class_name MarketRows
extends Node3D
## The market's stalls in the old town (plans/old-town.md, phase 7): none while the town is faded, the
## hall empty, then one after another opens as its buildings are bettered, till there are eight: six
## under the hall, two on the square. They're to look at (you trade at the MarketStall). Made by
## VillageDecor, which has the green's frame.

## [model (models/village/town_stall_<name>.gltf), offset on the green, facing], in the order they open.
const STALLS := [
	["fruit_in", Vector2(-5.1, 2.55), 0.0], ["bread_in", Vector2(5.1, 2.55), 0.0],
	["flowers", Vector2(-16.4, 2.2), PI / 2.0], ["cloth_in", Vector2(-1.7, 2.55), 0.0],
	["pots_in", Vector2(-5.1, -2.55), PI], ["fish_in", Vector2(5.1, -2.55), PI],
	["fruit", Vector2(16.2, 3.2), -PI / 2.0], ["flowers_in", Vector2(1.7, -2.55), PI]]
const POP := 0.35
## The hall's paving, over the ground.
const HALL_FLOOR := 0.145

var _stalls: Array[Prop] = []


func _ready() -> void:
	Village.tier_changed.connect(func(_id: StringName, _t: int) -> void: _open(true))
	_open(false)


## How many stalls are open: each two betterments of the eight buildings open one (a building counts
## up to its third tier).
static func open_count() -> int:
	return mini(mended() / 2, STALLS.size())


## The betterments of the eight buildings so far, 0 to 16.
static func mended() -> int:
	var n := 0
	for id: StringName in [&"town_hall", &"tavern", &"baker_cottage", &"home", &"smithy", &"woodcutter", &"fisher", &"prospector_cottage"]:
		n += clampi(Village.tier(id) - 1, 0, 2)
	return n


func stalls() -> Array[Prop]:
	return _stalls


func _open(pop: bool) -> void:
	var n := open_count()
	while _stalls.size() > n:  # (the debug menu, or another world)
		_stalls.pop_back().queue_free()
	var decor := get_parent() as VillageDecor
	while _stalls.size() < n:
		var s: Array = STALLS[_stalls.size()]
		var stall := Prop.new()
		stall.name = "Stall%d" % (_stalls.size() + 1)
		stall.model = load("res://models/village/town_stall_%s.gltf" % s[0])
		stall.snap_to_ground = true
		stall.collision_from_mesh = true  # (its keeper stands in behind the counter)
		stall.sink = -HALL_FLOOR if String(s[0]).ends_with("_in") else 0.0
		var at := VillageDecor.spot("stalls/%d" % _stalls.size(), [s[1], s[2]])
		stall.transform = decor.frame(at[0], at[1])
		add_child(stall)
		_stalls.append(stall)
		if pop:
			stall.scale = Vector3.ONE * 0.01
			create_tween().tween_property(stall, "scale", Vector3.ONE, POP).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
