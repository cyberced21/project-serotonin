class_name BellScene
extends Node
## The great bell's two scenes (plans/ending.md, phase 3), in first person, with the town looking on:
##   cast   that evening at Greta's gantry: the pot glows and tips, the metal runs into the mould,
##          it cools, three blows and the clay falls away: there she is, with the line you chose.
##          Greta gives her one tap. About 20 s.
##   hang   the town hauls her up the clock tower on a long rope and swings her in. The clapper
##          just brushes her. About 17 s. (She isn't rung till the festival.)
## A timeline of beats (_at) like ForgeCutscene's; E skips to the last part. What it's about is paid
## for and saved before it starts, so nothing's lost if the game stops half way.

const SOUND_DIR := "res://audio/forge/"
## The evening it's cast on, if it's earlier in the day (DayNight.time).
const EVENING := 0.815
const MOLTEN := Color("ff8a2a")
## Where you stand and look for the casting (the gantry's frame).
const SEAT := Vector3(-0.9, 0, 4.3)
const CAST_REVEAL := 13.0
const CAST_END := 22.5
## The hoist: from the paving before the tower, up in front of the belfry, in over the parapet.
## Where you watch from (the tower's frame): back far enough to see into the belfry.
const WATCH := Vector3(1.0, 0, 19.0)
const OUT := 3.9  # how far out from the tower's middle she goes up (m)
const HOIST_FROM := 2.2
const HOIST_TIME := 9.0
const HANG_SWING_IN := 11.2
const HANG_END := 20.5
const CHEERS: Array[String] = ["There she is!", "Look at her shine!", "Oh, she's lovely!", "Well poured, Greta!", "After all these years!"]
const HAULS: Array[String] = ["Heave!", "And again!", "Mind the parapet!", "Heave!"]

var _t := 0.0
var _opens_black := true
var _events: Array = []
var _skip_to := 0.0
var _player: Node3D
var _hud: CanvasLayer
var _gantry: BellGantry
var _quest: BellQuest
var _line := 0
var _tower: Fixture
var _bell: GreatBell  # the one going up
var _rope: MeshInstance3D
var _haul: MeshInstance3D
var _jib: MeshInstance3D
var _pullers: Array[Villager] = []
var _cast_of: Array[Villager] = []  # everyone in the scene
var _greta: Villager
var _look := Vector3.INF  # what your eyes follow
var _light: OmniLight3D
var _high: Camera3D  # up beside the belfry
var _lamp: SpotLight3D  # follows her up the tower
var _glow: Array[StandardMaterial3D] = []
var _melt: MeshInstance3D
var _stream: MeshInstance3D
var _pool: MeshInstance3D
var _voices: Array[AudioStreamPlayer] = []
var _layer: CanvasLayer
var _black: ColorRect
var _white: ColorRect
var _title: Label
var _sub: Label
var _caption: Label
var _hint: Label


## Pays for the casting and plays it. Null if it can't be paid.
static func cast(gantry: BellGantry, line: int) -> BellScene:
	if not Bell.can_cast() or not Projects.can_pay(Bell.CAST):
		return null
	var s := BellScene.new()
	s._gantry = gantry
	s._line = line
	s._quest = gantry.get_parent() as BellQuest
	s._quest.hold_yard = true
	gantry.staged = true
	Bell.cast(line)
	gantry.get_tree().current_scene.add_child(s)
	return s


## Plays the hanging (just paid for).
static func hang(quest: BellQuest) -> BellScene:
	var tower: Fixture = null
	for f in quest.get_tree().get_nodes_in_group("fixture"):
		if (f as Fixture).great_bell:
			tower = f as Fixture
	if tower == null:
		return null
	Bell.going_up = true
	var s := BellScene.new()
	s._quest = quest
	s._tower = tower
	quest.get_tree().current_scene.add_child(s)
	return s


