class_name CanyonUse
extends StaticBody3D
## Something in the canyon E does something with (CanyonWorks: the winch, a ladder, the hut's door):
## a box the crosshair finds (LookObject.LAYER, nothing collides with it) that says what E does
## (prompt) and does it (interact), both handed in.

var prompt_fn: Callable
var act_fn: Callable


static func make(size: Vector3, prompt_: Callable, act: Callable) -> CanyonUse:
	var u := CanyonUse.new()
	u.prompt_fn = prompt_
	u.act_fn = act
	u.collision_layer = LookObject.LAYER
	u.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	u.add_child(shape)
	return u


func prompt() -> String:
	return prompt_fn.call() if prompt_fn.is_valid() else ""


func interact() -> void:
	if act_fn.is_valid():
		act_fn.call()


func set_highlighted(_on: bool) -> void:
	pass
