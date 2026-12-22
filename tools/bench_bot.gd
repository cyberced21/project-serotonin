extends RefCounted
## A bot that plays like a skilled player, for the benches (tools/fishing_bench.gd,
## tools/talent_bench.gd). It holds the real input actions and looks the real way; only walking
## between spots is a teleport, charged as game time at walking speed so it costs what a walk would.
##
##   fishing: the rod casts on the sweet spot and pulls a quarter second after the take; the spear
##            wades (crouched, the real wading noise) into reach of the nearest fish and stabs, or
##            throws from the bank when one glints and hauls it in.
##   gathering: stands at a tree, rock or sheaf and holds the swing, aiming where a skilled player
##            would: into the notch's mouth (a clean cut), at the nearest crack tip.
##
## Time is the game's own (the physics steps' deltas added up), run `speed` times faster.
## (Untyped on purpose: an -s script can't name the game's classes that use autoloads.)

# RodFishing.State / FishingLure.Bite / LandedFish.Phase, as ints
const WAITING := 3
const YANK := 5
const TAKE := 4
const FLY := 0
## Seconds from the take to the click: about a person's reaction.
const REACTION := 0.25
## ... and from one catch to picking out the next fish to spear.
const LOOK := 1.0
## How far from a node's centre the gatherer stands (m; the swing reaches 2.4 from the eye).
const STAND_OFF := 1.5
## How deep the fisher stands for a cast or a throw (m), and how far from the school at most.
const WADE := 0.5
const FISH_FROM := 8.0
## Give up on a node after this long (game s): stuck, or out of reach.
const NODE_TIMEOUT := 40.0

var tree: SceneTree
## Gather only nodes of this tool tier (-1: any); an old-growth tree you can see always counts.
var only_tier := -1
var player
var speed := 3.0
var verbose := false
var clock := 0.0  # game seconds since start_clock(), walks charged included
var _timer: Node
var _clock0 := 0.0
var _charged := 0.0  # game seconds charged for walks the bot skipped (charge())
var _held := {}


func _init(scene_tree: SceneTree) -> void:
	tree = scene_tree
	mute()


## Silences the game (the master bus) unless `--sound=1`: benches run for minutes, sped up.
## start_clock() mutes again, as the settings can unmute it when they're applied.
func mute() -> void:
	if not "--sound=1" in OS.get_cmdline_user_args():
		AudioServer.set_bus_mute(0, true)


## Starts the game clock in the current scene, with `player` the scene's player.
func start_clock() -> void:
	mute()
	player = tree.get_first_node_in_group("player")
	_timer = Node.new()
	var counter := GDScript.new()
	counter.source_code = "extends Node
var t := 0.0
func _physics_process(d: float) -> void:
	t += d
"
	counter.reload()
	_timer.set_script(counter)
	_timer.process_mode = Node.PROCESS_MODE_ALWAYS
	tree.current_scene.add_child(_timer)
	await tree.physics_frame
	_clock0 = _timer.get("t")
	_charged = 0.0
	clock = 0.0


## Counts `seconds` of game time the bot didn't really play (a walk it skipped by teleporting).
## (The fishing bench used to add these to its clock, where the next steps swallowed them.)
func charge(seconds: float) -> void:
	_charged += seconds
	clock += seconds


# --- gathering ----------------------------------------------------------------------------------

## The nearest node of `skill` you can gather at your level and tools, or null. An old-growth
## tree you can see (the talent) is worth a walk: it counts as a quarter as far.
func nearest_node(skill: StringName):
	var best = null
	var best_d := INF
	for n in tree.get_nodes_in_group("gatherable"):
		if n.get("skill") != skill or not n.call("is_available") or not n.call("can_gather") or n.call("is_under_levelled"):
			continue
		var ancient: bool = skill == &"woodcutting" and n.call("_old_growth_active")
		if only_tier >= 0 and int(n.get("tool_tier")) != only_tier and not ancient:
			continue
		var d := flat(n.global_position, player.global_position)
		if ancient:
			d *= 0.25
		if d < best_d:
			best_d = d
			best = n
	return best


