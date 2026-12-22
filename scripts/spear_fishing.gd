class_name SpearFishing
extends Node
## Spearfishing (plans/spear.md), as a part of the Player (child node). The spear is a real thing in
## the world: held under the main camera, covered and tinted by the water it dips into, and what its
## tip touches it takes. There are no reach numbers to guess at: the point slides out along the
## crosshair's line, so the crosshair is where it goes, as far as the spear and a lunge carry it.
##
## Aiming at water brings it out (the rod instead, if that's the tool you've chosen: Player).
##
## A quick click stabs: wind-up -> thrust, the tip swept through the water each physics tick, taking every
## fish it touches -> lifted out with them wriggling on it -> into the satchel. Fish glint when a stab
## now would touch them (the same sweep, asked ahead of time).
##
## Fish your spear's tier can't take: it glances off ("Needs Iron spear"). Under-levelled ones may
## dodge ("Fishing 20"). A miss splashes and scatters the fish near it.
##
## Hold instead and it's drawn back; let go once it is and it's thrown, always as hard: fast, nearly
## straight, out to throw_range() on its cord. Water stops it WATER_DEEP m down (or WATER_REACH m along, thrown low across it). It stops in the
## first fish: hold to reel it in hand over hand, heavier the bigger it is, and it can't be lost (let go
## and it waits). A miss sticks in the bed and comes back by itself. Let go too early: it's lowered.
##
## At rest the point hangs back from whatever's in front of it: the bed, a fish close by, a wall.
## Diving, it works the same with no surface to go in through.

enum State { IDLE, WINDUP, DRAW, STAB, HOLD, FLY, STUCK, RETURN, CAUGHT, LAND, LIFT, RECOVER }

const WORLD_MASK := 1
const SPEAR_HIT := preload("res://audio/fishing/spear_hit.tres")
const SPLASH := preload("res://audio/movement/splash.tres")
const FISH_SHADER := preload("res://shaders/fish.gdshader")
const PALETTE := preload("res://art/palette.png")
const COMBO_WORDS := {2: "Double!", 3: "Triple!", 4: "Quadruple!"}
const DODGE_COLOR := Color("ff8a7a")

## How far past the hand each tier's point is (m): the models' own length (make_tools.py, spear()).
const FRONT: Array[float] = [1.85, 2.02, 2.18, 2.35]
## ... and the butt this far behind it, where the cord's tied.
const BUTT := 0.45
## Where the hand holds it, off to the side of your eye and below (m).
const HAND := Vector2(0.23, -0.3)
## How far in front of the eye the hand is at rest (m).
const HAND_AHEAD := 0.24
## A stab's push past the resting point (m): the arms, and the lean of the lunge (part of it).
const PUSH := 0.75
const LEAN := 0.18
## How far the wind-up draws it back (m), and the nearest to the eye the point is ever held.
const DRAW_BACK := 0.3
const NEAREST := 0.8
## The nearest to the eye a fish can be stabbed (m).
const SWEEP_FROM := 0.45
## At rest the point stops this far short of the ground, and of a fish (m).
const CLEAR := 0.12
const CLEAR_FISH := 0.25
## How far off water still brings the spear out (m, along your aim).
const READY_RANGE := 14.0

## How far a throw goes on its cord (m from the eye), per tier: through the air, and under water.
const THROW_RANGE: Array[float] = [8.0, 9.3, 10.7, 12.0]
const UNDER_RANGE: Array[float] = [4.0, 4.7, 5.4, 6.0]
## How fast it leaves the hand (m/s), in the air and under water, and its slight drop (m/s²).
const THROW_SPEED := 22.0
const UNDER_SPEED := 11.0
const DROP := 1.2
## How deep it goes before the water's stopped it (m), and how far through the water at a slant
## (from a bank you look across it: a fish 0.5 m down can have 2-3 m of water on the way).
const WATER_DEEP := 1.5
const WATER_REACH := 3.4
## A thrown point counts as this much thicker than a stabbed one.
const THROW_WIDER := 1.6
## Held no longer than this (s), a press is a click: a stab.
const CLICK := 0.2
## Seconds between the pulls as you haul it in.
const PULL_EVERY := 0.36

## A Follow-through's point counts as this much thicker.
const FOLLOW_WIDER := 2.5
## Still water: the fish's pace, and the water's ripples (of the usual), with a throw drawn.
const STILL_PACE := 0.5
const STILL_RIPPLES := 0.25

## How wide the ring on the water is, 2.5 m off (m).
const RING := 0.2

## How thick the point counts as (m, radius).
@export var tip_radius := 0.06
## Extra XP per additional fish on the same stab (0.3 = +30% each).
@export var multi_xp_bonus := 0.3
## Every speared fish pays this much of its XP (tools/fishing_bench.gd, against RodFishing.catch_xp).
@export var catch_xp := 0.75

## A thrown catch pays this much more than the same fish stabbed.
@export var throw_bonus := 1.25
## How long a small fish and the heaviest one (HEAVY kg) take to reel in (s), held all the way.
@export var reel_time := Vector2(1.0, 2.5)
const HEAVY := 12.0
## Reeling is this much quicker every 10 Fishing levels.
@export var reel_per_10_levels := 0.06

@export_group("Throw timing")
@export var draw_time := 0.5
@export var stuck_time := 0.22
@export var return_time := 0.5

@export_group("Stab timing")
@export var windup_time := 0.12
@export var stab_time := 0.08
@export var hold_time := 0.14
@export var lift_time := 0.4
@export var recover_time := 0.2
@export var cooldown := 0.15

@onready var player: CharacterBody3D = get_parent()
## The spear in your hands, under the main camera: its hand at the origin, its point down -Z.
@onready var spear: Node3D = player.get_node("%Spear")

var state := State.IDLE
var water: WaterBody
## Where your aim goes into the water (INF under it, or with no water in front).
var water_point := Vector3.INF
## The fish a stab now would touch first, or null.
var fish_target: Fish
## Under the water: no surface to go in through.
var under := false

