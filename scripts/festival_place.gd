class_name FestivalPlace
extends Prop
## Where one of the festival's jobs is done (Festival.JOBS): Ollie's grill, Rosa's bread table, the
## bonfire. E hands over what you have for it, and it fills up: the model's numbered pieces (KitFish1,
## KitBread2, KitLogs3...) come in one after another.

const POP := 0.3
const PIECES := {&"fish": "KitFish", &"wheat": "KitBread", &"logs": "KitLogs"}

var job: StringName
var _pieces: Array[MeshInstance3D] = []
var _surfaces: Array[MeshInstance3D] = []
var _said: Label3D


func _ready() -> void:
	super()
	add_to_group("festival_place")
	for m: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		_surfaces.append(m)
		if String(m.name).contains(PIECES[job]):
			_pieces.append(m)
	_pieces.sort_custom(func(a: MeshInstance3D, b: MeshInstance3D) -> bool: return String(a.name) < String(b.name))
	if job == &"logs":  # (you don't walk through the stack)
		var s := CollisionShape3D.new()
		var c := CylinderShape3D.new()
		c.radius = 0.8
		c.height = 1.7
		s.shape = c
		s.position.y = 0.85
		add_child(s)
	Festival.changed.connect(func() -> void: _fill(true))
	Festival.night_changed.connect(func() -> void: _fill(false))
	_fill(false)


## How many of its pieces are in: all once the job's done, one from the first gift.
## On the night it's full whatever you brought: the town saw to the rest.
func filled() -> int:
	if Festival.night != Festival.Night.NONE:
		return _pieces.size()
	var n := Festival.amount(job)
	return clampi(int(float(n) / Festival.need(job) * _pieces.size()), 1 if n > 0 else 0, _pieces.size())


func _fill(pop: bool) -> void:
	var n := filled()
	for i in _pieces.size():
		var on := i < n
		if on and pop and not _pieces[i].visible:
			_pieces[i].scale = Vector3.ONE * 0.01
			create_tween().tween_property(_pieces[i], "scale", Vector3.ONE, POP).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_pieces[i].visible = on


func prompt() -> String:
	var j: Dictionary = Festival.JOBS[job]
	if Festival.is_done(job) or Festival.night != Festival.Night.NONE:
		return j["place"]
	var so_far := "%d of %d" % [Festival.amount(job), Festival.need(job)]
	if Festival.have(job) == 0:
		return "%s: wants %s (%s)" % [j["place"], j["what"], so_far]
	return "E  Give %s for the festival (%s)" % [j["what"], so_far]


func interact() -> void:
	var j: Dictionary = Festival.JOBS[job]
	if Festival.is_done(job) or Festival.night != Festival.Night.NONE:
		return
	if Festival.give(job) == 0:
		_say("%d %s still wanted." % [Festival.need(job) - Festival.amount(job), j["what"]])
		return
	var tok := AudioStreamPlayer3D.new()
	tok.stream = VillageDecor.TOK
	tok.volume_db = -4.0
	add_child(tok)
	tok.finished.connect(tok.queue_free)
	tok.play()
	_say(j["all"] if Festival.is_done(job) else j["some"])


func _say(text: String) -> void:
	if is_instance_valid(_said):
		_said.queue_free()
	_said = Villager.speech(self, text)


func set_highlighted(on: bool) -> void:
	for s in _surfaces:
		OldTownLook.highlight(s, on)
