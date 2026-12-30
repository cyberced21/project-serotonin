extends SceneTree
## The first hour, played by a bot the way a newcomer might: a brand-new world with "Show me
## around", Old Rowan's tour step by step, then saving up for whatever's nearest to affordable
## (tools, upgrades, noticeboard projects), sleeping when the bed allows it. It walks with the real
## keys and chops, mines and spears with the real button; nothing is given to it. Writes what
## happened, second by second, as JSON (tools/playtest_report.py turns runs into tables).
##
##   godot --headless --fixed-fps 20 --audio-driver Dummy --path . -s res://tools/playtest_first_hour.gd \
##       -- --map=valley --save-root=user://playtest_1 --seed=1 --minutes=60 --out=C:/path/run1.json
##
## --style=new      aims roughly at the trunk or the rock and holds the button (the default)
## --style=neat     cuts neat Vs and goes for the crack tips
## What it can't do, so what the numbers leave out: farming, digging in the canyon's walls, trading,
## talking to folk, and looking around. Reading and menus are charged as time (READ, MENU).
## (Untyped on purpose: an -s script can't name the game's classes that use autoloads.)

const READ := 4.0  # a line of the elder's (s)
const MENU := 8.0  # opening a panel, reading it, choosing (s)
const CUTSCENE := 10.0  # Greta forging (ForgeCutscene.END_AT)
const FALLEN := -38.0
const RELOAD := 60.0
const JOG_FROM := 6.0  # Shift for anything further than this (m)
const NODE_TIMEOUT := 90.0
const LIP := 0.09
## Guesses until it has measured its own (s an item).
const GUESS := {&"wood": 6.0, &"birch": 6.0, &"ore": 8.0, &"stone": 5.0, &"perch": 20.0, &"oak": 9.0,
	&"coal": 15.0, &"iron": 15.0, &"trout": 25.0, &"pine": 9.0, &"gold": 30.0, &"crystal": 40.0}
const FISH := [&"perch", &"trout", &"pike", &"char", &"grayling", &"salmon"]

var minutes := 60.0
var style := "new"
var out := ""
var bot
var player
var rng := RandomNumberGenerator.new()
var mode := "look"
var events := []
var per_minute := []  # [{mode: seconds}]
var rate := {}  # item -> [seconds spent, got]
var swings := 0
var bounces := 0
var fell_log := []  # [item, swings, seconds, level]
var walked := 0.0
var stuck := 0
var _was_swinging := false
var _last_clock := 0.0
var _last_pos := Vector3.INF
var _stand_items := {}
var _dead := {}  # node instance id -> true: gave up on it
var _trail := []
var _recent := []
var _falling := false
var _keep_off := []  # places it fell through the world
var _start := Vector3.ZERO
var _hopped := -999.0
var _no_luck := {}  # water -> times its fish were out of reach


func _initialize() -> void:
	var s := 1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--minutes="): minutes = arg.trim_prefix("--minutes=").to_float()
		elif arg.begins_with("--seed="): s = arg.trim_prefix("--seed=").to_int()
		elif arg.begins_with("--style="): style = arg.trim_prefix("--style=")
		elif arg.begins_with("--out="): out = arg.trim_prefix("--out=")
	rng.seed = s
	seed(s)
	_run.call_deferred()


func _run() -> void:
	root.get_node("Settings").set("persist", false)
	var worlds := root.get_node("Worlds")
	worlds.call("reset", "classic")
	worlds.call("play", "classic", true)
	while get_first_node_in_group("player") == null:
		await process_frame
	player = get_first_node_in_group("player")
	for i in 40:
		await physics_frame
	bot = load("res://tools/bench_bot.gd").new(self)
	bot.set("speed", 1.0)
	await bot.start_clock()
	_listen()
	physics_frame.connect(_tick)
	_start = player.global_position
	_event("start", "new world")
	await _wait(6.0, "look")  # (taking the view in)
	await _tour()
	while _now() < minutes * 60.0:
		await _next_thing()
	_finish()


func _now() -> float:
	return bot.clock