# the throw
var _clicked := false  # a stab, however long the button's down
var _drawn := 0.0  # 0 at rest .. 1 drawn right back
var _flier: Node3D  # the spear out in the world, its hand's place at the origin (as the held one)
var _cord: Cord
var _at := Vector3.ZERO  # its point
var _vel := Vector3.ZERO
var _in_water := 0.0  # m it's gone under the surface
var _flown := 0.0
var _threw_under := false
var _thrown := false  # this catch was thrown at
var _from_pose := Transform3D.IDENTITY
var _hit_at := Vector3.ZERO  # where the fish was speared
var _reeled := 0.0  # 0 there .. 1 at your feet
var _reel_for := 1.0  # s it takes
var _pull := 0.0
var _pulling := false
var _heading := Vector3.FORWARD
var _bubbles: CPUParticles3D

var _still := 0.0  # 0 .. 1 how far Still water has settled in
var _still_mat: ShaderMaterial
var _still_was: Variant  # its ripples before (null: the shader's own)
var _still_from := 0.22

var _ring: MeshInstance3D
var _t := 0.0  # time in the state
var _tip := 2.0  # how far down the crosshair's line the point is now (m from the eye)
var _tip_from := 2.0  # ... as the state began
var _tip_last := 2.0  # ... at the last tick (the sweep's start)
var _lean := 0.0
var _raise := 0.0  # 0 aimed .. 1 lifted, showing the catch
var _carry := 1.0  # 0 aimed .. 1 carried upright (no water in front)
var _followed := false  # this stab is a Follow-through
var _wet := false  # this stab has gone through the surface
var _stopped := false  # ... and hit the ground
var _touched: Array[Fish] = []
var _caught := 0
var _caught_xp := 0.0
var _miss_text := ""
var _entry := Vector3.ZERO
## The fish on the spear: {node, item, count, given}.
var _catch: Array[Dictionary] = []


func _ready() -> void:
	SaveGame.saving.connect(_give_all)
	add_child(FishShadows.new())
	_cord = Cord.new()
	add_child(_cord)
	_make_ring()


func _exit_tree() -> void:
	FishSchool.still_pace = 1.0
	if _still_mat:
		_still_mat.set_shader_parameter("ripple_strength", _still_was)
	_give_all()


# --- the player asks ------------------------------------------------------------------------

func is_busy() -> bool:
	return state != State.IDLE


func can_thrust() -> bool:
	return water != null and state == State.IDLE


## The button's gone down: a stab if it's let go quickly, a throw if it's held.
func press() -> void:
	if state != State.IDLE:
		return
	_clicked = false
	player._swinging = true
	_enter(State.WINDUP)


## A stab, as a quick click does it.
func thrust() -> void:
	press()
	_clicked = true


## How fast you walk while it's going on (of your usual pace).
func pace() -> float:
	return 0.3 if state in [State.STAB, State.HOLD] else 0.55


## How far the view closes in on a drawn throw (degrees).
func zoom() -> float:
	return _drawn * 5.0


## How far the crosshair's line a throw carries now (m).
func throw_range() -> float:
	var ranges := UNDER_RANGE if under else THROW_RANGE
	return ranges[clampi(Tools.tier(&"spear"), 0, ranges.size() - 1)]


func clear_target() -> void:
	water = null
	under = false
	water_point = Vector3.INF
	_set_fish_target(null)


## Called by the Player each physics frame when nothing else is targeted: water in front of you.
func update_target() -> void:
	clear_target()
	var from := _eye()
	var dir := _dir()
	if dir.y > -0.03:
		return  # looking level or up: can't hit the water
	var best := READY_RANGE
	for node in get_tree().get_nodes_in_group("water"):
		var wb := node as WaterBody
		var t := (wb.surface_height - from.y) / dir.y
		if t <= 0.0 or t > best:
			continue
		var p := from + dir * t
		if wb.depth_here(p) < 0.05 or _ground_ahead(from, dir, t) < t - 0.01:
			continue  # (dry, or the bank or a rock is in the way)
		best = t
		water = wb
		water_point = p
	if water:
		_set_fish_target(_first_fish())


## Called by the Player each physics frame while its head's under `wb`.
func update_under(wb: WaterBody) -> void:
	clear_target()
	water = wb
	under = true
	_set_fish_target(_first_fish())


## Gives up whatever's going on and puts the spear back in your hands, the catch in the satchel.
func reset() -> void:
	_give_all()
	_drop_catch()
	_end_flight()
	if state != State.IDLE:
		player._swinging = false
	state = State.IDLE
	_raise = 0.0
	_lean = 0.0
	_drawn = 0.0


# --- where the point goes -------------------------------------------------------------------

## The eye, before the lunge's lean moves it.
func _eye() -> Vector3:
	return player.camera.global_position + player.camera.global_basis.z * _lean


func _dir() -> Vector3:
	return -(player.camera as Camera3D).global_basis.z


func _front() -> float:
	return FRONT[clampi(Tools.tier(&"spear"), 0, FRONT.size() - 1)]


## Where the point rests (m from the eye) with nothing in the way.
func rest_reach() -> float:
	return sqrt(_front() * _front() - HAND.length_squared()) + HAND_AHEAD


## How far from the eye a stab carries the point (m).
func stab_reach() -> float:
	return rest_reach() + PUSH


func _radius() -> float:
	return tip_radius * (1.0 + Village.stat(&"strike_window")) \
		* (1.0 + Perks.bonus(&"fishing", &"hands"))  # the hut's sharper eyes, the level's quick hands


## How far along `dir` the ground, a rock or a wall is, `far` if it's further.
func _ground_ahead(from: Vector3, dir: Vector3, far: float) -> float:
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * far, WORLD_MASK, [player.get_rid()])
	var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
	return far if hit.is_empty() else from.distance_to(hit["position"])


