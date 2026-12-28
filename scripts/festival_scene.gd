class_name FestivalScene
extends BellScene
## The three moments of the festival's night that are played for you (plans/ending.md, phase 5), in first person:
##   OPENING   the lanterns lit string by string, the fire, the fiddles, everybody out (15 s)
##   SPEECH    the mayor's three sentences, from the front row; then the rope's yours (21 s)
##   RINGING   you ring the great bell, and then everyone sets a lantern on the river. Yours is for you
##             to set down (E), whenever you like.
## The rest of the evening is yours. How far it's come is saved as each ends (Festival.set_night), so one
## broken off half way is played again.

enum Part { OPENING, SPEECH, RINGING }

const SPEECH := ["Friends! I had eleven pages. Rosa has them, and I'm told they burn nicely.",
	"I used to count the lit windows from my desk. There were nights I got to one. Tonight I lost count.",
	"That's all of us, and it's one of us most of all. So: the bell is yours to ring, my friend. Wake the whole valley."]
const CHEER_OPEN: Array[String] = ["Oh, look at them!", "Every one of them!", "Fiddles!"]
const CHEER_SPEECH: Array[String] = ["Three sentences!", "Hear, hear!", "Ring her!"]
## Where you see each from (offsets on the green).
const SEE_LANTERNS := Vector2(-17.6, -3.2)
const SEE_SPEECH := Vector2(2.1, -6.6)
const ALL_LIT := 10.6
const SPOKEN := 19.6
const RIVERSIDE := 9.4
const TOLLS := 12
## How long the river waits for you to set yours down (s).
const YOURS_IN := 20.0

var night: FestivalNight
var part := Part.OPENING
var _words: Label
var _waiting := false
var _waited := 0.0
var _yours := {}
var _your_at := 0.0  # where along the river you stand
var _setting: Array = []  # who sets one down: [villager or null, where, when]


static func play(on: FestivalNight, which: Part) -> FestivalScene:
	var s := FestivalScene.new()
	s.night = on
	s.part = which
	s._opens_black = which != Part.RINGING
	on.scene = s
	on.get_tree().current_scene.add_child(s)
	return s


func _plan() -> void:
	_words = _text(30, 0.78, false)
	_words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_words.anchor_left = 0.18
	_words.anchor_right = 0.82
	match part:
		Part.OPENING:
			_plan_opening()
		Part.SPEECH:
			_plan_speech()
		Part.RINGING:
			_plan_ringing()


func _process(delta: float) -> void:
	_hint.modulate.a = 0.0 if _waiting or _t > _skip_to else 1.0
	if _waiting:  # (time waits; your eyes don't)
		_waited += delta
		if _waited > YOURS_IN:
			_set_yours()
		else:
			_t -= delta
	if not _yours.is_empty() and is_instance_valid(night):
		_look = night.river.where(_yours) + Vector3.UP * 0.2
	super(delta)


func _input(event: InputEvent) -> void:
	if _waiting and event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		_set_yours()
		return
	super(event)


func _on_square(o: Vector2, up := 0.0) -> Vector3:
	return night.spot(o) + Vector3.UP * up


func _hud_says(title: String, line: String) -> void:
	night._announce(title, line)


# --- the lanterns lit -------------------------------------------------------------------------------

func _plan_opening() -> void:
	_skip_to = ALL_LIT
	_at(0.7, _set_up_square)
	_at(0.9, _say_caption.bind("The sun's down", 1.5))
	_at(2.3, _fade.bind(_black, 0.0, 1.2))
	var n := night.square.strings.size()
	for i in n:
		_at(3.4 + 5.6 * i / maxi(n, 1), _light_string.bind(i))
	_at(8.6, func() -> void: night.light_fire())
	_at(9.2, func() -> void: night.playing = true)
	_at(ALL_LIT, night.light_all)
	_at(ALL_LIT + 0.3, _show_title.bind("THE LANTERN FESTIVAL", "The lanterns are out again" if Festival.is_small() else "The first since the road closed"))
	_at(ALL_LIT + 0.9, _crowd_cheers.bind(CHEER_OPEN))
	_at(ALL_LIT + 4.2, _hide_title)
	_at(ALL_LIT + 5.2, _end)


func _set_up_square() -> void:
	Festival.set_night(Festival.Night.PARTY)
	SaveGame.save()
	night.everyone_out()
	_put_player(_on_square(SEE_LANTERNS))
	_look = _on_square(Vector2(-1.0, -8.6), 3.4)  # (the dancers, the stage and the fire, the tower behind)
	_turn_to(_look, 1.0)


func _light_string(i: int) -> void:
	var s := night.square.strings[i]
	s.create_tween().tween_property(s, "lit", 1.0, 1.5)
	var a := AudioStreamPlayer3D.new()
	a.stream = Lantern.LIGHT_SOUND
	a.volume_db = -14.0
	a.unit_size = 8.0
	a.pitch_scale = randf_range(0.9, 1.15)
	a.bus = &"Effects"
	add_child(a)
	a.global_position = s.at(0.5)
	a.play()