func _ready() -> void:
	name = "BellScene"
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("bell_scene")
	_player = get_tree().get_first_node_in_group("player") as Node3D
	_build_overlay()
	_player.call("set_cutscene", true)
	_hud = get_tree().current_scene.get_node_or_null("HUD") as CanvasLayer
	if _hud:
		_hud.visible = false
	Biome.hide_card()
	Tutorial.hold_cards = true
	if _opens_black:
		_fade(_black, 1.0, 0.6)
	var hush := create_tween().set_parallel()
	hush.tween_property(Biome, "ambience_duck", 0.3, 0.8)
	hush.tween_property(Music, "duck", 0.2, 0.8)
	_plan()
	_events.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])


func _plan() -> void:
	if _tower:
		_plan_hang()
	else:
		_plan_cast()


func _process(delta: float) -> void:
	_t += delta
	while not _events.is_empty() and _events[0][0] <= _t:
		((_events.pop_front() as Array)[1] as Callable).call()
	if _look.is_finite():
		_turn_to(_look, 1.0 - exp(-3.2 * delta))
	if _light and _light.visible and _light.light_energy > 0.5:
		_light.light_energy += (randf() - 0.5) * 0.5


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("interact") and _t > 1.2 and _t < _skip_to:
		get_viewport().set_input_as_handled()
		_skip()


func _at(time: float, f: Callable) -> void:
	_events.append([time, f])


## E: from a white flash, straight to the last part (whose beats set all they need).
func _skip() -> void:
	for v in _voices:
		if is_instance_valid(v):
			v.stop()
	_events = _events.filter(func(e: Array) -> bool: return e[0] >= _skip_to)
	_black.color.a = 0.0
	_caption.modulate.a = 0.0
	_white.color.a = 1.0
	_fade(_white, 0.0, 0.7)
	_t = _skip_to - 0.01


# --- the casting ----------------------------------------------------------------------------

func _plan_cast() -> void:
	_skip_to = CAST_REVEAL
	_at(0.7, _set_up_cast)
	_at(0.8, _say_caption.bind("That evening", 1.6))
	_at(2.0, _fade.bind(_black, 0.0, 1.0))
	_at(2.6, _greta_says.bind("Stand well back, now."))
	_at(3.0, _heat)
	_at(4.6, _tip)
	_at(5.4, _pour.bind(true))
	_at(8.4, _pour.bind(false))
	_at(9.0, _say_caption.bind("And then you wait", 1.5))
	_at(9.0, _fade.bind(_black, 1.0, 0.6))
	_at(9.8, _cooled)
	_at(10.6, _fade.bind(_black, 0.0, 0.8))
	for i in 3:
		_at(11.0 + i - 0.45, _raise)
		_at(11.0 + i, _blow.bind(i))
	_at(CAST_REVEAL, _break_mould)
	_at(CAST_REVEAL + 0.5, _show_title.bind("THE GREAT BELL", Bell.LINES[_line]))
	_at(CAST_REVEAL + 4.6, _tap)
	_at(CAST_REVEAL + 5.2, _cheer.bind(CHEERS))
	_at(CAST_REVEAL + 6.6, _hide_title)
	_at(CAST_END, _end)


func _spot(at: Vector3) -> Vector3:
	return _gantry.global_transform * at