## The fish a point `radius` thick touches going from `a` to `b`, nearest `a` first.
func _fish_between(a: Vector3, b: Vector3, radius: float) -> Array[Fish]:
	var capsule := CapsuleShape3D.new()
	capsule.radius = radius
	capsule.height = a.distance_to(b) + radius * 2.0
	var y := (b - a).normalized() if a.distance_squared_to(b) > 1e-8 else Vector3.UP
	var x := y.cross(Vector3.UP).normalized() if absf(y.y) < 0.99 else Vector3.RIGHT
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.transform = Transform3D(Basis(x, y, x.cross(y)), (a + b) / 2.0)
	query.collision_mask = Fish.FISH_LAYER
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var out: Array[Fish] = []
	for r in player.get_world_3d().direct_space_state.intersect_shape(query, 16):
		var f := (r["collider"] as Node).get_parent() as Fish
		if f and not f.is_queued_for_deletion() and not out.has(f):
			out.append(f)
	out.sort_custom(func(p: Fish, q: Fish) -> bool:
		return p.global_position.distance_squared_to(a) < q.global_position.distance_squared_to(a))
	return out


## The first fish a stab now would touch: its own sweep, asked ahead of time.
func _first_fish() -> Fish:
	var from := _eye()
	var dir := _dir()
	var far := _ground_ahead(from, dir, stab_reach())
	var fish := _fish_between(from + dir * SWEEP_FROM, from + dir * far, _radius())
	return fish[0] if not fish.is_empty() else null


func _set_fish_target(f: Fish) -> void:
	if f == fish_target:
		return
	if is_instance_valid(fish_target):
		fish_target.set_highlighted(false)
	fish_target = f
	if f:
		f.set_highlighted(true)


## Where the point hangs at rest: short of the ground, and of a fish right in front.
func _rest_tip() -> float:
	var from := _eye()
	var dir := _dir()
	var rest := minf(rest_reach(), _ground_ahead(from, dir, rest_reach() + CLEAR) - CLEAR)
	if is_instance_valid(fish_target):
		rest = minf(rest, (fish_target.global_position - from).dot(dir) - CLEAR_FISH)
	return maxf(rest, NEAREST)


# --- every tick -----------------------------------------------------------------------------

func _enter(s: State) -> void:
	state = s
	_t = 0.0
	_tip_from = _tip


func _held_down() -> bool:
	return Input.is_action_pressed("gather") and player._gather_mouse_ok()


## While it's busy the Player leaves the aiming to it.
func _aim() -> void:
	var was := water
	var was_under := under
	if player.head_under:
		var wb := WaterBody.surface_at(get_tree(), player.global_position)
		if wb:
			update_under(wb)
	else:
		update_target()
	if water == null:  # (glanced away: it's still that water)
		water = was
		under = was_under


func _physics_process(delta: float) -> void:
	if state == State.IDLE:
		if not player.cutscene:
			_tip = lerpf(_tip, _rest_tip(), 1.0 - exp(-14.0 * delta))
		return
	if player.cutscene:
		reset()
		return
	_t += delta
	match state:
		State.WINDUP:
			_tip = lerpf(_tip_from, maxf(_rest_tip() - DRAW_BACK, SWEEP_FROM), ease(clampf(_t / windup_time, 0.0, 1.0), 0.5))
			_aim()
			if _t >= windup_time and (_clicked or not _held_down()):
				_start_stab()
			elif _t >= CLICK:
				_play_at(load("res://audio/fishing/spear_draw.tres"), player.camera.global_position, 1.0, -4.0)
				_enter(State.DRAW)
		State.DRAW:
			_draw(delta)
		State.STAB:
			_stab(delta)
		State.HOLD:
			if _follow_through():
				return
			if _t >= hold_time:
				_enter(State.LIFT)
		State.FLY:
			_fly(delta)
		State.STUCK:
			if _t >= stuck_time:
				_from_pose = _flier.global_transform
				_enter(State.RETURN)
		State.RETURN:
			if _t >= return_time:
				_end_flight()
				_play_at(load("res://audio/fishing/jerk.tres"), player.camera.global_position, 0.8, -14.0)
				_enter(State.RECOVER)
		State.CAUGHT:
			_reel(delta)
		State.LAND:
			if _t >= 0.18:
				_take_in_hand()
		State.LIFT:
			if _follow_through():
				return
			_tip = lerpf(_tip_from, rest_reach(), ease(clampf(_t / (lift_time * 0.5), 0.0, 1.0), 0.4))
			if _t >= lift_time:
				_fling_to_inventory()
				_enter(State.RECOVER)
		State.RECOVER:
			_tip = lerpf(_tip_from, _rest_tip(), ease(clampf(_t / recover_time, 0.0, 1.0), 0.4))
			if _t >= recover_time:
				state = State.IDLE
				player._cooldown = cooldown
				player._swinging = false


## The spearman's Follow-through: a click right after a stab's catch is another stab, a wider one,
## the first fish still on the spear. Once a catch.
func _follow_through() -> bool:
	if _thrown or _followed or not Skills.talents.has(&"follow_through") \
			or not Input.is_action_just_pressed("gather") or not player._gather_mouse_ok():
		return false
	_aim()
	_start_stab()
	_followed = true
	return true


func _start_stab() -> void:
	_enter(State.STAB)
	_thrown = false
	_followed = false
	_tip_last = SWEEP_FROM  # (a fish by your feet, nearer than the drawn-back point, counts too)
	_touched.clear()
	_caught = 0
	_caught_xp = 0.0
	_miss_text = ""
	_wet = false
	_stopped = false
	if player.swing_sfx:
		player.audio.stream = player.swing_sfx
		player.audio.play()


## The thrust: the point runs out along your aim, and everything between where it was and where it
## is now has been touched.
func _stab(_delta: float) -> void:
	var from := _eye()
	var dir := _dir()
	var k := clampf(_t / stab_time, 0.0, 1.0)
	var want := lerpf(_tip_from, stab_reach(), ease(k, 1.6))
	var ground := _ground_ahead(from, dir, want)
	_stopped = ground < want - 0.001
	_tip = ground
	_go_wet(from, dir)
	for f in _fish_between(from + dir * _tip_last, from + dir * _tip, _radius() * (FOLLOW_WIDER if _followed else 1.0)):
		if not _touched.has(f):
			_touched.append(f)
			_touch(f)
	_tip_last = _tip
	if k >= 1.0 or _stopped:
		_end_stab()


