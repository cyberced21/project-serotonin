class_name BellRope
extends StaticBody3D
## The great bell's rope (plans/ending.md, phase 5), let down the front of the clock tower for the
## festival's night: yours to pull once the mayor's had his say. A child of the tower's Fixture.

const AT := Vector3(1.75, 0.0, 3.95)  # its foot, in the tower's frame, beside the door
const TOP := 16.4
const LOW := 1.05

var night: FestivalNight
var _rope: Node3D
var _mats: Array[StandardMaterial3D] = []


func _ready() -> void:
	collision_layer = Villager.NPC_LAYER
	collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := CylinderShape3D.new()
	box.radius = 0.22
	box.height = 1.6
	shape.shape = box
	shape.position.y = 1.4
	add_child(shape)
	_rope = Node3D.new()
	add_child(_rope)
	_bar(Color("9c7f55"), 0.022, LOW, TOP)
	_bar(Color("a63a2c"), 0.05, LOW + 0.25, LOW + 1.15)  # the woollen grip
	_bar(Color("e4d6b4"), 0.052, LOW + 0.58, LOW + 0.82)
	_bar(Color("9c7f55"), 0.045, LOW - 0.02, LOW + 0.09)  # its knot


func _bar(color: Color, r: float, from: float, to: float) -> void:
	var m := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = to - from
	c.radial_segments = 10
	c.rings = 1
	m.mesh = c
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.95
	m.material_override = mat
	_mats.append(mat)
	_rope.add_child(m)
	m.position.y = (from + to) / 2.0


## Down, and up again with the bell's swing.
func pull(times := 3) -> void:
	var t := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	for i in times:
		t.tween_property(_rope, "position:y", -0.45, GreatBell.BEAT * 0.4)
		t.tween_property(_rope, "position:y", 0.1, GreatBell.BEAT * 0.6)
	t.tween_property(_rope, "position:y", 0.0, 1.0)


func prompt() -> String:
	match Festival.night:
		Festival.Night.ROPE:
			return "E  Ring the great bell"
		Festival.Night.PARTY:
			return "The bell's rope (after a word with the mayor)" if Festival.is_small() else "The bell's rope (after the mayor's speech)"
	return "The bell's rope"


func interact() -> void:
	if Festival.night == Festival.Night.ROPE:
		night.ring()


func set_highlighted(on: bool) -> void:
	for m in _mats:
		m.emission_enabled = on
		m.emission = Color(0.16, 0.12, 0.06)
