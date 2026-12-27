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
	"KitInner", "KitFloor", "KitCeiling", "KitRail", "KitTable", "KitGoods", "KitHay", "KitPaint", "KitBar", "KitStage", "KitHearth", "KitForge"]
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


## Its walls and roof themselves (its stone and wood are inside as much as out).
static func is_wall(m: Node3D) -> bool:
	return ["KitWall", "KitRoof", "KitShutter", "KitPlants", "KitWindowGlassOld"].any(
			func(p: String) -> bool: return kit_name(m).begins_with(p))


## What stands in for village model `m` in the old town (tools/blender/oldtown_fixtures.py): a
## fixture's, a prop's; `m` itself on another map, or with none of its own.
static func town_model(m: PackedScene) -> PackedScene:
	if m == null or not Maps.old_town():
		return m
	var own := m.resource_path
	var path := ""
	if own.begins_with("res://models/village/props/"):
		path = "res://models/village/town_prop_%s.gltf" % own.get_file().get_basename()
	elif own.begins_with("res://models/village/fx_"):
		path = "res://models/village/town_%s.gltf" % own.get_file().get_basename()
	return load(path) if path != "" and ResourceLoader.exists(path) else m


static var _lit: StandardMaterial3D

## Warms a town piece while you look at it (the palette's have a highlight of their own).
static func highlight(m: GeometryInstance3D, on: bool) -> void:
	if not m is MeshInstance3D or not is_piece(m):
		return
	if _lit == null:
		_lit = StandardMaterial3D.new()
		_lit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_lit.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_lit.albedo_color = Color(1.0, 0.92, 0.6, 0.12)
	m.material_overlay = _lit if on else null


static func is_standing(m: Node3D) -> bool:
	var piece := kit_name(m)
	return STANDING.any(func(p: String) -> bool: return piece.begins_with(p))


## A piece's name without its tier's or add-on's ("T2_KitWall", "AO-guestroom_KitWall": "KitWall").
static func kit_name(m: Node3D) -> String:
	return String(m.name).get_slice("_", 1)