## The point breaks the surface: the splash is where it does.
func _go_wet(from: Vector3, dir: Vector3) -> void:
	if _wet or water == null:
		return
	if under:
		_wet = true
		_entry = from + dir * _tip
		_splash(_entry, 0.7)
		return
	if (from + dir * _tip).y < water.surface_height and dir.y < 0.0:
		_wet = true
		_entry = from + dir * ((water.surface_height - from.y) / dir.y)
		_splash(_entry, 0.8)


## The point is in a fish: yours (true), unless the spear's too weak for it or it's quicker than you.
func _touch(f: Fish) -> bool:
	if not f.tool_can_take(&"spear"):
		_play_at(load("res://audio/fishing/jerk.tres"), f.global_position, 1.6, -2.0)
		_miss_text = f.needs_text(&"spear")
	elif randf() >= f.catch_chance():
		_miss_text = "%s %d" % [Skills.display_name(&"fishing"), f.species.required_level]
	else:
		_caught += 1
		_caught_xp += f.species.xp * f.xp_scale() * (1.5 if f.is_under_levelled() else 1.0)  # (reaching up pays)
		_put_on_spear(f)
		return true
	return false


func _end_stab() -> void:
	var tip := _eye() + _dir() * _tip
	if _caught > 0:
		FishPond.disturb(get_tree(), tip, 2.0)  # the rest of the school bolts
		_impact(_caught, _caught_xp, tip)
		_enter(State.HOLD)
		return
	if _wet:
		FishPond.disturb(get_tree(), tip, 2.0)  # the miss scatters everything nearby
	if _stopped:
		_play_at(load("res://audio/stone_hit.tres"), tip, 1.3, -14.0)
	if _miss_text != "":
		PopupText.spawn(player.get_parent(), (_entry if not under else tip) + Vector3.UP * 0.3, _miss_text, DODGE_COLOR, 5)
	_enter(State.RECOVER)


# --- the throw ------------------------------------------------------------------------------

## Held: it's drawn back, and once it is, let go to throw. Fish in the way of it glint.
func _draw(delta: float) -> void:
	_drawn = clampf(_t / draw_time, 0.0, 1.0)
	_tip = lerpf(_tip, maxf(_rest_tip() - DRAW_BACK - 0.35 * _drawn, NEAREST), 1.0 - exp(-14.0 * delta))
	_aim()
	if _drawn >= 1.0:
		_set_fish_target(_fish_in_flight())
	else:
		_set_fish_target(null)
	var free: bool = Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not player._gather_mouse_ok()
	if free or (player.swimming and not player.head_under):  # a menu, or up at the surface: lowered
		_enter(State.RECOVER)
	elif not _held_down():
		if _drawn >= 1.0:
			_throw()
		else:
			_enter(State.RECOVER)


## One step of a spear in flight: {at, vel, in_water, flown}, moved on by `delta` s.
func _step(s: Dictionary, delta: float, wb: WaterBody, from_under: bool, far: float) -> void:
	var at: Vector3 = s["at"]
	var vel: Vector3 = s["vel"]
	if from_under:  # the water drags on it all the way
		var left := clampf(1.0 - float(s["flown"]) / far, 0.0, 1.0)
		vel = vel.normalized() * maxf(UNDER_SPEED * sqrt(left), 1.5)
	elif wb and at.y < wb.surface_height and wb.depth_here(at) > 0.0:
		var left := 1.0 - _slowed(s)
		vel = vel.normalized() * maxf(THROW_SPEED * sqrt(left), 1.5)
		s["in_water"] = float(s["in_water"]) + vel.length() * delta
	else:
		vel += Vector3.DOWN * DROP * delta
	s["vel"] = vel
	s["at"] = at + vel * delta
	s["flown"] = float(s["flown"]) + vel.length() * delta


## Spent: at the end of its cord, or the water's stopped it.
func _spent(s: Dictionary, far: float) -> bool:
	return float(s["flown"]) >= far or _slowed(s) >= 1.0


## How much the water's taken out of a throw from above: 0 none .. 1 stopped.
func _slowed(s: Dictionary) -> float:
	if float(s["in_water"]) <= 0.0 or water == null:
		return 0.0
	return clampf(maxf(float(s["in_water"]) / WATER_REACH, (water.surface_height - (s["at"] as Vector3).y) / WATER_DEEP), 0.0, 1.0)


## How it leaves the hand now: from the drawn-back point, down the crosshair's line.
func _launch() -> Dictionary:
	return {"at": _eye() + _dir() * _tip, "vel": _dir() * (UNDER_SPEED if under else THROW_SPEED), "in_water": 0.0, "flown": _tip}


## The first fish a throw now would go through: its own flight, asked ahead of time, with each fish
## where it'll have swum to by then. (So the glint already leads a swimming one.)
func _fish_in_flight() -> Fish:
	var s := _launch()
	var far := throw_range()
	var a: Vector3 = s["at"]
	for i in 90:
		_step(s, 1.0 / 60.0, water, under, far)
		if i % 2 == 0 and not _spent(s, far):
			continue  # (looks along every other step: half the cost, the same path)
		var b: Vector3 = s["at"]
		var ground := _ground_ahead(a, (b - a).normalized(), a.distance_to(b))
		var stopped := ground < a.distance_to(b) - 0.001
		b = a + (b - a).normalized() * ground
		for f in _fish_between(a, b, _radius() * THROW_WIDER + 0.3):
			var swum := f.velocity * (i + 1) / 60.0
			if _fish_between(a - swum, b - swum, _radius() * THROW_WIDER).has(f):
				return f
		if stopped or _spent(s, far):
			return null
		a = b
	return null


