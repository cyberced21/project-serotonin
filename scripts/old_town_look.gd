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
const SOLID: Array[String] = ["KitWall", "KitStone", "KitRoof", "KitWood", "KitPot", "KitWindowGlassOld",
	"KitInner", "KitFloor", "KitCeiling", "KitRail", "KitTable", "KitBar", "KitStage", "KitHearth", "KitForge"]
## The pieces of an upgradable building (tools/blender/oldtown_buildings.py) that stand through an
## upgrade: they change in the dust, while the shutters, flowers and furniture pop in.
const STANDING: Array[String] = ["KitWall", "KitStone", "KitRoof", "KitWood", "KitWindowGlassOld", "KitInner", "KitFloor",
	"KitCeiling", "KitRail", "KitDoor", "KitStair"]

## ...and those too thin or too deep in for their shadow to show.
const NO_SHADOW: Array[String] = ["KitCurtain", "KitIron"]


## Whether the piece is one of the kit's (dressed, or its window glass).
static func is_piece(m: MeshInstance3D) -> bool:
	if is_glass(m) or String(m.name).contains("KitDaylight"):  # (the windows from inside)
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
	var piece := kit_name(m)
	if NO_SHADOW.any(func(p: String) -> bool: return piece.begins_with(p)):
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func is_solid(m: MeshInstance3D) -> bool:
	var piece := kit_name(m)
	return SOLID.any(func(p: String) -> bool: return piece.begins_with(p))


## The outside of the house (an old town room's own light leaves it be: Building._light_rooms).
static func is_outside(m: Node3D) -> bool:
	return ["KitWall", "KitStone", "KitRoof", "KitWood", "KitShutter", "KitPlants", "KitIron", "KitPot", "KitWindowGlassOld"].any(
			func(p: String) -> bool: return kit_name(m).begins_with(p))


static func is_standing(m: Node3D) -> bool:
	var piece := kit_name(m)
	return STANDING.any(func(p: String) -> bool: return piece.begins_with(p))


## A piece's name without its tier's or add-on's ("T2_KitWall", "AO-guestroom_KitWall": "KitWall").
static func kit_name(m: Node3D) -> String:
	return String(m.name).get_slice("_", 1)
