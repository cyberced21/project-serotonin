extends "res://tools/playtest_first_hour.gd"
## The whole way to the Lantern Festival, and past it (plans/ending.md, phase 7): the first hour's bot,
## playing on. In real time that'd be days of computing, so what it has gathered enough of by hand with
## the tool it has now (MEASURED of it), it takes as read from then on: that many seconds pass, by the day's
## clock too, and the goods and the practice are its own. What it can't do at all is charged at a
## guess (GUESSED), and said so in what it writes.
##
##   godot --headless --fixed-fps 20 --audio-driver Dummy --path . -s res://tools/playtest_long.gd \
##       -- --map=valley --save-root=user://long_1 --seed=1 --minutes=2400 --aim=end --out=C:/path/long1.json
##
## --aim=end   only what the festival needs (and the tools to get it): the shortest way there
## --aim=all   whatever's soonest paid for, as a newcomer does, till there's nothing left to buy
## --real=N    minutes of real time at most (it writes what it has by then)

const MEASURED := 10
## A sheaf or a rare stone, seconds each with the walk to it: farming, digging and deep fishing are beyond it.
const GUESSED := {&"wheat": 12.0, &"barley": 14.0, &"gold": 35.0, &"crystal": 45.0, &"pike": 60.0, &"char": 60.0, &"grayling": 45.0,
	&"trout": 45.0, &"iron": 18.0, &"coal": 15.0, &"pine": 9.0, &"oak": 9.0, &"stone": 8.0, &"perch": 45.0}
## The bell's pieces: [piece, the pickaxe it takes, minutes to work out where, get there and back].
const PIECES := [[&"clapper", 0, 12.0], [&"crown", 1, 12.0], [&"rim", 2, 18.0]]
const SKILL_TOOL := {&"wood": &"axe", &"birch": &"axe", &"oak": &"axe", &"pine": &"axe", &"perch": &"spear", &"trout": &"spear",
	&"pike": &"spear", &"char": &"spear", &"grayling": &"spear", &"salmon": &"spear", &"wheat": &"sickle", &"barley": &"sickle"}
const SKILL := {&"axe": &"woodcutting", &"pickaxe": &"mining", &"spear": &"fishing", &"sickle": &"farming"}

var aim := "end"
var real := 0.0
var known := {}  # "item:tool tier" -> [seconds, got, xp]
var guessed := {}  # item -> how many came at a guess
var _fails := {}
var _xp := 0
var _goal := {}
var _t0 := Time.get_ticks_msec()
var _hung := false
var _leapt := 0.0


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--aim="): aim = arg.trim_prefix("--aim=")
		elif arg.begins_with("--real="): real = arg.trim_prefix("--real=").to_float()
	var festival := root.get_node("Festival")  # (its scenes aren't for a bot)
	root.get_node("DayNight").disconnect("day_broke", Callable(festival, "_on_day"))
	root.get_node("Skills").connect("xp_gained", func(_s: StringName, n: int, _t: int) -> void: _xp += n)
	await super()


func _next_thing() -> void:
	if real > 0.0 and Time.get_ticks_msec() - _t0 > real * 60000.0:
		_event("snag", "out of real time")
		_finish()
		await create_timer(5.0).timeout
	_bell()
	if not _hung and root.get_node("Festival").call("can_start"):
		_hung = true
		_event("festival", "the bell's up and the town's mended: announced next morning")
		if aim == "end":
			_finish()
			await create_timer(5.0).timeout
	_goal = _pick_goal()
	if _goal.is_empty():
		_event("done", "nothing left to buy")
		_finish()
		await create_timer(5.0).timeout
		return
	await super()


## The pieces, as soon as the pickaxe is up to it; and the bell's two projects, without their scenes.
func _bell() -> void:
	var bell := root.get_node("Bell")
	var projects := root.get_node("Projects")
	if not bell.call("is_open"):
		return
	for p: Array in PIECES:
		if not bell.call("has_piece", p[0]) and int(root.get_node("Tools").call("tier", &"pickaxe")) >= p[1]:
			_pass_time(p[2] * 60.0, "walk")
			bell.call("find", p[0])
			_event("bell", "found the %s (at a guess, %d min)" % [p[0], p[2]])
	for id: StringName in [&"bell_cast", &"bell_hang"]:
		var p: Dictionary = projects.call("get_project", id)
		if not p.is_empty() and not p["done"] and projects.call("can_pay", id):
			root.get_node("Inventory").call("spend", p["cost"])
			projects.call("set_done", id, true)
			_pass_time(90.0, "menu")
			_event("bell", id)


func _key(item: StringName) -> String:
	return "%s:%d" % [item, int(root.get_node("Tools").call("tier", SKILL_TOOL.get(item, &"pickaxe")))]


func _is_known(item: StringName) -> bool:
	return item in [&"wheat", &"barley"] or int(known.get(_key(item), [0, 0, 0])[1]) >= MEASURED or int(_fails.get(_key(item), 0)) >= 3


## Seconds for one, as it goes for this player now.
func _seconds(item: StringName) -> float:
	var k: Array = known.get(_key(item), [0.0, 0, 0])
	if int(k[1]) >= 4:
		return float(k[0]) / float(k[1])
	return float(GUESSED.get(item, GUESS.get(item, 1e9)))


func _can_get(item: StringName) -> bool:
	var tools := root.get_node("Tools")
	match item:
		&"wheat":
			return true
		&"barley":
			return int(tools.call("tier", &"sickle")) >= 1
		&"grayling":
			return int(tools.call("tier", &"spear")) >= 1
		&"pike", &"char":
			return int(tools.call("tier", &"spear")) >= 2
		&"salmon":
			return int(tools.call("tier", &"spear")) >= 3
	return super(item)


