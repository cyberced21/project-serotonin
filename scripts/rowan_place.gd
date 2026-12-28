class_name RowanPlace
extends Node3D
## Where Rowan's walk happens (plans/ending.md, phase 6): puts him by your door in the morning and
## takes him in for the night, always while you aren't looking; knows the way to each place; makes the
## lookout's bench a seat for two, with his crook leaning on it; and draws what's on the screen: his drawings,
## his words on the bench, and the credits, which play once while you stay seated. Made by VillageDecor.

## Where he waits or stops: on the ground (x, z). The smithy's and the board's go with them (offsets
## in their own frames).
const SPOTS := {&"grove": Vector2(54.0, 29.0), &"rocks": Vector2(6.0, 0.5), &"market": Vector2(84.6, 12.4), &"river": Vector2(118.6, 0.4)}
## The grove is off the paths, behind the row of houses: in and out by the alley between two of them.
const ALLEY := Vector3(59.5, 0.0, 16.0)
const BY_SMITHY := Vector3(6.5, 0.0, 6.0)
const BY_BOARD := Vector3(1.9, 0.0, 3.4)
## By your door: out from it, and to the side.
const BY_DOOR := Vector2(2.7, 0.5)
## He's about between these hours, waiting.
const HOURS := Vector2(5.5, 20.5)
## Further off than this, or behind you, he can come and go (m).
const UNSEEN := 25.0
const BEHIND_YOU := 10.0
const BENCH := "LookoutBench"
const PATH := "lookout_path"
## His hut on the hill, beside the path to the lookout, its back in the bank (Fixture mends it), where he stands by it (its frame), and from
## which hour he's on the bench instead. On a festival's night: by the fire (on the green).
const HUT := "rowans_hut"
const HUT_MODEL := preload("res://models/village/town_fx_rowans_hut.gltf")
const HUT_AT := Vector3(175.6, 0.0, -25.5)
const HUT_YAW := -PI / 2.0 - 0.1
const BY_HUT := Vector3(1.15, 0.0, 1.0)
const BENCH_FROM := 17.0
const FIRE_FROM := 18.0
const BY_FIRE := Vector2(-10.2, -10.2)
## Where the two of you sit, along the bench.
const APART := 0.45
## Round the end of the bench and in from the front (he cuts his corners).
const ROUND_BENCH: Array[Vector3] = [Vector3(2.3, 0.0, 1.4), Vector3(0.6, 0.0, 1.35)]
const CROOK_AT := Vector3(1.14, 0.0, -0.24)
const CROOK_LEAN := 0.23
const THEN := "res://art/then/%s.jpg"
## The credits: [heading, who], one after the other (the SOURCES.md files say who made what).
const CREDITS := [
	["Music", "RandomMind\nYoiyami\ncynicmusic (The Cynic Project)\nAlex McCulloch (Pro Sensory)\nTinyWorlds"],
	["Houses, animals and movements", "Quaternius"],
	["Models", "Kenney\nKay Lousberg\nloafbrr\nrubberduck\nAssetQuest"],
	["People", "MakeHuman and its community"],
	["Stone, roofs and wild plants", "Poly Haven"],
	["Sounds", "The recordists of Freesound\nSonniss"],
	["Made with", "Godot Engine\nBlender\nTerrain3D, by Cory Petkovsek, Roope Palmroos and contributors"],
	["", "And you, who lit the lamps again.\nThank you."],
]
const CREDIT_TIME := 5.0
const CREDIT_FADE := 1.2
## After his last words, and after sitting down again.
const BEFORE_CREDITS := 4.0

var rowan: RowanWalker
## Him at home, once the walk's behind you.
var neighbour: RowanNeighbour
var _neighbour_at := &""
var your_seat: Marker3D
var his_seat: Marker3D
var crook: RowanCrook
var _bench: Node3D
var _look_in := 0.0
var _going_home := false
var _layer: CanvasLayer
var _caption: Label
var _caption_left := 0.0
var _heading: Label
var _names: Label
var _sheet: PanelContainer
var _picture: TextureRect
var _credits := -1.0  # seconds into them; under 0: not running
var _sat := 0.0
var _quiet := false


func _ready() -> void:
	add_to_group("rowan_place")
	RowanWalk.changed.connect(_sync)
	_build_overlay()
	var hut := Fixture.new()
	hut.name = HUT
	hut.model = HUT_MODEL
	hut.doors_open = false
	hut.position = HUT_AT
	hut.rotation.y = HUT_YAW
	add_child(hut)
	_find_bench.call_deferred()


