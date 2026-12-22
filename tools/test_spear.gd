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
