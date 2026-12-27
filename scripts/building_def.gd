class_name BuildingDef
extends Resource
## An upgradable village building and the villager who lives there.
## Instances live in data/buildings/*.tres; a Building in the world points at one.
## The model (.glb) holds every tier's pieces, named T1_*, T2_*, T3_* (see tools/blender/).

## Stable save key — don't change it once players have saves.
@export var id: StringName = &"woodcutter"
@export var display_name := "Woodcutter's Lodge"
## Its model, and the one it has in the old town (tools/blender/oldtown_buildings.py; plans/old-town.md):
## paths, so a map loads only its own (for_map; the loading screen reads them in: models_of_map).
@export_file("*.gltf", "*.glb") var model_path := ""
@export_file("*.gltf", "*.glb") var town_model_path := ""
var model: PackedScene:
	get:
		if model == null and model_path != "":
			model = load(model_path)
		return model
## Standing in the old town: the house is there from the start, and upgrades mend it.
var in_town := false
## Tier 1 first. Every building starts at tier 1.
@export var tiers: Array[BuildingTier] = []

@export_group("Villager")
@export var villager_name := "Bram"
@export var villager_role := "Woodcutter"
## Said when the next upgrade is held back by the town hall's tier.
@export_multiline var capped_line := "The mayor hasn't let us build any bigger yet."
## Said when you knock at night (the villager steps out of the door to talk).
## (A PackedStringArray(...) default, not a bare [...]: in the editor, where this script isn't
## @tool, a bare array default makes the stand-in object drop the saved lines on load, and the
## next save from the editor writes the file back without them.)
@export_multiline var night_lines := PackedStringArray([
	"You're up late! Well, the lamps are lit. What can I do for you?",
	"Couldn't sleep either? Come in out of the dark a moment.",
])


## Add-ons (plans/home.md): the two forks of each slot, and the tier each slot opens at (slot 1
## first; a PackedInt32Array default for the same reason as night_lines).
@export var addons: Array[AddonDef] = []
@export var addon_slots := PackedInt32Array()

## Things worth a look inside (plans/home.md), one entry per Look* marker in the model:
## "<marker>|<what it is>|<the line>", e.g. "LookAxe|the old axe|Grandad's. Still the best edge
## in the valley." A marker name with ".<tier>" ("LookAxe.3") is that tier's own line for it.
## (PackedStringArray default for the same reason as night_lines.)
@export_multiline var looks := PackedStringArray()


## This building as the current map has it: itself, or a copy with its old town model, names and lines.
func for_map() -> BuildingDef:
	if in_town or town_model_path == "" or not Maps.old_town():
		return self
	var d := duplicate() as BuildingDef
	d.in_town = true
	d.model_path = town_model_path
	d.model = null
	var mended: Array[BuildingTier] = []
	for t in tiers:
		var c := t.duplicate() as BuildingTier
		if t.town_name != "":
			c.name = t.town_name
		if not t.town_lines.is_empty():
			c.lines = t.town_lines
		mended.append(c)
	d.tiers = mended
	return d


## The models of the current map's buildings, for the loading screen to read in ahead.
static func models_of_map() -> Array[String]:
	var out: Array[String] = []
	for id in ["town_hall", "tavern", "baker_cottage", "home", "smithy", "woodcutter", "fisher", "prospector_cottage"]:
		out.append("res://models/village/%s%s.gltf" % ["town_" if Maps.old_town() else "", id])
	if Maps.old_town():  # (OldTownLook.town_model's)
		for f in ["barn", "stable", "storehouse", "granary", "cart_shed", "chapel", "clock_tower", "washhouse", "ore_store", "woodshed", "timber_yard", "empty_cottage", "pump"]:
			out.append("res://models/village/town_fx_%s.gltf" % f)
	return out


func max_tier() -> int:
	return tiers.size()


## The look entry for marker `look` (without its TN_) at tier `tier`: [what it is, the line], or [].
func look(look: String, tier: int) -> PackedStringArray:
	var plain := PackedStringArray()
	for entry in looks:
		var parts := entry.split("|", true, 2)
		if parts.size() < 3:
			continue
		if parts[0] == "%s.%d" % [look, tier]:
			return PackedStringArray([parts[1], parts[2]])
		if parts[0] == look:
			plain = PackedStringArray([parts[1], parts[2]])
	return plain


## The add-on `addon_id`, or null.
func get_addon(addon_id: StringName) -> AddonDef:
	for a in addons:
		if a.id == addon_id:
			return a
	return null


## The tier resource for `tier` (1-based), or null.
func get_tier(tier: int) -> BuildingTier:
	return tiers[tier - 1] if tier >= 1 and tier <= tiers.size() else null