## Walks to the nearest node of `skill` and works it until it's gone (or NODE_TIMEOUT). With
## woodcutting talents it plays them as a player would: Power swing charges every swing, Back cut
## walks round to the far side once the notch is started.
func gather_try(skill: StringName) -> void:
	var node = nearest_node(skill)
	if node == null:
		why("gather: no %s node left" % skill)
		await wait_game(2.0)
		return
	await _stand_by(node)
	var talents = tree.root.get_node("Skills").get("talents")
	var power: bool = skill == &"woodcutting" and talents.call("has", &"power_swing")
	var back: bool = skill == &"woodcutting" and talents.call("has", &"back_cut")
	var went_round := false
	var t := 0.0
	while t < NODE_TIMEOUT and is_instance_valid(node) and node.call("is_available"):
		var c0 := clock
		if back and not went_round and int(node.get("_bites")) >= 3:
			went_round = true
			await _stand_by(node, true)
		look_at(_aim_point(node))
		if power:
			await _power_swing(node)
		else:
			set_held("gather", true)
			await step()
		t += clock - c0
	set_held("gather", false)
	if t >= NODE_TIMEOUT:
		why("gather: gave up on %s" % node.name)
	await wait_game(1.0)  # the drops land and fly over


## Power swing: hold until it's fully charged (tracking the aim), let go, wait out the swing.
func _power_swing(node) -> void:
	press("gather")
	var held := 0.0
	while held < float(player.get("power_charge_time")) + 0.1 and is_instance_valid(node) and node.call("is_available"):
		look_at(_aim_point(node))
		var c0 := clock
		await step()
		held += clock - c0
	release("gather")
	await step()
	while player.get("_swinging"):
		if is_instance_valid(node):
			look_at(_aim_point(node))
		await step()


## Where a skilled player aims at `node` for this swing.
func _aim_point(node) -> Vector3:
	var eye: Vector3 = player.camera.global_position
	var center: Vector3 = node.global_position
	match node.get("skill"):
		&"woodcutting":
			var knot = node.get("_knot")
			if knot != null and knot.visible:  # Heartwood's knot: hit it
				return knot.global_position
			var trunk = node.get("_trunk")
			var carve = node.get("_carve")
			if trunk != null and carve != null and carve.call("is_started"):
				# into the notch's mouth from this side, as ResourceNode._is_clean_cut checks
				var dir: Vector3 = trunk.global_transform.affine_inverse().basis * (eye - trunk.global_position)
				dir.y = 0.0
				var deep: float = carve.call("depth_toward", dir)
				return trunk.global_transform * (carve.call("bite_point", dir) + dir.normalized() * deep * 0.5)
			var base: Vector3 = trunk.global_position if trunk != null else center
			return Vector3(base.x, eye.y - 0.35, base.z)
		&"mining":
			var best := Vector3.INF
			for p in node.call("crack_tips"):
				if best == Vector3.INF or p.distance_to(eye) < best.distance_to(eye):
					best = p
			if best != Vector3.INF:
				return best
			return center + Vector3.UP * float(node.get("popup_height")) * 0.4
	return center + Vector3.UP * 0.4  # a sheaf


## Teleports to STAND_OFF from `node` on the side you're coming from (or the far side, for a back
## cut), charging the walk.
func _stand_by(node, far_side := false) -> void:
	var c: Vector3 = node.global_position
	var from := Vector3(player.global_position.x - c.x, 0, player.global_position.z - c.z)
	if from.length() < 0.1:
		from = Vector3.FORWARD
	if far_side:
		from = -from
	var at := c + from.normalized() * STAND_OFF
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 30.0, at + Vector3.DOWN * 30.0, 1)
	q.exclude = [player.get_rid()]
	var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(q)
	if hit:
		at = hit["position"] + Vector3.UP * 0.1
	charge(flat(at, player.global_position) / player.get("walk_speed"))
	player.call("teleport", at, c)
	await wait_game(0.3)


# --- the rod ------------------------------------------------------------------------------------

## Fish landed with the rod, and how many were Big or Huge.
var catches := 0
var big_catches := 0