func _throw() -> void:
	var s := _launch()
	_at = s["at"]
	_vel = s["vel"]
	_in_water = 0.0
	_flown = _tip
	_threw_under = under
	_thrown = true
	_touched.clear()
	_caught = 0
	_caught_xp = 0.0
	_miss_text = ""
	_wet = false
	_set_fish_target(null)
	_flier = Node3D.new()
	_flier.name = "ThrownSpear"
	_flier.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	for c in spear.get_children():
		var model := c.duplicate() as Node3D
		_flier.add_child(model)
		for h in model.find_children("Hand*", "MeshInstance3D", true, false):
			(h as Node3D).visible = false
	player.get_parent().add_child(_flier)
	_heading = _vel.normalized()
	_flier.global_transform = _pointing(_at, _heading)
	_flier.reset_physics_interpolation()
	_show_in_hand(false)
	if under:
		_bubbles = _make_bubbles()
	Sfx.play(load("res://audio/fishing/spear_throw.tres"), 1.0, -4.0)
	player.camera.kick(-0.5, 0.0, 0.0)
	_enter(State.FLY)


func _fly(delta: float) -> void:
	var far := throw_range() if _threw_under == under else (UNDER_RANGE if _threw_under else THROW_RANGE)[clampi(Tools.tier(&"spear"), 0, 3)]
	var s := {"at": _at, "vel": _vel, "in_water": _in_water, "flown": _flown}
	_step(s, delta, water, _threw_under, far)
	var a := _at
	var b: Vector3 = s["at"]
	var dir := (b - a).normalized()
	var ground := _ground_ahead(a, dir, a.distance_to(b))
	var stuck := ground < a.distance_to(b) - 0.001
	b = a + dir * ground
	_vel = s["vel"]
	_in_water = s["in_water"]
	_flown = s["flown"]
	if not _threw_under and not _wet and water and b.y < water.surface_height and water.depth_here(b) > 0.0:
		_wet = true
		var k := clampf(inverse_lerp(a.y, b.y, water.surface_height), 0.0, 1.0)
		_entry = a.lerp(b, k)
		_splash(_entry, 1.0)
	for f in _fish_between(a, b, _radius() * THROW_WIDER):
		if _touched.has(f):
			continue
		_touched.append(f)
		var at := f.global_position
		if _touch(f):
			_at = _nearest_on(a, b, at)
			if _caught >= _most_on_throw():
				_catch_thrown()
				return
		elif not f.tool_can_take(&"spear"):  # glanced off: that's as far as it goes
			b = _nearest_on(a, b, at)
			stuck = false
			_flown = INF
			break
	_at = b
	_heading = dir
	_flier.global_transform = _pointing(_at, _heading)
	if stuck or _spent({"at": _at, "in_water": _in_water, "flown": _flown}, far):
		if _caught > 0:
			_catch_thrown()
		else:
			_missed(stuck)


## How many fish a throw goes through before it stops.
func _most_on_throw() -> int:
	return 3 if Skills.talents.has(&"skewer") else 1


static func _nearest_on(a: Vector3, b: Vector3, p: Vector3) -> Vector3:
	return Geometry3D.get_closest_point_to_segment(p, a, b)


