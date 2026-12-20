class_name Haven
extends Node3D
## The hidden haven deep in the Pinewood (plans/world-pass.md, phase 7): a secret glade behind a
## thicket, a spring-fed pool, a mossy ruin, old trees, a log to sit on (its dressing is in the
## scene). It keeps the forest's own trees and scenery out ("keep_clear", `radius`), and the first
## time you find it a pressed-flower trophy lies by the pool (TrophyFind, kind &"flower"): once per
## world, remembered here.

@export var radius := 18.0
## Its spring pool (a WaterBody): up here, its water sits at the glade's height (the terrain
## generator digs it there), so it's lifted to match before it sets itself up.
@export var pool_path := NodePath("HavenPool")
## Where the flower lies, in the haven's frame.
@export var flower_at := Vector3(2.5, 0.0, -1.0)

var _found := false
var _flower: TrophyFind


func _ready() -> void:
	add_to_group("keep_clear")
	_lift_pool()
	_dress()
	SaveGame.register(&"haven", self)
	_put_flower.call_deferred()


func _lift_pool() -> void:
	var pool := get_node_or_null(pool_path) as Node3D
	var terrain := get_tree().get_first_node_in_group("terrain") as Terrain3D
	if pool == null or terrain == null or terrain.data == null:
		return
	var top: float = terrain.data.get_height(global_position)  # (the glade's level middle)
	if is_nan(top):
		return
	pool.global_position.y = top
	pool.set("surface_height", top - 0.12)
	var surface := pool.get_node_or_null("Surface") as Node3D
	if surface:
		surface.position.y = -0.12


## The circle it keeps clear, (x, z, radius).
func keep_clear() -> Vector3:
	return Vector3(global_position.x, global_position.z, radius)


func _put_flower() -> void:
	if _found or _flower:
		return
	var at := global_transform * flower_at
	var terrain := get_tree().get_first_node_in_group("terrain") as Terrain3D
	if terrain and terrain.data:
		var h: float = terrain.data.get_height(at)
		if not is_nan(h):
			at.y = h
	_flower = TrophyFind.make(at, &"flower")
	_flower.picked.connect(func() -> void:
		_found = true
		_flower = null
		SaveGame.mark_dirty())
	get_tree().current_scene.add_child.call_deferred(_flower)


func to_dict() -> Dictionary:
	return {"found": _found}


func from_dict(d: Dictionary) -> void:
	_found = bool(d.get("found", false))
	if _found and _flower:
		_flower.queue_free()
		_flower = null


# --- the oasis (plans/pinewood-alive.md, phase 3): what it gained at the forest's heart ---------

## The great old tree (in the haven's frame) and how much bigger than an oak it stands.
const GREAT_TREE_AT := Vector3(-6.0, 0.0, -5.0)
const GREAT_TREE_SCALE := Vector3(2.6, 2.9, 2.6)
## The spring: its rocks beside the pool and the lip its water trickles over into it.
const SPRING_ROCKS := [[Vector3(7.4, 0, 5.4), "boulder_big", 1.5], [Vector3(6.4, 0, 3.6), "boulder_flat", 1.1],
		[Vector3(8.2, 0, 3.2), "boulder_big", 0.9]]
const SPRING_LIP := Vector3(6.0, 1.4, 4.2)
## Wildflowers in a ring round the glade (m from its middle, clear of the pool), and how many.
const FLOWER_RING := Vector2(4.5, 13.0)
const FLOWERS := 90
## Glowing mushrooms round the great tree's roots and the ruin, and their glow's colour.
const MUSHROOMS := 12
const MUSHROOM_GLOW := Color(0.45, 1.0, 0.85, 1.0)


func _dress() -> void:
	_great_tree()
	_spring()
	_flowers()
	_mushrooms()
	var flutter := Critters.new()  # butterflies over the flowers by day
	flutter.name = "Butterflies"
	flutter.kind = &"butterfly"
	flutter.count = 8
	flutter.radius = 9.0
	add_child(flutter)
	var glow := Node3D.new()  # and fireflies round it after dark (Fireflies)
	glow.name = "FireflySpot"
	glow.add_to_group("firefly_spot")
	glow.set_meta(&"fireflies", 10)
	add_child(glow)


func _great_tree() -> void:
	var oak := get_node_or_null("OldOak1") as Node3D
	if oak == null:
		return
	var tree := Prop.new()
	tree.name = "GreatTree"
	tree.model = oak.get("model")
	tree.snap_to_ground = true
	tree.collision_size = Vector3(3.0, 16.0, 3.0)
	tree.model_scale = GREAT_TREE_SCALE
	tree.position = GREAT_TREE_AT
	tree.rotation.y = 0.7
	add_child(tree)