func _pick_goal() -> Dictionary:
	var goals := []
	var tools := root.get_node("Tools")
	var village := root.get_node("Village")
	var end := aim == "end" and not _hung
	for t in ([&"pickaxe", &"axe", &"spear"] if end else [&"pickaxe", &"axe", &"spear", &"sickle", &"hoe", &"can", &"rod"]):
		var r: Dictionary = tools.call("next_recipe", t)
		if not r.is_empty() and tools.call("forge_unlocked", t) and not (end and int(tools.call("tier", t)) >= 2):
			goals.append({"id": "forge:%s" % t, "kind": "tool", "what": t, "cost": r["cost"], "pull": 0.5})
	for id in village.call("building_ids"):
		var next = village.call("next_tier", id)
		var enough: int = {&"smithy": 4, &"town_hall": 3}.get(id, 2)
		if next != null and not village.call("is_capped", id) and not (end and int(village.call("tier", id)) >= enough):
			goals.append({"id": "build:%s:%d" % [id, int(village.call("tier", id)) + 1], "kind": "build", "what": id, "cost": next.cost,
				"pull": 0.6 if id in [&"smithy", &"town_hall", &"home"] else 0.8})
		if not end:
			var def = village.call("get_def", id)
			for a in def.addons:
				if village.call("slot_open", id, a.slot) and village.call("addon", id, a.slot) == &"":
					goals.append({"id": "addon:%s:%s" % [id, a.id], "kind": "addon", "what": [id, a.id], "cost": a.cost, "pull": 1.1})
	for p in root.get_node("Projects").call("all"):
		if not p["done"] and int(p["hall"]) <= int(village.call("tier", &"town_hall")) and (not end or String(p["id"]).begins_with("bell_")):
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
		if t > 1e7:
			continue
		t *= float(g["pull"]) * (0.7 if g["id"] == _last_goal else 1.0) * (1.0 + 0.25 * float(_bought.get(_family(g["id"]), 0)))
		if t < best_t:
			best_t = t
			best = g
	return best


func _buy(goal: Dictionary) -> void:
	if goal["kind"] == "addon":
		await _go(_door(goal["what"][0]), 3.0)
		await _wait(MENU, "menu")
		var ok: bool = root.get_node("Village").call("build_addon", goal["what"][0], goal["what"][1])
		_event("addon" if ok else "snag", goal["id"])
		return
	await super(goal)


# --- taking it as read ------------------------------------------------------------------------------

func _gather_one(item: StringName) -> void:
	if _is_known(item):
		await _leap(item)
		return
	var x := _xp
	await super(item)
	_xp_for(item, x)


func _fish_for(item: StringName, n: int) -> void:
	if _is_known(item):
		await _leap(item)
		return
	var x := _xp
	await super(item, mini(n, 4))
	_xp_for(item, x)


func _xp_for(item: StringName, before: int) -> void:
	if known.has(_key(item)):
		known[_key(item)][2] += _xp - before


func _learn(item: StringName, t0: float, had: int) -> void:
	super(item, t0, had)
	var got: int = maxi(int(root.get_node("Inventory").call("count", item)) - had, 0)
	var k: Array = known.get_or_add(_key(item), [0.0, 0, 0])
	k[0] += _now() - t0
	k[1] += got
	if got == 0:
		_fails[_key(item)] = int(_fails.get(_key(item), 0)) + 1
		if _fails[_key(item)] == 3:
			_event("snag", "%s: three times nothing, so at %.0f s each from here" % [_key(item), _seconds(item)])


## What the goal still wants of `item`, a while at a time, till it has it or it's bedtime.
func _leap(item: StringName) -> void:
	var k: Array = known.get(_key(item), [0.0, 0, 0])
	var each := _seconds(item)
	var sure := int(k[1]) >= 4
	var xp := float(k[2]) / float(k[1]) if sure else 6.0
	var inv := root.get_node("Inventory")
	var home = get_first_node_in_group("home")
	var owed := 0.0
	while int(inv.call("count", item)) < int(_goal["cost"].get(item, 0)):
		var n := mini(maxi(int(30.0 / each), 1), int(_goal["cost"][item]) - int(inv.call("count", item)))
		_pass_time(each * n, "gather")
		_leapt += each * n
		inv.call("add", item, n)
		if not sure:
			guessed[item] = int(guessed.get(item, 0)) + n
		owed += xp * n
		root.get_node("Skills").call("add_xp", SKILL[SKILL_TOOL.get(item, &"pickaxe")], int(owed))
		owed -= int(owed)
		await bot.step()
		if home != null and home.call("can_sleep"):
			return


func _pass_time(seconds: float, as_what: String) -> void:
	var day := root.get_node("DayNight")
	bot.charge(seconds)
	day.set("time", fposmod(float(day.get("time")) + seconds / 1200.0, 1.0))
	var m := int(_now() / 60.0)
	while per_minute.size() <= m:
		per_minute.append({})
		_trail.append([])
	per_minute[m][as_what] = float(per_minute[m].get(as_what, 0.0)) + seconds
	_last_clock += seconds


func _finish() -> void:
	print("LONG aim %s: %.1f h played, %.0f%% of it taken as read, at a guess: %s" % [aim, _now() / 3600.0, 100.0 * _leapt / maxf(_now(), 1.0), guessed])
	for key: String in known:
		if int(known[key][1]) > 0:
			print("RATE %s: %.1f s each (%d by hand)" % [key, float(known[key][0]) / int(known[key][1]), known[key][1]])
	super()
