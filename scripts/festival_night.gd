class_name FestivalNight
extends Node3D
## The night of the Lantern Festival on the square (plans/ending.md, phase 5; how far it's come is
## Festival.night). It begins when you come to the square after dark on the third day (FestivalScene's
## opening), and this keeps it going: the lanterns lit, the fire, the fiddles, where each villager
## stands, dice at one of the long tables, the bell's rope; and the way it was when a save's loaded
## half way. FestivalSquare makes it.

## Come this near the square's middle (m) and it begins.
const NEAR := 21.0
## An evening it hasn't begun: they send for you from this hour.
const SENT_FOR := 19.5
## How long the mayor's few words are up at the later festivals, before you're told of the rope (s).
const FEW_WORDS_TIME := 7.5
## Each villager's place: [offset on the green, facing (radians, 0: +Z), what they do there, plays dice].
const POSTS := {
	&"town_hall": [Vector2(5.1, -10.6), 0.0, &"fold_arms", false],
	&"fisher": [Vector2(12.4, 15.75), PI, &"tend", false],
	&"baker_cottage": [Vector2(17.2, -4.4), -PI / 2.0, &"offer", false],
	&"woodcutter": [Vector2(-12.7, -6.6), PI, &"stoke", false],
	&"smithy": [Vector2(-18.3, -11.2), -PI / 2.0 - 0.3, &"idle", false],
	&"tavern": [Vector2(10.6, -1.75), PI, &"drink", true],
	&"prospector_cottage": [Vector2(2.2, -6.5), 0.0, &"dance", true],
}
## Tried in turn about a place with no room to stand.
const NUDGES: Array[Vector2] = [Vector2.ZERO, Vector2(0.6, 0), Vector2(-0.6, 0), Vector2(0, 0.6), Vector2(0, -0.6), Vector2(1.2, 0), Vector2(-1.2, 0), Vector2(0, 1.2), Vector2(0, -1.2), Vector2(1.2, 1.2), Vector2(-1.2, -1.2)]
## The fiddlers, on the stage (its frame), and the mayor's place on it.
const FIDDLERS: Array[Vector3] = [Vector3(-0.95, 0.46, -0.25), Vector3(0.95, 0.46, -0.25)]
const SPEAKS := Vector3(0.0, 0.46, 0.75)
## The table the dice are on, that night.
const DICE_TABLE := "Table2"
const FIRE := preload("res://audio/tavern/fire.wav")
const MURMUR := preload("res://audio/tavern/murmur.wav")
const BAND_DB := -4.0
const BAND_NEAR := 20.0
const BAND_FAR := 60.0
const FIRE_ENERGY := 5.0

## 0..1: how near you are to the fiddles while they play (Tavern hands it on to Music.band).
static var band := 0.0

var square: FestivalSquare
var river: RiverLanterns
var rope: BellRope
## 0..1: how loudly they play (the scenes turn it down).
var hush := 1.0
## The fire's burning, and the fiddles are going (the opening starts each in its turn).
var fire_lit := false
var playing := false
var scene: FestivalScene
var _posts: Dictionary[StringName, Marker3D] = {}
var _tower: Fixture
var _band: AudioStreamPlayer3D
var _band_level := 0.0
var _tune := 0  # the next one, in turn
var _murmur: LoopBed
var _fire_bed: LoopBed
var _fire: Node3D
var _fire_light: OmniLight3D
var _flames: Array[CPUParticles3D] = []
var _stage_light: OmniLight3D
var _dice_seats: Array[Marker3D] = []
var _sent := false
var _resumed := false
var _shadeless := false


static func here(tree: SceneTree) -> FestivalNight:
	return tree.get_first_node_in_group("festival_night") as FestivalNight


func _ready() -> void:
	add_to_group("festival_night")
	band = 0.0
	river = RiverLanterns.new()
	river.name = "RiverLanterns"
	add_child(river)
	_band = AudioStreamPlayer3D.new()
	_band.name = "Fiddles"
	_band.bus = &"Music"
	_band.unit_size = 11.0
	_band.max_distance = 110.0
	_band.attenuation_filter_cutoff_hz = 3500.0
	_band.attenuation_filter_db = -14.0
	_band.volume_db = -80.0
	add_child(_band)
	_murmur = _bed(MURMUR, -12.0, 9.0, 70.0)
	_fire_bed = _bed(FIRE, -7.0, 4.0, 40.0)
	Festival.changed.connect(_sync)
	Festival.night_changed.connect(_sync)


func _exit_tree() -> void:
	band = 0.0


func _bed(stream: AudioStream, db: float, unit: float, reach: float) -> LoopBed:
	var b := LoopBed.new()
	b.stream = stream
	b.positional = true
	b.unit_size = unit
	b.max_distance = reach
	b.trim_db = db
	add_child(b)
	return b