func _event(kind: String, what: String, n := 0) -> void:
	events.append([snappedf(_now(), 0.1), kind, what, n])
	if kind != "item" and kind != "xp":
		print("[%5.1f] %-9s %s%s" % [_now() / 60.0, kind, what, " x%d" % n if n else ""])


func _listen() -> void:
	root.get_node("Inventory").connect("added", func(i: StringName, n: int) -> void: _event("item", i, n))
	root.get_node("Skills").connect("leveled_up", func(s: StringName, l: int) -> void: _event("level", s, l))
	root.get_node("Skills").connect("xp_gained", func(s: StringName, n: int, _t: int) -> void: _event("xp", s, n))
	root.get_node("Tutorial").connect("step_done", func(s: StringName) -> void: _event("tour", s))
	root.get_node("Tutorial").connect("hint_shown", func(s: StringName) -> void: _event("hint", s))
	root.get_node("Satchel").connect("found_new", func(s: StringName) -> void: _event("new", s))
	root.get_node("DayNight").connect("night_fell", func() -> void: _event("clock", "night fell"))
	root.get_node("DayNight").connect("day_broke", func() -> void: _event("clock", "day broke"))


## Every physics step: whose second it was, metres walked, swings.
func _tick() -> void:
	var now := _now()
	var d := now - _last_clock
	_last_clock = now
	if d <= 0.0 or not is_instance_valid(player):
		return
	var m := int(now / 60.0)
	while per_minute.size() <= m:
		per_minute.append({})
		var p: Vector3 = player.global_position
		_trail.append([snappedf(p.x, 0.1), snappedf(p.z, 0.1)])
	per_minute[m][mode] = float(per_minute[m].get(mode, 0.0)) + d
	if _last_pos != Vector3.INF:
		var s: float = bot.flat(player.global_position, _last_pos)
		if s < 1.0:
			walked += s
	_last_pos = player.global_position
	_recent.append(player.global_position.snappedf(0.1))
	if _recent.size() > 90:
		_recent.pop_front()
	if player.global_position.y < FALLEN and not _falling:  # (under the canyon's floor: through the world)
		_falling = true
		_event("fell", "through the world from %s, %.0f s after a hop" % [_recent[0], now - _hopped])
		_keep_off.append(_recent[0])  # (once bitten)
		bot.charge(RELOAD)  # (falling, then loading the save again)
		per_minute[m]["stuck"] = float(per_minute[m].get("stuck", 0.0)) + RELOAD
		_last_clock += RELOAD
		_hop(_start, Vector3.ZERO)
	elif player.global_position.y > FALLEN + 5.0:
		_falling = false
	var cards := get_first_node_in_group("talent_cards")
	if cards != null and cards.call("is_open"):  # (the game waits on them: read both, take one)
		var defs: Array = cards.get("_cards").get_children().filter(func(c: Node) -> bool: return not c.is_queued_for_deletion()).map(
				func(c: Node): return c.get_meta("def"))
		var def = defs[rng.randi() % defs.size()]
		cards.call("_select", def)
		cards.call("_on_take")
		bot.charge(2.0 * READ)
		per_minute[m]["read"] = float(per_minute[m].get("read", 0.0)) + 2.0 * READ
		_last_clock += 2.0 * READ
		_event("talent", "%s: %s" % [def.skill, def.id])
	var sw: bool = player.get("_swinging")
	if sw and not _was_swinging:
		swings += 1
	_was_swinging = sw


func _wait(seconds: float, as_what: String) -> void:
	var was := mode
	mode = as_what
	await bot.wait_game(seconds)
	mode = was


# --- the tour ----------------------------------------------------------------------------------

