class_name SpearFishing
extends Node
## Spearfishing (plans/spear.md), as a part of the Player (child node). The spear is a real thing in
## the world: held under the main camera, covered and tinted by the water it dips into, and what its
## tip touches it takes. There are no reach numbers to guess at: the point slides out along the
## crosshair's line, so the crosshair is where it goes, as far as the spear and a lunge carry it.
##
## Aiming at water brings it out (the rod instead, if that's the tool you've chosen: Player). A quick
## click stabs: wind-up -> thrust, the tip swept through the water each physics tick, taking every
## fish it touches -> lifted out with them wriggling on it -> into the satchel. Fish glint when a stab
## now would touch them (the same sweep, asked ahead of time).
##
## Fish your spear's tier can't take: it glances off ("Needs Iron spear"). Under-levelled ones may
## dodge ("Fishing 20"). A miss splashes and scatters the fish near it.
##
## At rest the point hangs back from whatever's in front of it: the bed, a fish close by, a wall.
## Diving, it works the same with no surface to go in through.

enum State { IDLE, WINDUP, STAB, HOLD, LIFT, RECOVER }

const WORLD_MASK := 1
const SPEAR_HIT := preload("res://audio/fishing/spear_hit.tres")
const SPLASH := preload("res://audio/movement/splash.tres")
const FISH_SHADER := preload("res://shaders/fish.gdshader")
const PALETTE := preload("res://art/palette.png")
const COMBO_WORDS := {2: "Double!", 3: "Triple!", 4: "Quadruple!"}
const DODGE_COLOR := Color("ff8a7a")

## How far past the hand each tier's point is (m): the models' own length (make_tools.py, spear()).
const FRONT: Array[float] = [1.85, 2.02, 2.18, 2.35]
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

## How wide the ring on the water is, 2.5 m off (m).
const RING := 0.2

## How thick the point counts as (m, radius).
@export var tip_radius := 0.06
## Extra XP per additional fish on the same stab (0.3 = +30% each).
@export var multi_xp_bonus := 0.3
## Every speared fish pays this much of its XP (tools/fishing_bench.gd, against RodFishing.catch_xp).
@export var catch_xp := 0.85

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

var _ring: MeshInstance3D
var _t := 0.0  # time in the state
var _tip := 2.0  # how far down the crosshair's line the point is now (m from the eye)
var _tip_from := 2.0  # ... as the state began
var _tip_last := 2.0  # ... at the last tick (the sweep's start)
var _lean := 0.0
var _raise := 0.0  # 0 aimed .. 1 lifted, showing the catch
var _carry := 1.0  # 0 aimed .. 1 carried upright (no water in front)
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
	_make_ring()


func _exit_tree() -> void:
	_give_all()


# --- the player asks ------------------------------------------------------------------------

func is_busy() -> bool:
	return state != State.IDLE


func can_thrust() -> bool:
	return water != null and state == State.IDLE


## A stab, as a quick click does it.
func thrust() -> void:
	if state != State.IDLE:
		return
	player._swinging = true
	_enter(State.WINDUP)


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
	if state != State.IDLE:
		player._swinging = false
	state = State.IDLE
	_raise = 0.0
	_lean = 0.0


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
			if _t >= windup_time:
				_start_stab()
		State.STAB:
			_stab(delta)
		State.HOLD:
			if _t >= hold_time:
				_enter(State.LIFT)
		State.LIFT:
			_tip = lerpf(_tip_from, rest_reach() - 0.35, ease(clampf(_t / (lift_time * 0.5), 0.0, 1.0), 0.4))
			if _t >= lift_time:
				_fling_to_inventory()
				_enter(State.RECOVER)
		State.RECOVER:
			_tip = lerpf(_tip_from, _rest_tip(), ease(clampf(_t / recover_time, 0.0, 1.0), 0.4))
			if _t >= recover_time:
				state = State.IDLE
				player._cooldown = cooldown
				player._swinging = false


func _start_stab() -> void:
	_enter(State.STAB)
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
	for f in _fish_between(from + dir * _tip_last, from + dir * _tip, _radius()):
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


## The point is in a fish: yours, unless the spear's too weak for it or it's quicker than you.
func _touch(f: Fish) -> void:
	if not f.tool_can_take(&"spear"):
		_play_at(load("res://audio/fishing/jerk.tres"), f.global_position, 1.6, -2.0)
		_miss_text = f.needs_text(&"spear")
	elif randf() >= f.catch_chance():
		_miss_text = "%s %d" % [Skills.display_name(&"fishing"), f.species.required_level]
	else:
		_caught += 1
		_caught_xp += f.species.xp * f.xp_scale() * (1.5 if f.is_under_levelled() else 1.0)  # (reaching up pays)
		_put_on_spear(f)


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
	spear.add_child(copy)
	copy.scale = Vector3.ONE * FishSize.scale_for(f.size)
	copy.position = Vector3(0, 0, -_front() + 0.16 + i * 0.14)
	copy.rotation = Vector3(randf_range(-0.4, 0.4), PI / 2 + randf_range(-0.3, 0.3), randf_range(-0.3, 0.3))
	_catch.append({"node": copy, "item": f.species.id, "count": FishSize.count_for(f.size) * (2 if bonus else 1), "given": false})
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
		PopupText.spawn(player.get_parent(), at + Vector3.UP * 0.25, "+%d" % gained, color, 4 if n < 2 else 5, 0.06)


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
	_ring.visible = water != null and not under and spear.visible and dir.y < -0.03 and state <= State.WINDUP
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


## The held spear, in the camera's own space: its point `_tip` down the crosshair's line (from the
## eye, so the lean doesn't push it further), its hand low on the right. Lifted, the point comes up
## to show the catch; with no water in front it's carried upright.
func _held() -> Transform3D:
	var front := _front()
	var tip := Vector3(0.0, 0.0, -(_tip - _lean))
	var hand := Vector3(HAND.x, HAND.y, tip.z + sqrt(front * front - HAND.length_squared()))
	var aimed := Transform3D(Basis.looking_at(tip - hand, Vector3.UP), hand)
	aimed.basis = aimed.basis.rotated(Vector3.RIGHT, _raise * 0.32)
	aimed.origin += Vector3(0.0, 0.05, 0.0) * _raise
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