# --- where things are -------------------------------------------------------------------------------

func _decor() -> VillageDecor:
	return get_tree().get_first_node_in_group("village_decor") as VillageDecor


func crowd() -> TownCrowd:
	return get_tree().get_first_node_in_group("town_crowd") as TownCrowd


## A place on the square: `o` on the green, on its floor.
func spot(o: Vector2) -> Vector3:
	var p := _decor().frame(o, 0.0).origin
	p.y = crowd().floor_at(p)
	return p


func post_of(building: StringName) -> Marker3D:
	return _posts.get(building)


func _prop(id: String) -> Prop:
	var p: Variant = square.props().get(id)
	return p as Prop if is_instance_valid(p) else null


## Fiddler `i`'s place, or an empty transform.
func fiddler(i: int) -> Transform3D:
	var stage := _prop("Stage")
	return stage.global_transform.orthonormalized() * Transform3D(Basis(Vector3.UP, [0.25, -0.25][i]), FIDDLERS[i]) if stage else Transform3D()


func stage_point(at: Vector3) -> Vector3:
	var stage := _prop("Stage")
	return stage.global_transform.orthonormalized() * at if stage else spot(Vector2(2.1, -12.0))


## The middle of the bonfire, or Vector3.INF.
func fire_at() -> Vector3:
	var p := _prop("Bonfire")
	return p.global_position if p else Vector3.INF


func tower() -> Fixture:
	if not is_instance_valid(_tower):
		for f: Fixture in get_tree().get_nodes_in_group("fixture"):
			if f.great_bell:
				_tower = f
	return _tower


## Everyone with a house here.
func villagers() -> Array[Villager]:
	var out: Array[Villager] = []
	for b in get_tree().get_nodes_in_group("building"):
		var v := b.get_node_or_null("Villager") as Villager
		if v and _posts.has(v.building.def.id) and v.building.tier_shown > 0:
			out.append(v)
	return out


func _make_posts() -> void:
	for id: StringName in POSTS:
		var p: Array = POSTS[id]
		var m := Marker3D.new()
		m.name = "Post_" + String(id)
		add_child(m)
		var at := spot(p[0])
		for n in NUDGES:
			if crowd().has_room(spot((p[0] as Vector2) + n)):
				at = spot((p[0] as Vector2) + n)
				break
		m.global_transform = Transform3D(_decor().frame(p[0], p[1]).basis, at)
		m.set_meta(&"clip", p[2])
		if p[3]:
			m.set_meta(&"dice", true)
		_posts[id] = m


# --- its evening ------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	var on := Festival.night != Festival.Night.NONE
	if Festival.day == Festival.DAYS and square.is_strung():
		if _posts.is_empty() and crowd() and crowd().paths:
			_make_posts()
			river.find(spot(Vector2.ZERO))
			_murmur.global_position = spot(Vector2.ZERO) + Vector3.UP * 2.0
			_band.global_position = stage_point(Vector3(0, 1.6, 0))
			_sync()
		if on and not _resumed and scene == null and not _posts.is_empty():
			_resume()
		_wait_for_you()
	if on and Festival.is_night() != _shadeless or not on and _shadeless:
		_shadeless = not _shadeless
		_shade()
	_sounds(delta, on)
	if _fire and _fire.visible:
		var t := Time.get_ticks_msec() / 1000.0
		_fire_light.light_energy = FIRE_ENERGY * (1.0 + 0.12 * sin(t * 8.3) + 0.09 * sin(t * 13.9 + 1.0) + 0.05 * sin(t * 23.1))


func _player() -> Node3D:
	return get_tree().get_first_node_in_group("player") as Node3D


func _wait_for_you() -> void:
	var player := _player()
	if player == null or scene or player.get("cutscene"):
		return
	var h := VillagerDay.evening_hours(DayNight.time)
	if h < 18.0:
		_sent = false
	var mid := spot(Vector2.ZERO)
	var far := Vector2(player.global_position.x - mid.x, player.global_position.z - mid.z).length()
	if Festival.can_begin() and far < NEAR and player.get("seat") == null and not _busy():
		FestivalScene.play(self, FestivalScene.Part.OPENING)
	elif Festival.night == Festival.Night.NONE and not _sent and h >= SENT_FOR and h < Festival.TILL:
		_sent = true
		if far > NEAR:
			_announce("The sun's going down", "They're waiting for you on the square, to light the lanterns.")


func _busy() -> bool:
	return get_tree().paused or get_tree().get_nodes_in_group("modal_panel").any(func(p: Node) -> bool: return p.call("is_open"))


func _announce(title: String, line: String) -> void:
	var hud := get_tree().get_first_node_in_group("hud")
	if hud:
		hud.call("announce", title, line, Color("ffd98f"))