func rod_try(water) -> void:
	var rod = player.get_node("RodFishing")
	var school = nearest_school(water, "rod")
	if school == null:
		await wait_game(2.0)
		return
	await stand_on_shore(water, school, true)
	# cast a little short of the school (right on top of it spooks it)
	var c: Vector3 = center(school)
	var me: Vector3 = player.global_position
	var to := Vector3(c.x - me.x, 0, c.z - me.z)
	var aim := c - to.normalized() * 1.5 if to.length() > 3.5 else c
	look_at(Vector3(aim.x, water.surface_height, aim.z))
	await wait_game(0.2)
	if not rod.call("can_cast"):
		why("rod: can't cast at %s from %s (state %d)" % [aim, player.global_position, rod.get("state")])
		await wait_game(1.0)
		return
	press("gather")
	for k in 30:  # the back-cast starts on the player's next physics frame
		if rod.get("state") == 1:
			break
		await step()
	var sweet: float = rod.call("_sweet_time")  # (a power cast's is later)
	while rod.get("state") == 1 and rod.get("_t") < sweet - 1.5 / 60.0:
		await step()
	release("gather")
	await wait_game(1.2)
	if rod.get("state") != WAITING:
		why("rod: not floating after the cast (state %d)" % rod.get("state"))
		return
	var lure = rod.get("lure")
	var waited := 0.0
	while waited < 30.0 and is_instance_valid(lure) and rod.get("state") == WAITING:
		if lure.get("bite") == TAKE:
			await wait_game(REACTION)
			await tap("gather")
			break
		var c0 := clock
		await step()
		waited += clock - c0
	await wait_game(0.15)
	if rod.get("state") == YANK:
		catches += 1
		big_catches += int(rod.get("_catch_size") != "")
		var caught = rod.get("caught")
		while is_instance_valid(caught) and caught.get("phase") == FLY:
			await step()
		if is_instance_valid(caught):
			await wait_game(0.5)
			await walk_to(caught.global_position, 1.2, false)
			var t := 0.0
			while is_instance_valid(caught) and t < 3.0:
				var c0 := clock
				await step()
				t += clock - c0
	elif rod.get("state") == WAITING:  # nothing took it: reel in
		await tap("gather")
	while rod.get("state") != 0:
		await step()


## On the bank nearest `school`, within casting reach of it (the walk there is charged as game
## time at walking speed, if `charge`).
func stand_on_shore(water, school, charge: bool) -> void:
	if school == null:
		return
	var c: Vector3 = center(school)
	var best := Vector3.INF
	for k in 16:
		var dir := Vector3(sin(k * TAU / 16.0), 0, cos(k * TAU / 16.0))
		for s in 120:
			var p := c + dir * (s * 0.25)
			if water.call("depth_here", p) <= WADE:
				var at := p + dir * 0.4
				if best == Vector3.INF or flat(at, player.global_position) < flat(best, player.global_position):
					if flat(at, c) < FISH_FROM:
						best = at
				break
	if best == Vector3.INF:
		return
	var q := PhysicsRayQueryParameters3D.create(best + Vector3.UP * 30.0, best + Vector3.DOWN * 30.0, 1)
	q.exclude = [player.get_rid()]
	var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():  # (voxel ground only takes shape around the player: go there, and wait for it)
		player.call("teleport", best + Vector3.UP * 2.0, c)
		for i in 100:
			await wait_real(0.05)
			player.velocity = Vector3.ZERO
			player.global_position = best + Vector3.UP * 2.0
			await tree.physics_frame
			hit = player.get_world_3d().direct_space_state.intersect_ray(q)
			if hit:
				break
	if hit:
		best = hit["position"] + Vector3.UP * 0.1
	if charge and flat(best, player.global_position) > 1.5:
		charge(flat(best, player.global_position) / player.get("walk_speed"))
	if flat(best, player.global_position) > 0.5:
		player.call("teleport", best, c)
		await wait_game(0.3)


# --- the spear ----------------------------------------------------------------------------------

## SpearFishing.State, as ints
const DRAW := 2
const FLY_OUT := 5
const CAUGHT := 8
const LIFT := 10


## Wade over, crouched, until the point reaches one, and stab it.
func stab_try(water) -> void:
	var spear = player.get("spearfishing")
	var reach: float = spear.call("stab_reach")
	await wait_game(LOOK)
	if player.get("swimming"):  # (chased one out too deep: back to the shallows)
		await stand_on_shore(water, nearest_school(water, "spear"), true)
	var f = nearest_fish(water, reach * 0.85, true)  # (the stab comes in at a slant)
	if f == null:
		await wait_game(2.0)
		return
	if not await walk_to(f.global_position, 1.7, true, f):
		why("stab: couldn't wade to it")
		await wait_game(0.5)
		return
	# aim at it and stab (a skilled player tracks it through the wind-up)
	var t := 0.0
	while t < 2.5 and is_instance_valid(f):
		look_at(f.global_position)
		if spear.get("fish_target") != null and not player.get("_swinging"):
			press("gather")
			await step()
			await step()
			release("gather")
			while player.get("_swinging"):
				if is_instance_valid(f):
					look_at(f.global_position)
				await step()
			return
		var c0 := clock
		await step()
		t += clock - c0
	if is_instance_valid(f):
		why("stab: no glint (the %s %.1f m from the eye, %.1f deep of %.1f, stab reaches %.1f; ground %.2f along; busy %s, water %s, you're %.2f deep, swimming %s)" % [
			f.species.id, player.camera.global_position.distance_to(f.global_position), water.surface_height - f.global_position.y,
			water.call("depth_here", f.global_position), reach,
			spear.call("_ground_ahead", spear.call("_eye"), spear.call("_dir"), 8.0), player.get("_swinging"), spear.get("water"),
			water.call("depth_here", player.global_position), player.get("swimming")])


