extends Node
## Village projects (plans/projects.md): things you pay for to make the village prettier, pinned
## on the noticeboard by the green. Two kinds:
##   spots: decorations with set places round the green (benches, flower boxes, a well,
##     bunting, a fountain) and the mended footbridge; done ones are saved here, per world;
##   road lamps: one per road stretch not lit from the start (the Lamps autoload keeps which are
##     lit, so that's where a road project's "done" lives);
##   better roads (plans/road-travel.md): each road's next level, packed then cobbled (the Roads
##     autoload keeps them: "road:<id>:<level>", laid overnight).
## A project opens with the town hall's tier (`hall`) and costs gathered goods. Some wait for
## something first (a SPOTS entry's sixth field, `needs`): another project done (so the doghouse
## grows in steps, plans/dog.md), &"dog" for having a dog, or &"slide" for the landslide's boulders
## all broken (plans/market.md); until then they aren't on the board.

## Paid for (not ticked off in the debug menu): VillageDecor builds it in view.
signal completed(id: StringName)
signal changed

## The decorations, in the board's order: [id, title, what it adds, cost, town hall tier, needs].
const SPOTS := [
	[&"benches", "Benches round the green", "Two more benches on the green: somewhere to sit when the lamps come on.", {&"wood": 10}, 1],
	[&"flower_boxes", "Flower boxes", "Planters full of flowers round the green.", {&"birch": 8, &"wheat": 6}, 1],
	[&"well", "A well on the green", "A stone well with a bucket on a rope. Someone will always be drawing water.", {&"ore": 20, &"wood": 15}, 2],
	[&"bunting", "Bunting", "Strings of little flags between the green's lamps.", {&"birch": 10, &"barley": 8}, 2],
	[&"fountain", "A fountain", "A little fountain on the green, splashing away.", {&"iron": 30, &"gold": 10, &"oak": 20}, 3],
	[&"footbridge", "Mend the footbridge", "Planks across the water, so you stop wading.", {&"oak": 30, &"iron": 10}, 3],
	[&"terrace", "A terrace at the bakery", "Tables and stools under a striped awning outside Rosa's bakery: breakfast in the morning sun.", {&"wood": 15, &"birch": 8, &"wheat": 6}, 2],
	[&"kennel", "A kennel for your dog", "A little wooden house by your door: somewhere of his own to sleep at night.", {&"wood": 15}, 1, &"dog"],
	[&"kennel_paint", "Paint it and hang his name", "Cream walls, a red roof and a sign over the door with his name on it.", {&"birch": 10, &"wheat": 6, &"barley": 4}, 1, &"kennel"],
	[&"market", "A market stall", "A stall on the green with a striped awning, where you can swap what you have plenty of for what you need.", {&"wood": 20, &"birch": 10, &"wheat": 8}, 1],
	# the village's fixtures (plans/world-pass.md, phase 5): Fixture shows each one put right
	[&"mend_granary", "Mend the granary", "Straighten the old granary on its stones and patch its walls, so the grain keeps dry.", {&"wood": 15, &"oak": 8, &"ore": 6}, 1],
	[&"restore_barn", "Restore the old barn", "New planks and doors for the barn by the farm yard, and hay stacked to the rafters.", {&"wood": 30, &"pine": 15, &"wheat": 10}, 2],
	[&"open_cottage", "Open up an empty cottage", "Air out the shuttered cottage north of the green, light a fire and hang flower boxes: ready for a newcomer.", {&"wood": 20, &"birch": 10, &"iron": 4}, 2],
	# the new places (phase 7)
	[&"mill_wheel", "Mend the mill wheel", "New paddles for the watermill's wheel below the village, so it turns again and the miller can grind.", {&"oak": 20, &"iron": 10, &"wood": 15}, 2],
	[&"orchard_wall", "Mend the orchard wall", "Lay the fallen stones of the orchard's wall back up, so the sheep stay out of the apples.", {&"ore": 25, &"wood": 8}, 1],
	[&"retaining_wall", "Shore up the road east", "A timber wall to hold the slope back, so the landslide's road stays open and traders can come over the pass. Dig out the boulders first.", {&"wood": 25, &"pine": 15, &"iron": 6}, 2, &"slide"],
	# the carter's cart (plans/road-travel.md): once a road's packed, it runs along the better (gravel) roads
	[&"carter", "Wake up the cart shed", "A pony, a cart and a carter in the old cart shed: ring the bell at a stop and ride the packed and cobbled roads (not the footpaths) to wherever they go.", {&"wood": 30, &"oak": 10, &"wheat": 12}, 1, &"packed_road"],
	[&"kennel_porch", "A bowl, a blanket and a porch", "A deck out front with a rail, a water bowl and a checked blanket to flop on.", {&"oak": 12, &"iron": 4}, 2, &"kennel_paint"],
	# the canyon (plans/voxel-world.md, H2): CanyonWorks builds each in the mining half; on the board
	# only with a basin in the world. "canyon:" needs are QuarryBasin's (the cave found).
	[&"canyon_winch", "A winch down the wall", "A cage on a rope from the rim beside the ramp's top straight down to the canyon floor. Ride it both ways.", {&"wood": 40, &"iron": 15, &"coal": 10}, 2],
	[&"canyon_ramp_lamps", "Lamps down the ramp", "Lanterns on posts all the way down the ramp road, lit at dusk.", {&"wood": 15, &"iron": 6, &"coal": 6}, 1],
	[&"canyon_ramp_rail", "A rail along the ramp", "A timber rail on the ramp's open side, so nobody steps off the drop in the dark.", {&"wood": 20, &"pine": 10}, 1],
	[&"canyon_hut", "A miners' hut on the floor", "A little hut at the ramp's foot with a fire and a bench: somewhere warm to sit, and a bunk to sleep in till morning.", {&"wood": 35, &"oak": 10, &"iron": 6, &"stone": 30}, 2],
	[&"canyon_ladders", "Ladders up the mesas", "A ladder with scaffold landings up the side of each of the five mesas, so you can get onto their flat tops.", {&"wood": 30, &"pine": 15, &"iron": 4}, 1],
	[&"canyon_bridge", "A rope bridge between two mesas", "Planks and rope from the mesa in mid-canyon to its northern neighbour: a walk across the sky.", {&"wood": 25, &"pine": 15, &"iron": 8}, 2, &"canyon_ladders"],
	[&"canyon_cave_frames", "Frames and lamps in the cave", "Timber frames and hanging lamps through the cave under the middle mesa.", {&"pine": 20, &"wood": 10, &"iron": 4}, 1, &"canyon:cave"],
	[&"canyon_bench", "A bench on the rim", "A bench and a short rail at the ramp's top, looking out over the canyon. Mostly for sunsets.", {&"wood": 10, &"stone": 12}, 1],
	[&"canyon_cairns", "Cairns on the floor", "Waymarker cairns of your own dug stone across the canyon floor, pointing back to the ramp, so you can find your way out in the fog.", {&"stone": 40}, 1],
	# the great bell (plans/ending.md): Bell says when each can start
	[&"bell_cast", "Cast the great bell", "Greta melts the three pieces down with good new metal and pours her whole again, with the town looking on.", {&"ore": 40, &"gold": 10, &"crystal": 4, &"coal": 20}, 2, &"bell:cast"],
	[&"bell_hang", "Hang the great bell", "An oak frame, iron straps and a long rope, and the whole town pulling: up she goes into the clock tower.", {&"oak": 20, &"iron": 15}, 2, &"bell:hang"],
]
## Road lamps: a stretch near the village (one that keeps within NEAR_VILLAGE m of the green on
## average: PathLamps) is cheaper and opens at once; the far roads wait for the town hall's second tier.
const NEAR_VILLAGE := 140.0
const ROAD_NEAR := {&"wood": 10, &"ore": 5, &"coal": 3}
const ROAD_FAR := {&"wood": 15, &"iron": 8, &"coal": 5}
const ROAD_PREFIX := "lamps:"
const BETTER_PREFIX := "road:"
const CANYON_PREFIX := "canyon_"
const BELL_PREFIX := "bell_"
## The board's categories (plans/noticeboard.md), in order: [id, name].
const CATEGORIES := [[&"bell", "The great bell"], [&"green", "The green"], [&"mending", "Mending"], [&"roads", "Roads"], [&"canyon", "The canyon"], [&"dog", "Your dog"]]
## The decorations that go on the green (the rest of SPOTS is mending, but the canyon's and the dog's).
const GREEN := [&"benches", &"flower_boxes", &"well", &"bunting", &"fountain", &"terrace", &"market"]
## A better road's card: [title verb, what it does].
const BETTER := [[], ["Pack and edge", "Packed earth and kerb stones the whole way: firmer and quicker underfoot (+15%). Laid overnight."],
	["Cobble", "Stone setts the whole way, kerbs and all: the quickest going there is (+30%). Laid overnight."]]
