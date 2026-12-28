class_name BellPiece
extends StaticBody3D
## A piece of the great bell lying where it was left (plans/ending.md; Bell keeps what's found): big
## old bronze you look at and pick up with E. Stand-in shapes for now (phase 2 has the models). It
## rests on whatever ground is under it when you come near (the canyon's can be dug away). The dog
## finds it and it glints as a TrophyFind does.

const BRONZE := Color("8a6a35")
const NEAR := 18.0
const SETTLE_EVERY := 0.5
const GLINT_SOUND := preload("res://audio/forge/glint.wav")

var piece: StringName
var _settle_in := 0.0
var _heard := false


static func make(id: StringName) -> BellPiece:
	var b := BellPiece.new()
	b.piece = id
	b.name = "BellPiece_%s" % id
	b.add_to_group("bell_piece")
	b.add_to_group("trophy_find")
	b.collision_layer = LookObject.LAYER
	b.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.2, 0.8, 1.2)
	shape.shape = box
	shape.position.y = 0.4
	b.add_child(shape)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = BRONZE
	mat.metallic = 0.7
	mat.roughness = 0.45
	mat.emission_enabled = true  # (a faint glint, so it can be spotted)
	mat.emission = Color("fff3c4")
	mat.emission_energy_multiplier = 0.12
	match id:
		&"clapper":  # a rod with a ball at its end, on its side
			var rod := CylinderMesh.new()
			rod.top_radius = 0.05
			rod.bottom_radius = 0.07
			rod.height = 0.9
			b._part(rod, mat, Vector3(0, 0.14, 0), Vector3(PI / 2, 0, 0.0))
			var ball := SphereMesh.new()
			ball.radius = 0.16
			ball.height = 0.32
			b._part(ball, mat, Vector3(0, 0.15, 0.45))
		&"crown":  # a stout loop, standing
			var loop := TorusMesh.new()
			loop.inner_radius = 0.17
			loop.outer_radius = 0.33
			b._part(loop, mat, Vector3(0, 0.3, 0), Vector3(PI / 2, 0, 0))
		_:  # the rim: a wide ring, leaning
			var ring := TorusMesh.new()
			ring.inner_radius = 0.48
			ring.outer_radius = 0.64
			b._part(ring, mat, Vector3(0, 0.2, 0), Vector3(0.25, 0, 0))
	return b


func _part(mesh: Mesh, mat: Material, at: Vector3, turn := Vector3.ZERO) -> void:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.position = at
	m.rotation = turn
	add_child(m)


func _physics_process(delta: float) -> void:
	_settle_in -= delta
	if _settle_in > 0.0:
		return
	_settle_in = SETTLE_EVERY
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null or player.global_position.distance_to(global_position) > NEAR:
		return
	var from := global_position + Vector3.UP * 0.6
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 40.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty() and not hit["collider"] is CharacterBody3D:
		global_position.y = (hit["position"] as Vector3).y
	if not _heard:
		_heard = true
		var sound := AudioStreamPlayer3D.new()
		sound.stream = GLINT_SOUND
		sound.volume_db = -12.0
		sound.max_distance = 30.0
		sound.bus = &"Effects"
		add_child(sound)
		sound.play()


func prompt() -> String:
	var n := Bell.piece_name(piece)
	return "E  Pick up %s of the great bell" % (n.left(1).to_lower() + n.substr(1))


func interact() -> void:
	var scene := get_tree().current_scene
	PopupText.spawn(scene, global_position + Vector3.UP * 1.2, "%s of the great bell!" % Bell.piece_name(piece), Trophies.FOUND_COLOR, 12)
	PopupText.spawn(scene, global_position + Vector3.UP * 0.9, "What it tells is on the noticeboard", Trophies.FOUND_COLOR, 8, 0.5)
	Music.play_cue(&"discovery")
	Bell.find(piece)  # (BellQuest takes it away)


func set_highlighted(_on: bool) -> void:
	pass
