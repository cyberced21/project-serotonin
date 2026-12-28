class_name GreatBell
extends Node3D
## The great bell, whole again (plans/ending.md, phase 3): hung by its top (this node), with the line
## you chose for it round the front and the old words behind. ring() swings it and tolls it over the
## valley, softer and duller the farther off you are, and a little late.
## The model is tools/blender/great_bell.py --new.

const MODEL := preload("res://models/bell/great_bell.glb")
const HEADSTOCK := preload("res://models/bell/headstock.glb")
const TOLL := preload("res://audio/bell/toll.wav")
## From the hanging point down to the lip (m).
const DROP := 1.12
## Seconds from one toll to the next (a whole swing there and back).
const BEAT := 3.3
const SWING := 0.42  # (radians, at its widest)
## How far off it's still at half its loudness (m), and how fast its sound comes to you (m/s).
const CARRIES := 45.0
const SOUND_SPEED := 340.0

signal tolled

var _hung: Node3D  # turns about its pins
var _clapper: Node3D
var _words: Array[Node3D] = []
var _left := 0  # tolls still to come
var _t := 0.0  # into the swing (s)
var _db := 0.0  # how far under her full voice
var _wide := 0.0  # how widely it swings now (radians)


## One to put up; `beam`: with the oak beam it hangs by in the tower.
static func make(beam := false) -> GreatBell:
	var b := GreatBell.new()
	b.name = "GreatBell"
	b._hung = MODEL.instantiate() as Node3D
	b.add_child(b._hung)
	for m: MeshInstance3D in b._hung.find_children("*", "MeshInstance3D", true, false):
		m.visibility_range_end = 260.0 if m.name == &"Bell" else 60.0
		for i in m.mesh.get_surface_count():
			var mat := m.mesh.surface_get_material(i) as BaseMaterial3D
			mat.metallic = minf(mat.metallic, BellPiece.METAL)
		if String(m.name).begins_with("Words"):
			b._words.append(m)
		elif m.name == &"Clapper":
			b._clapper = m
	if beam:
		var stock := HEADSTOCK.instantiate() as Node3D
		b.add_child(stock)
		for m: MeshInstance3D in stock.find_children("*", "MeshInstance3D", true, false):
			m.visibility_range_end = 120.0
	b.set_process(false)
	return b


func _ready() -> void:
	Bell.changed.connect(_show_words)
	_show_words()


func _show_words() -> void:
	for i in _words.size():
		_words[i].visible = i == Bell.line


## Swings up and tolls `times`, `db` under her full voice (the hours are gentler than a festival).
func ring(times := 3, db := 0.0) -> void:
	_db = db
	if _left == 0 and _wide < 0.02:
		_t = 0.0
	_left += times
	set_process(true)


func is_ringing() -> bool:
	return _left > 0


func _process(delta: float) -> void:
	var before := _t
	_t += delta
	_wide = move_toward(_wide, SWING if _left > 0 else 0.0, delta * (0.26 if _left > 0 else 0.055))
	var turn := TAU * _t / BEAT
	_hung.rotation.x = _wide * sin(turn)
	if _clapper:
		_clapper.rotation.x = _wide * 0.75 * sin(turn - 0.9)
	# (it strikes once a swing, near its widest)
	if _left > 0 and floorf(_t / BEAT - 0.3) > floorf(before / BEAT - 0.3) and _wide > SWING * 0.4:
		_left -= 1
		toll(_db)
	if _left == 0 and _wide <= 0.0:
		_hung.rotation.x = 0.0
		if _clapper:
			_clapper.rotation.x = 0.0
		set_process(false)


## One stroke, heard over the valley. `db` under its full voice for a tap.
func toll(db := 0.0) -> void:
	tolled.emit()
	var ear := get_viewport().get_camera_3d()
	var late := ear.global_position.distance_to(global_position) / SOUND_SPEED if ear else 0.0
	var a := AudioStreamPlayer3D.new()
	a.stream = TOLL
	a.volume_db = db
	a.bus = &"Effects"
	a.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	a.unit_size = CARRIES
	a.max_db = 0.0
	a.panning_strength = 0.6
	a.attenuation_filter_cutoff_hz = 1400.0  # (far off, only its low hum)
	a.attenuation_filter_db = -20.0
	add_child(a)
	a.finished.connect(a.queue_free)
	if late > 0.03:
		get_tree().create_timer(late).timeout.connect(func() -> void:
			if is_instance_valid(a):
				a.play())
	else:
		a.play()
