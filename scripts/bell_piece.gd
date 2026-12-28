class_name BellPiece
extends StaticBody3D
## A piece of the great bell lying where it was left (plans/ending.md; Bell keeps what's found): big
## old bronze you look at and pick up with E. It rests on whatever ground is under it when you come near (the canyon's can be dug away). The dog
## finds it and it glints as a TrophyFind does. The crown has a fallen rock on it, to be broken off first
## (pin). One brought home stands on_show in Greta's yard, to look at.

const MODELS := "res://models/bell/%s.glb"  # (tools/blender/great_bell.py)
const NEAR := 18.0
const SETTLE_EVERY := 0.5
const GLINT_SOUND := preload("res://audio/forge/glint.wav")

const ROCK := "res://scenes/iron_rock.tscn"  # (takes a copper pick)
const ROCK_OFF := Vector3(1.12, 0.0, 0.15)  # (on its far side: the loops stick out to -x)
const ROCK_SIZE := 0.72
## The bronze's metal, as a share of the picture's: all metal is black in the shade, with nothing to mirror.
const METAL := 0.45
const ICE: Array[Vector3] = [Vector3(2.5, 1.15, 6), Vector3(4.4, 0.7, 5), Vector3(0.6, 0.45, 3)]

var piece: StringName
var on_show := false
var _rock: ResourceNode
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
	var box: AABB
	var model := (load(MODELS % id) as PackedScene).instantiate() as Node3D
	model.name = "Model"
	b.add_child(model)
	for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		box = m.get_aabb()  # (the glb is one mesh at its origin)
		m.visibility_range_end = 90.0
		(m.mesh.surface_get_material(0) as BaseMaterial3D).metallic = METAL
	var shape := CollisionShape3D.new()
	var solid := BoxShape3D.new()
	solid.size = box.size.max(Vector3(0.4, 0.3, 0.4))
	shape.shape = solid
	shape.position = box.get_center()
	b.add_child(shape)
	return b


## A dim warm light on it, for one lying in the dark of a cave.
func glimmer() -> void:
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.82, 0.55)
	light.light_energy = 1.6
	light.omni_range = 3.6
	light.position = Vector3(-0.5, 1.3, 0.6)
	light.distance_fade_enabled = true
	light.distance_fade_begin = 25.0
	light.distance_fade_length = 8.0
	add_child(light)


## Ice grown up round it (the Frost Vault's): a few clumps of spikes, tall and thin, none alike.
func ice_over() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	for clump: Vector3 in ICE:  # (angle, how tall, how many)
		for i in int(clump.z):
			var a := clump.x + rng.randf_range(-0.42, 0.42)
			var cone := CylinderMesh.new()
			cone.top_radius = 0.0
			cone.height = clump.y * (1.0 if i == 0 else rng.randf_range(0.3, 0.75))
			cone.bottom_radius = 0.05 + cone.height * 0.09
			cone.radial_segments = 6
			cone.rings = 1
			var spike := MeshInstance3D.new()
			spike.mesh = cone
			spike.material_override = VeiledHollow.ice_material()
			var out := Vector3(cos(a), 0.0, sin(a))
			spike.position = out * rng.randf_range(0.64, 0.92) + Vector3.UP * cone.height * 0.36
			spike.rotation = Vector3(out.z, 0.0, -out.x) * rng.randf_range(-0.15, 0.35)
			add_child(spike)


## In Greta's yard: nothing to find any more, something to look at (and solid).
func show_off() -> void:
	on_show = true
	remove_from_group("trophy_find")
	collision_layer |= 1


## A fallen rock lies on it till it's broken.
func pin() -> void:
	_rock = (load(ROCK) as PackedScene).instantiate() as ResourceNode
	_rock.save_id = &"bell_crown_rock"
	_rock.required_level = 1  # (the pick decides, not your mining)
	_rock.name = "BellCrownRock"
	_rock.show_respawn_timer = false
	_rock.show_respawn_ghost = false
	_rock.position = ROCK_OFF
	_rock.scale = Vector3.ONE * ROCK_SIZE
	add_child(_rock)
	_rock.depleted.connect(func(_n: ResourceNode) -> void:
		var rock := _rock
		_rock = null
		Bell.free_crown()
		get_tree().create_timer(4.0).timeout.connect(func() -> void:  # (once its rubble has settled)
			if is_instance_valid(rock):
				rock.queue_free()))


func pinned() -> bool:
	return _rock != null


func _physics_process(delta: float) -> void:
	if on_show:  # (it's solid, and stands where it was put)
		return
	_settle_in -= delta
	if _settle_in > 0.0:
		return
	_settle_in = SETTLE_EVERY
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null or player.global_position.distance_to(global_position) > NEAR:
		return
	var from := global_position + Vector3.UP * 0.6
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 40.0, 1)
	if _rock:
		q.exclude = [_rock.get_rid()]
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
	if on_show:
		return "E  Look at %s" % (n.left(1).to_lower() + n.substr(1))
	if pinned():
		return "%s, held fast under a fallen rock" % n
	return "E  Pick up %s of the great bell" % (n.left(1).to_lower() + n.substr(1))


func interact() -> void:
	if on_show:
		Villager.speech(self, Bell.story(piece))
		return
	if pinned():
		return
	var scene := get_tree().current_scene
	PopupText.spawn(scene, global_position + Vector3.UP * 1.2, "%s of the great bell!" % Bell.piece_name(piece), Trophies.FOUND_COLOR, 12)
	PopupText.spawn(scene, global_position + Vector3.UP * 0.9, "Off to Greta's yard with it", Trophies.FOUND_COLOR, 8, 0.5)
	Music.play_cue(&"discovery")
	Bell.find(piece)  # (BellQuest takes it away)


func set_highlighted(_on: bool) -> void:
	pass