func _crowd_cheers(lines: Array) -> void:
	var near := night.crowd().out()
	near.sort_custom(func(a: Townsperson, b: Townsperson) -> bool:
		return a.global_position.distance_squared_to(_player.global_position) < b.global_position.distance_squared_to(_player.global_position))
	var said := 0
	var ahead := -(_player.get("camera") as Camera3D).global_basis.z
	for p in near:
		if p.spot.get("seat") == null and not p.is_player():
			p.set("_clip_in", 2.2)
			(p.get("_body") as PersonBody).play(&"cheer")
		if said < lines.size() and (p.global_position - _player.global_position).normalized().dot(ahead) > 0.75 and p.global_position.distance_to(_player.global_position) > 2.0:
			PopupText.spawn(get_tree().current_scene, p.global_position + Vector3.UP * 2.1, lines[said], Color.WHITE, 10, 0.85 * said)
			said += 1


# --- the speech -------------------------------------------------------------------------------------

func _plan_speech() -> void:
	_skip_to = SPOKEN
	_at(0.7, _set_up_speech)
	_at(2.0, _fade.bind(_black, 0.0, 0.9))
	_at(3.0, _speak.bind(SPEECH[0], 4.6))
	_at(8.0, _speak.bind(SPEECH[1], 5.2))
	_at(13.6, _speak.bind(SPEECH[2], 5.6))
	_at(SPOKEN, _spoken)
	_at(SPOKEN + 3.4, _end)


## Everyone before the stage, in rows, room left for you in the middle of the first.
func _set_up_speech() -> void:
	night.hush = 0.0
	var stage := night.stage_point(FestivalNight.SPEAKS)
	var places := []
	for row in 4:
		for i in 9:
			var o := Vector2(2.1 + (i - 4) * 1.15 + (0.55 if row % 2 else 0.0), -8.7 + row * 1.0)
			if absf(o.x - SEE_SPEECH.x) < 0.95 and o.y < SEE_SPEECH.y + 0.8:
				continue  # (your view, and your own place)
			var at := _on_square(o)
			if night.crowd().has_room(at):
				places.append([at, atan2(stage.x - at.x, stage.z - at.z), &"idle"])
	var villagers := night.villagers()
	var front := 0
	for v in villagers:
		v.hush()
		if v.building.def.id == &"town_hall":
			_place(v, stage, _on_square(SEE_SPEECH))
			v.script_play(&"orate")
		elif front < places.size():
			_place(v, places[front][0], stage)
			front += 1
	night.crowd().gather(places.slice(front))
	_put_player(_on_square(SEE_SPEECH))
	_look = stage + Vector3.UP * 1.35
	_turn_to(_look, 1.0)
	_zoom(16.0, 9.0)


func _speak(text: String, time: float) -> void:
	_words.text = text
	var t := create_tween()
	t.tween_property(_words, "modulate:a", 1.0, 0.35)
	t.tween_interval(time - 0.7)
	t.tween_property(_words, "modulate:a", 0.0, 0.35)
	for v in _cast_of:
		if v.building.def.id == &"town_hall" and v._body:
			v._body.talking = true


func _spoken() -> void:
	_words.modulate.a = 0.0
	night.hush = 1.0
	Festival.set_night(Festival.Night.ROPE)
	SaveGame.save()
	_zoom(0.0, 1.5)
	for v in _cast_of:  # (all but the mayor, who takes it in)
		v.script_play(&"idle" if v.building.def.id == &"town_hall" else &"cheer")
	night.crowd().staged_play(&"cheer")
	_crowd_cheers(CHEER_SPEECH)


# --- the bell, the river ----------------------------------------------------------------------------

func _plan_ringing() -> void:
	_skip_to = RIVERSIDE - 0.1
	_at(0.0, _pull)
	_at(3.0, _above)
	_at(RIVERSIDE - 1.0, _fade.bind(_black, 1.0, 0.8))
	_at(RIVERSIDE, _set_up_river)
	_at(RIVERSIDE + 1.0, _fade.bind(_black, 0.0, 1.2))
	_at(RIVERSIDE + 2.4, _others_set_theirs)
	_at(RIVERSIDE + 5.0, _your_turn)
	_at(RIVERSIDE + 8.4, _show_title.bind("ONE LANTERN EACH", "All the way down, under the bridge"))
	_at(RIVERSIDE + 13.0, _hide_title)
	_at(RIVERSIDE + 15.0, _end)


func _pull() -> void:
	night.hush = 0.0
	var tower := night.tower()
	night.rope.pull(TOLLS)
	tower.great_bell.ring(TOLLS)
	_sound("settle", -14.0, 0.6)
	_look = tower.global_transform * Vector3(0.6, 15.5, 3.0)