func _tour() -> void:
	var tut := root.get_node("Tutorial")
	var guard := 0
	while tut.get("active") and _now() < minutes * 60.0 and guard < 40:
		guard += 1
		var step: StringName = tut.call("current_step")
		if step == &"sleep":
			break  # (that's for the evening: _next_thing turns in when it can)
		await _wait(0.5, "read")
		var elder = tut.call("elder")
		if elder != null and elder.get("target") != Vector3.INF:
			await _go(elder.get("target"), 2.5)
		await _wait(READ, "read")
		if step == &"market":  # (no stall yet: he explains, then it's done)
			await _wait(4.0, "read")
			if tut.call("current_step") == &"market" and guard > 14:
				_event("snag", "the market step won't tick")
				tut.call("complete", &"market")
			continue
		match step:
			&"move":
				await _go(player.global_position - player.global_basis.z * 8.0, 0.5)
			&"chop":
				await _gather_one(&"birch")
			&"mine":
				await _gather_one(&"ore")
			&"fish":
				if not await _try_fishing_here(60.0):
					_event("snag", "nothing to catch where Rowan fishes: gave up on the tour")
					await _look_round()
					return
			&"tools":
				await _wait(MENU, "menu")  # (Greta's panel, the forge tab)
				tut.call("complete", &"tools")
			&"board":
				await _wait(MENU, "menu")
				tut.call("complete", &"board")
	_event("note", "tour walked")


## A minute at the spot he showed: is there anything here this spear can take?
func _try_fishing_here(seconds: float) -> bool:
	var t := _now()
	var had: int = root.get_node("Tutorial").get("done").size()
	while _now() - t < seconds:
		var near = null
		for s in get_nodes_in_group("fish_school"):
			if not s.fish.is_empty() and bot.flat(bot.center(s), player.global_position) < 25.0 and s.fish[0].call("tool_can_take", &"spear"):
				near = s
		if near != null:
			mode = "fish"
			await bot.throw_try(near.water)
			bot.release_all()
			mode = "look"
		else:
			await _wait(5.0, "stuck")
		if root.get_node("Tutorial").get("done").size() > had:
			return true
	return false


## The rest of the tour without Rowan: the smithy, then the noticeboard.
func _look_round() -> void:
	await _go(_door(&"smithy"), 3.0)
	await _wait(MENU, "menu")
	root.get_node("Tutorial").call("complete", &"tools")
	await _go(get_first_node_in_group("noticeboard").global_position, 3.0)
	await _wait(MENU, "menu")
	root.get_node("Tutorial").call("complete", &"board")


# --- what next --------------------------------------------------------------------------------

func _next_thing() -> void:
	var home = get_first_node_in_group("home")
	if home != null and home.call("can_sleep"):
		await _go(home.global_position, 7.0)
		if home.call("can_sleep"):
			mode = "sleep"
			home.call("sleep")
			_event("sleep", "to bed")
			for i in 2000:
				await bot.step()
				if not home.get("sleeping"):
					break
			mode = "look"
			return
	var goal := _pick_goal()
	if goal.is_empty():
		_event("snag", "nothing it can work toward")
		await _wait(20.0, "stuck")
		return
	if goal["id"] != _last_goal:
		_last_goal = goal["id"]
		_event("goal", "%s: %s" % [goal["id"], _short(goal["cost"])])
	var inv := root.get_node("Inventory")
	if inv.call("has_all", goal["cost"]):
		await _buy(goal)
		return
	# the missing good it can get soonest from here
	var item := &""
	for i in goal["cost"]:
		if int(inv.call("count", i)) < int(goal["cost"][i]):
			if item == &"" or _seconds(i) < _seconds(item):
				item = i
	if item in FISH:
		await _fish_for(item, int(goal["cost"][item]) - int(inv.call("count", item)))
	else:
		await _gather_one(item)


var _last_goal := ""
var _bought := {}  # family -> how many


func _short(cost: Dictionary) -> String:
	var a := []
	for i in cost:
		a.append("%s %d/%d" % [i, root.get_node("Inventory").call("count", i), cost[i]])
	return ", ".join(a)


func _seconds(item: StringName) -> float:
	var r: Array = rate.get(item, [0.0, 0])
	return (r[0] + float(GUESS.get(item, 1e9)) * 4.0) / (r[1] + 4.0)


