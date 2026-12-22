extends SceneTree
## Checks spearfishing (plans/spear.md) in the playground's pond: what the spear's tip touches it
## takes, and nothing else.
##   godot --headless --path . -s res://tools/test_spear.gd -- --save-root=user://tmp
## (No game class names: an -s script compiles before the autoloads exist.)

const SCENE := "res://scenes/playground/playground.tscn"
const CENTER := Vector2(26.0, 38.0)
const SURFACE := -0.5

var _fails := 0
var player: CharacterBody3D
var pond: Node3D
var spear: Node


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
	spear = player.get_node("SpearFishing")
	await _pond_is_there()
	await _still_schools()
	await _models()
	await _stabs()
	await _bed_and_rest()
	await _depth_cues()
	await _throws()
	await _reeling()
	await _throw_ends()
	await _cut_short()
	await _talents()
	Input.action_release("gather")
	print("test_spear: %s" % ("all passed" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails else 0)


# --- the pond -----------------------------------------------------------------------------------

func _pond_is_there() -> void:
	_check(pond != null, "the playground has a pond")
	_check(_schools().size() == 4, "four schools in it (%d)" % _schools().size())
	var bank := Vector3(CENTER.x + 9.0, 0.0, CENTER.y)
	await _stand(bank)
	_check(absf(player.global_position.y) < 0.15, "the bank is level with the meadow (%.2f)" % player.global_position.y)
	await _stand(Vector3(CENTER.x - 5.7, 0.0, CENTER.y))
	var wade := SURFACE - player.global_position.y
	_check(wade > 0.15 and wade < 0.9 and not player.get("swimming"), "you can wade in from the west (%.2f m)" % wade)
	await _stand(Vector3(CENTER.x, 0.0, CENTER.y))
	_check(player.get("swimming"), "the middle is deep enough to swim in")


# --- the stab -----------------------------------------------------------------------------------

const TIERS := ["stick", "copper", "iron", "crystal"]


## The spears' points are where SpearFishing thinks they are.
func _models() -> void:
	for tier in 4:
		root.get_node("Tools").call("set_tier", &"spear", tier)
		await process_frame
		await process_frame
		var node: Node3D = spear.get("spear")
		var front := 0.0
		for m: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			_check_quiet(m.layers == 1, "the spear is in the world, not the viewmodel")
			var box := node.global_transform.affine_inverse() * m.global_transform * m.get_aabb()
			front = maxf(front, -box.position.z)
		_check(absf(front - float(spear.get("FRONT")[tier])) < 0.02, "%s: the point is %.2f m past the hand" % [TIERS[tier], front])
	root.get_node("Tools").call("set_tier", &"spear", 0)
	await _settle(2)
	_check(absf(float(spear.call("stab_reach")) - 2.8) < 0.05, "a stick's stab reaches 2.8 m (%.2f)" % spear.call("stab_reach"))
	root.get_node("Tools").call("set_tier", &"spear", 3)
	_check(absf(float(spear.call("stab_reach")) - 3.3) < 0.05, "a crystal one 3.3 m (%.2f)" % spear.call("stab_reach"))


## A still perch at every distance and depth, stabbed with a stick: taken exactly when the point's
## way to it is short enough, and it glints exactly then.
func _stabs() -> void:
	root.get_node("Tools").call("set_tier", &"spear", 0)
	var places := {"bank": Vector3(CENTER.x + 8.9, 0, CENTER.y), "wading": Vector3(CENTER.x - 5.7, 0, CENTER.y)}
	for place: String in places:
		var at: Vector3 = places[place]
		await _stand(at)
		var inward := -1.0 if place == "bank" else 1.0
		var took := 0
		var agreed := 0
		var right := 0
		var n := 0
		for out: float in [0.35, 0.9, 1.5, 2.1, 2.8, 3.6]:
			for deep: float in [0.12, 0.3, 0.55]:
				var p := Vector3(at.x + inward * out, SURFACE - deep, at.z)
				var bed := SURFACE - float(pond.call("depth_here", p))
				if p.y < bed + 0.1:
					continue
				var f := await _still_perch(p)
				await _aim_at(p)
				var eye: Vector3 = player.get("camera").global_position
				var dist := eye.distance_to(p)
				var reach: float = spear.call("stab_reach")
				if absf(dist - reach) < 0.25:
					continue  # (on the edge: its body is in or out)
				n += 1
				var glint: bool = spear.get("fish_target") == f
				var caught := await _stab(f)
				took += int(caught)
				agreed += int(glint == caught)
				right += int(caught == (dist < reach))
				if glint != caught or caught != (dist < reach):
					print("       %s: %.2f m out, %.2f deep, %.2f m from the eye: glint %s, caught %s" % [place, out, deep, dist, glint, caught])
		_check(n >= 8 and agreed == n, "%s: a fish glints exactly when a stab takes it (%d of %d)" % [place, agreed, n])
		_check(right == n, "%s: taken exactly when the spear reaches it (%d of %d)" % [place, right, n])
		_check(took >= 1 and took < n, "%s: some in reach, some not (%d taken)" % [place, took])

	# beside it: no
	var here := Vector3(CENTER.x - 4.2, SURFACE - 0.25, CENTER.y)
	var g := await _still_perch(here)
	await _aim_at(here + Vector3(0, 0, 0.4))
	_check(spear.get("fish_target") == null and not await _stab(g), "a stab 40 cm beside a fish misses it")

	# two in a line: both; and they're in the satchel
	var a := await _still_perch(here)
	var eye2: Vector3 = player.get("camera").global_position
	var b := _take_perch([a])
	b.global_position = here + (here - eye2).normalized() * 0.25
	await _aim_at(here)
	var before: int = root.get_node("Inventory").call("count", &"perch")
	await _stab(a)
	_check(_gone(a) and _gone(b), "two in a line: one stab takes both")
	await _settle(40)
	_check(int(root.get_node("Inventory").call("count", &"perch")) >= before + 2, "...and they're in the satchel")

	# a fleeing one, touched, is caught; too weak a spear isn't
	var c := await _still_perch(here)
	c.set("state", 2)
	await _aim_at(here)
	_check(await _stab(c), "a bolting fish the point touches is caught")
	var salmon := _first_of(&"salmon")
	salmon.global_position = here
	await _aim_at(here)
	_check(not await _stab(salmon), "a stick glances off a salmon")

	# under the water
	var mid := Vector3(CENTER.x, SURFACE - 1.6, CENTER.y)
	player.set("swim_drift", 0.0)
	player.set("breath", 1.0)
	var d := await _still_perch(mid + Vector3(-2.0, 0, 0))
	player.call("teleport", mid - Vector3.UP * 1.6, d.global_position)
	await _aim_at(d.global_position)
	_check(player.get("head_under") and player.get("_equipped") == &"spear", "under the water the spear is out")
	_check(spear.get("fish_target") == d, "...and a fish 2 m off glints")
	_check(await _stab(d), "...and a stab takes it")


## The point never rests in the ground, and stops there on a stab.
func _bed_and_rest() -> void:
	await _stand(Vector3(CENTER.x - 5.7, 0, CENTER.y))
	_look(-1.3)
	await _settle(60)
	var tip := _tip_at()
	var bed := float(current_scene.get_node("Playground").call("height", tip.x, tip.z))
	_check(tip.y > bed + 0.02, "looking down in the shallows the point hangs over the bed (%.2f m)" % (tip.y - bed))
	spear.call("thrust")
	var low := INF
	while spear.call("is_busy"):
		await physics_frame
		await process_frame
		tip = _tip_at()
		low = minf(low, tip.y - bed)
	_check(low > -0.2, "a stab at the bed stops there (%.2f m)" % low)
	_check(not player.get("_swinging"), "the hands are free after it")


func _tip_at() -> Vector3:
	return (spear.get("spear") as Node3D).global_transform * Vector3(0, 0, -float(spear.call("_front")))


# --- judging depth --------------------------------------------------------------------------------

## A fish's shadow lies on the bed right under it, fainter the higher it swims; the ring's on the
## water under the crosshair, and gone under the water.
func _depth_cues() -> void:
	await _stand(Vector3(CENTER.x - 5.7, 0, CENTER.y))
	var shadows: Node = null
	for c in spear.get_children():
		if c is Node3D and c.get("_decals") != null:
			shadows = c
	var alphas := []
	for up: float in [0.12, 0.6]:
		var x := CENTER.x - 3.6
		var bed := SURFACE - float(pond.call("depth_here", Vector3(x, 0, CENTER.y)))
		var f := await _still_perch(Vector3(x, bed + up, CENTER.y))
		await _aim_at(f.global_position)
		await _settle(20)
		var mine: Decal = null
		for d: Decal in shadows.get("_decals"):
			if d.visible and Vector2(d.global_position.x - x, d.global_position.z - CENTER.y).length() < 0.05:
				mine = d
		_check(mine != null and absf(mine.global_position.y - bed) < 0.05, "a fish %.1f m up has its shadow on the bed" % up)
		if mine:
			alphas.append(mine.modulate.a)
			_check(mine.global_position.y + mine.size.y / 2.0 <= f.global_position.y + 0.01, "...and isn't in it itself")
	_check(alphas.size() == 2 and alphas[1] < alphas[0], "fainter the higher it swims (%s)" % [alphas])
	var ring: Node3D = spear.get("_ring")
	var eye: Vector3 = player.get("camera").global_position
	var on_line: Vector3 = (ring.global_position - eye).normalized()
	_check(ring.visible and on_line.dot(-player.get("camera").global_basis.z) > 0.9995, "the ring's on the water under the crosshair")
	_look(0.3)
	await _settle(5)
	_check(not ring.visible, "looking up there's no ring")


var _look_us := 0.0  # the dearest look ahead down a throw (µs)


# --- the throw ----------------------------------------------------------------------------------

enum S { IDLE, WINDUP, DRAW, STAB, HOLD, FLY, STUCK, RETURN, CAUGHT, LAND, LIFT, RECOVER }


## Holds the button till it's drawn back (or for `hold` s), then lets go. The fish that glinted.
func _hold_and_throw(hold := 1.0) -> Node3D:
	while player.get("_swinging"):
		await physics_frame
	Input.action_press("gather")
	await _settle(int(hold * 60.0))
	var glint: Node3D = spear.get("fish_target") if is_instance_valid(spear.get("fish_target")) else null
	if spear.get("state") == S.DRAW:
		var t0 := Time.get_ticks_usec()
		for i in 20:
			spear.call("_fish_in_flight")
		_look_us = maxf(_look_us, (Time.get_ticks_usec() - t0) / 20.0)
	Input.action_release("gather")
	await _settle(2)
	return glint


func _until(states: Array, most := 240) -> int:
	for i in most:
		if spear.get("state") in states:
			return i
		await physics_frame
	return -1


func _throws() -> void:
	root.get_node("Tools").call("set_tier", &"spear", 0)
	var at := Vector3(CENTER.x + 8.9, 0, CENTER.y)
	await _stand(at)
	var agreed := 0
	var took := 0
	var n := 0
	var fair := 0
	for out: float in [2.5, 4.0, 5.5, 6.6, 9.0, 11.0]:
		for deep: float in [0.15, 0.6, 1.8]:
			var p := Vector3(at.x - out, SURFACE - deep, at.z)
			if p.y < SURFACE - float(pond.call("depth_here", p)) + 0.1:
				continue
			var f := await _still_perch(p)
			await _aim_at(p)
			n += 1
			var eye: Vector3 = player.get("camera").global_position
			var glint := await _hold_and_throw()
			await _until([S.CAUGHT, S.STUCK, S.RETURN, S.RECOVER, S.IDLE])
			var caught := _gone(f)
			agreed += int((glint == f) == caught)
			took += int(caught)
			var under_for := deep / maxf(-(p - eye).normalized().y, 0.01)
			var should := eye.distance_to(p) < 7.8 and deep < 1.4 and under_for < 3.2
			var edge := absf(eye.distance_to(p) - 8.0) < 0.3 or absf(deep - 1.5) < 0.2 or absf(under_for - 3.4) < 0.3
			fair += int(edge or caught == should)
			if (glint == f) != caught or (not edge and caught != should):
				print("       %.1f m out, %.2f deep, %.2f m off, %.2f m of water: glint %s, caught %s" % [out, deep, eye.distance_to(p), under_for, glint == f, caught])
			Input.action_press("gather")
			await _until([S.LIFT, S.RECOVER, S.IDLE], 400)
			Input.action_release("gather")
			await _until([S.IDLE])
	_check(agreed == n and n >= 12, "a drawn throw glints exactly the fish it takes (%d of %d)" % [agreed, n])
	_check(fair == n, "taken within 8 m and 1.5 m down, and no further (%d of %d)" % [fair, n])
	_check(took >= 4 and took < n, "some in range, some not (%d taken)" % took)


func _reeling() -> void:
	var at := Vector3(CENTER.x + 8.9, 0, CENTER.y)
	await _stand(at)
	var inv := root.get_node("Inventory")
	var p := Vector3(at.x - 4.5, SURFACE - 0.4, at.z)
	var f := await _still_perch(p)
	f.set("size", 0.1)
	await _aim_at(p)
	var before: int = inv.call("count", &"perch")
	await _hold_and_throw()
	_check(await _until([S.CAUGHT]) >= 0 and _gone(f), "a thrown spear takes a fish 4.5 m out")
	await _settle(90)
	_check(spear.get("state") == S.CAUGHT and spear.get("_reeled") == 0.0, "not held, it waits on the cord")
	_check((spear.get("_cord") as Node3D).visible, "...the cord out to it")
	Input.action_press("gather")
	await _settle(25)
	Input.action_release("gather")
	var part: float = spear.get("_reeled")
	await _settle(60)
	_check(part > 0.05 and part < 1.0 and is_equal_approx(part, spear.get("_reeled")), "let go halfway, it stays there (%.2f)" % part)
	root.get_node("SaveGame").emit_signal("saving")
	_check(int(inv.call("count", &"perch")) > before, "the game saving, it's already yours")
	var given: int = inv.call("count", &"perch")
	Input.action_press("gather")
	var took := await _until([S.LIFT], 400)
	_check(took > 0 and took < 80, "held, it comes in (%.2f s more)" % (took / 60.0))
	await _until([S.IDLE], 400)
	await _settle(40)
	_check(spear.get("state") == S.IDLE, "still holding afterwards doesn't start another")
	_check(not player.get("_beat_queued") and not player.get("_swinging"), "...or a swing of some other tool")
	Input.action_release("gather")
	_check(int(inv.call("count", &"perch")) == given, "...and it's only counted once")
	_check(not (spear.get("_cord") as Node3D).visible and spear.get("_flier") == null, "the spear's back in your hands")

	# a heavy one takes longer
	root.get_node("Tools").call("set_tier", &"spear", 3)
	root.get_node("Skills").call("set_level", &"fishing", 40) if root.get_node("Skills").has_method("set_level") else null
	var salmon := _first_of(&"salmon")
	salmon.set("size", 1.0)
	salmon.global_position = p
	await _aim_at(p)
	for i in 6:  # (under its level it may dodge)
		await _hold_and_throw()
		if await _until([S.CAUGHT], 60) >= 0:
			break
		await _until([S.IDLE])
	if spear.get("state") == S.CAUGHT:
		_check(float(spear.get("_reel_for")) > 1.8, "a huge salmon is heavy (%.2f s)" % spear.get("_reel_for"))
		player.call("set_cutscene", true)
		await _settle(3)
		player.call("set_cutscene", false)
		_check(spear.get("state") == S.IDLE and not player.get("_swinging") and int(inv.call("count", &"salmon")) > 0,
			"a cutscene mid-haul: the spear's back, the fish is yours")
	root.get_node("Tools").call("set_tier", &"spear", 0)


func _throw_ends() -> void:
	_check(_look_us < 2000.0, "looking ahead down a throw is cheap (%.0f us a tick)" % _look_us)
	var at := Vector3(CENTER.x + 8.9, 0, CENTER.y)
	await _stand(at)
	await _still_perch(Vector3(CENTER.x + 3.0, SURFACE - 2.0, CENTER.y + 4.0))
	await _aim_at(Vector3(at.x - 4.0, SURFACE - 0.3, at.z))
	await _hold_and_throw(0.35)
	_check(spear.get("state") == S.RECOVER or spear.get("state") == S.IDLE, "let go too early: lowered, not thrown")
	await _until([S.IDLE])
	await _hold_and_throw(0.08)
	_check(await _until([S.STAB], 40) >= 0, "a quick click stabs")
	await _until([S.IDLE])
	await _hold_and_throw()
	_check(await _until([S.STUCK]) >= 0, "a miss stops out there")
	var back := await _until([S.RECOVER, S.IDLE])
	_check(back > 0 and back < 60, "...and comes back by itself (%.2f s)" % (back / 60.0))
	await _until([S.IDLE])
	_check((spear.get("spear") as Node3D).find_child("Tip", true, false).visible, "...into your hands")

	# under the water
	var mid := Vector3(CENTER.x + 0.6, SURFACE - 0.55, CENTER.y)  # (near the top: the bowl's sides are close)
	for far: float in [3.6, 5.0]:
		var f := await _still_perch(mid + Vector3(-far, 0, 0))
		player.call("teleport", mid - Vector3.UP * 1.6, f.global_position)
		player.set("breath", 1.0)
		await _aim_at(f.global_position)
		await _hold_and_throw()
		await _until([S.CAUGHT, S.STUCK, S.RETURN])
		_check(_gone(f) == (far < 4.0), "under water a stick thrown at a fish %.1f m off %s" % [far, "takes it" if far < 4.0 else "falls short"])
		Input.action_press("gather")
		await _until([S.LIFT, S.RECOVER, S.IDLE], 400)
		Input.action_release("gather")
		await _until([S.IDLE])


## A haul that's cut short: up for air with a fish on the cord, taken far away, a throw on dry land.
func _cut_short() -> void:
	root.get_node("Tools").call("set_tier", &"spear", 0)
	var inv := root.get_node("Inventory")
	var mid := Vector3(CENTER.x + 0.6, SURFACE - 0.55, CENTER.y)
	var f := await _still_perch(mid + Vector3(-3.4, 0, 0))
	player.call("teleport", mid - Vector3.UP * 1.6, f.global_position)
	player.set("breath", 1.0)
	await _aim_at(f.global_position)
	await _hold_and_throw()
	_check(await _until([S.CAUGHT]) >= 0, "a fish on the cord under water")
	player.global_position.y += 0.9  # up to the surface
	player.velocity = Vector3.ZERO
	await _settle(30)
	_check(not player.get("head_under") and spear.get("state") == S.CAUGHT, "...still on it once you're up for air")
	Input.action_press("gather")
	_check(await _until([S.LIFT], 400) >= 0, "...and it comes in from there")
	Input.action_release("gather")
	await _until([S.IDLE], 400)

	var at := Vector3(CENTER.x + 8.9, 0, CENTER.y)
	await _stand(at)
	var p := Vector3(at.x - 4.5, SURFACE - 0.4, at.z)
	await _still_perch(p)
	await _aim_at(p)
	var had: int = inv.call("count", &"perch")
	await _hold_and_throw()
	await _until([S.CAUGHT])
	player.global_position += Vector3(80, 5, 0)
	await _settle(4)
	_check(spear.get("state") == S.IDLE and not player.get("_swinging") and int(inv.call("count", &"perch")) > had,
		"taken far away mid-haul: the fish is yours, the spear's back")
	await _stand(at)


# --- the spearman's talents -----------------------------------------------------------------------

func _talents() -> void:
	var talents: RefCounted = root.get_node("Skills").get("talents")
	(talents.get("picks") as Dictionary).clear()
	var at := Vector3(CENTER.x + 8.9, 0, CENTER.y)
	var p := Vector3(at.x - 4.5, SURFACE - 0.4, at.z)

	# Skewer: three in a line, one without it
	for with_it: bool in [false, true]:
		_pick(30, &"skewer" if with_it else &"")
		await _stand(at)
		var line: Array[Node3D] = [await _still_perch(p)]
		var way: Vector3 = (p - player.get("camera").global_position).normalized()
		for i in 2:
			var f := _take_perch(line)
			f.global_position = p + way * 0.22 * (i + 1)
			line.append(f)
		await _aim_at(p)
		await _hold_and_throw()
		await _until([S.CAUGHT, S.STUCK, S.RETURN])
		var n := line.filter(func(f: Variant) -> bool: return _gone(f)).size()
		_check(n == (3 if with_it else 1), "a throw at three in a line takes %d %s Skewer" % [n, "with" if with_it else "without"])
		Input.action_press("gather")
		await _until([S.LIFT, S.RECOVER, S.IDLE], 400)
		Input.action_release("gather")
		await _until([S.IDLE])

	# Still water: near fish at half pace while it's drawn, and back after
	_pick(40, &"still_water")
	var school: GDScript = load("res://scripts/fish_school.gd")
	await _aim_at(p)
	Input.action_press("gather")
	await _settle(80)
	_check(is_equal_approx(school.get("still_pace"), 0.5), "Still water: the fish slow down as you hold a throw")
	Input.action_release("gather")
	await _until([S.IDLE])
	await _settle(60)
	_check(school.get("still_pace") == 1.0, "...and not after")

	# Quiet wading
	var perch := _take_perch()
	for quiet: bool in [false, true]:
		_pick(10, &"quiet_wading" if quiet else &"")
		await _stand(Vector3(CENTER.x - 5.0, 0, CENTER.y))
		perch.global_position = player.global_position + Vector3(0.4, 0.3, 0)
		perch.set("state", 0)
		player.get_node("Footsteps").call("_play", 0.0, 1.0, 1.0)
		_check((int(perch.get("state")) == 0) == quiet, "a step in the water %s them%s" % ["doesn't scatter" if quiet else "scatters", " (Quiet wading)" if quiet else ""])

	# Follow-through: a click after the catch stabs again
	for follow: bool in [false, true]:
		_pick(20, &"follow_through" if follow else &"")
		await _stand(Vector3(CENTER.x - 5.7, 0, CENTER.y))
		var here := Vector3(CENTER.x - 4.2, SURFACE - 0.25, CENTER.y)
		var a := await _still_perch(here)
		await _aim_at(here)
		spear.call("thrust")
		await _until([S.HOLD])
		if not _gone(a):
			print("       state %s, fish %s, eye %s, tip %s, touched %s, target %s" % [spear.get("state"), a.global_position, player.get("camera").global_position, spear.get("_tip"), spear.get("_touched"), spear.get("fish_target")])
		_check_quiet(_gone(a), "the first stab takes one")
		var b := _take_perch([a])
		b.global_position = here + Vector3(0, 0, 0.12)
		await _settle(2)
		Input.action_press("gather")
		await _settle(12)
		Input.action_release("gather")
		_check(_gone(b) == follow, "a second click %s" % ["is a second stab (Follow-through)" if follow else "does nothing without the talent"])
		await _until([S.IDLE])
	_pick(0, &"")
	var old := {"picks": {"fishing": {"40": "spear_throw"}}}
	talents.call("from_dict", old)
	_check(talents.call("has", &"still_water"), "an old save's Spear throw is Still water now")
	_pick(0, &"")


## Just this fishing talent ("" for none).
func _pick(milestone: int, id: StringName) -> void:
	var picks: Dictionary = root.get_node("Skills").get("talents").get("picks")
	picks.clear()
	if id != &"":
		picks[&"fishing"] = {milestone: id}


# --- helpers ------------------------------------------------------------------------------------

func _schools() -> Array:
	return get_nodes_in_group("fish_school")


## Puts you on the ground at `at` (its height is found), the ground there loaded.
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


## Every school holds still: the fish stay where they're put.
func _still_schools() -> void:
	pond.get_node("Fish").set_process(false)  # (no fresh school in place of one that's been speared out)
	for s in _schools():
		s.set_physics_process(false)
		for f: Node3D in s.get("fish"):
			f.global_position = Vector3(CENTER.x + 3.0, SURFACE - 2.0, CENTER.y + 4.0)  # (out of the way)
	await _settle(2)


func _first_of(id: StringName) -> Node3D:
	for s in _schools():
		if s.get("species").id == id and not (s.get("fish") as Array).is_empty():
			return s.get("fish")[0]
	return null


func _take_perch(but := []) -> Node3D:
	for s in _schools():
		if s.get("species").id != &"perch":
			continue
		for f: Node3D in s.get("fish"):
			if not but.has(f):
				return f
		var fresh: Node3D = s.call("_spawn_fish", Vector3(CENTER.x + 3.0, SURFACE - 2.0, CENTER.y))
		return fresh
	return null


## A perch held at `at`, side on to you, calm; the others out of the way.
func _still_perch(at: Vector3) -> Node3D:
	for s in _schools():
		for o: Node3D in s.get("fish"):
			o.global_position = Vector3(CENTER.x + 3.0, SURFACE - 2.0, CENTER.y + 4.0)
	var f := _take_perch()
	f.global_transform = Transform3D(Basis.IDENTITY, at)
	f.set("state", 0)
	await _settle(3)
	return f


func _look(pitch: float) -> void:
	player.set("_pitch", pitch)


func _aim_at(p: Vector3) -> void:
	for i in 12:
		var eye: Vector3 = player.get("camera").global_position
		var d := p - eye
		player.rotation.y = atan2(-d.x, -d.z)
		_look(atan2(d.y, Vector2(d.x, d.z).length()))
		await physics_frame
		await process_frame


func _stab(f: Variant) -> bool:
	while player.get("_swinging"):
		await physics_frame
	spear.call("thrust")
	await physics_frame
	while spear.call("is_busy"):
		await physics_frame
	return _gone(f)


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