## A world loaded in the middle of it: everything as it was, nobody walking in.
func _resume() -> void:
	_resumed = true
	light_all()
	everyone_out()


## The stage's own lamp, that night.
func _light_stage(on: bool) -> void:
	if _stage_light == null and on and _prop("Stage"):
		_stage_light = OmniLight3D.new()
		_stage_light.light_color = LanternString.LIGHT
		_stage_light.omni_range = 5.5
		_stage_light.light_energy = 1.7
		_stage_light.light_specular = 0.2
		add_child(_stage_light)
		_stage_light.global_position = stage_point(Vector3(0, 2.5, 2.0))
	elif _stage_light and not on:
		_stage_light.queue_free()
		_stage_light = null


## All of it lit, at once.
func light_all() -> void:
	for s in square.strings:
		s.lit = 1.0
	light_fire()
	_light_stage(true)
	playing = true


func everyone_out() -> void:
	_resumed = true
	for v in villagers():
		v.festival_now()
	crowd().release(true)


## Puts up (or away) what the night has: the rope, the dice, the fire; the lanterns go out with it.
func _sync() -> void:
	var on := Festival.night != Festival.Night.NONE
	if Festival.day != Festival.DAYS:
		for id in _posts:
			_posts[id].queue_free()
		_posts.clear()
	if on and rope == null and tower():
		rope = BellRope.new()
		rope.night = self
		tower().add_child(rope)
		rope.position = BellRope.AT
	elif not on and rope:
		rope.queue_free()
		rope = null
	if not on:
		_resumed = false
		playing = false
		for s in square.strings:
			s.lit = 0.0
		put_out_fire()
		_light_stage(false)
		river.clear()
	_dice(on)
	if crowd():
		crowd()._dirty = true


## The tavern's dice, out on one of the long tables for the night: its two middle seats.
func _dice(on: bool) -> void:
	var tavern := get_tree().get_first_node_in_group("tavern") as Tavern
	if tavern == null or tavern.dice == null or on == not _dice_seats.is_empty():
		return
	var table := _prop(DICE_TABLE)
	if on and table:
		for id: String in ["Seat2", "Seat5"]:
			for c in table.get_children():
				if c is Marker3D and c.name == id:
					_dice_seats.append(c)
		if _dice_seats.size() != 2:
			_dice_seats.clear()
			return
		for s in _dice_seats:
			s.remove_from_group("seat")
			s.add_to_group("dice_seat")
		_table_laid(table, false)
		tavern.dice.visible = true
		tavern.dice.process_mode = Node.PROCESS_MODE_INHERIT
		tavern.dice.place(_dice_seats[0], _dice_seats[1], null)
	elif not on:
		for s in _dice_seats:
			if is_instance_valid(s):
				s.remove_from_group("dice_seat")
				s.add_to_group("seat")
		_dice_seats.clear()
		if table:
			_table_laid(table, true)
		tavern.dice.leave()
		tavern._place_dice()


func _table_laid(table: Node3D, on: bool) -> void:
	for m: MeshInstance3D in table.find_children("*", "MeshInstance3D", true, false):
		if String(m.name).contains("KitPot") or String(m.name).contains("KitPlants"):
			m.visible = on


## With all these people out, the lamps' and the sun's shadows rest till they've gone home (they cost
## half the frame rate and barely show among the lanterns: GraphicsSettings).
func _shade() -> void:
	for group in ["night_light", "path_light"]:
		for l in get_tree().get_nodes_in_group(group):
			GraphicsSettings._apply_to(l)
	for s in get_tree().root.find_children("*", "DirectionalLight3D", true, false):
		GraphicsSettings._apply_to(s)


# --- the fire, the fiddles --------------------------------------------------------------------------

func light_fire() -> void:
	var at := fire_at()
	if not at.is_finite():
		return
	fire_lit = true
	if _fire == null:
		_fire = Node3D.new()
		add_child(_fire)
		_fire_light = OmniLight3D.new()
		_fire_light.light_color = Color(1.0, 0.56, 0.24)
		_fire_light.omni_range = 13.0
		_fire_light.omni_attenuation = 1.1
		_fire_light.light_specular = 0.3
		_fire.add_child(_fire_light)
		_fire_light.position.y = 2.3
		_tongue(Vector3(0, 0.5, 0), Vector2(2.5, 4.4), 0.0)  # (up through the middle, over its top)
		_tongue(Vector3(0.12, 0.4, 0.1), Vector2(1.7, 3.3), 1.0)
		for i in 5:  # (and out between the logs)
			var a := TAU * i / 5.0 + 0.4
			_tongue(Vector3(sin(a) * 0.62, 0.35 + 0.12 * (i % 3), cos(a) * 0.62), Vector2(0.95, 1.7 + 0.25 * (i % 2)), 2.0 + i)
		_flames.append(_flame(26, 2.8, 0.45, 2.0, 0.035, Color(1.0, 0.6, 0.2), 6.0))
	_fire.global_position = at
	_fire_bed.global_position = at + Vector3.UP
	_fire.visible = true
	for f in _flames:
		f.emitting = true