## Everything it could buy, the one soonest paid for (tools and houses pull harder than the rest,
## and it sticks with what it's saving for unless something's much closer).
func _pick_goal() -> Dictionary:
	var goals := []
	var tools := root.get_node("Tools")
	var village := root.get_node("Village")
	for t in [&"pickaxe", &"axe", &"spear"]:
		var r: Dictionary = tools.call("next_recipe", t)
		if not r.is_empty() and tools.call("forge_unlocked", t):
			goals.append({"id": "forge:%s" % t, "kind": "tool", "what": t, "cost": r["cost"], "pull": 0.5})
	for id in village.call("building_ids"):
		var next = village.call("next_tier", id)
		if next != null and not village.call("is_capped", id):
			goals.append({"id": "build:%s:%d" % [id, int(village.call("tier", id)) + 1], "kind": "build", "what": id, "cost": next.cost,
				"pull": 0.6 if id in [&"smithy", &"town_hall", &"home"] else 0.8})
	for p in root.get_node("Projects").call("all"):
		if not p["done"] and int(p["hall"]) <= int(village.call("tier", &"town_hall")):
			goals.append({"id": "project:%s" % p["id"], "kind": "project", "what": p["id"], "cost": p["cost"], "pull": 1.2})
	var best := {}
	var best_t := INF
	var inv := root.get_node("Inventory")
	for g in goals:
		var t := 20.0
		for i in g["cost"]:
			var short := int(g["cost"][i]) - int(inv.call("count", i))
			if short > 0:
				t += short * (_seconds(i) if _can_get(i) else 1e9)
		t *= float(g["pull"]) * (0.7 if g["id"] == _last_goal else 1.0)
		t *= 1.0 + 0.25 * float(_bought.get(_family(g["id"]), 0))  # (the fifth lamp is less fun than the first)
		if t < best_t:
			best_t = t
			best = g
	return best if best_t < 1e7 else {}


## What sort of thing a goal is: "project:lamps:lane_west" -> "project:lamps"; others are their own.
static func _family(id: String) -> String:
	return ":".join(id.split(":").slice(0, 2))


func _can_get(item: StringName) -> bool:
	if not GUESS.has(item):
		return false
	var tools := root.get_node("Tools")
	match item:
		&"perch":
			return true
		&"trout":
			return int(tools.call("tier", &"spear")) >= 1
		&"wood", &"birch", &"ore", &"stone":
			return true
		&"oak":
			return int(tools.call("tier", &"axe")) >= 1
		&"pine":
			return int(tools.call("tier", &"axe")) >= 2
		&"iron", &"coal":
			return int(tools.call("tier", &"pickaxe")) >= 1
	return int(tools.call("tier", &"pickaxe")) >= 2


func _buy(goal: Dictionary) -> void:
	var at: Vector3 = player.global_position
	match goal["kind"]:
		"tool":
			at = _door(&"smithy")
		"build":
			at = _door(goal["what"])
		"project":
			at = get_first_node_in_group("noticeboard").global_position
	await _go(at, 3.0)
	await _wait(MENU, "menu")
	var ok := false
	match goal["kind"]:
		"tool":
			ok = root.get_node("Tools").call("forge", goal["what"])
			if ok:
				await _wait(CUTSCENE, "menu")
		"build":
			ok = root.get_node("Village").call("upgrade", goal["what"])
			await _wait(4.0, "look")
		"project":
			ok = root.get_node("Projects").call("pay", goal["what"])
			await _wait(4.0, "look")
	if ok and goal["kind"] == "project":
		_bought[_family(goal["id"])] = int(_bought.get(_family(goal["id"]), 0)) + 1
	_event(goal["kind"] if ok else "snag", String(goal["id"]) if ok else "couldn't buy " + String(goal["id"]))


func _door(id: StringName) -> Vector3:
	for b in get_nodes_in_group("building"):
		if b.get("def") != null and b.get("def").get("id") == id:
			var d = b.call("door_point")
			return d.global_position if d else b.global_position
	return player.global_position


# --- gathering ----------------------------------------------------------------------------------