func _set_up_cast() -> void:
	if DayNight.time < EVENING and not DayNight.is_night():
		DayNight.time = EVENING
	_put_player(_spot(SEAT))
	_look = _spot(Vector3(0, 1.75, 0))
	_turn_to(_look, 1.0)
	_quest.hold_yard = false
	_quest._sync()  # (the pieces are in the pot now)
	_gantry.bell.visible = false
	_gantry.mould.visible = true
	_gantry.pot.visible = true
	_gantry.hang_bell(BellGantry.IN_MOULD)
	var others := _villagers()
	_greta = null
	for v in others:
		if v.building.def.id == Bell.FORGE:
			_greta = v
	others.erase(_greta)
	if _greta:
		_place(_greta, _spot(Vector3(1.25, 0, 1.15)), _gantry.global_position)
	for i in others.size():  # in a half ring behind it, all in your view
		var a := lerpf(-0.85, 0.85, (i + 0.5) / others.size())
		_place(others[i], _spot(Vector3(sin(a) * 4.6, 0, -cos(a) * 3.0 - (i % 2) * 0.7)), _gantry.global_position)

	_light = OmniLight3D.new()
	_light.light_color = MOLTEN
	_light.omni_range = 9.0
	_light.light_energy = 0.0
	add_child(_light)
	_light.global_position = _spot(BellGantry.POT + Vector3(0, 0.6, 0.9))
	_melt = _disc(0.235)
	_gantry.pot.add_child(_melt)
	_melt.position.y = 0.09
	_pool = _disc(0.125)
	_gantry.add_child(_pool)
	_pool.position = BellGantry.MOUTH + Vector3.UP * 0.045
	_pool.visible = false
	_stream = MeshInstance3D.new()
	var run := CylinderMesh.new()
	run.top_radius = 0.045
	run.bottom_radius = 0.028
	run.height = 1.0
	run.radial_segments = 10
	_stream.mesh = run
	_stream.material_override = _hot()
	_stream.visible = false
	_stream.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_stream)


func _hot() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color("ffb14a")
	m.emission_enabled = true
	m.emission = MOLTEN
	m.emission_energy_multiplier = 3.0
	return m


func _disc(r: float) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = 0.01
	c.radial_segments = 24
	m.mesh = c
	m.material_override = _hot()
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m


func _heat() -> void:
	_sound("flare", -4.0)
	_sound("drone", -8.0)
	create_tween().tween_property(_light, "light_energy", 5.0, 1.2)
	_embers(_spot(BellGantry.POT + Vector3.UP * 0.2), 40, 0.5, 2.0)


