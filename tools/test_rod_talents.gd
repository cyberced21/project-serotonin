extends SceneTree
## Checks the Angler's four talents (plans/levels.md) with the real rod in the playground's pond,
## each with and without the talent.
##   godot --headless --path . -s res://tools/test_rod_talents.gd -- --save-root=user://tmp
## (No game class names: an -s script compiles before the autoloads exist.)

const SCENE := "res://scenes/playground/playground.tscn"
const CENTER := Vector2(26.0, 38.0)
const SURFACE := -0.5

## RodFishing.State and FishingLure.Bite, as ints
enum S { IDLE, BACKCAST, FLIGHT, WAITING, RETRIEVE, YANK, DONE }
enum B { NONE, APPROACH, WAIT, TELLS, TAKE, SLIP }

var _fails := 0
var player: CharacterBody3D
var pond: Node3D
var rod: Node
var _heard: Array[Dictionary] = []  # the float's tells: {kind, tick}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file(SCENE)
	await process_frame
	await process_frame
	player = current_scene.get_node("Player")
	var t0 := Time.get_ticks_msec()
	while player.process_mode == Node.PROCESS_MODE_DISABLED and Time.get_ticks_msec() - t0 < 30000:
		await physics_frame
	pond = get_first_node_in_group("water")
	rod = player.get_node("RodFishing")
	root.get_node("Tools").call("set_tier", &"rod", 3)
	root.get_node("Tools").set("fishing_style", &"rod")
	pond.get_node("Fish").set_process(false)
	for s in _schools():
		s.set_physics_process(false)
	_park()
	await _stand(Vector3(CENTER.x + 8.9, 0, CENTER.y))
	await _feel_the_take()
	await _second_strike()
	await _power_cast()
	await _trophy_hunter()
	Input.action_release("gather")
	print("test_rod_talents: %s" % ("all passed" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails else 0)


# --- the talents --------------------------------------------------------------------------------

func _feel_the_take() -> void:
	for id: StringName in [&"perch", &"pike"]:
		for with_it: bool in [false, true]:
			_pick(10, &"feel_the_take" if with_it else &"")
			await _cast(6.0)
			_bite(id)
			await _until_bite(B.TAKE)
			var felt := _ticks_of(&"tremble")
			if with_it:
				var before: float = (_ticks_of(&"take")[0] - felt[0]) / 60.0 if felt.size() == 1 else -1.0
				_check(absf(before - 0.3) < 0.04, "Feel the take: a %s's take is felt once, %.2f s before" % [id, before])
			else:
				_check(felt.is_empty(), "...and not without the talent (%s)" % id)
			await _reel_in()
	# reacting to the tremble itself, a touch early: it's yours, even a pike, which gives no other sign
	_pick(10, &"feel_the_take")
	await _cast(6.0)
	var f := _bite(&"pike")
	await _until_told(&"tremble")
	await _settle(13)
	await _click()
	_check(rod.get("state") == S.YANK and _gone(f), "a pull a moment after the tremble lands a pike")
	await _reel_in()


func _second_strike() -> void:
	# without it, late is late
	_pick(20, &"")
	await _cast(6.0)
	var f := _bite(&"perch")
	await _until_told(&"spat")
	_check(_ticks_of(&"slip").is_empty() and not _gone(f), "without Second strike a late fish just spits the hook")
	await _reel_in()

	# with it: late, again, and it's yours
	_pick(20, &"second_strike")
	await _cast(6.0)
	f = _bite(&"perch")
	await _until_bite(B.SLIP)
	await _settle(12)
	await _click()
	var lure = rod.get("lure")
	_check(rod.get("state") == S.WAITING and lure.get("bite") == B.TAKE, "Second strike: a late pull and it grabs the hook again")
	await _settle(15)
	await _click()
	_check(rod.get("state") == S.YANK and _gone(f), "...and the next pull lands it")
	_check(not rod.get("_catch_perfect"), "...never as a Perfect")
	await _reel_in()

	# only once a bite, and only if you do pull
	await _cast(6.0)
	f = _bite(&"perch")
	await _until_bite(B.SLIP)
	await _click()
	await _until_told(&"spat")
	_check(_ticks_of(&"slip").size() == 1 and not _gone(f), "late twice: it's gone")
	await _reel_in()
	await _cast(6.0)
	f = _bite(&"perch")
	await _until_told(&"spat")
	var gap: float = (_ticks_of(&"spat")[0] - _ticks_of(&"slip")[0]) / 60.0
	_check(absf(gap - 0.55) < 0.05 and not _gone(f), "no pull at all: it lets go after %.2f s" % gap)
	await _reel_in()


func _power_cast() -> void:
	# (the pond's small: a shorter rod, so there's water past its range)
	rod.set("cast_range", 6.0)
	rod.set("range_per_tier", 0.0)
	rod.set("range_per_10_levels", 0.0)
	for with_it: bool in [false, true]:
		_pick(30, &"power_cast" if with_it else &"")
		await _aim_at(_out(7.0))
		_check(rod.call("can_cast") == with_it, "past the usual range: %s" % ("in reach with Power cast" if with_it else "out of reach without it"))
	await _aim_at(_out(12.0))
	_check(not rod.call("can_cast"), "...but no further than half as far again")
	await _aim_at(_out(4.0))
	var near := await _throw()
	await _reel_in()
	await _aim_at(_out(7.0))
	var far := await _throw()
	_check(absf(near - 0.51) < 0.05, "a cast within range is timed as ever (%.2f s)" % near)
	_check(absf(far - 0.96) < 0.05, "a power cast winds up longer (%.2f s)" % far)
	var lure: Node3D = rod.get("lure")
	var off := _flat(lure.global_position, _out(7.0))
	_check(rod.get("_verdict")["quality"] == 0 and off < 0.2, "...and lands on the spot when released on the whip (%.2f m off)" % off)
	var f := _bite(&"perch")
	await _until_bite(B.TAKE)
	await _settle(15)
	await _click()
	_check(rod.get("state") == S.YANK and _gone(f), "...and a fish that far out can be landed")
	await _reel_in()
	rod.set("cast_range", 14.0)
	rod.set("range_per_tier", 1.5)
	rod.set("range_per_10_levels", 1.0)


func _trophy_hunter() -> void:
	var school := _school(&"perch")
	var first := {}
	for with_it: bool in [false, true]:
		_pick(40, &"trophy_hunter" if with_it else &"")
		await _cast(6.0)
		var lure = rod.get("lure")
		lure.set_physics_process(false)  # (only looking, over and over)
		var fish: Array = school.get("fish")
		while fish.size() < 6:
			school.call("_spawn_fish", _out(6.0))
		for i in fish.size():
			fish[i].set("size", 0.8 if i == 3 else 0.3)
			fish[i].global_position = lure.global_position + Vector3(1.2, -0.3, 0).rotated(Vector3.UP, i * TAU / fish.size())
		var big := 0
		for k in 200:
			for i in 3000:
				lure.call("_look_for_fish", 1.0 / 60.0)
				if lure.get("bite") != B.NONE:
					break
			big += int(lure.get("fish") == fish[3])
			lure.call("_release_fish", false)
		first[with_it] = big / 200.0
		# a Big one further off than fish usually notice from
		for f: Node3D in fish:
			f.global_position = _out(6.0) + Vector3(0, 0, 30)
		fish[3].global_position = lure.global_position + Vector3(3.2, -0.3, 0)
		for i in 3000:
			lure.call("_look_for_fish", 1.0 / 60.0)
		_check((lure.get("bite") != B.NONE) == with_it, "a Big perch 3.2 m off %s" % ("comes with Trophy hunter" if with_it else "doesn't notice without it"))
		lure.call("_release_fish", false)
		_park()
		lure.set_physics_process(true)
		await _reel_in()
	_check(first[false] < 0.35, "one Big perch in a school of six is first %.0f%% of the time" % (first[false] * 100))
	_check(first[true] > 0.6, "...and %.0f%% with Trophy hunter" % (first[true] * 100))

	# the fish that take the place of the ones you land
	var share := {}
	for with_it: bool in [false, true]:
		_pick(40, &"trophy_hunter" if with_it else &"")
		var big := 0
		for k in 300:
			var fish: Array = school.get("fish")
			while fish.size() >= int(school.get("target_size")):
				(fish.pop_back() as Node).free()
			var n := fish.size()
			school.set("_regrow_timer", 0.001)
			school.call("_regrow", 0.01)
			big += int(fish.size() == n + 1 and float(fish.back().get("size")) >= 0.75)
		share[with_it] = big / 300.0
	_check(share[false] < 0.27 and share[true] > 0.32, "fish moving in are Big or Huge %.0f%% of the time, %.0f%% with the talent" % [share[false] * 100, share[true] * 100])
	_park()
	_pick(0, &"")


# --- helpers ------------------------------------------------------------------------------------

## Just this fishing talent ("" for none).
func _pick(milestone: int, id: StringName) -> void:
	var picks: Dictionary = root.get_node("Skills").get("talents").get("picks")
	picks.clear()
	if id != &"":
		picks[&"fishing"] = {milestone: id}


func _schools() -> Array:
	return get_nodes_in_group("fish_school")


func _school(id: StringName) -> Node:
	for s in _schools():
		if s.get("species").id == id:
			return s
	return null


## Every fish out of the way.
func _park() -> void:
	for s in _schools():
		for f: Node3D in s.get("fish"):
			f.global_position = Vector3(CENTER.x, SURFACE - 2.0, CENTER.y + 60.0)


## The water `d` m out from where you stand, toward the middle.
func _out(d: float) -> Vector3:
	return Vector3(player.global_position.x - d, SURFACE, player.global_position.z)


## Has a fish of `id` take an interest in the float, from close by.
func _bite(id: StringName) -> Node3D:
	root.get_node("Skills").call("set_level", &"fishing", 45)  # (nothing slips the hook)
	var s := _school(&"perch")
	var fish: Array = s.get("fish")
	var f: Node3D = fish[0] if not fish.is_empty() else s.call("_spawn_fish", _out(6.0))
	f.set("species", load("res://data/fish/%s.tres" % id))  # (there's no pike in the pond: a perch plays it)
	var lure: Node3D = rod.get("lure")
	f.global_position = lure.global_position + Vector3(0.5, -0.3, 0)
	lure.call("_engage", f)
	return f


## Casts to the water `d` m out, released on the whip, and waits for the float to settle.
func _cast(d: float) -> void:
	await _aim_at(_out(d))
	await _throw()


## Holds and lets go on the sweet spot; returns how long it was held (s).
func _throw() -> float:
	_heard.clear()
	Input.action_press("gather")
	await _until_state(S.BACKCAST)
	var sweet: float = rod.call("_sweet_time")
	while rod.get("state") == S.BACKCAST and rod.get("_t") < sweet - 1.5 / 60.0:
		await physics_frame
	var held: float = rod.get("_t")
	Input.action_release("gather")
	await _until_state(S.WAITING)
	_check_quiet(rod.get("state") == S.WAITING, "the float's out")
	rod.get("lure").connect("tell", func(kind: StringName) -> void:
		_heard.append({"kind": kind, "tick": Engine.get_physics_frames()}))
	return held


func _ticks_of(kind: StringName) -> Array:
	return _heard.filter(func(h: Dictionary) -> bool: return h["kind"] == kind).map(func(h: Dictionary) -> int: return h["tick"])


func _click() -> void:
	Input.action_press("gather")
	await _settle(2)
	Input.action_release("gather")
	await _settle(2)


## Back to an empty hook, whatever's going on.
func _reel_in() -> void:
	if rod.get("state") == S.WAITING:
		rod.call("_retrieve")
	await _until_state(S.IDLE)
	_park()
	await _settle(5)


func _until_state(state: int) -> void:
	for i in 400:
		if rod.get("state") == state:
			return
		await physics_frame
	_check(false, "the rod got to state %d (it's in %d)" % [state, rod.get("state")])


func _until_bite(bite: int) -> void:
	for i in 1200:
		if is_instance_valid(rod.get("lure")) and rod.get("lure").get("bite") == bite:
			return
		await physics_frame
	_check(false, "the bite got to %d" % bite)


func _until_told(kind: StringName) -> void:
	for i in 1200:
		if not _ticks_of(kind).is_empty():
			return
		await physics_frame
	_check(false, "the float told of a %s" % kind)


func _stand(at: Vector3) -> void:
	var pg := current_scene.get_node("Playground")
	at.y = float(pg.call("height", at.x, at.z)) + 0.3
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 15000:
		player.global_position = at
		player.velocity = Vector3.ZERO
		await physics_frame
		if pg.call("ground_ready", at):
			break
	await _settle(40)


func _aim_at(p: Vector3) -> void:
	for i in 12:
		var d: Vector3 = p - player.get("camera").global_position
		player.rotation.y = atan2(-d.x, -d.z)
		player.set("_pitch", atan2(d.y, Vector2(d.x, d.z).length()))
		await physics_frame
		await process_frame


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _gone(f: Variant) -> bool:
	return not is_instance_valid(f) or (f as Node).is_queued_for_deletion()


func _settle(frames: int) -> void:
	for i in frames:
		await physics_frame


func _check_quiet(ok: bool, what: String) -> void:
	if not ok:
		_check(ok, what)


func _check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		_fails += 1