func _process(delta: float) -> void:
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = 0.5
		_put_out()
	if _caption_left > 0.0:
		_caption_left -= delta
	_caption.modulate.a = move_toward(_caption.modulate.a, 1.0 if _caption_left > 0.0 else 0.0, delta * 2.5)
	_roll(delta)
	var quiet := is_captioned() or are_credits_on() or _sheet.visible or is_seated() and is_instance_valid(rowan)
	if quiet != _quiet:  # (no tips over his words)
		_quiet = quiet
		Tutorial.hold_cards = quiet


# --- him --------------------------------------------------------------------------------------

func _put_out() -> void:
	if Worlds.entering or _player() == null:
		return
	var h := VillagerDay.hours(DayNight.time)
	var day := h >= HOURS.x and h < HOURS.y
	if is_instance_valid(rowan):
		var idle := rowan.doing == RowanWalker.Doing.WAITING or RowanWalk.done
		if (_going_home or idle and (not day or RowanWalk.done) or not RowanWalk.is_on() and not RowanWalk.done) \
				and _unseen(rowan.global_position):
			rowan.queue_free()
			rowan = null
			_going_home = false
		return
	_going_home = false
	_be_home(h)
	if RowanWalk.is_on() and day and not is_instance_valid(Tutorial.elder()):
		var at := door()
		if at != Vector3.INF and _unseen(at):
			put_at(at)


## Him living here: by his hut, on the bench, by the fire, or in bed; moved while you aren't looking.
func _be_home(h: float) -> void:
	var want := &""
	if RowanWalk.home:
		var late := VillagerDay.evening_hours(DayNight.time)
		if Festival.is_on() and Festival.day == Festival.DAYS and late >= FIRE_FROM and late < Festival.TILL:  # (down there before you are)
			want = &"fire"
		elif h >= HOURS.x + 1.0 and h < BENCH_FROM:
			want = &"hut"
		elif h >= BENCH_FROM and h < HOURS.y - 0.2:
			want = &"bench"
	if want == _neighbour_at and (want == &"" or is_instance_valid(neighbour)):
		return
	if is_instance_valid(neighbour) and not _unseen(neighbour.global_position):
		return
	var to := _home_spot(want)
	if want != &"" and (to == Transform3D() or not _unseen(to.origin)):
		return
	if is_instance_valid(neighbour):
		neighbour.free()
	neighbour = null
	_neighbour_at = want
	if want == &"":
		return
	neighbour = RowanNeighbour.new()
	neighbour.name = "RowanAtHome"
	neighbour.place = self
	neighbour.seat = his_seat if want == &"bench" else null
	neighbour.position = to_local(to.origin)
	neighbour.rotation.y = to.basis.get_euler().y
	add_child(neighbour)


func _home_spot(what: StringName) -> Transform3D:
	match what:
		&"bench":
			return his_seat.global_transform if his_seat else Transform3D()
		&"hut":
			for f: Node3D in get_tree().get_nodes_in_group("fixture"):
				if f.name == HUT:
					return f.global_transform.orthonormalized() * Transform3D(Basis.IDENTITY, BY_HUT)
			return his_seat.global_transform * Transform3D(Basis.IDENTITY, Vector3(-1.5, 0.0, 1.0)) if his_seat else Transform3D()
		&"fire":
			var t := (get_parent() as VillageDecor).frame(BY_FIRE, 0.0)
			var fire := (get_parent() as VillageDecor).frame(Vector2(-12.6, -8.7), 0.0).origin
			t.basis = Basis(Vector3.UP, atan2(fire.x - t.origin.x, fire.z - t.origin.z))
			return t
	return Transform3D()


## Him, at `at`, facing you (or where you'll come from).
func put_at(at: Vector3) -> RowanWalker:
	rowan = RowanWalker.new()
	rowan.name = "Rowan"
	rowan.place = self
	rowan.position = to_local(at)
	var home := get_tree().get_first_node_in_group("home") as Node3D
	if home:
		var to := home.global_position - at
		rowan.rotation.y = atan2(to.x, to.z)
	add_child(rowan)
	return rowan


## He's off, once you look away.
func send_home() -> void:
	_going_home = true