## A rock, a wall of stone or dug rock at `at`: a spear doesn't stick in that.
func _is_stone(at: Vector3, dir: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(at - dir * 0.3, at + dir * 0.3, WORLD_MASK, [player.get_rid()])
	var node := player.get_world_3d().direct_space_state.intersect_ray(query).get("collider") as ResourceNode
	return node != null and node.skill == &"mining"


## Nothing on it: stuck where it struck (a puff of silt off the bed), or stopped by the water.
func _missed(stuck: bool) -> void:
	var in_water: bool = _threw_under or _wet
	if in_water:
		FishPond.disturb(get_tree(), _at, 2.0)
	if _miss_text != "":
		PopupText.spawn(player.get_parent(), (_entry if _wet else _at) + Vector3.UP * 0.3, _miss_text, DODGE_COLOR, 7)
	if stuck:
		var stone := not in_water and _is_stone(_at, _heading)
		_play_at(load("res://audio/stone_hit.tres" if stone else "res://audio/fishing/spear_bed.tres"), _at, 1.1 if stone else 1.0, -6.0 if stone else -4.0)
		if in_water:
			_silt(_at)
		if stone:  # (bounces off: straight back)
			_from_pose = _flier.global_transform
			_enter(State.RETURN)
			return
		_flier.global_transform = _pointing(_at + _heading * 0.1, _heading)  # (buried a little)
	_enter(State.STUCK)


func _catch_thrown() -> void:
	_hit_at = _at
	_reeled = 0.0
	_pull = 0.0
	_flier.global_transform = _pointing(_at, _heading)
	var kg := 0.0
	for c in _catch:
		kg += c["kg"]
	_reel_for = lerpf(reel_time.x, reel_time.y, pow(clampf(kg / HEAVY, 0.0, 1.0), 0.6)) \
		/ (1.0 + reel_per_10_levels * floorf(Skills.level(&"fishing") / 10.0))
	FishPond.disturb(get_tree(), _at, 2.0)  # the rest of the school bolts
	_impact(_caught, _caught_xp * throw_bonus, _at)
	Sfx.play(load("res://audio/fishing/spear_cord.tres"), 1.0, -4.0)  # the cord snaps tight
	if not _threw_under and water:
		RodFishing.splash(player.get_parent(), Vector3(_at.x, water.surface_height, _at.z), 1.0)
		WaterRipple.spawn(water, Vector3(_at.x, water.surface_height, _at.z), 2.8, 1.2)
	player.camera.kick(-0.8, 0.0, 0.0)
	_enter(State.CAUGHT)


## A fish on the cord: hold to haul it in hand over hand. Let go and it waits there, thrashing.
func _reel(delta: float) -> void:
	var held := _held_down()
	var to_go := _at.distance_to(player.camera.global_position)
	if to_go > 60.0:  # you've been taken elsewhere: it's in the satchel
		reset()
		return
	_pulling = held or to_go > THROW_RANGE.back() * 1.5  # (walked off with it: it comes along)
	if _pulling:
		_pull += delta
		var stroke := fposmod(_pull, PULL_EVERY) / PULL_EVERY
		if fposmod(_pull - delta, PULL_EVERY) > fposmod(_pull, PULL_EVERY) or _pull <= delta:
			_haul()
		_reeled = minf(_reeled + delta / _reel_for * (0.35 + 1.3 * sin(stroke * PI) * PI / 4.0), 1.0)
	var end := _reel_end()
	var p := _hit_at.lerp(end, _reeled)
	if not player.head_under:  # up to the surface first, then along it, and up over the bank
		if water:
			p.y = lerpf(_hit_at.y, minf(end.y, water.surface_height - 0.06), smoothstep(0.0, 0.4, _reeled))
		p.y = lerpf(p.y, end.y, smoothstep(0.75, 1.0, _reeled))
		p.y = maxf(p.y, _floor_under(p) + 0.08)
	p += Vector3(sin(_t * 19.0), 0.0, cos(_t * 23.0)) * 0.03  # (it fights)
	_at = p
	var away := _at - (player.global_position + Vector3.UP * 0.9)
	if away.length_squared() > 0.01:
		_heading = _heading.slerp(away.normalized(), 1.0 - exp(-6.0 * delta)).normalized()
	_flier.global_transform = _pointing(_at, _heading)
	if _reeled >= 1.0:
		_from_pose = _flier.global_transform
		_enter(State.LAND)


## Where a haul ends: in front of you, about where the point rests.
func _reel_end() -> Vector3:
	var dir := _dir()
	if player.head_under:
		return _eye() + dir * rest_reach()
	var flat := Vector3(dir.x, 0.0, dir.z).normalized() if Vector2(dir.x, dir.z).length() > 0.05 else -player.global_basis.z
	return player.global_position + flat * (rest_reach() - 0.3) + Vector3.UP * 0.5


func _floor_under(p: Vector3) -> float:
	var top := maxf(p.y, player.global_position.y) + 1.2
	var d := _ground_ahead(Vector3(p.x, top, p.z), Vector3.DOWN, 8.0)
	return top - d if d < 8.0 else -INF


## One pull on the cord: a tug on the view, a splash where the fish is.
func _haul() -> void:
	player.camera.kick(0.35, randf_range(-0.2, 0.2), 0.0)
	Sfx.play(load("res://audio/fishing/spear_haul.tres"), randf_range(0.95, 1.07), -4.0)
	_play_at(load("res://audio/fishing/spear_thrash.tres"), _at, randf_range(0.94, 1.02), -4.0)
	if not player.head_under and water and water.depth_here(_at) > 0.05 and _at.y > water.surface_height - 0.35:
		var on := Vector3(_at.x, water.surface_height, _at.z)
		RodFishing.splash(player.get_parent(), on, 0.45)
		WaterRipple.spawn(water, on, 1.4, 0.8)


## Reeled in: the spear's back in your hands, the fish on it, held up.
func _take_in_hand() -> void:
	for c in _catch:
		if is_instance_valid(c["node"]):
			(c["node"] as Node3D).reparent(spear, false)
	_end_flight()
	Sfx.play(load("res://audio/fishing/spear_lift.tres"), 1.0, -4.0)
	_enter(State.LIFT)


func _end_flight() -> void:
	if is_instance_valid(_flier):
		_flier.queue_free()
	_flier = null
	if is_instance_valid(_bubbles):
		_bubbles.emitting = false
		get_tree().create_timer(1.5).timeout.connect(_bubbles.queue_free)
	_bubbles = null
	if _cord:
		_cord.visible = false
	_show_in_hand(true)
	_drawn = 0.0
	_tip = rest_reach()


## The held spear, or (thrown) just the hand with the cord in it.
func _show_in_hand(on: bool) -> void:
	for m in spear.find_children("*", "MeshInstance3D", true, false):
		if not String(m.name).begins_with("Hand"):
			(m as Node3D).visible = on


## The spear with its point at `at`, pointing along `dir`.
func _pointing(at: Vector3, dir: Vector3) -> Transform3D:
	var up := Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT
	return Transform3D(Basis.looking_at(dir, up), at - dir * _front())


## A puff of silt off the bed.
func _silt(at: Vector3) -> void:
	var p := _puff(Color(0.5, 0.43, 0.32, 0.55), 16, 1.3, 0.09)
	p.one_shot = true
	p.explosiveness = 0.9
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = 0.2
	p.initial_velocity_max = 0.7
	p.gravity = Vector3(0, -0.15, 0)
	p.damping_min = 0.6
	p.damping_max = 1.0
	player.get_parent().add_child(p)
	p.global_position = at
	p.emitting = true
	p.finished.connect(p.queue_free)


## The thin trail of bubbles behind a spear thrown under the water.
func _make_bubbles() -> CPUParticles3D:
	var p := _puff(Color(0.85, 0.97, 1.0, 0.6), 40, 0.9, 0.02)
	p.local_coords = false
	p.gravity = Vector3(0, 0.6, 0)
	p.spread = 180.0
	p.initial_velocity_max = 0.12
	player.get_parent().add_child(p)
	p.global_position = _at
	return p


static func _puff(color: Color, amount: int, life: float, size: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var ball := SphereMesh.new()
	ball.radius = size
	ball.height = size * 2.0
	ball.radial_segments = 6
	ball.rings = 3
	var mat := StandardMaterial3D.new()
	# (opaque pixels only: what's see-through under the water isn't seen through its surface)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_HASH
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	ball.material = mat
	p.mesh = ball
	p.amount = amount
	p.lifetime = life
	p.color = color
	var fade := Gradient.new()
	fade.set_color(0, Color.WHITE)
	fade.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = fade
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


# --- the catch ------------------------------------------------------------------------------

## Takes the fish out of the pond and puts it on the spear, just behind the point, wriggling.
func _put_on_spear(f: Fish) -> void:
	# a Big one counts 2, a Huge one 3; and the fisher's dock sometimes doubles it
	var bonus := randf() < Village.stat(&"bonus_fish_chance")
	var i := _catch.size()
	var word := " ".join(PackedStringArray([FishSize.word(f.size), "Bonus!" if bonus else ""])).strip_edges()
	if word != "":
		PopupText.spawn(player.get_parent(), f.global_position + Vector3.UP * (0.6 + i * 0.12), word, Skills.color(&"fishing"), 5, 0.1)
	var copy := f.species.model.instantiate() as Node3D
	var mat := ShaderMaterial.new()
	mat.shader = FISH_SHADER
	mat.set_shader_parameter("palette", PALETTE)
	for m in copy.find_children("*", "MeshInstance3D", true, false):
		var mesh := m as MeshInstance3D
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.material_override = mat
		mesh.set_instance_shader_parameter("body_length", f.length)
		mesh.set_instance_shader_parameter("swim", 1.0)  # frantic wriggling
		mesh.set_instance_shader_parameter("phase", randf() * TAU)
	(_flier if _thrown and is_instance_valid(_flier) else spear).add_child(copy)
	copy.scale = Vector3.ONE * FishSize.scale_for(f.size)
	copy.position = Vector3(0, 0, -_front() + 0.16 + i * 0.14)
	copy.rotation = Vector3(randf_range(-0.4, 0.4), PI / 2 + randf_range(-0.3, 0.3), randf_range(-0.3, 0.3))
	_catch.append({"node": copy, "item": f.species.id, "count": FishSize.count_for(f.size) * (2 if bonus else 1),
		"given": false, "kg": f.weight()})
	f.school.remove_fish(f)
	f.queue_free()


## Escalating feedback + XP (`xp`: the fish's own, summed) for n fish at once.
func _impact(n: int, xp: float, at: Vector3) -> void:
	var gained := Skills.add_xp(&"fishing", roundi(xp * catch_xp * (1.0 + multi_xp_bonus * (n - 1))))
	Juice.shake(0.6 + 0.3 * (n - 1))
	for i in n:  # one wet thwack per fish, each a little higher (real time)
		get_tree().create_timer(i * 0.05, true, false, true).timeout.connect(
			_play_at.bind(SPEAR_HIT, at, 1.0 + 0.12 * i, 0.0))
	var color := Skills.color(&"fishing")
	# popups are small: this happens at arm's length, not across a clearing
	if n >= 2:
		PopupText.spawn(player.get_parent(), at + Vector3.UP * 0.42, COMBO_WORDS.get(n, "x%d!" % n), color, 6)
	if gained > 0:
		# (bigger across the water than at arm's length)
		PopupText.spawn(player.get_parent(), at + Vector3.UP * 0.25, "+%d" % gained, color,
			roundi((4 if n < 2 else 5) * clampf(player.camera.global_position.distance_to(at) / 3.0, 1.0, 3.0)), 0.06)


## A caught fish into the satchel, once.
func _give(c: Dictionary) -> void:
	if c["given"]:
		return
	c["given"] = true
	Inventory.add(c["item"], c["count"])
	Trophies.fish(c["item"], c["count"], player.global_position)


## Every fish still on the spear (the game's saving, or you're leaving: they're yours already).
func _give_all() -> void:
	for c in _catch:
		_give(c)


func _drop_catch() -> void:
	for c in _catch:
		if is_instance_valid(c["node"]):
			(c["node"] as Node).queue_free()
	_catch.clear()


## The fish flip off the spear one after another, into the satchel.
func _fling_to_inventory() -> void:
	for i in _catch.size():
		var c := _catch[i]
		var fish := c["node"] as Node3D
		fish.reparent(player.camera)
		var t := fish.create_tween().set_parallel()
		t.tween_property(fish, "position", Vector3(0.3, -0.55, -0.35), 0.24).set_delay(i * 0.08) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		t.tween_property(fish, "scale", Vector3.ONE * 0.1, 0.24).set_delay(i * 0.08)
		t.chain().tween_callback(func() -> void:
			_give(c)
			_catch.erase(c)
			Sfx.play_pickup()
			fish.queue_free())


## The small ring on the water where the spear would go in.
func _make_ring() -> void:
	_ring = MeshInstance3D.new()
	_ring.name = "EntryRing"
	var quad := PlaneMesh.new()
	quad.size = Vector2.ONE * RING
	_ring.mesh = quad
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/water_ripple.gdshader")
	mat.set_shader_parameter("progress", 0.0)
	mat.set_shader_parameter("ring", 0.8)
	mat.set_shader_parameter("thickness", 0.16)
	mat.render_priority = 2  # (over the water it lies on)
	_ring.material_override = mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.top_level = true
	_ring.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_ring.visible = false
	add_child(_ring)


## On the water's surface (its waves and all) under the crosshair, bigger further off so it keeps
## about the same size to the eye, fainter toward the end of your reach.
func _place_ring() -> void:
	var from := _eye()
	var dir := _dir()
	_ring.visible = water != null and not under and spear.visible and dir.y < -0.03 and state <= State.DRAW
	if not _ring.visible:
		return
	var t := (water.surface_height - from.y) / dir.y
	t = (water.surface_y(from + dir * t) - from.y) / dir.y  # (the wave there)
	var at := from + dir * t
	_ring.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * clampf(t / 2.5, 0.8, 3.0)), at + Vector3.UP * 0.015)
	var far := clampf(inverse_lerp(READY_RANGE, 2.0, t), 0.0, 1.0)
	(_ring.material_override as ShaderMaterial).set_shader_parameter("color", Color(1, 1, 1, lerpf(0.12, 0.5, far)))