## A better patch's (the lanes, the market place: Roads.PATCHES): no kerbs, it's open ground.
const BETTER_PATCH := [[], ["Pack", "Packed earth all over: firmer and quicker underfoot (+15%). Laid overnight."],
	["Cobble", "Stone setts all over: the quickest going there is (+30%). Laid overnight."]]

var _done: Dictionary[StringName, bool] = {}
## Whether this world has somewhere for the footbridge (set by VillageDecor): if not, it isn't
## on the board.
var footbridge_here := false


## all() is kept (plans/noticeboard.md: the board's prompt asks every frame) until something it
## depends on changes, or STALE_MSEC passes (for needs the world decides: the canyon's cave found,
## the landslide cleared). Callers mustn't change what it returns.
const STALE_MSEC := 1000
var _all: Array[Dictionary] = []
var _by_id: Dictionary[StringName, Dictionary] = {}
var _all_msec := -STALE_MSEC


func _ready() -> void:
	SaveGame.register(&"projects", self)
	changed.connect(_forget)
	Lamps.changed.connect(changed.emit)
	Roads.changed.connect(changed.emit)
	Companion.adopted.connect(changed.emit)  # (the kennel goes up on the board)
	Village.tier_changed.connect(func(_id: StringName, _t: int) -> void: _forget())  # (discounts)
	Village.addon_changed.connect(func(_id: StringName, _s: int, _a: StringName) -> void: _forget())


