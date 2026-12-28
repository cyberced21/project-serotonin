class_name BellQuest
extends Node3D
## The great bell out in the world (plans/ending.md): puts out the pieces not found yet, each where
## it was left: the clapper in the haven's glade, the crown at the end of the cave under the
## canyon's middle mesa, the rim at the back of the Frost Vault. Made by VillageDecor on old-town
## maps; Bell keeps the state.

## The clapper in the haven's frame: in front of the mossy ruin.
const CLAPPER_AT := Vector3(-6.5, 0.0, 0.8)
## The rim, from the middle of the Frost Vault: before its far wall.
const RIM_AT := Vector2(-3.2, 0.6)

var _out: Dictionary[StringName, BellPiece] = {}


func _ready() -> void:
	add_to_group("bell_quest")
	Bell.changed.connect(_sync)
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
				add_child(b)
				_out[id] = b


## Where a piece lies, in the world (INF where this map hasn't the place).
func place_of(id: StringName) -> Vector3:
	match id:
		&"clapper":
			for k in get_tree().get_nodes_in_group("keep_clear"):
				if k is Haven:
					var at: Vector3 = (k as Haven).global_transform * CLAPPER_AT
					var terrain := get_tree().get_first_node_in_group("terrain") as Terrain3D
					var h: float = terrain.data.get_height(at) if terrain and terrain.data else NAN
					return Vector3(at.x, h if not is_nan(h) else at.y, at.z)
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