## By your door, to one side of it.
func door() -> Vector3:
	var home := get_tree().get_first_node_in_group("home")
	var m: Node3D = home.call("door_point") if home else null
	if m == null:
		return Vector3.INF
	var out := m.global_position - (home as Node3D).global_position
	out.y = 0.0
	out = out.normalized()
	return m.global_position + out * BY_DOOR.x + out.cross(Vector3.UP) * BY_DOOR.y


## You can't see `at`: far off, behind you, or you're indoors or in bed.
func _unseen(at: Vector3) -> bool:
	var player := _player()
	var home := get_tree().get_first_node_in_group("home")
	if home and (home.get("sleeping") or home.call("inside", player.global_position)):
		return true
	var to := at - player.global_position
	return to.length() > UNSEEN or to.length() > BEHIND_YOU and to.normalized().dot(-player.global_basis.z) < -0.2


func _player() -> Node3D:
	return get_tree().get_first_node_in_group("player") as Node3D


# --- the way ----------------------------------------------------------------------------------

func spot(stop: StringName) -> Vector3:
	match stop:
		&"smithy":
			for b in get_tree().get_nodes_in_group("building"):
				if b.get("def").id == Tools.SMITHY:
					return (b as Node3D).global_transform * BY_SMITHY
		&"board":
			var board := get_tree().get_first_node_in_group("noticeboard") as Node3D
			if board:
				return board.global_transform * BY_BOARD
		&"bench":
			if _bench:
				return _bench.global_transform * Vector3(-APART, 0.0, 0.75)
	if SPOTS.has(stop):
		return Vector3(SPOTS[stop].x, 0.0, SPOTS[stop].y)
	return Vector3.INF


## The corners he walks by from `from` to the next place: the village's paths, then up the hill by
## its own path.
func way_to(stop: StringName, from: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	var to := spot(stop)
	if to == Vector3.INF:
		return out
	var paths := get_tree().get_first_node_in_group("village_paths") as VillagePaths
	var climb := _hill_path() if stop == &"bench" else PackedVector3Array()
	var gate := climb[0] if not climb.is_empty() else to
	var grove := Vector3(SPOTS[&"grove"].x, from.y, SPOTS[&"grove"].y)
	if stop == &"grove":
		gate = ALLEY
	elif from.distance_to(grove) < 3.0:
		out.append(ALLEY)
		from = ALLEY
	if paths:
		out.append_array(paths.route(from, gate))
	else:
		out.append(gate)
	if not climb.is_empty():
		out.append_array(climb.slice(1))
		for p: Vector3 in ROUND_BENCH:
			out.append(_bench.global_transform * p)
	if gate != to:
		out.append(to)
	return out


func _hill_path() -> PackedVector3Array:
	var out := PackedVector3Array()
	var layout: Variant = JSON.parse_string(FileAccess.get_file_as_string(LayoutAnchors.layout_path))
	if layout is Dictionary:
		for t in layout.get("terrain", []):
			if t.get("id", "") == PATH:
				for p in t["points"]:
					out.append(Vector3(float(p[0]), 0.0, float(p[1])))
	return out


# --- the bench --------------------------------------------------------------------------------

func _find_bench() -> void:
	_bench = get_tree().current_scene.find_child(BENCH, true, false) as Node3D if get_tree().current_scene else null
	if _bench == null:
		return
	your_seat = _seat("YourSeat", APART)
	his_seat = _seat("HisSeat", -APART)
	_sync()


func _seat(seat_name: String, x: float) -> Marker3D:
	var m := Marker3D.new()
	m.name = seat_name
	m.position = Vector3(x, 0.0, 0.05)
	m.set_meta(&"kind", &"lookout")
	m.add_to_group("seat")
	_bench.add_child(m)
	return m


func is_seated() -> bool:
	var player := _player()
	return player != null and your_seat != null and player.get("seat") == your_seat


func _sync() -> void:
	if RowanWalk.done and not RowanWalk.crook_taken:
		lean_crook()
	if crook:
		crook.yours()
		if RowanWalk.crook_taken or not RowanWalk.done and not (is_instance_valid(rowan) and rowan.doing == RowanWalker.Doing.SITTING):
			crook.queue_free()
			crook = null


## His crook against the end of the bench's back, on your side.
func lean_crook() -> void:
	if crook or _bench == null or RowanWalk.crook_taken:
		return
	crook = RowanCrook.make()
	_bench.add_child(crook)
	crook.transform = Transform3D(Basis(Vector3.BACK, CROOK_LEAN), CROOK_AT)


# --- on the screen ----------------------------------------------------------------------------

func caption(text: String, time := 4.0) -> void:
	_caption.text = text
	_caption.modulate.a = 0.0
	_caption_left = time


func is_captioned() -> bool:
	return _caption_left > 0.0


## His drawing of a place, up beside the place itself. False if there's none.
func show_drawing(id: String) -> bool:
	var file := THEN % id
	if id.is_empty() or not ResourceLoader.exists(file):
		return false
	_picture.texture = load(file)
	_sheet.visible = true
	var t := _sheet.create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.tween_property(_sheet, "modulate:a", 1.0, 0.5).from(0.0)
	t.tween_property(_sheet, "rotation", -0.035, 0.6).from(-0.12)
	Sfx.play_ui(&"open")
	return true


func hide_drawing() -> void:
	if not _sheet.visible:
		return
	var t := _sheet.create_tween()
	t.tween_property(_sheet, "modulate:a", 0.0, 0.5)
	t.tween_callback(func() -> void: _sheet.visible = false)


func drawing_texture() -> Texture2D:
	return _picture.texture


func _build_overlay() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 2
	add_child(_layer)
	_caption = _text(28, 0.76)
	_caption.modulate.a = 0.0
	_heading = _text(22, 0.62)
	_heading.add_theme_color_override("font_color", Color("ffd98f"))
	_names = _text(28, 0.66)
	_heading.modulate.a = 0.0
	_names.modulate.a = 0.0
	_sheet = PanelContainer.new()
	var paper := NoticeboardPanel._box(NoticeboardPanel.PAPER, NoticeboardPanel.PAPER.darkened(0.25), 1, 14)
	paper.shadow_color = Color(0, 0, 0, 0.35)
	paper.shadow_size = 14
	_sheet.add_theme_stylebox_override("panel", paper)
	_sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.anchor_left = 0.035
	_sheet.anchor_right = 0.375
	_sheet.anchor_top = 0.5
	_sheet.anchor_bottom = 0.5
	_sheet.grow_vertical = Control.GROW_DIRECTION_BOTH
	_picture = TextureRect.new()
	_picture.expand_mode = TextureRect.EXPAND_FIT_HEIGHT_PROPORTIONAL
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.add_child(_picture)
	_sheet.visible = false
	_layer.add_child(_sheet)


func _text(font_size: int, high: float) -> Label:
	var l := NoticeboardPanel._label("", font_size, Color("fff1d6"))
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.02, 0.55))
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.anchor_left = 0.2
	l.anchor_right = 0.8
	l.anchor_top = high
	l.anchor_bottom = high
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(l)
	return l


