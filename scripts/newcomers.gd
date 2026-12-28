class_name Newcomers
extends Node3D
## The families who move in after the first Lantern Festival (plans/ending.md, phase 7; Festival.families says who has,
## TownCrowd has them about the town). For their first days their boxes stand by their door, and the neighbours
## stop to look; after that, a planter. Made by VillageDecor.

const BOXES := "res://models/village/town_prop_%s.gltf"
## Beside the door [model, along the front, out from it, turned].
const MOVING := [["crates", 1.75, 0.5, 0.3], ["crates", 2.75, 0.35, -0.5], ["barrel", 3.5, 0.1, 0.0]]
const SETTLED := [["planter", 1.7, -0.25, 0.0]]
## How many days the boxes are out.
const UNPACKING := 3

var _shown := {}  # family -> [boxes out, its things]


func _ready() -> void:
	Festival.changed.connect(_sync)
	_sync.call_deferred()


func _sync() -> void:
	for i in Festival.FAMILIES.size():
		var here := i < Festival.families
		var boxes := here and Festival.held == 1 and Festival.day == 0 and Festival.since < int(Festival.FAMILIES[i][0]) + UNPACKING
		if _shown.has(i) and (not here or _shown[i][0] != boxes):
			for n: Node in _shown[i][1]:
				n.queue_free()
			_shown.erase(i)
		if here and not _shown.has(i):
			_shown[i] = [boxes, _put_out(String(Festival.FAMILIES[i][2]), MOVING if boxes else SETTLED)]
	var crowd := get_tree().get_first_node_in_group("town_crowd")
	if crowd:
		crowd.set("_dirty", true)


func _put_out(house_name: String, what: Array) -> Array:
	var out := []
	var house: TownHouse
	for h: TownHouse in get_tree().get_nodes_in_group("town_house"):
		if h.name == house_name:
			house = h
	if house == null or house.doorstep() == null:
		return out
	var step: Vector3 = house.doorstep()
	var front := house.global_basis.z.normalized()
	var along := house.global_basis.x.normalized()
	var way := 1.0 if (house.global_transform.affine_inverse() * step).x < 0.0 else -1.0  # (to the longer side of the door)
	for w: Array in what:
		var p := Prop.new()
		p.model = load(BOXES % w[0])
		p.snap_to_ground = true
		p.collision_from_mesh = true
		p.transform = Transform3D(Basis(Vector3.UP, house.global_rotation.y + float(w[3])), step + along * way * float(w[1]) + front * float(w[2]))
		add_child(p)
		out.append(p)
	if what == MOVING:
		var m := Marker3D.new()  # (somebody always stops to look)
		add_child(m)
		m.global_position = step + along * way * 1.9 + front * 2.1
		m.global_rotation.y = house.global_rotation.y + PI
		m.add_to_group("look_spot")
		out.append(m)
	return out