func _spring() -> void:
	for i in SPRING_ROCKS.size():
		var r: Array = SPRING_ROCKS[i]
		var rock := Prop.new()
		rock.name = "SpringRock%d" % i
		rock.model = load("res://models/scenery/%s.glb" % r[1])
		rock.snap_to_ground = true
		rock.collision_from_mesh = true
		rock.model_scale = Vector3.ONE * float(r[2])
		rock.position = r[0]
		add_child(rock)
	var fall := Falls.new()  # a thin trickle over the rocks into the pool: babbling, no roar
	fall.name = "Spring"
	fall.drop = SPRING_LIP.y
	fall.width = 0.5
	var pool := global_transform * Vector3(WorldMap.HAVEN_POOL["offset"].x, 0, WorldMap.HAVEN_POOL["offset"].y)
	var lip := global_transform * Vector3(SPRING_LIP.x, 0, SPRING_LIP.z)
	var way := Vector3(pool.x - lip.x, 0, pool.z - lip.z).normalized()
	fall.forward = way
	fall.sheet = true
	fall.sound = &"spring"  # (a soft trickle, not the cascades' babble: audio/ambience/spring.mp3)
	fall.position = to_local(Vector3(lip.x, _ground_at(lip) + SPRING_LIP.y, lip.z))  # (placed before it's added: Falls marks where it churns the water then)
	add_child(fall)


func _flowers() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 6101
	var pool := Vector2(WorldMap.HAVEN_POOL["offset"].x, WorldMap.HAVEN_POOL["offset"].y)
	for file in ["flowers_warm", "flowers_cool"]:
		var mesh := _mesh_of(load("res://models/scenery/%s.glb" % file))
		if mesh == null:
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = FLOWERS / 2
		for k in mm.instance_count:
			var p := Vector2.ZERO
			for tries in 20:
				var a := rng.randf() * TAU
				var r := sqrt(rng.randf_range(FLOWER_RING.x * FLOWER_RING.x, FLOWER_RING.y * FLOWER_RING.y))
				p = Vector2(cos(a), sin(a)) * r
				if p.distance_to(pool) > WorldMap.HAVEN_POOL["radius"] + 1.2 and p.distance_to(Vector2(GREAT_TREE_AT.x, GREAT_TREE_AT.z)) > 3.0:
					break
			var world := global_transform * Vector3(p.x, 0, p.y)
			var local_y := _ground_at(world) - global_position.y
			var s := rng.randf_range(0.8, 1.3)
			mm.set_instance_transform(k, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s), Vector3(p.x, local_y, p.y)))
		var mi := MultiMeshInstance3D.new()
		mi.name = "Wildflowers_" + file
		mi.multimesh = mm
		mi.material_override = PaletteMaterial.for_mesh(mesh)
		add_child(mi)


func _mushrooms() -> void:
	var scene: PackedScene = load("res://models/scenery/mushrooms.glb")
	var rng := RandomNumberGenerator.new()
	rng.seed = 6102
	for k in MUSHROOMS:
		var at := Vector3(GREAT_TREE_AT.x, 0, GREAT_TREE_AT.z)
		if k >= MUSHROOMS - 3:  # (a few by the ruin too)
			var ruin := get_node_or_null("RuinWall") as Node3D
			if ruin:
				at = ruin.position
		var a := rng.randf() * TAU
		var r := rng.randf_range(2.0, 3.6)
		var p := at + Vector3(cos(a) * r, 0, sin(a) * r)
		var m := scene.instantiate() as Node3D
		m.name = "GlowCap%d" % k
		m.scale = Vector3.ONE * rng.randf_range(0.8, 1.4)
		m.rotation.y = rng.randf() * TAU
		add_child(m)
		var world := global_transform * p
		m.global_position = Vector3(world.x, _ground_at(world), world.z)
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			var mesh_i := mi as MeshInstance3D
			mesh_i.material_override = PaletteMaterial.for_mesh(mesh_i.mesh)
			DayNightSky.make_glow(mesh_i)  # lit after dark, as the lamps are: here a cool glow
			mesh_i.set_instance_shader_parameter("glow_tint", MUSHROOM_GLOW)


static func _mesh_of(scene: PackedScene) -> Mesh:
	if scene == null:
		return null
	var n := scene.instantiate()
	var found: Mesh = null
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		found = (mi as MeshInstance3D).mesh
		break
	if found == null and n is MeshInstance3D:
		found = (n as MeshInstance3D).mesh
	n.free()
	return found


func _ground_at(world: Vector3) -> float:
	var terrain := get_tree().get_first_node_in_group("terrain") as Terrain3D
	if terrain and terrain.data:
		var h: float = terrain.data.get_height(world)
		if not is_nan(h):
			return h
	return global_position.y