func _tongue(at: Vector3, size: Vector2, seed: float) -> void:
	var m := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = size
	quad.center_offset = Vector3(0, size.y / 2.0, 0)
	m.mesh = quad
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/bonfire.gdshader")
	mat.set_shader_parameter(&"seed", seed)
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fire.add_child(m)
	m.position = at


func put_out_fire() -> void:
	fire_lit = false
	if _fire:
		_fire.visible = false
		for f in _flames:
			f.emitting = false


func _flame(amount: int, time: float, r: float, rise: float, size: float, color: Color, glow: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = time
	p.randomness = 0.5
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = r
	p.direction = Vector3.UP
	p.spread = 8.0 if size > 0.1 else 35.0
	p.gravity = Vector3(0.15, 0.7, 0.0)
	p.initial_velocity_min = rise * 0.6
	p.initial_velocity_max = rise
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 0.5))
	shrink.add_point(Vector2(0.25, 1.0))
	shrink.add_point(Vector2(1.0, 0.1))
	p.scale_amount_curve = shrink
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.0))
	fade.add_point(0.15, Color(1, 1, 1, 0.75))
	fade.set_color(fade.get_point_count() - 1, Color(1, 0.4, 0.2, 0))
	p.color_ramp = fade
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size * (1.5 if size > 0.1 else 1.0))
	p.mesh = quad
	p.material_override = ForgeCutscene._glow_material(color, glow, true)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fire.add_child(p)
	p.position.y = 0.75
	return p


func _sounds(delta: float, on: bool) -> void:
	var out := on and Festival.is_night()
	_murmur.level = move_toward(_murmur.level, (crowd().bustle() * lerpf(0.3, 1.0, hush) if out and crowd() else 0.0), delta * 0.5)
	_fire_bed.level = move_toward(_fire_bed.level, 1.0 if fire_lit else 0.0, delta * 0.7)
	_band_level = move_toward(_band_level, hush if playing and out else 0.0, delta / 2.0)
	if playing and out and not _band.playing:
		var tunes := Music.LIBRARY.pieces(&"festival")
		if tunes.is_empty():
			tunes = Music.LIBRARY.pieces(&"tavern")
		_band.stream = tunes[_tune % tunes.size()]
		_tune += 1
		_band.play()
	elif _band.playing and _band_level <= 0.0 and not (playing and out):
		_band.stop()
	var trim: float = Music.LIBRARY.trim_db.get(_band.stream.resource_path, 0.0) if _band.stream else 0.0
	_band.volume_db = BAND_DB + trim + linear_to_db(maxf(_band_level, 0.0001))
	var player := _player()
	band = 0.0
	if player and _band.playing:
		band = 1.0 - smoothstep(BAND_NEAR, BAND_FAR, player.global_position.distance_to(_band.global_position))


# --- you --------------------------------------------------------------------------------------------

func prompt_for(v: Villager) -> String:
	if v.building.def.id == &"town_hall" and Festival.night == Festival.Night.PARTY and Festival.has_thanked(&"town_hall"):
		return "E  \"I'm ready to ring her\"" if Festival.is_small() else "E  \"I'm ready for the speech\""
	return "E  Talk to %s" % v.display_name()


func talk_to(v: Villager) -> void:
	var id := v.building.def.id
	if id == &"town_hall" and Festival.night == Festival.Night.PARTY and Festival.has_thanked(id):
		if scene == null and Festival.is_small():  # (no speech at the later ones: a few words, and up you go)
			v.say(Festival.FEW_WORDS)
			Festival.set_night(Festival.Night.ROPE)
			SaveGame.save()
			get_tree().create_timer(FEW_WORDS_TIME).timeout.connect(func() -> void:
				if is_inside_tree() and scene == null:
					_announce("The rope is yours", "It hangs by the door of the clock tower."))
		elif scene == null:
			FestivalScene.play(self, FestivalScene.Part.SPEECH)
		return
	var line := Festival.night_line(id)
	if id == &"town_hall" and Festival.night == Festival.Night.PARTY:
		line += " " + String(Festival.AGAIN[id])
	v.say(line)


## You've pulled the rope.
func ring() -> void:
	if scene == null and Festival.night == Festival.Night.ROPE:
		FestivalScene.play(self, FestivalScene.Part.RINGING)