func _forget() -> void:
	_all_msec = -STALE_MSEC


## Every project of this world, in the board's order: {id, title, blurb, cost, hall, done, road}
## (road: the stretch id, or &"" for a decoration).
func all() -> Array[Dictionary]:
	var now := Time.get_ticks_msec()
	if now - _all_msec >= STALE_MSEC:
		_all = _build()
		_by_id.clear()
		for p in _all:
			_by_id[p["id"]] = p
		_all_msec = now
	return _all


func _build() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in SPOTS:
		if s[0] == &"footbridge" and not footbridge_here:
			continue
		if s.size() > 5 and not _needs_met(s[5]):
			continue
		if String(s[0]).begins_with(CANYON_PREFIX) and QuarryBasin.live == null:
			continue
		out.append({"id": s[0], "title": s[1], "blurb": s[2], "cost": _cost(s[0], s[3]), "hall": s[4],
				"done": _done.has(s[0]), "road": &"", "cat": _category(s[0], s.size() > 5 and s[5] in [&"dog", &"kennel", &"kennel_paint"])})
	for s in Lamps.stretches:
		if s["id"] in Lamps.DEFAULT_LIT:
			continue
		var near := float(s.get("closest", INF)) < NEAR_VILLAGE
		out.append({"id": StringName(ROAD_PREFIX + String(s["id"])), "title": "Lamps along " + _lower_first(s["title"]),
				"blurb": "Lamp posts all along it, lit at dusk.", "cost": _cost(&"", ROAD_NEAR if near else ROAD_FAR),
				"hall": 1 if near else 2, "done": Lamps.is_lit(s["id"]), "road": s["id"], "cat": &"roads", "on_road": s["id"], "road_title": s["title"], "step": "Lamps"})
	for r in Roads.roads():  # each road's next level (or its last, done)
		var now := Roads.planned_level(r["id"])
		var lvl := mini(now + 1, Roads.MAX_LEVEL)
		var words: Array = (BETTER_PATCH if r["kind"] == &"patch" else BETTER)[lvl]
		out.append({"id": StringName("%s%s:%d" % [BETTER_PREFIX, r["id"], lvl]),
				"title": "%s %s" % [words[0], _lower_first(r["title"])], "blurb": words[1],
				"cost": _cost(&"", Roads.cost(r["length"], lvl)), "hall": Roads.HALL[lvl], "done": now >= lvl, "road": &"", "better": r["id"],
				"cat": &"roads", "on_road": r["id"], "road_title": r["title"], "step": words[0]})
	return out


## Which category a SPOTS entry goes in.
static func _category(id: StringName, for_dog: bool) -> StringName:
	if for_dog:
		return &"dog"
	if String(id).begins_with(CANYON_PREFIX):
		return &"canyon"
	if String(id).begins_with(BELL_PREFIX):
		return &"bell"
	return &"green" if id in GREEN else &"mending"


## The board's categories with what's in each, in order: {id, name, projects} (the board's order
## within each; on Roads, a road's lamps before its paving).
func categories() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c in CATEGORIES:
		if c[0] == &"bell" and not Bell.is_open():  # (its page comes with the mayor's word of it)
			continue
		var named: String = "The Lantern Festival" if c[0] == &"bell" and (Festival.is_on() or Festival.held > 0) else c[1]
		out.append({"id": c[0], "name": named, "projects": all().filter(func(p: Dictionary) -> bool: return p["cat"] == c[0] and not _elsewhere(p))})
	return out