## From the bank: draw back, wait for a fish to glint, throw, and haul it in.
func throw_try(water) -> void:
	var spear = player.get("spearfishing")
	var school = nearest_school(water, "spear")
	if school == null:
		await wait_game(2.0)
		return
	var far: float = spear.call("throw_range") - 1.0
	await wait_game(LOOK)
	if flat(center(school), player.global_position) > far:
		await stand_on_shore(water, school, true)
		if flat(center(school), player.global_position) > far:
			await walk_to(center(school), far * 0.8, true)
	var f = nearest_fish(water, 1.2)
	if f == null:
		await wait_game(2.0)
		return
	press("gather")
	var t := 0.0
	while t < 4.0:
		if not is_instance_valid(f) or flat(f.global_position, player.global_position) > far:
			f = nearest_fish(water, 1.2)
			if f == null:
				break
		look_at(f.global_position)
		if spear.get("state") == DRAW and spear.get("_drawn") >= 1.0 and spear.get("fish_target") != null:
			for i in int(REACTION * 60.0):  # (you see it glint, and let go, still following it)
				if is_instance_valid(f):
					look_at(f.global_position)
				await step()
			break
		var c0 := clock
		await step()
		t += clock - c0
	var glint = spear.get("fish_target")
	var at := Vector3.ZERO
	if glint != null:
		at = glint.global_position
	var st = spear.get("state")
	release("gather")
	await step()
	await step()
	var began: float = clock
	while spear.get("state") == FLY_OUT:
		await step()
	if glint == null and st == 0:
		why("throw: the press did nothing (can %s, busy %s, water %s, swimming %s, target %s, dig %s, state %s, cooldown %s, floor %s, equipped %s)" % [spear.call("can_thrust"),
			player.get("_swinging"), spear.get("water"), player.get("swimming"), player.get("_target"), player.get("_dig_rock"), player.get("_state"), player.get("_cooldown"), player.is_on_floor(), player.get("_equipped")])
	elif not is_instance_valid(glint) and spear.get("state") == CAUGHT:
		why("throw: caught")
	elif glint == null:
		var eye: Vector3 = player.camera.global_position
		why("throw: no glint, state %s; fish %s" % [st, "%.1f m off, %.2f deep, %.1f m of water on the way, ground %.1f" % [eye.distance_to(f.global_position),
			water.surface_height - f.global_position.y, (water.surface_height - f.global_position.y) / maxf(-spear.call("_dir").y, 0.01),
			spear.call("_ground_ahead", eye, spear.call("_dir"), 20.0)] if is_instance_valid(f) else "gone"])
	else:
		why("throw: at %.1f m, %s; %.2f s in the air; it moved %s" % [player.camera.global_position.distance_to(at),
			"caught" if spear.get("state") == CAUGHT else "missed", clock - began,
			"%.2f m, state %s" % [at.distance_to(glint.global_position), glint.get("state")] if is_instance_valid(glint) and not glint.is_queued_for_deletion() else "-"])
	t = 0.0
	while player.get("_swinging") and t < 12.0:
		set_held("gather", spear.get("state") == CAUGHT)
		var c0 := clock
		await step()
		t += clock - c0
	set_held("gather", false)
	await wait_game(0.2)


## The nearest fish your spear can take, by flat distance, no deeper than `deep` m
## (and, `wading`, where you can stand).
func nearest_fish(water, deep: float, wading := false):
	var best = null
	for s in schools(water):
		for f in s.fish:
			if f.lure != null or not f.call("tool_can_take", &"spear"):
				continue
			if water.surface_height - f.global_position.y > deep:
				continue
			if wading and water.call("depth_here", f.global_position) > 0.95:
				continue
			if best == null or flat(f.global_position, player.global_position) < flat(best.global_position, player.global_position):
				best = f
	return best


# --- the water ----------------------------------------------------------------------------------

