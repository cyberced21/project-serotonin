class_name Prop
extends StaticBody3D
## A piece of set dressing from a .glb (benches, lamps, barrels...): instances the model with the
## shared palette material and, unless turned off, one box collider around the whole thing.

const PALETTE := preload("res://materials/node_palette.tres")

@export var model: PackedScene
@export var collide := true
## Exact collision box, centred on the prop's origin, instead of one fitted around the model
## (the parkour blocks: mantle and step heights depend on it).
@export var collision_size := Vector3.ZERO
## Collide with the model's own shape (ramps you run up, arches you pass under) instead of a box.
@export var collision_from_mesh := false
## Stand on the terrain wherever it's placed (props out on uneven ground), sunk this far in.
@export var snap_to_ground := false
@export var sink := 0.05
## Keep the model's own materials (the CC0 pack pieces with painted textures, models/mine/)
## instead of the palette.
@export var own_materials := false
## The model's size (picked CC0 models come at all scales: a toy windmill, a 2 m high wall).
@export var model_scale := Vector3.ONE

var _radius := 0.5  # half the widest side of the model's footprint


func _ready() -> void:
	add_to_group("prop")
	if snap_to_ground:
		var terrain := get_tree().get_first_node_in_group("terrain") as Terrain3D
		var h: float = terrain.data.get_height(global_position) if terrain and terrain.data else NAN
		if not is_nan(h):
			global_position.y = h - sink
	model = OldTownLook.town_model(model)
	var inst := model.instantiate() as Node3D
	inst.scale *= model_scale  # (on top of any scale the model's own root has)
	add_child(inst)
	var bounds := AABB()
	var first := true
	for m in inst.find_children("*", "MeshInstance3D", true, false):
		var mesh := m as MeshInstance3D
		if OldTownLook.is_piece(mesh):
			OldTownLook.apply(mesh)
		elif not own_materials and not Building._is_kit_piece(mesh):
			PaletteMaterial.apply(mesh)
		if String(mesh.name).begins_with("Lamp"):  # lamp posts light up after dark
			DayNightSky.make_glow(mesh, true)
		var box := global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
		bounds = box if first else bounds.merge(box)
		first = false
	if not first:
		_radius = maxf(bounds.size.x, bounds.size.z) * 0.5
	if collide and collision_from_mesh:
		for m in inst.find_children("*", "MeshInstance3D", true, false):
			var mesh := m as MeshInstance3D
			if OldTownLook.is_piece(mesh) and not OldTownLook.is_solid(mesh):
				continue
			var shape := CollisionShape3D.new()
			shape.shape = MeshReads.trimesh(mesh.mesh)
			add_child(shape)
			shape.global_transform = mesh.global_transform
	elif collide and not first:
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		var exact := collision_size != Vector3.ZERO
		(shape.shape as BoxShape3D).size = collision_size if exact else bounds.size
		shape.position = Vector3.ZERO if exact else bounds.get_center()
		add_child(shape)


## Half the widest side of its footprint, for keeping scenery clear of it.
func footprint_radius() -> float:
	for c in get_children():
		var box := (c as CollisionShape3D).shape as BoxShape3D if c is CollisionShape3D else null
		if box:
			return maxf(box.size.x, box.size.z) * 0.5
	return _radius