## Where the nearest thing giving `item` is: [node or null, its place]. A wood's trees sleep till
## you're near (ForestStand), so those are places first.
func _find(item: StringName) -> Array:
	var best = null
	var at := Vector3.INF
	var best_d := INF
	for n in get_nodes_in_group("gatherable"):
		if _dead.has(n.get_instance_id()) or not n.is_visible_in_tree() or not n.call("is_available") or not n.call("can_gather"):
			continue
		if _keep_off.any(func(k: Vector3) -> bool: return bot.flat(k, n.global_position) < 45.0):
			continue
		if String(n.get_path()).contains("/Caves/"):  # (it walks in straight lines: it can't find its way in there)
			continue
		if n.get("item") != item and not (item == &"stone" and n.get("skill") == &"mining"):
			continue
		var d: float = bot.flat(n.global_position, player.global_position)
		if d < best_d:
			best_d = d
			best = n
			at = n.global_position
	for st in get_nodes_in_group("forest_stand"):
		var kinds: PackedInt32Array = st.get("kinds")
		var spots: PackedVector3Array = st.get("spots")
		var ks := []
		for e in st.get("entries").size():
			var sc: PackedScene = st.get("entries")[e].scene
			if not _stand_items.has(sc):
				var t = sc.instantiate()
				_stand_items[sc] = [t.get("item"), t.get("tool_tier")]
				t.free()
			if _stand_items[sc][0] == item:
				ks.append(e)
		if ks.is_empty():
			continue
		for i in spots.size():
			if kinds[i] in ks and not st.call("is_felled", i) and not _dead.has("%s%d" % [st.name, i]):
				var g: Vector3 = st.global_transform * spots[i]
				var d: float = bot.flat(g, player.global_position)
				if d < best_d - 1.0 and st.call("awake_tree", i) == null:
					best_d = d
					best = null
					at = g
	return [best, at]


func _gather_one(item: StringName) -> void:
	var t0 := _now()
	var had: int = root.get_node("Inventory").call("count", item)
	var found := _find(item)
	if found[1] == Vector3.INF:
		await _wait(5.0, "wait")  # (all felled or broken: growing back)
		_learn(item, t0, had)
		return
	await _go(found[1], 2.2)
	var node = found[0]
	if node == null:  # (a wood's tree wakes as you come near)
		await _wait(0.4, "walk")
		for n in get_nodes_in_group("gatherable"):
			if n.get("item") == item and n.call("is_available") and bot.flat(n.global_position, found[1]) < 1.0:
				node = n
	if node == null or not is_instance_valid(node):
		_learn(item, t0, had)
		return
	await _close_in(node)
	var level: int = root.get_node("Skills").call("level", node.get("skill"))
	var s0 := swings
	var t := _now()
	mode = "gather"
	var tries := 0
	var off := Vector3(rng.randf_range(-0.05, 0.05), rng.randf_range(-0.12, 0.12), rng.randf_range(-0.05, 0.05))
	while _now() - t < NODE_TIMEOUT and is_instance_valid(node) and node.call("is_available"):
		bot.look_at(_aim(node, off))
		bot.set_held("gather", true)
		await bot.step()
		if swings == s0 and _now() - t > 3.0 * (tries + 1):  # (it can't reach from here: try another side)
			tries += 1
			if tries > 3:
				break
			bot.set_held("gather", false)
			var c: Vector3 = node.global_position
			var away: Vector3 = (player.global_position - c).rotated(Vector3.UP, PI / 2.0)
			await _go(c + Vector3(away.x, 0.0, away.z).normalized() * 1.6, 0.6)
			mode = "gather"
	bot.set_held("gather", false)
	if _now() - t >= NODE_TIMEOUT or tries > 3:
		_dead[node.get_instance_id()] = true
		_event("snag", "gave up on %s at %s after %d swings" % [item, node.global_position.round(), swings - s0])
	else:
		fell_log.append([item, swings - s0, snappedf(_now() - t, 0.1), level, snappedf(t / 60.0, 0.1)])
	await _pick_up()
	mode = "look"
	_learn(item, t0, had)


## Whatever dropped: over to it if it doesn't come by itself.
func _pick_up() -> void:
	mode = "loot"
	var t := _now()
	await bot.wait_game(1.2)
	while _now() - t < 10.0:
		var near = null
		for c in current_scene.find_children("*", "Node3D", false, false):
			if c.get_script() != null and String(c.get_script().resource_path).ends_with("scripts/pickup.gd"):
				if bot.flat(c.global_position, player.global_position) < 14.0 and (near == null
						or bot.flat(c.global_position, player.global_position) < bot.flat(near.global_position, player.global_position)):
					near = c
		if near == null:
			break
		var d: Vector3 = near.global_position - player.global_position
		player.rotation.y = atan2(-d.x, -d.z)
		bot.set_held("move_up", bot.flat(near.global_position, player.global_position) > 1.0)
		await bot.step()
	bot.set_held("move_up", false)