# --- the spear in your hands ------------------------------------------------------------------

func _process(delta: float) -> void:
	var stabbing := state == State.STAB or state == State.HOLD
	_lean = lerpf(_lean, LEAN if stabbing else 0.0, 1.0 - exp(-(30.0 if stabbing else 9.0) * delta))
	player.camera.position.z = -_lean
	_raise = lerpf(_raise, 1.0 if state == State.LIFT else 0.0, 1.0 - exp(-12.0 * delta))
	_carry = lerpf(_carry, 1.0 if water == null and state == State.IDLE else 0.0, 1.0 - exp(-8.0 * delta))
	spear.transform = _held()
	_place_ring()
	_still_water(delta)
	if state != State.DRAW and state != State.WINDUP:
		_drawn = move_toward(_drawn, 0.0, delta * 6.0)
	if is_instance_valid(_flier):
		_hand_out(delta)
		_draw_flight()


## The spearman's Still water: with a throw drawn, the ripples calm and the fish near slow down.
func _still_water(delta: float) -> void:
	var on := state == State.DRAW and _drawn >= 1.0 and water != null and Skills.talents.has(&"still_water")
	var was := _still
	_still = move_toward(_still, 1.0 if on else 0.0, delta * (3.0 if on else 1.5))
	if _still == 0.0 and was == 0.0:
		return
	if on:
		FishSchool.still_at = water_point if not under else _eye() + _dir() * 3.0
	FishSchool.still_pace = lerpf(1.0, STILL_PACE, _still)
	if on and _still_mat == null:
		var surface := water.get_node_or_null("Surface") as MeshInstance3D
		_still_mat = surface.get_active_material(0) as ShaderMaterial if surface and surface.mesh else null
		if _still_mat:
			var now: Variant = _still_mat.get_shader_parameter("ripple_strength")
			_still_was = now
			_still_from = float(now) if now != null else 0.22  # (water.gdshader's own)
	if _still_mat:
		_still_mat.set_shader_parameter("ripple_strength", lerpf(_still_from, _still_from * STILL_RIPPLES, _still))
		if _still == 0.0:
			_still_mat.set_shader_parameter("ripple_strength", _still_was)
			_still_mat = null