## Paid for somewhere else than the board: the bell's casting, at Greta's mould (BellPanel).
static func _elsewhere(p: Dictionary) -> bool:
	return p["id"] == Bell.CAST and not p["done"]


func _needs_met(need: StringName) -> bool:
	if String(need).begins_with("bell:"):
		return Bell.need_met(need)
	if String(need).begins_with("canyon:"):
		return QuarryBasin.live != null and QuarryBasin.live.need_met(need)
	if need == &"dog":
		return Companion.has_dog
	if need == &"packed_road":  # a road the cart could run on
		return Roads.roads().any(func(r: Dictionary) -> bool: return Roads.carts_on(r) and Roads.planned_level(r["id"]) >= 1)
	if need == &"slide":  # every boulder of the landslide broken
		var slide := get_tree().get_first_node_in_group("landslide")
		return slide != null and slide.call("cleared")
	return _done.has(need)


## What a project costs now: less with the town hall's notice-board lamp (project_discount), and
## the canyon's timber less again with the woodcutter's timber slide (mine_timber). Never below 1.
func _cost(id: StringName, base: Dictionary) -> Dictionary:
	var off := Village.stat(&"project_discount")
	var timber := Village.stat(&"mine_timber") if String(id).begins_with(CANYON_PREFIX) else 0.0
	var out := {}
	for item: StringName in base:
		var k := 1.0 - off - (timber if item in [&"wood", &"pine", &"oak", &"birch"] else 0.0)
		out[item] = maxi(roundi(base[item] * k), 1)
	return out


static func _lower_first(t: String) -> String:
	return t.left(1).to_lower() + t.substr(1)


func get_project(id: StringName) -> Dictionary:
	all()
	return _by_id.get(id, {})


## How many projects you could pay for now if you had the goods (not done, town hall high enough).
func open_count() -> int:
	var hall := Village.tier(Village.TOWN_HALL)
	var n := 0
	for p in all():
		if not p["done"] and hall >= int(p["hall"]) and not _elsewhere(p):
			n += 1
	return n


func is_done(id: StringName) -> bool:
	if String(id).begins_with(ROAD_PREFIX):
		return Lamps.is_lit(StringName(String(id).trim_prefix(ROAD_PREFIX)))
	if String(id).begins_with(BETTER_PREFIX):
		var b := _better(id)
		return Roads.planned_level(b[0]) >= b[1]
	return _done.has(id)


## The town hall isn't high enough yet.
func is_locked(id: StringName) -> bool:
	var p := get_project(id)
	return p.is_empty() or Village.tier(Village.TOWN_HALL) < int(p["hall"])


func can_pay(id: StringName) -> bool:
	var p := get_project(id)
	return not p.is_empty() and not p["done"] and not is_locked(id) and Inventory.has_all(p["cost"])


## Pays for `id` and has it built. False (and nothing spent) if it isn't open or affordable.
func pay(id: StringName) -> bool:
	if not can_pay(id) or not Inventory.spend(get_project(id)["cost"]):
		return false
	_finish(id, true, true)
	SaveGame.save()  # progress worth keeping right away
	return true


## Debug: done or not, for free.
func set_done(id: StringName, on: bool) -> void:
	if on != is_done(id):
		_finish(id, on)


## A better road's id: [road id, level].
static func _better(id: StringName) -> Array:
	var parts := String(id).trim_prefix(BETTER_PREFIX).rsplit(":", true, 1)
	return [StringName(parts[0]), int(parts[1])]


func _finish(id: StringName, on: bool, paid := false) -> void:
	if String(id).begins_with(ROAD_PREFIX):
		Lamps.set_lit(StringName(String(id).trim_prefix(ROAD_PREFIX)), on)
	elif String(id).begins_with(BETTER_PREFIX):  # (paid for: laid overnight; the debug menu's: at once)
		var b := _better(id)
		Roads.set_level(b[0], b[1] if on else b[1] - 1, paid)
	elif on:
		_done[id] = true
	else:
		_done.erase(id)
	SaveGame.mark_dirty()
	if paid:
		completed.emit(id)
	changed.emit()


func to_dict() -> Dictionary:
	var ids: Array[String] = []
	for id in _done:
		ids.append(String(id))
	return {"done": ids}


func from_dict(d: Dictionary) -> void:
	_done.clear()
	for id in d.get("done", []):
		_done[StringName(id)] = true
	changed.emit()