func _learn(item: StringName, t0: float, had: int) -> void:
	var r: Array = rate.get_or_add(item, [0.0, 0])
	r[0] += _now() - t0
	r[1] += maxi(int(root.get_node("Inventory").call("count", item)) - had, 0)


## Where this player looks for the next swing.
func _aim(node, off: Vector3) -> Vector3:
	if style == "neat":
		var carve = node.get("_carve")
		if node.get("skill") == &"woodcutting" and carve != null and carve.call("is_started"):
			var trunk = node.get("_trunk")
			var ring: Vector3 = trunk.global_transform * Vector3(0.0, carve.ring, 0.0)
			return ring + Vector3.UP * (LIP if swings % 2 == 0 else -LIP)
		return bot._aim_point(node)
	if node.get("skill") == &"woodcutting":
		var trunk = node.get("_trunk")
		var base: Vector3 = trunk.global_position if trunk != null else node.global_position
		return Vector3(base.x, player.camera.global_position.y - 0.35, base.z) + off
	return node.global_position + Vector3.UP * float(node.get("popup_height")) * 0.4 + off


func _close_in(node) -> void:
	mode = "walk"
	var t := _now()
	while _now() - t < 4.0 and is_instance_valid(node):
		bot.look_at(_aim(node, Vector3.ZERO))
		if player.get("_target") == node or bot.flat(node.global_position, player.global_position) < 1.3:
			break
		bot.set_held("move_up", true)
		await bot.step()
	bot.set_held("move_up", false)
	await bot.wait_game(0.2)


# --- fishing ------------------------------------------------------------------------------------

func _fish_for(item: StringName, n: int) -> void:
	var t0 := _now()
	var had: int = root.get_node("Inventory").call("count", item)
	var tries := 0
	while int(root.get_node("Inventory").call("count", item)) < had + n and tries < 4 + n * 2 and _now() < minutes * 60.0:
		tries += 1
		var home = null  # (the nearest school of them, wherever it is: the satchel names the water)
		for s in get_nodes_in_group("fish_school"):
			if s.species.id == item and s.water.is_visible_in_tree() and int(_no_luck.get(s.water, 0)) < 3 and (home == null or
					bot.flat(s.global_position, player.global_position) < bot.flat(home.global_position, player.global_position)):
				home = s
		if home == null:
			_no_luck.clear()
			await _wait(5.0, "wait")
			continue
		var water = home.water
		if bot.nearest_school(water, "spear", true) == null or bot.flat(home.global_position, player.global_position) > 60.0:
			await _go(home.global_position, 45.0)
		var school = bot.nearest_school(water, "spear", true)
		if school == null:
			await _go(home.global_position, 25.0)
			await _wait(6.0, "wait")
			school = bot.nearest_school(water, "spear", true)
		if school == null:
			_no_luck[water] = int(_no_luck.get(water, 0)) + 1
			if _no_luck[water] == 3:
				_event("snag", "%s in the %s stay too far out to reach" % [item, water.name])
			continue
		var c: Vector3 = bot.center(school)
		if bot.flat(c, player.global_position) > 12.0:
			await _go(c, 9.0)
		mode = "fish"
		await bot.throw_try(water)
		bot.release_all()
		mode = "look"
	_event("fishing", "%s: %d throws" % [item, tries], int(root.get_node("Inventory").call("count", item)) - had)
	_learn(item, t0, had)


# --- walking --------------------------------------------------------------------------------------