## From up beside the belfry: her swinging, and the square all lit below.
func _above() -> void:
	var tower := night.tower()
	_high = Camera3D.new()
	_high.fov = 58.0
	_high.near = 0.1
	_high.far = (_player.get("camera") as Camera3D).far
	add_child(_high)
	var mid := tower.global_transform * (Fixture.BELL_AT + Vector3(0, -0.9, 0))
	_high.global_position = tower.global_transform * Vector3(-2.6, 18.4, -7.4)
	_high.look_at(mid + Vector3.DOWN * 1.2)
	_high.make_current()
	create_tween().tween_property(_high, "global_position", tower.global_transform * Vector3(-0.6, 18.9, -8.2), 6.5).set_trans(Tween.TRANS_SINE)
	_lamp = SpotLight3D.new()
	_lamp.light_color = Color("ffc98a")
	_lamp.light_energy = 5.0
	_lamp.spot_range = 14.0
	_lamp.spot_angle = 22.0
	add_child(_lamp)
	_lamp.global_position = tower.global_transform * Vector3(-3.2, 17.4, -6.2)
	_lamp.look_at(mid)


func _set_up_river() -> void:
	if is_instance_valid(_high):
		(_player.get("camera") as Camera3D).make_current()
		_high.queue_free()
	if _lamp:
		_lamp.visible = false
	var tower := night.tower()
	if not tower.great_bell.is_ringing():  # (skipped to here)
		tower.great_bell.ring(TOLLS / 2)
	var river := night.river
	_your_at = river.bridge_at - 9.5
	river.drift(16, river.bridge_at - 34.0, river.bridge_at + 6.0)
	var side := river.home_side
	var here := river.bank(_your_at, side, 0.15)
	var crowd := night.crowd()
	var villagers := night.villagers()
	var places := []
	var spots := []
	for i in 9:  # your neighbours over the water, where you see them (yours is clear down to the bridge)
		spots.append([_your_at + 4.6 - i * 1.25, -side])
	for i in 9:  # and the rest up the river from you, on your side
		spots.append([_your_at - 1.7 - i * 1.05, side])
	for s: Array in spots:
		var at := river.bank(s[0], s[1], 0.3)
		if not at.is_finite() or not crowd.has_room(at):
			continue
		var to := river.point(s[0])
		var yaw := atan2(to.x - at.x, to.y - at.z)
		var off := river.water_off(s[0], s[1])
		if s[1] != side and not villagers.is_empty():
			var v: Villager = villagers.pop_front()
			_place(v, at, Vector3(to.x, at.y, to.y))
			_setting.append([v, off])
		else:
			places.append([at, yaw, &"idle"])
			_setting.append([null, off])
	var b := river.bridge
	var up := -Vector3(river.point(river.bridge_at + 1.0).x - river.point(river.bridge_at).x, 0.0, river.point(river.bridge_at + 1.0).y - river.point(river.bridge_at).y).normalized()
	for i in 6:  # on the bridge, watching them come
		var at := b.deck_at(0.18 + 0.128 * i) + up * (b.width * 0.5 - 0.45)
		places.append([at, atan2(up.x, up.z), &"idle"])
	crowd.gather(places)
	_put_player(here)
	var out := river.point(_your_at + 5.0)
	_look = Vector3(out.x, here.y + 0.3, out.y)
	_turn_to(_look, 1.0)


func _others_set_theirs() -> void:
	for i in _setting.size():
		var t := create_tween()
		t.tween_interval(0.33 * i * randf_range(0.8, 1.2))
		t.tween_callback(func() -> void:
			var v: Villager = _setting[i][0]
			if v:
				v.script_play(&"gather")
			night.river.set_down(_setting[i][1]))


func _your_turn() -> void:
	_waiting = true
	_caption.text = "E  Set your lantern on the water"
	_caption.anchor_top = 0.72
	_caption.anchor_bottom = 0.72
	create_tween().tween_property(_caption, "modulate:a", 1.0, 0.5)


func _set_yours() -> void:
	_waiting = false
	create_tween().tween_property(_caption, "modulate:a", 0.0, 0.3)
	_yours = night.river.set_down(night.river.water_off(_your_at, night.river.home_side))
	_yours["pace"] = 1.0
	var a := AudioStreamPlayer.new()
	a.stream = preload("res://audio/movement/splash_02.wav")
	a.volume_db = -20.0
	a.pitch_scale = 1.3
	a.bus = &"Effects"
	add_child(a)
	a.play()
	_zoom(14.0, 6.0)


# --- over to you ------------------------------------------------------------------------------------

func _end() -> void:
	night.scene = null
	night.hush = 1.0
	night.crowd().release()
	var cast := _cast_of.duplicate()
	super()
	for v: Villager in cast:
		var post := night.post_of(v.building.def.id)
		if post and v.at_festival():
			v._walk_to(post)
	match part:
		Part.OPENING:
			_hud_says("The evening's yours", "Everyone's out tonight. When you're ready for the bell, find the mayor by the stage.")
		Part.SPEECH:
			_hud_says("The rope is yours", "It hangs by the door of the clock tower.")
		Part.RINGING:
			Festival.set_night(Festival.Night.RUNG)
			SaveGame.save()
