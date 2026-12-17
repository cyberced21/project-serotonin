class_name FarmKit
extends StaticBody3D
## Rosa's basket at the edge of Goldmeadow's wood (plans/goldmeadow-farm.md): E takes the stone hoe,
## the little can and a starter bag of seed, with her note. Afterwards, on a morning you've no seed
## at all and nothing planted, it has a few wheat seed again (FarmPlots.kit_offer): never stuck.
## Made by FarmWood at the corner of the wood nearest the road.

const NOTE := "For whoever clears the old field:\na hoe, a can, and seed to start.\n— Rosa"

var plots: FarmPlots


func _ready() -> void:
	add_to_group("farm_kit")
	collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.7, 0.5, 0.5)
	shape.shape = box
	shape.position.y = 0.25
	add_child(shape)
	_build_look()


func prompt() -> String:
	if plots == null:
		return ""
	if not plots.kit_taken:
		return "E  Rosa's basket: a hoe, a can, seed"
	return "E  Rosa's basket: a few seed" if not plots.kit_offer().is_empty() else "Rosa's basket (empty)"


func interact() -> void:
	if plots == null:
		return
	var first := not plots.kit_taken
	var got := plots.take_kit()
	if got.is_empty():
		return
	var y := 1.3
	if first:
		PopupText.spawn(get_parent(), global_position + Vector3.UP * 1.9, NOTE, Color(1.0, 0.95, 0.85), 9)
		y = 0.9
		var player := get_tree().get_first_node_in_group("player")
		if player:
			player.call("equip_now", &"hoe")
	for item in got:
		PopupText.spawn(get_parent(), global_position + Vector3.UP * y, "+%d %s" % [got[item], Items.display_name(item)],
			Skills.color(&"farming"), 8)
		y += 0.25
	Sfx.play(preload("res://audio/country/hay_rustle.mp3"), 1.1, -6.0)


func set_highlighted(_on: bool) -> void:
	pass


## A wicker basket with a cloth over it and two seed bags, a hoe leaning on it (code-made for now).
func _build_look() -> void:
	var wicker := Color(0.62, 0.45, 0.25)
	_mesh(_cyl(0.26, 0.22, 0.32), Vector3(0, 0.16, 0), Vector3.ZERO, wicker)
	_mesh(_cyl(0.27, 0.27, 0.03), Vector3(0, 0.31, 0), Vector3.ZERO, wicker.darkened(0.15))
	var handle := TorusMesh.new()
	handle.inner_radius = 0.2
	handle.outer_radius = 0.23
	_mesh(handle, Vector3(0, 0.32, 0), Vector3(PI * 0.5, 0, 0), wicker.darkened(0.1))
	_mesh(_cyl(0.08, 0.07, 0.14), Vector3(0.09, 0.38, 0.05), Vector3.ZERO, Color(0.85, 0.78, 0.6))
	_mesh(_cyl(0.07, 0.06, 0.12), Vector3(-0.1, 0.37, -0.04), Vector3.ZERO, Color(0.7, 0.8, 0.62))
	var cloth := BoxMesh.new()
	cloth.size = Vector3(0.3, 0.01, 0.22)
	_mesh(cloth, Vector3(0, 0.33, 0.08), Vector3(0.2, 0.3, 0), Color(0.86, 0.36, 0.32))
	var hoe := PlayerFarming.make_tool(&"hoe", 0)
	for m in hoe.find_children("*", "MeshInstance3D", true, false):
		(m as MeshInstance3D).layers = 1
		(m as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	hoe.position = Vector3(0.3, 0.0, 0.05)
	hoe.rotation = Vector3(0, 0, 0.35)
	add_child(hoe)


func _mesh(mesh: Mesh, at: Vector3, turn: Vector3, col: Color) -> void:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.9
	m.material_override = mat
	m.position = at
	m.rotation = turn
	add_child(m)


static func _cyl(top: float, bottom: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = 14
	return c
