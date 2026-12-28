class_name RowanCrook
extends StaticBody3D
## Old Rowan's crook leaning on the bench at the lookout (plans/ending.md, phase 6), the very one he
## walks with. Once he's said it's yours, E picks it up (RowanWalk.take_crook: a trophy for the pegs
## at home). Standing on its foot at the origin, its loop up.

## The model lies along x: its foot this far down, its loop's top this far up (m).
const FOOT := 1.029
const TOP := 0.484


static func make() -> RowanCrook:
	var c := RowanCrook.new()
	c.name = "Crook"
	c.collision_mask = 0
	var m := model()
	m.transform = Transform3D(Basis(Vector3.UP, Vector3.RIGHT, Vector3.FORWARD), Vector3.UP * FOOT)
	c.add_child(m)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.3, FOOT + TOP, 0.3)
	shape.shape = box
	shape.position.y = (FOOT + TOP) / 2.0
	c.add_child(shape)
	c.yours()
	return c


## The crook as it comes: along x, the loop at +x.
static func model() -> MeshInstance3D:
	PersonBody._load_shared()
	var m := MeshInstance3D.new()
	m.mesh = PersonBody._tools[&"staff"][1]
	return m


## Yours to take now, or not yet (nothing to look at).
func yours() -> void:
	collision_layer = LookObject.LAYER if RowanWalk.done else 0


func prompt() -> String:
	return "E  Take Rowan's crook"


func interact() -> void:
	RowanWalk.take_crook(global_position + Vector3.UP)


func set_highlighted(_on: bool) -> void:
	pass
