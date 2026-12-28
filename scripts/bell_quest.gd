class_name BellQuest
extends Node3D
## The great bell out in the world (plans/ending.md): puts out the pieces not found yet, each where
## it was left: the clapper in the haven's glade, the crown at the end of the cave under the
## canyon's middle mesa, the rim at the back of the Frost Vault. Made by VillageDecor on old-town
## maps; Bell keeps the state. The ones found stand along the smithy's wall in Greta's yard till they're
## melted down.

## The clapper in the haven's frame: in front of the mossy ruin.
const CLAPPER_AT := Vector3(-6.5, 0.0, 0.8)
## The rim, from the middle of the Frost Vault: before its far wall.
const RIM_AT := Vector2(-3.2, 0.6)

## Where each stands by the smithy (its frame), and its turn.
const YARD := {&"rim": [Vector3(6.0, 0.0, -5.6), 0.4], &"crown": [Vector3(5.9, 0.0, -4.0), 1.9], &"clapper": [Vector3(5.8, 0.0, -2.7), 0.1]}

## Greta's gantry, by the smithy (its frame).
const GANTRY_AT := Vector3(8.6, 0.0, 2.6)

var gantry: BellGantry
## A scene is melting them down: they stay till it says (BellScene).
var hold_yard := false
var _yard: Dictionary[StringName, BellPiece] = {}
var _out: Dictionary[StringName, BellPiece] = {}


func _ready() -> void:
	add_to_group("bell_quest")
	Bell.changed.connect(_sync)
	Projects.completed.connect(func(id: StringName) -> void:
		if id == Bell.HANG:
			BellScene.hang(self))
	_sync.call_deferred()  # (once the places are in the world)


## The pieces out now, by id.
func pieces() -> Dictionary[StringName, BellPiece]:
	return _out


func _sync() -> void:
	if not is_inside_tree():
		return
	for p in Bell.PIECES:
		var id: StringName = p[0]
		if Bell.has_piece(id):
			if _out.has(id):
				_out[id].queue_free()
				_out.erase(id)
		elif not _out.has(id):
			var at := place_of(id)
			if at.is_finite():
				var b := BellPiece.make(id)
				b.position = at
				b.rotation.y = float(hash(id) % 628) / 100.0
				if id == &"crown":  # (its loops towards you as you come in, the rock behind)
					var cave: Array[Vector4] = QuarryBasin.BASIN_GENERATOR.BASIN_CAVE_FLOOR
					var on := cave[-1] - cave[-2]
					b.rotation.y = atan2(-on.z, on.x)
				add_child(b)
				_out[id] = b
				if id != &"clapper":  # (those two lie in caves)
					b.glimmer()
				if id == &"rim":
					b.ice_over()
				if id == &"crown" and not Bell.crown_free:
					b.pin()
		_sync_yard(id)
	_sync_gantry()


func _sync_yard(id: StringName) -> void:
	if hold_yard:
		return
	var wanted := Bell.has_piece(id) and not Bell.is_cast()
	if wanted == _yard.has(id):
		return
	if not wanted:
		_yard[id].queue_free()
		_yard.erase(id)
		return
	var b := smithy()
	if b == null:
		return
	var p := BellPiece.make(id)
	p.name = "Yard_%s" % id
	p.show_off()
	p.position = _on_land(b.global_transform * (YARD[id][0] as Vector3))
	p.rotation.y = b.global_rotation.y + float(YARD[id][1])
	add_child(p)
	_yard[id] = p


func smithy() -> Building:
	for b: Node3D in get_tree().get_nodes_in_group("building"):
		if b.get("def") != null and (b.get("def") as BuildingDef).id == Bell.FORGE:
			return b as Building
	return null


## The gantry stands from when it can be cast till it's up in the tower.
func _sync_gantry() -> void:
	var wanted := Bell.can_cast() or (Bell.is_cast() and not Bell.is_hung())
	if wanted == (gantry != null) or (gantry and gantry.staged):
		return
	if gantry:
		gantry.queue_free()
		gantry = null
		return
	var b := smithy()
	if b:
		gantry = BellGantry.make()
		gantry.position = _on_land(b.global_transform * GANTRY_AT)
		gantry.rotation.y = b.global_rotation.y
		add_child(gantry)


## The ones in Greta's yard, by id.
func in_yard() -> Dictionary[StringName, BellPiece]:
	return _yard


func _on_land(at: Vector3) -> Vector3:
	var terrain := get_tree().get_first_node_in_group("terrain") as Terrain3D
	var h: float = terrain.data.get_height(at) if terrain and terrain.data else NAN
	return Vector3(at.x, h if not is_nan(h) else at.y, at.z)


## Where a piece lies, in the world (INF where this map hasn't the place).
func place_of(id: StringName) -> Vector3:
	match id:
		&"clapper":
			for k in get_tree().get_nodes_in_group("keep_clear"):
				if k is Haven:
					return _on_land((k as Haven).global_transform * CLAPPER_AT)
		&"crown":
			if QuarryBasin.live != null:
				var c: Vector4 = QuarryBasin.BASIN_GENERATOR.BASIN_CAVE_FLOOR[-1]
				return Vector3(c.x, c.y + 0.3, c.z)
		&"rim":
			var hollow := get_tree().get_first_node_in_group("veiled_hollow")
			if hollow:
				for r in (hollow.get("spec") as Dictionary).get("rooms", []):
					if r["id"] == "frost_vault":
						return Vector3(float(r["at"][0]) + RIM_AT.x, float(r["floor"]) + 0.1, float(r["at"][1]) + RIM_AT.y)
	return Vector3.INF
