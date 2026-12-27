class_name Maps
extends RefCounted
## The maps (plans/map-maker.md): data/maps.json lists them and names the one the game plays
## (`active`). Each map is a layout the map editor draws and the files made from it: its terrain,
## its baked layout scene, its roads as laid, and what the editor reads back. Hearthvale keeps the
## paths it always had; a new map's files are under data/maps/<id>/ (the editor's pictures of it
## under tools/map_editor/maps/<id>/, which Godot doesn't import).
## A tool run with `-- --map=<id>` works on that map instead of the active one, and so does
## everything it reads through here (LayoutAnchors, LayoutWater, WorldMap...).

const REGISTRY := "res://data/maps.json"
const DEFAULT := &"hearthvale"
## Terrain3D's regions: this many vertices a side, `spacing()` m apart (a tile, tile() m: a map is a
## whole number of them each way).
const REGION_VERTICES := 256
## Hearthvale's tile (m), at its 1 m spacing: other maps' are tile().
const TILE := REGION_VERTICES
## Hearthvale's files, where they were before there were other maps.
const HEARTHVALE := {
	"layout": "res://data/layout/hearthvale.json",
	"baked": "res://data/layout/baked.json",
	"applied": "res://data/layout/terrain_applied.json",
	"scene": "res://scenes/layout.tscn",
	"terrain": "res://terrain_data",
	"roads": "res://scripts/world_roads.gd",
	"editor": "res://tools/map_editor/",
}

static var _registry: Dictionary = {}
static var _current: StringName = &""


## The map being played or worked on: `--map=<id>` on the command line, else the registry's active one.
static func current() -> StringName:
	if _current == &"":
		_current = active()
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--map="):
				_current = StringName(arg.trim_prefix("--map="))
	return _current


## Works on map `id` from now on (a tool or a test).
static func use(id: StringName) -> void:
	_current = id


## The map the game plays (data/maps.json's `active`).
static func active() -> StringName:
	return StringName(registry().get("active", DEFAULT))


## data/maps.json (read once): {active, maps: [{id, name}]}.
static func registry() -> Dictionary:
	if _registry.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(REGISTRY)) if FileAccess.file_exists(REGISTRY) else null
		_registry = d if d is Dictionary else {"active": String(DEFAULT), "maps": [{"id": String(DEFAULT), "name": "Hearthvale"}]}
	return _registry


## Whether the current map's village is the old town (plans/old-town.md): `old_town` in the registry.
static func old_town() -> bool:
	for m in registry().get("maps", []):
		if StringName(m["id"]) == current():
			return bool(m.get("old_town", false))
	return false


## Every map's id.
static func ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for m in registry().get("maps", []):
		out.append(StringName(m["id"]))
	return out


## Map `id`'s file `what` (layout, baked, applied, scene, terrain, roads, editor).
static func path(what: String, id: StringName = &"") -> String:
	if id == &"":
		id = current()
	if id == DEFAULT:
		return HEARTHVALE[what]
	var dir := "res://data/maps/%s/" % id
	match what:
		"layout": return dir + "layout.json"
		"baked": return dir + "baked.json"
		"applied": return dir + "terrain_applied.json"
		"scene": return dir + "layout.tscn"
		"terrain": return dir + "terrain"
		"roads": return dir + "roads.gd"
		"editor": return "res://tools/map_editor/maps/%s/" % id
	return ""


## The current map's width and depth (m): its layout's `world.size`, a whole number of tile() m
## tiles each way (Hearthvale, from before maps had one: 768 x 768). Like origin(), spacing() and
## tile(): the world of layout `file` instead, if given (a tool's `--layout=`).
static func size(file := "") -> Vector2i:
	var s: Array = _world(file).get("size", [768, 768])
	return Vector2i(int(s[0]), int(s[1]))


## Where the current map starts: its north-west corner, on the tile grid (Hearthvale's: -256, -256).
static func origin(file := "") -> Vector2:
	var o: Array = _world(file).get("origin", [-256, -256])
	return Vector2(float(o[0]), float(o[1]))


## How far apart the current map's terrain vertices are (m): its layout's `world.spacing` (plans/valley.md,
## "Finer land"), 1 m if it doesn't say (Hearthvale). Main's Terrain3D and the generator both use it.
static func spacing(file := "") -> float:
	return float(_world(file).get("spacing", 1.0))


## The current map's tiles (m): a Terrain3D region, REGION_VERTICES vertices spacing() m apart
## (Hearthvale's 256 m, a 0.5 m map's 128 m). The map's size and origin are whole numbers of them.
static func tile(file := "") -> float:
	return REGION_VERTICES * spacing(file)


## Whether `p` (world XZ) is on the current map.
static func on_map(p: Vector2) -> bool:
	return Rect2(origin(), Vector2(size())).has_point(p)


static var _world_cache: Dictionary = {}
static var _world_of: StringName = &""


static func _world(file := "") -> Dictionary:
	if file != "":
		return read_layout(file).get("world", {})
	if _world_of != current():
		_world_of = current()
		_world_cache = read_layout().get("world", {})
	return _world_cache


## The current map's layout file.
static func layout() -> String:
	return path("layout")


## The current map's layout, parsed ({} if it can't be read).
static func read_layout(file: String = "") -> Dictionary:
	if file == "":
		file = layout()
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(file)) if FileAccess.file_exists(file) else null
	return d if d is Dictionary else {}