## The middle of the hand, where the cord runs from.
func _palm() -> Vector3:
	for m in spear.find_children("Hand*", "MeshInstance3D", true, false):
		var mesh := m as MeshInstance3D
		if mesh.is_visible_in_tree():
			return mesh.global_transform * mesh.get_aabb().get_center()
	return spear.global_position


## The empty hand while it's out: held where it holds the spear, drawing back with each pull.
func _hand_out(delta: float) -> void:
	var pull := sin(fposmod(_pull, PULL_EVERY) / PULL_EVERY * PI) * 0.22 if state == State.CAUGHT and _pulling else 0.0
	_tip = lerpf(_tip, rest_reach() - pull, 1.0 - exp(-14.0 * delta))


## The spear out in the world: coming back to your hand (nothing on it, or the last of the haul),
## and the cord between.
func _draw_flight() -> void:
	var hand := _palm()
	if state == State.RETURN or state == State.LAND:
		var k := ease(clampf(_t / (return_time if state == State.RETURN else 0.18), 0.0, 1.0), -1.8)
		var home := spear.global_transform
		var pose := _from_pose.interpolate_with(home, k)
		if state == State.RETURN:
			pose.origin.y += sin(k * PI) * 0.35
		_flier.global_transform = pose
		_flier.reset_physics_interpolation()
	var out := _flier.get_global_transform_interpolated()
	var butt := out * Vector3(0, 0, BUTT)
	var long := hand.distance_to(butt)
	var slack := 0.0
	match state:
		State.FLY:
			slack = long * 0.05
		State.STUCK, State.RETURN:
			slack = long * 0.03
		State.CAUGHT:
			slack = 0.0 if _pulling else long * 0.03
	_cord.lay(hand, butt, slack, 0.012 if state == State.CAUGHT and _pulling else 0.0)
	if is_instance_valid(_bubbles):
		_bubbles.global_position = out * Vector3(0, 0, -_front())


## The held spear, in the camera's own space: its point `_tip` down the crosshair's line (from the
## eye, so the lean doesn't push it further), its hand low on the right. Lifted, the point comes up
## to show the catch; with no water in front it's carried upright.
func _held() -> Transform3D:
	var front := _front()
	var tip := Vector3(0.0, 0.0, -(_tip - _lean))
	var hand := Vector3(HAND.x, HAND.y, tip.z + sqrt(front * front - HAND.length_squared()))
	var aimed := Transform3D(Basis.looking_at(tip - hand, Vector3.UP), hand)
	aimed.basis = aimed.basis.rotated(Vector3.RIGHT, _raise * 0.32)
	aimed.origin += Vector3(0.06, -0.12, -0.15) * _raise
	aimed.origin += Vector3(0.09, -0.08, 0.0) * _drawn  # (drawn, it's held off the crosshair: you see the fish)
	var upright := Transform3D(Basis.from_euler(Vector3(1.15, 0.12, 0.0)), Vector3(0.36, -0.42, -0.5))
	var pose := aimed.interpolate_with(upright, _carry)
	var still := 0.0 if is_busy() else 1.0  # (a stab goes exactly where you look)
	var sway: Vector2 = player._sway * still
	pose.origin += Vector3(sway.x * 0.35, -sway.y * 0.35 - player._equip_dip, 0.0)
	return pose


func _splash(at: Vector3, volume: float) -> void:
	if under:  # (no surface to break: a dull whump through the water, muffled by UnderwaterView)
		_play_at(SPLASH, at, randf_range(0.7, 0.85), linear_to_db(volume) - 8.0)
		return
	_play_at(SPLASH, at, randf_range(1.15, 1.35), linear_to_db(volume) - 2.0)
	WaterRipple.spawn(water, Vector3(at.x, water.surface_height, at.z), 2.2, 1.1)


func _play_at(stream: AudioStream, at: Vector3, pitch: float, db: float) -> void:
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.pitch_scale = pitch
	p.volume_db = db
	p.unit_size = 4.0
	player.get_parent().add_child(p)
	p.global_position = at
	p.play()
	p.finished.connect(p.queue_free)