# --- the credits ------------------------------------------------------------------------------

func are_credits_on() -> bool:
	return _credits >= 0.0


## Over the view, a name or a few at a time, once you've sat still a while after his last words. Stand
## up and they stop; sit down again and they start over, till you've seen them once.
func _roll(delta: float) -> void:
	if not RowanWalk.done or RowanWalk.credits_seen or not is_seated():
		_sat = 0.0
		if _credits >= 0.0:
			_credits = -1.0
			_show_hud(true)
		_heading.modulate.a = move_toward(_heading.modulate.a, 0.0, delta * 2.0)
		_names.modulate.a = move_toward(_names.modulate.a, 0.0, delta * 2.0)
		return
	_sat += delta
	if _sat < BEFORE_CREDITS or is_captioned():
		return
	if _credits < 0.0:
		_credits = 0.0
		_show_hud(false)
	_credits += delta
	var i := int(_credits / CREDIT_TIME)
	if i >= CREDITS.size():
		_credits = -1.0
		_show_hud(true)
		RowanWalk.credits_done()
		return
	var t := fmod(_credits, CREDIT_TIME)
	var a := smoothstep(0.0, CREDIT_FADE, t) * (1.0 - smoothstep(CREDIT_TIME - CREDIT_FADE * 0.7, CREDIT_TIME, t))
	_heading.text = CREDITS[i][0]
	_names.text = CREDITS[i][1]
	_heading.modulate.a = a
	_names.modulate.a = a


func _show_hud(on: bool) -> void:
	var hud := get_tree().get_first_node_in_group("hud") as CanvasLayer
	if hud:
		hud.visible = on


func _exit_tree() -> void:
	if _quiet:
		Tutorial.hold_cards = false