## Really walks to within `near` of `at`, feeling its way round what's in front; what it can't get
## past in a while is skipped over (charged as a walk) and noted.
func _go(at: Vector3, near: float) -> void:
	var was := mode
	mode = "walk"
	var side := 1.0
	var best := INF
	var best_t := _now()
	var began := _now()
	var skips := 0
	var turn := 0.0
	var n := 0
	while bot.flat(at, player.global_position) > near:
		if _keep_off.any(func(k: Vector3) -> bool: return bot.flat(k, at) < 20.0):
			break  # (just fell there)
		var left: float = bot.flat(at, player.global_position)
		if left < best - 0.5:
			best = left
			best_t = _now()
		elif _now() - best_t > 12.0:
			stuck += 1
			skips += 1
			var hop: Vector3 = player.global_position.move_toward(Vector3(at.x, player.global_position.y, at.z), minf(12.0, left - near * 0.5))
			_event("stuck", "at %s on the way to %s" % [player.global_position.round(), at.round()])
			_hop(hop, at)
			await bot.wait_game(0.3)
			best = bot.flat(at, player.global_position)
			best_t = _now()
			if skips > 12:
				_hop(at, at)
				break
		if n % 5 == 0:
			var found := _way(at, side, left)
			turn = found
			if absf(turn) > 0.1:
				side = signf(turn)
		n += 1
		var d: Vector3 = at - player.global_position
		player.rotation.y = atan2(-d.x, -d.z) + turn
		player.set("_pitch", 0.0)
		bot.set_held("move_up", true)
		bot.set_held("sprint", left > JOG_FROM)
		if _now() - best_t > 2.0 and n % 30 == 0:  # (something low in the way: hop it)
			bot.press("jump")
		elif n % 30 == 6:
			bot.release("jump")
		await bot.step()
		if _now() - began > 240.0:
			_event("snag", "walk to %s took over 4 min" % at.round())
			_hop(at, at)
			break
	bot.set_held("move_up", false)
	bot.set_held("sprint", false)
	bot.release("jump")
	mode = was


func _hop(to: Vector3, look: Vector3) -> void:
	var q := PhysicsRayQueryParameters3D.create(to + Vector3.UP * 30.0, to + Vector3.DOWN * 40.0, 1)
	var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(q)
	_hopped = _now()
	player.call("teleport", (hit["position"] if hit else to) + Vector3.UP * 0.15, look)


## The turn (radians off the straight line) that's clear for a few metres, nearest the way we want,
## keeping to the side already chosen.
func _way(at: Vector3, side: float, left: float) -> float:
	var to: Vector3 = at - player.global_position
	to.y = 0.0
	to = to.normalized()
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var ahead := minf(2.6, left)
	for a: float in [0.0, 0.35, 0.7, 1.05, 1.4, 1.75, 2.1, 2.5]:
		for s: float in ([side] if a == 0.0 else [side, -side]):
			if a > 0.0 and s != side and a < 1.0:
				continue
			var dir := to.rotated(Vector3.UP, a * s)
			var across := dir.cross(Vector3.UP) * 0.38
			var clear := true
			for o: Vector3 in [Vector3.ZERO, across, -across, Vector3.DOWN * 0.3]:
				var from: Vector3 = player.global_position + Vector3.UP * 0.75 + o
				var q := PhysicsRayQueryParameters3D.create(from, from + dir * ahead, 1 | 1 << 6)
				q.exclude = [player.get_rid()]
				var hit: Dictionary = space.intersect_ray(q)
				if hit and (hit["normal"] as Vector3).y < 0.6:
					clear = false
					break
			if clear:
				return a * s
	return PI * 0.9 * side


func _finish() -> void:
	bot.release_all()
	var lv := {}
	for s in [&"woodcutting", &"mining", &"fishing", &"farming"]:
		lv[s] = root.get_node("Skills").call("level", s)
	var d := {"style": style, "minutes": minutes, "events": events, "per_minute": per_minute, "swings": swings,
		"walked": walked, "stuck": stuck, "fells": fell_log, "levels": lv, "trail": _trail,
		"rate": rate, "items": root.get_node("Inventory").get("items"), "day_time": root.get_node("DayNight").get("time")}
	if out != "":
		var f := FileAccess.open(out, FileAccess.WRITE)
		f.store_string(JSON.stringify(d))
		f.close()
	print("playtest_first_hour: %.0f min played, levels %s, walked %d m, stuck %d" % [_now() / 60.0, lv, walked, stuck])
	quit()