func _tip() -> void:
	if _greta:
		_greta.script_pose(&"ArmR", -1.6)
	create_tween().tween_property(_gantry.pot, "rotation:z", 1.25, 1.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _pour(on: bool) -> void:
	if on:
		var lip := _spot(Vector3(0.01, 1.9, 0))
		var mouth := _spot(BellGantry.MOUTH + Vector3.UP * 0.05)
		_stream.global_position = (lip + mouth) / 2.0
		_stream.scale = Vector3(0.3, lip.distance_to(mouth), 0.3)
		_stream.visible = true
		_pool.visible = true
		var t := create_tween().set_parallel()
		t.tween_property(_stream, "scale:x", 1.0, 0.4)
		t.tween_property(_stream, "scale:z", 1.0, 0.4)
		t.tween_property(_light, "light_energy", 11.0, 0.4)
		_sound("hiss", -10.0, 0.6)
		_embers(mouth, 90, 1.6, 2.8)
		Juice.shake(0.4)
	else:
		var t := create_tween()
		t.tween_property(_stream, "scale:x", 0.05, 0.35)
		t.parallel().tween_property(_stream, "scale:z", 0.05, 0.35)
		t.tween_callback(_stream.hide)
		create_tween().tween_property(_gantry.pot, "rotation:z", 0.0, 0.9).set_trans(Tween.TRANS_SINE)
		create_tween().tween_property(_light, "light_energy", 3.0, 1.0)


## Behind the black: the pot's put away, the clay's gone cold.
func _cooled() -> void:
	_gantry.pot.visible = false
	_pool.visible = false
	_light.light_energy = 0.0
	_gantry.hang_bell(BellGantry.IN_MOULD)
	if DayNight.time < 0.835 and not DayNight.is_night():
		DayNight.time = 0.835
	if _greta:
		_place(_greta, _spot(Vector3(1.05, 0, 0.95)), _gantry.global_position)
		_greta.script_pose(&"ArmR", -0.85)


func _raise() -> void:
	if _greta:
		_greta.script_pose(&"ArmR", -2.3)


func _blow(i: int) -> void:
	if _greta:
		_greta.script_pose(&"ArmR", -0.85)
	_sound("blow_%d" % (i + 1), -7.0, 0.7)
	Juice.shake(0.4 + 0.3 * i)
	_clay(_spot(Vector3(0.5, 1.0, 0.6)), 10 + 6 * i, 1.8)


func _break_mould() -> void:
	_quest.hold_yard = false
	_gantry.pot.visible = false
	if _pool:
		_pool.visible = false
	if _stream:
		_stream.visible = false
	if _light:
		_light.visible = false
	_gantry.mould.visible = false
	_gantry.bell.visible = true
	_gantry.hang_bell(BellGantry.IN_MOULD)
	_clay(_spot(Vector3(0, 0.7, 0)), 90, 3.2)
	_dust(_spot(Vector3(0, 0.7, 0)))
	_sound("shockwave", -8.0, 0.8)
	Juice.shake(1.4)
	var t := create_tween()
	t.tween_interval(0.8)
	t.tween_method(_gantry.hang_bell, BellGantry.IN_MOULD, BellGantry.HANGS, 2.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	# (she turns on her chain till the new line's to you)
	var to_you := _gantry.to_local(_player.global_position)
	var yaw := atan2(to_you.x, to_you.z)
	_gantry.bell.rotation.y = yaw - 1.4
	create_tween().tween_property(_gantry.bell, "rotation:y", yaw, 3.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_look = _spot(Vector3(0, 1.3, 0))
	_zoom(24.0, 3.6)
	_sound("reveal", -6.0)
	var shine := SpotLight3D.new()  # low sun on new bronze
	shine.light_color = Color("ffcf8a")
	shine.light_energy = 0.0
	shine.spot_range = 7.0
	shine.spot_angle = 24.0
	add_child(shine)
	shine.global_position = _spot(Vector3(-2.6, 2.6, 3.0))
	shine.look_at(_spot(Vector3(0, 1.2, 0)))
	var glow := create_tween()
	glow.tween_property(shine, "light_energy", 26.0, 1.4)
	glow.tween_interval(4.8)
	glow.tween_property(shine, "light_energy", 0.0, 1.4)


## Greta's knuckles on the rim: just to hear.
func _tap() -> void:
	if _greta:
		_place(_greta, _spot(Vector3(1.0, 0, 0.75)), _gantry.global_position)
	_gantry.bell.toll(-15.0)
	_zoom(0.0, 1.6)
	_greta_says("Hear that? She remembers.")


# --- the hanging ----------------------------------------------------------------------------

func _plan_hang() -> void:
	_skip_to = HANG_SWING_IN
	_at(0.7, _set_up_hang)
	_at(1.2, _fade.bind(_black, 0.0, 0.9))
	_at(1.8, _hoist)
	for i in HAULS.size():
		_at(2.2 + i * 2.1, _call_out.bind(HAULS[i], i))
	_at(HANG_SWING_IN, _swing_in)
	_at(HANG_SWING_IN + 2.6, _settle)
	_at(HANG_SWING_IN + 3.0, _show_title.bind("HOME AGAIN", "The great bell hangs in the clock tower"))
	_at(HANG_SWING_IN + 5.0, _look_down)
	_at(HANG_SWING_IN + 5.6, _cheer.bind(["There she hangs!", "Up she went!", "Who's ringing her first?", "Not yet! Not till the lanterns!"]))
	_at(HANG_SWING_IN + 5.0, _hide_title)
	_at(HANG_END, _end)


func _on_tower(at: Vector3) -> Vector3:
	return _tower.global_transform * at


func _set_up_hang() -> void:
	_put_player(_on_tower(WATCH))
	_bell = GreatBell.make()
	add_child(_bell)
	_bell.global_basis = _tower.global_basis
	_jib = _bar(Color("4a3220"), 0.09)
	_reach(_jib, _on_tower(Vector3(0, 17.45, 0)), _on_tower(Vector3(0, 17.45, OUT + 0.3)))
	_rope = _bar(Color("9c7f55"), 0.022)
	_haul = _bar(Color("9c7f55"), 0.022)
	_lamp = SpotLight3D.new()  # (somebody's brought a big lamp to see her up by)
	_lamp.light_color = Color("ffd39a")
	_lamp.light_energy = 7.0
	_lamp.spot_range = 34.0
	_lamp.spot_angle = 11.0
	_lamp.spot_attenuation = 0.8
	_lamp.spot_angle_attenuation = 2.0
	add_child(_lamp)
	_lamp.global_position = _on_tower(Vector3(-3.0, 1.4, 17.0))
	_lift(0.0)
	_look = _bell.global_position + Vector3.DOWN * 0.5
	_turn_to(_look, 1.0)
	var all := _villagers()
	for i in all.size():
		if i < 4:  # on the rope, one behind the other
			_pullers.append(all[i])
			_place(all[i], _on_tower(Vector3(1.9 + i * 0.12, 0, 6.0 + i * 1.05)), _on_tower(Vector3(0.3, 0, OUT)))
		else:
			_place(all[i], _on_tower(Vector3(3.9 + (i - 4) * 1.25, 0, 7.4 + (i % 2) * 0.9)), _on_tower(Vector3(0, 0, OUT)))


func _bar(color: Color, r: float) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = 1.0
	c.radial_segments = 8
	c.rings = 1
	m.mesh = c
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.95
	m.material_override = mat
	add_child(m)
	return m


func _reach(bar: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var d := b - a
	bar.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, d.normalized())), (a + b) / 2.0).scaled_local(Vector3(1, maxf(d.length(), 0.01), 1))


## `k` of the way up (0..1), in pulls rather than one smooth climb.
func _lift(k: float) -> void:
	var pulls := 5.0
	var step := k * pulls
	var eased := (floorf(step) + smoothstep(0.0, 0.8, step - floorf(step))) / pulls if k < 1.0 else 1.0
	var y := lerpf(HOIST_FROM, Fixture.BELL_AT.y - 0.05, eased)
	_bell.global_position = _on_tower(Vector3(0.05 * sin(_t * 1.7), y, OUT))
	_bell.rotation.y = _tower.global_rotation.y + 0.25 * sin(_t * 0.6)
	_reach(_rope, _bell.global_position, _on_tower(Vector3(0, 17.45, OUT)))
	_reach(_haul, _on_tower(Vector3(0, 17.45, OUT)), _on_tower(Vector3(1.9, 1.25, 6.0)))
	_look = _bell.global_position + Vector3.DOWN * 0.5
	_lamp.look_at(_look)
	for i in _pullers.size():
		_pullers[i].script_pose(&"ArmR", -0.9 - 0.9 * absf(sin(step * PI)))


func _hoist() -> void:
	_zoom(44.0, HOIST_TIME)
	_sound("drone", -14.0)
	create_tween().tween_method(_lift, 0.0, 1.0, HOIST_TIME)


func _swing_in() -> void:
	if _bell == null:
		return
	_lift(1.0)
	_up_there()
	_bell.global_rotation = _tower.global_rotation
	var from := _bell.global_position
	var to := _on_tower(Fixture.BELL_AT)
	_rope.visible = true
	create_tween().tween_method(func(k: float) -> void:
		_bell.global_position = from.lerp(to, k)
		_reach(_rope, _bell.global_position, _bell.global_position + Vector3.UP * 0.35)
		_high.look_at(_bell.global_position + Vector3.DOWN * 0.3), 0.0, 1.0, 2.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## In her place: the tower's own bell from here on, and one soft note as the clapper brushes her.
func _settle() -> void:
	Bell.going_up = false
	Bell.changed.emit()
	for n: Node3D in [_bell, _rope, _haul, _jib]:
		n.visible = false
	_tower.great_bell.toll(-13.0)
	_sound("settle", -8.0, 0.7)


## From here on you see it from beside the belfry: down on the square its battlements hide her. Your own
## eyes meanwhile come down to the people.
func _up_there() -> void:
	_high = Camera3D.new()
	_high.fov = 36.0
	_high.near = 0.1
	_high.far = (_player.get("camera") as Camera3D).far
	add_child(_high)
	_high.global_position = _on_tower(Vector3(4.6, 17.6, 9.6))
	_high.look_at(_bell.global_position + Vector3.DOWN * 0.3)
	_high.make_current()
	create_tween().tween_property(_high, "global_position", _on_tower(Vector3(2.6, 17.0, 8.4)), 5.0).set_trans(Tween.TRANS_SINE)
	_lamp.global_position = _on_tower(Vector3(3.6, 15.2, 8.0))
	_lamp.look_at(_on_tower(Fixture.BELL_AT + Vector3.DOWN * 0.5))
	_look = _on_tower(Vector3(2.6, 3.2, 6.0))
	_zoom(26.0, 0.5)


## Back down on the square.
func _look_down() -> void:
	if is_instance_valid(_high):
		(_player.get("camera") as Camera3D).make_current()
		_high.queue_free()
	create_tween().tween_property(_lamp, "light_energy", 0.0, 1.0)


# --- the two scenes' shared parts -----------------------------------------------------------

## Everyone who lives here and is about (not gone in for the night).
func _villagers() -> Array[Villager]:
	var out: Array[Villager] = []
	for v: Villager in get_tree().current_scene.find_children("*", "Villager", true, false):
		if v.building.tier_shown > 0 and not v._away and not (v._inside and v.building.bed() == null) and not v.scripted:
			out.append(v)
	return out


func _place(v: Villager, at: Vector3, toward: Vector3) -> void:
	if not v in _cast_of:
		_cast_of.append(v)
	v.scripted = true
	v.script_place(at, toward)
	v.script_play(&"idle")


func _put_player(at: Vector3) -> void:
	var to := at
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 3.0, at + Vector3.DOWN * 6.0, 1)
	q.exclude = [(_player as CollisionObject3D).get_rid()]
	var hit := _player.get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		to.y = (hit["position"] as Vector3).y
	_player.call("teleport", to + Vector3.UP * 0.05)


func _turn_to(p: Vector3, k: float) -> void:
	var d := p - (_player.get("camera") as Camera3D).global_position
	_player.rotation.y = lerp_angle(_player.rotation.y, atan2(-d.x, -d.z), k)
	_player.set("_pitch", lerpf(_player.get("_pitch"), atan2(d.y, Vector2(d.x, d.z).length()), k))


func _zoom(degrees: float, time: float) -> void:
	create_tween().tween_property(_player, "cutscene_zoom", degrees, time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _greta_says(text: String) -> void:
	if _greta:
		_greta.say(text)


func _call_out(text: String, i: int) -> void:
	if not _pullers.is_empty():
		var v := _pullers[i % _pullers.size()]
		PopupText.spawn(get_tree().current_scene, v.global_position + Vector3.UP * 2.2, text, Color.WHITE, 11)


func _cheer(lines: Array) -> void:
	var k := 0
	for v in _cast_of:
		if v != _greta or _tower:
			v.script_play(&"cheer")
			if k < lines.size():
				PopupText.spawn(get_tree().current_scene, v.global_position + Vector3.UP * 2.3, lines[k], Color.WHITE, 10, 0.85 * k)  # (one after another, to be read)
			k += 1


func _end() -> void:
	(_player.get("camera") as Camera3D).make_current()
	if Bell.going_up:
		_settle()
	if _gantry:
		_gantry.staged = false
		var yaw := _gantry.bell.rotation.y
		_gantry.settle()
		_gantry.bell.rotation.y = yaw
	for v in _cast_of:
		v.scripted = false
	_player.call("set_cutscene", false)
	if _hud:
		_hud.visible = true
	Tutorial.hold_cards = false
	Biome.ambience_duck = 1.0
	Music.duck = 1.0
	queue_free()


func _embers(at: Vector3, amount: int, speed: float, time: float) -> void:
	var p := _puff(at, amount, speed, time)
	p.explosiveness = 0.0
	p.gravity = Vector3(0, 0.6 if speed < 1.0 else -5.0, 0)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.05, 0.05)
	p.mesh = quad
	p.material_override = ForgeCutscene._glow_material(Color("ffb050"), 5.0, true)
	p.emitting = true


func _clay(at: Vector3, amount: int, speed: float) -> void:
	var p := _puff(at, amount, speed, 1.4)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.7 if amount > 50 else 0.2
	p.gravity = Vector3(0, -9.8, 0)
	p.angular_velocity_max = 400.0
	p.particle_flag_rotate_y = true
	p.scale_amount_min = 0.4
	p.scale_amount_max = 1.7
	var chunk := PrismMesh.new()
	chunk.size = Vector3(0.14, 0.1, 0.06)
	p.mesh = chunk
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("8a6246")
	mat.roughness = 1.0
	p.material_override = mat
	p.emitting = true


func _dust(at: Vector3) -> void:
	var p := _puff(at, 60, 1.6, 2.2)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.6
	p.damping_min = 1.0
	p.damping_max = 1.6
	p.gravity = Vector3(0, 0.15, 0)
	p.scale_amount_min = 1.0
	p.scale_amount_max = 2.6
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = fade
	var quad := QuadMesh.new()
	quad.size = Vector2(0.6, 0.6)
	p.mesh = quad
	p.material_override = ForgeCutscene._glow_material(Color(0.62, 0.5, 0.4, 0.4), 0.0, true)
	p.emitting = true


func _puff(at: Vector3, amount: int, speed: float, time: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.amount = amount
	p.lifetime = time
	p.explosiveness = 0.95
	p.direction = Vector3.UP
	p.spread = 85.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	add_child(p)
	p.global_position = at
	p.finished.connect(p.queue_free)
	return p


func _sound(id: String, db := 0.0, pitch := 1.0) -> void:
	var a := AudioStreamPlayer.new()
	a.stream = load(SOUND_DIR + id + ".wav")
	a.volume_db = db
	a.pitch_scale = pitch
	a.bus = &"Effects"
	add_child(a)
	a.play()
	a.finished.connect(a.queue_free)
	_voices.append(a)


func _fade(r: ColorRect, to: float, time: float) -> void:
	create_tween().tween_property(r, "color:a", to, time)


func _say_caption(text: String, time: float) -> void:
	_caption.text = text
	var t := create_tween()
	t.tween_property(_caption, "modulate:a", 1.0, 0.4)
	t.tween_interval(time - 0.7)
	t.tween_property(_caption, "modulate:a", 0.0, 0.3)


func _show_title(title: String, sub: String) -> void:
	_title.text = title
	_sub.text = sub
	_hint.visible = false
	var t := create_tween().set_parallel()
	t.tween_property(_title, "modulate:a", 1.0, 0.7)
	t.tween_property(_sub, "modulate:a", 1.0, 0.8).set_delay(0.8)


func _hide_title() -> void:
	var t := create_tween().set_parallel()
	t.tween_property(_title, "modulate:a", 0.0, 0.8)
	t.tween_property(_sub, "modulate:a", 0.0, 0.8)


func _build_overlay() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 5
	add_child(_layer)
	_black = _rect(Color(0, 0, 0, 0))
	_white = _rect(Color(1, 1, 1, 0))
	_title = _text(56, 0.72, true)
	_title.add_theme_color_override("font_color", Color("ffd98f"))
	_sub = _text(26, 0.82, false)
	_caption = _text(34, 0.46, false)
	_hint = MenuUI.label("E  skip", 16, Color(1, 1, 1, 0.5))
	_hint.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_hint.position -= Vector2(110, 50)
	_layer.add_child(_hint)


func _rect(color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(r)
	return r


func _text(font_size: int, high: float, bold: bool) -> Label:
	var l := NoticeboardPanel._label("", font_size, Color.WHITE, bold)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 3)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.anchor_right = 1.0
	l.anchor_top = high
	l.anchor_bottom = high
	l.modulate.a = 0.0
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(l)
	return l