## Waters with fish in them, biggest first.
func waters() -> Array:
	var out := []
	for w in tree.get_nodes_in_group("water"):
		if not schools(w).is_empty():
			out.append(w)
	out.sort_custom(func(a, b) -> bool:
		var sa: Vector3 = a.get_node("Volume").shape.size
		var sb: Vector3 = b.get_node("Volume").shape.size
		return sa.x * sa.z > sb.x * sb.z)
	return out


func schools(water) -> Array:
	var out := []
	for s in tree.get_nodes_in_group("fish_school"):
		if s.water == water:
			out.append(s)
	return out


## The water with the nearest school `tool` can fish now, wherever it is (or null).
func nearest_water(tool: String):
	var best = null
	var best_d := INF
	for w in waters():
		var s = nearest_school(w, tool, true)
		if s != null and w.call("depth_here", center(s)) > 0.0 and flat(center(s), player.global_position) < best_d:
			best = w
			best_d = flat(center(s), player.global_position)
	return best


## Whether there's a spot in the shallows to fish `school` from (see stand_on_shore).
func _near_shore(water, school) -> bool:
	var c: Vector3 = center(school)
	for k in 16:
		var dir := Vector3(sin(k * TAU / 16.0), 0, cos(k * TAU / 16.0))
		for s in 30:
			if water.call("depth_here", c + dir * (s * 0.25)) <= WADE:
				return true
	return false


## The nearest school with a fish `tool` can take, near enough the shore to fish.
func nearest_school(water, tool: String, quiet := false):
	var best = null
	for s in schools(water):
		if s.fish.is_empty() or not s.fish[0].call("tool_can_take", StringName(tool)) or not _near_shore(water, s):
			continue
		if best == null or flat(center(s), player.global_position) < flat(center(best), player.global_position):
			best = s
	if best == null and not quiet:
		why("no school in reach: %s" % [schools(water).map(func(s): return "%s x%d (%s, %.1f deep)" % [s.species.id, s.fish.size(),
			"near" if not s.fish.is_empty() and _near_shore(water, s) else "far", water.call("depth_here", center(s))])])
	return best


func center(school) -> Vector3:
	var c := Vector3.ZERO
	for f in school.fish:
		c += f.global_position
	return c / maxf(school.fish.size(), 1)


# --- moving and looking -------------------------------------------------------------------------

## Walks (really: held keys, the real speed and footsteps) until within `near` of `at` (or of
## `follow`, which moves). False if it couldn't get there in 20 s.
func walk_to(at: Vector3, near: float, crouch: bool, follow = null) -> bool:
	if crouch:
		set_held("crouch", true)
	var t := 0.0
	var ok := false
	while t < 20.0:
		if follow != null:
			if not is_instance_valid(follow):
				break
			at = follow.global_position
		if flat(at, player.global_position) <= near:
			ok = true
			break
		var d: Vector3 = at - player.global_position
		player.rotation.y = atan2(-d.x, -d.z)
		set_held("move_up", true)
		var c0 := clock
		await step()
		t += clock - c0
	set_held("move_up", false)
	set_held("crouch", false)
	await wait_game(0.1)
	return ok


func look_at(p: Vector3) -> void:
	var eye: Vector3 = player.camera.global_position
	var d := p - eye
	player.rotation.y = atan2(-d.x, -d.z)
	player.set("_pitch", atan2(d.y, Vector2(d.x, d.z).length()))


func why(s: String) -> void:
	if verbose:
		print("  [%.0f s] %s" % [clock, s])


func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# --- time and input -----------------------------------------------------------------------------

## One physics frame (the game runs `speed` times faster; a hit-stop slows it).
func step() -> void:
	if is_equal_approx(Engine.time_scale, 1.0):
		Engine.time_scale = speed
	await tree.physics_frame
	if is_instance_valid(_timer):
		clock = float(_timer.get("t")) - _clock0 + _charged


func wait_game(seconds: float) -> void:
	var until := clock + seconds
	while clock < until:
		await step()


func wait_real(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await tree.process_frame


func press(action: String) -> void:
	Input.action_press(action)
	_held[action] = true


func release(action: String) -> void:
	Input.action_release(action)
	_held.erase(action)


func set_held(action: String, on: bool) -> void:
	if on and not _held.has(action):
		press(action)
	elif not on and _held.has(action):
		release(action)


func tap(action: String) -> void:
	press(action)
	await step()
	await step()
	release(action)


func release_all() -> void:
	for a in _held.keys():
		Input.action_release(a)
	_held.clear()
