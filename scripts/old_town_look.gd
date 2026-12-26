class_name OldTownLook
## Dresses the old town's kit pieces (tools/blender/oldtown_kit.py, plans/old-town.md) in the game's
## materials: each surface by its material's name in the model.

const MATERIALS := {
	&"ot_plaster": preload("res://materials/oldtown/ot_plaster.tres"),
	&"ot_stone": preload("res://materials/oldtown/ot_stone.tres"),
	&"ot_roof": preload("res://materials/oldtown/ot_roof.tres"),
	&"ot_wood": preload("res://materials/oldtown/ot_wood.tres"),
	&"ot_paint": preload("res://materials/oldtown/ot_paint.tres"),
	&"ot_plants": preload("res://materials/oldtown/ot_plants.tres"),
}
## The kit's pieces you bump into; the rest (shutters, flowers, awnings...) you don't.
const SOLID: Array[String] = ["KitWall", "KitStone", "KitRoof", "KitWood", "KitPot", "KitWindowGlassOld"]


## Whether the piece is one of the kit's (dressed, or its window glass).
static func is_piece(m: MeshInstance3D) -> bool:
	if is_glass(m):
		return true
	var own := m.mesh.surface_get_material(0) if m.mesh != null and m.mesh.get_surface_count() > 0 else null
	return own != null and MATERIALS.has(StringName(own.resource_name))


## The kit's window glass: palette-painted, so Building can light it.
static func is_glass(m: MeshInstance3D) -> bool:
	return String(m.name).contains("KitWindowGlassOld")


static func apply(m: MeshInstance3D) -> void:
	for i in m.mesh.get_surface_count():
		var own := m.mesh.surface_get_material(i)
		var dressed: Material = MATERIALS.get(StringName(own.resource_name)) if own != null else null
		if dressed != null:
			m.set_surface_override_material(i, dressed)


static func is_solid(m: MeshInstance3D) -> bool:
	var piece := String(m.name).substr(3)
	return SOLID.any(func(p: String) -> bool: return piece.begins_with(p))
