class_name FestivalSquare
extends Node3D
## The square made ready for the Lantern Festival (plans/ending.md, phase 4), a bit more each morning
## (Festival.day): the lantern strings and the places for the three jobs, then long tables and flags (the
## flags are TownLife's, as on market day), then the stage. All of it is DRESSING and STRINGS, so a season can hang something
## else. Offsets are on the green, metres; they keep off the walkways. Made by VillageDecor.

const MODEL := "res://models/village/town_prop_fest_%s.gltf"
## [from which day, its name, model, offset, facing, the job done there]
const DRESSING := [
	[1, "Grill", "grill", Vector2(12.4, 14.4), PI, &"fish"],
	[1, "Bread", "bread", Vector2(15.9, -4.4), -PI / 2.0, &"wheat"],
	[1, "Bonfire", "bonfire", Vector2(-12.6, -8.7), 0.0, &"logs"],
	[2, "Table1", "table", Vector2(-10.7, 0.2), PI / 2.0, &""],
	[2, "Table2", "table", Vector2(10.7, 0.2), PI / 2.0, &""],
	[2, "Table3", "table", Vector2(4.4, 7.5), 0.0, &""],
	[2, "Table4", "table", Vector2(-6.2, 7.5), 0.0, &""],
	[3, "Stage", "stage", Vector2(2.1, -12.8), 0.0, &""],
]
## The lantern strings: each from the market hall's eaves to whatever wall stands that way.
const STRINGS: Array[Vector2] = [Vector2(6.0, -19.0), Vector2(-11.5, -21.0), Vector2(-22.5, -14.0), Vector2(-24.0, -4.0), Vector2(-24.0, 6.0),
	Vector2(-11.0, 20.5), Vector2(-4.0, 21.0), Vector2(7.5, 20.5), Vector2(14.5, 19.5), Vector2(22.0, 9.5), Vector2(22.0, 3.0), Vector2(23.0, -10.5)]
## How high on that wall they're tied (m over the ground), tried in turn, and how long one may be.
const HOOKS: Array[float] = [5.0, 4.5, 4.0, 3.6]
const LONGEST := 22.0
const EAVES := 3.4  # (where the hall's can't be felt)
const POP := 0.4
## Things to stand and look at: [the dressing's name, how far in front].
const SIGHTS := [["Stage", 3.2], ["Bonfire", 2.1], ["Grill", 1.5]]

var strings: Array[LanternString] = []
var bunting: Bunting  # along the stage's front
var _props: Dictionary[String, Prop] = {}
var _strung := false
var _day := 0


func _ready() -> void:
	add_to_group("festival_square")
	set_physics_process(false)
	Festival.changed.connect(_sync.bind(true))
	_sync(false)
	var night := FestivalNight.new()
	night.name = "FestivalNight"
	night.square = self
	add_child(night)


## The lantern strings are up.
func is_strung() -> bool:
	return _strung


func props() -> Dictionary[String, Prop]:
	return _props


func _sync(pop: bool) -> void:
	var day := Festival.day if Festival.is_on() else 0
	if day == _day:
		return
	_day = day
	var decor := get_parent() as VillageDecor
	for d: Array in DRESSING:
		var wanted := day >= int(d[0])
		if wanted == _props.has(d[1]):
			continue
		if not wanted:  # (the debug menu, or another world)
			_props[d[1]].queue_free()
			_props.erase(d[1])
			continue
		var p: Prop
		if d[5] != &"":
			p = FestivalPlace.new()
			(p as FestivalPlace).job = d[5]
		else:
			p = Prop.new()
		p.name = d[1]
		p.model = load(MODEL % d[2])
		p.snap_to_ground = true
		p.sink = 0.02
		p.collision_from_mesh = true
		var at := VillageDecor.spot("festival/" + String(d[1]).to_lower(), [d[3], d[4]])
		p.transform = decor.frame(at[0], at[1])
		add_child(p)
		_props[d[1]] = p
		if d[2] == "table":
			_seats(p)
		if d[2] == "stage":
			_deck(p)
		for s: Array in SIGHTS:
			if s[0] == d[1]:
				var m := Marker3D.new()
				p.add_child(m)
				m.position = Vector3(0, 0, s[1])
				m.rotation.y = PI
				m.add_to_group("look_spot")
		if pop:
			p.scale = Vector3.ONE * 0.01
			create_tween().tween_property(p, "scale", Vector3.ONE, POP).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if day == 0:
		for s in strings:
			s.queue_free()
		strings.clear()
		_strung = false
	set_physics_process(day > 0 and not _strung)
	var crowd := get_tree().get_first_node_in_group("town_crowd")
	if crowd:
		crowd.set("_dirty", true)


func _seats(p: Prop) -> void:
	for n in p.find_children("Seat*", "Node3D", true, false):
		if n is MeshInstance3D or n is Marker3D:
			continue
		var m := Marker3D.new()
		m.name = n.name
		m.set_meta(&"kind", &"cafe")
		m.set_meta(&"table", StringName("festival/" + String(p.name)))
		p.add_child(m)
		m.global_transform = (n as Node3D).global_transform
		m.add_to_group("seat")


## Little flags along the stage's front beam.
func _deck(p: Prop) -> void:
	bunting = Bunting.new()
	bunting.from = p.global_transform * Vector3(-1.85, 2.74, 1.30)
	bunting.to = p.global_transform * Vector3(1.85, 2.74, 1.30)
	p.add_child(bunting)


## The strings go up once the houses are solid (they're found by feel).
func _physics_process(_delta: float) -> void:
	var life := get_tree().get_first_node_in_group("town_life") as TownLife
	if life == null or life.crowd == null or life.crowd._hall == null:
		return
	_strung = true
	set_physics_process(false)
	var decor := get_parent() as VillageDecor
	var hall := life.crowd._hall
	var space := get_world_3d().direct_space_state
	var skip: Array[RID] = []
	for g in ["player", "villager", "prop"]:
		for n in get_tree().get_nodes_in_group(g):
			if n is CollisionObject3D:
				skip.append((n as CollisionObject3D).get_rid())
	for i in STRINGS.size():
		var there := decor.frame(VillageDecor.spot("festival/string%d" % (i + 1), [STRINGS[i], 0.0])[0], 0.0).origin
		var l := hall.global_transform.affine_inverse() * there
		var b := hall.box.grow(-0.15)
		var a := hall.global_transform * Vector3(clampf(l.x, b.position.x, b.end.x), 0.0, clampf(l.z, b.position.y, b.end.y))
		var ground := life.crowd.floor_at(a)
		a.y = ground + EAVES
		var up := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(a.x, ground + 2.2, a.z), Vector3(a.x, ground + 6.0, a.z), VillagePaths.WORLD_LAYER))
		if not up.is_empty():
			a.y = maxf((up["position"] as Vector3).y - 0.05, ground + 2.9)
		var way := Vector3(there.x - a.x, 0.0, there.z - a.z).normalized()
		for h in HOOKS:
			var from := a + way * 0.9
			from.y = ground + h
			var q := PhysicsRayQueryParameters3D.create(from, from + way * LONGEST, VillagePaths.WORLD_LAYER)
			q.exclude = skip
			var hit := space.intersect_ray(q)
			if hit.is_empty() or (hit["position"] as Vector3).distance_to(from) < 4.0:
				continue
			var s := LanternString.new()
			s.name = "String%d" % (i + 1)
			s.from = a
			s.to = (hit["position"] as Vector3) - way * 0.04
			add_child(s)
			strings.append(s)
			break
