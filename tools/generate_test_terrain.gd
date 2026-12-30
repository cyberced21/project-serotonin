extends SceneTree
## Generates the terrain into res://terrain_data. Run headless from the project folder:
##   godot --headless --path . -s res://tools/generate_test_terrain.gd
## Add `-- --preview=<file.png>` to also write a top-down map of the result (surface ids, shaded).
## WARNING: overwrites any sculpting you've done in res://terrain_data.
##
## Layout (plans/world.md, plans/world-pass.md map C): a wide shallow bowl with Hearthvale low in
## its middle, rising to rim hills where the other places sit, each up its own road through a
## notch in the rim. Broad warped hills with soft crests roll over it all, gentler on the bowl's
## floor. The village, the clearing just outside it (where the trees, rocks and ruins sit) and the
## lake basin beyond the south rim are flats at height 0 whose edges wander outward.
## The clearing and village have wading ponds, the lake is wider and deeper (still wadeable);
## their water surfaces live in main.tscn at WATER_LEVEL. Frostpeak is one broad mountain in the
## north-west, and the world's edge rises into high hills all round so the valley feels closed in.
## A relax pass eases anything steeper than about 30° (the peak's top may be steeper).
## The path (and the village square and the lanes to each house) is painted as texture id
## PATH_TEXTURE in the control map; the terrain shader colours it and the footsteps sound like
## dirt on it.
##
## Around all that sit the biomes (shapes in scripts/world_map.gd): the Pinewood over the northern
## hills, Greystone Quarry (a five-level pit) on a mountain shoulder to the west, Goldmeadow's
## swells and crop squares in the south-east, and a graded gravel ring road joining them, with
## spurs into each area. Each biome paints its own control-map texture id (WorldMap.TEX_*).
##
## Hand-placed buildings, props and ruins in main.tscn stand on the flats (the run lists any whose
## ground isn't at 0); the resource nodes under "Nodes" get their Y rewritten to the new ground.
## The map editor's layout (scenes/layout.tscn) isn't moved: rebake it after (tools/bake_layout.gd).
## Its terrain shapes (data/layout/hearthvale.json, "terrain": flats, hills and hollows, ponds,
## roads and paths drawn in the editor) go on top of all that, before the relax pass; the roads are
## laid in the layout's order and written to the map's roads file (WorldMap.roads() reads them back). The terrain
## it applied is written to data/layout/terrain_applied.json, so the editor knows when it's stale.
## Its rivers (plans/terrain-editing.md, LayoutWater) get a vale with the other shapes and a channel
## carved with the creek's; the layout bake gives them, and its ponds, their water.
## The layout's anchors (plans/map-editor-places.md) stand the buildings, fixtures and places: each
## with a `pad` gets level ground under it (at the height of the land at its middle), the village
## flat and the bowl sit round the green's anchor, the village pond is dug where its node is, the
## lanes painted are the villagers' walkways (and the step from each door to them), and the paths
## out to the mill, orchard and shepherd's hill end at their place.
##   -- --layout=<file>   read the layout (anchors, walkways, terrain shapes) from another file
##   -- --dry-run         write nothing (terrain, roads, main.tscn, the applied terrain)
##   -- --report=<file>   write what it did as JSON: each pad's flatness, each road's ends, the ponds,
##                        warnings ({msg, at, ref}: a road across a pad, the mill's wheel out of the creek)
##   -- --hash            print a fingerprint of the heights, ground ids and roads laid

const WorldMap := preload("res://scripts/world_map.gd")

## The map's vertex spacing (SP, m a heightmap pixel: Maps.spacing(), plans/valley.md "Finer land"),
## its width (MX) and depth (MZ) in metres, the same in heightmap pixels (SX along x, SZ along z),
## and the world position of pixel (0, 0), on the region grid (Maps.size(), origin(): Hearthvale's
## 768 x 768 m from (-256, -256) at 1 m, 3 x 3 regions; the `--layout=` file's world if it has one,
## set in _run). Everything here is measured in metres (radii,
## slopes, the road router's cells); only the buffers are in pixels, through _world, _pixel,
## _for_pixels_near and _sample.
var SP := Maps.spacing()
var MX := Maps.size().x
var MZ := Maps.size().y
var SX := roundi(MX / SP)
var SZ := roundi(MZ / SP)
var ORIGIN := Vector3(Maps.origin().x, 0, Maps.origin().y)
## Where the map's areas are and how big (WorldMap's: _read_areas(), after the command line's read:
## NOWHERE, far off the map, for one it hasn't), cached for the run.
var CLEARING_CENTER := WorldMap.NOWHERE
var CLEARING_RADIUS := 28.0
const HILL_RAMP := 55.0                 # metres over which the hills rise out of the clearing
## The flats' edges wander outward by up to this much (never inward: what's placed on them stays
## on flat ground).
const FLAT_GROW := 24.0
## The hills: broad, rounded, warped so nothing reads as a circle. Height = HILL_BASE + up to
## HILL_RANGE, eased down to the flats.
const HILL_BASE := 3.0
const HILL_RANGE := 12.0  # (the bowl's rim already lifts them: gentler on top of it)
const WARP := 38.0                      # how far (m) the hills' noise is pushed around
## Between the places the paths run along valleys: the hills keep this share of their height on
## the valley floor, easing back to full over VALLEY_RAMP.
const VALLEY_FLOOR := 0.22
const VALLEY_HALF := 5.0
const VALLEY_RAMP := 42.0
## The roads out of the bowl climb through notches in its rim: along a spoke from the village to
## each place the land keeps this share of its height, easing back over VALLEY_RAMP.
const SPOKE_FLOOR := 0.5
## How much of the hills' roll the bowl's floor keeps (the rim keeps it all), and how far the rim
## wanders in and out (m).
const BOWL_HILLS := 0.3
const BOWL_WANDER := 28.0
## The creek (WorldMap.creek_points()) runs down a vale of its own: the hills keep this share of their
## height along it, easing back over CREEK_VALE. Its channel is CREEK_DEPTH deep under the water
## (CREEK_POOL_DEPTH in the pools), and its banks ease up over CREEK_BANK. Deep enough to swim
## down its middle; where a path crosses (the roads have bridges: Creek) it shallows to a ford,
## FORD_DEPTH deep, deepening again over FORD_REACH along the creek.
const CREEK_VALE_FLOOR := 0.05
const CREEK_VALE := 70.0  # (wide: it cuts through the bowl's rim to the lake)
const CREEK_DEPTH := 1.9
const CREEK_POOL_DEPTH := 3.0
const FORD_DEPTH := 0.5
const FORD_REACH := 7.0
const CREEK_BANK := 12.0
## A layout river's banks ease up from its channel over this much (m): plans/terrain-editing.md.
const RIVER_BANK := 8.0
## In the valley, a stream's banks don't step down with it at a low drop (under STEP_EASED m): they
## slope down to the lower water over STEP_EASE m along it, so only its channel has a ledge.
const STEP_EASE := 11.0
const STEP_EASED := 2.0
## Biome borders: each biome's ground thins out into the plain grass over this wide a belt.
const BORDER_BELT := 22.0
## Goldmeadow's swells ease into the hills over this much.
const FIELD_RAMP := 60.0
## The world's edge rises into higher hills so the valley feels closed in, not cut off.
const RIM_WIDTH := 95.0
const RIM_HEIGHT := 24.0
## Frostpeak: a summit with spurs running down from it and a high shoulder to the west, each a
## ridge with a rounded crest and steep flanks (rock where steeper than ~47°, snow on the gentler
## high ground: shaders/terrain.gdshader), gullies cut down its sides.
var PEAK_CENTER := WorldMap.NOWHERE
var PEAK_RADIUS := 76.0
const PEAK_HEIGHT := 66.0
## [from, to, crest height at each end, flank steepness at each end (rise per metre)], in
## Hearthvale (the peak's home): _ridges has them where the peak stands, turned and sized with it.
const PEAK_RIDGES := [
	[Vector2(-98, -54), Vector2(-98, -54), 66.0, 66.0, 1.0, 1.0],     # the summit
	[Vector2(-98, -54), Vector2(-56, -26), 64.0, 10.0, 1.3, 0.55],    # the north-east spur
	[Vector2(-98, -54), Vector2(-104, -4), 62.0, 12.0, 1.25, 0.55],   # the south spur
	[Vector2(-98, -54), Vector2(-90, -112), 62.0, 8.0, 1.2, 0.5],     # the north spur
	[Vector2(-98, -54), Vector2(-132, -66), 60.0, 44.0, 1.4, 0.9],   # up to the shoulder
	[Vector2(-132, -66), Vector2(-158, -94), 44.0, 10.0, 0.9, 0.5], # and down off it
]
const PEAK_CREST := 5.0  # how rounded the crests are (m)
## Steepest rise per metre the relax pass leaves between neighbouring cells, along x or z (so
## diagonally at most ~0.64, about 32°). Not in the quarry pit; Frostpeak may be steeper by up to
## PEAK_SLOPE (its rock faces).
const MAX_SLOPE := 0.45
const PEAK_SLOPE := 1.2
const RELAX_PASSES := 80
var DATA_DIR := Maps.path("terrain")  # (the map's: Hearthvale's is res://terrain_data)
const WATER_LEVEL := -0.15     # keep in sync with the ponds' WaterBody nodes in main.tscn
## Water deeper than SHELF_DEPTH (swimming water, plans/water.md) keeps a wadeable shelf this deep
## and up to SHORE_SHELF m wide round its shore before it drops away (_bed).
const SHELF_DEPTH := 0.9
const SHORE_SHELF := 5.0
## Ponds: centre, radius (roughly where the bed rises to the water line), deepest point below
## the water line. The village pond's centre is where its node
## (Village/Green/VillagePond) stands, the green moved or turned. A pond the layout has (by id: the
## clearing's pond and the lake are the map editor's, plans/terrain-editing.md) is dug as the layout
## has it instead, and the layout bake gives it its water.
const VILLAGE_POND := 1
const PONDS := [
	{"id": "pond", "center": Vector2(66, 86), "radius": 9.0, "depth": 2.5},   # the clearing's pond
	{"id": "village_pond", "center": Vector2(131, 131), "radius": 3.5, "depth": 0.75},  # on the market place
	{"id": "lake", "center": Vector2(38, 340), "radius": 22.0, "depth": 5.0},  # the lake
]
## The lake's flat basin beyond the south rim (hills ease up beyond radius over the ramp).
var LAKE_BASIN := {"center": WorldMap.NOWHERE, "radius": 34.0, "ramp": 85.0}
## Which area each built-in pond comes with (none without it, unless the layout has that pond).
const POND_AREA := {"pond": &"clearing", "village_pond": &"village", "lake": &"lake"}
var _has_village := false
var _quarry_c := WorldMap.NOWHERE
var _field_c := WorldMap.NOWHERE
var _field_r := 97.0
var _field_yaw := 0.0
var _forest_c := WorldMap.NOWHERE
var _forest_r := Vector2(172, 108)
var _forest_yaw := 0.0
var _haven_c := WorldMap.NOWHERE
var _creek_pts: Array[Vector2] = []
var _ridges: Array = []

var VILLAGE_CENTER := WorldMap.village_center()  # the middle of the village green (its anchor)
const VILLAGE_RADIUS := WorldMap.VILLAGE_RADIUS
const VILLAGE_RAMP := 50.0
## Goldmeadow's plain sits up on the rim: its swells ride on this height.
const FIELD_BASE := WorldMap.BOWL_RIM_HEIGHT * 0.85
## Control-map texture id that marks the path (see shaders/terrain.gdshader, footsteps.gd).
const PATH_TEXTURE := WorldMap.TEX_PATH
## The roads the land is eased down along (their `valley`: the path from the clearing over the pass
## to the green, the road east), the ones the world's edge dips to a pass for (`pass`: the road
## east), and where the roads out of the village's bowl end (`spoke`: a notch along the line from
## the village to each), all as drawn (WorldMap.road_spec).
var _valleys: Array = []
var _passes: Array = []
var _spokes: Array[Vector2] = []
## The market place is paved (WorldMap.in_market, plans/village-street.md); the village street
## (the layout's main_street) is a road like the others. The lanes from it out to where the north, lake
## and fields roads start are drawn with the green at GREEN_HOME: they turn and move with it. The
## lanes in to the doors are the villagers' walkways (the layout's, as VillagePaths links them).
const GREEN_HOME := Vector2(137, 125)
const ROAD_LANES := [
	[Vector2(108, 124), Vector2(108, 100), Vector2(118, 80), Vector2(128, 58)],  # north, the road to the Pinewood
	[Vector2(163, 128), Vector2(165, 160), Vector2(178, 178)],  # the fields road, to Goldmeadow
	[Vector2(110, 128), Vector2(110, 172), Vector2(118, 198)],  # south, the road to the lake
]
## A pad's level ground eases into the land over this much past its radius (m).
const PAD_SOFT := 6.0
## The mill's wheel wants water: warn when it's further than this from the creek's edge (m).
const WHEEL_REACH := 1.5
const PATH_HALF_WIDTH := 1.6
const LANE_HALF_WIDTH := 1.0

var _green_angle := 0.0  # the green's turn (radians): the market place lies along its X
var _layout_path := Maps.layout()
var _dry := false
var _report := {"pads": {}, "roads": {}, "warnings": []}
var _ponds: Array = PONDS.duplicate(true)
var _lanes: Array = []  # every lane painted: the road lanes and the walkways' legs, on the map
var _pads: Array = []  # [{id, at, r}]
var _scene_points: Array[Vector2] = []  # where hand-placed things stand (see _baked_points)
var _road_mask := PackedByteArray()  # 1 where a road or path was laid (its bed and banks)
var _pad_cells := {}  # anchor id -> the router cells its pad made costly
var _anchored_nodes := {}  # (while reading the scene) anchored node -> true

## The quarry's haul road: each ramp runs along the inside of a wall, this wide, climbing one
## level over RAMP_LENGTH metres; the next ramp down starts RAMP_GAP metres further round.
const RAMP_WIDTH := 4.5
const RAMP_LENGTH := 38.0
const RAMP_GAP := 4.0

## Roads and paths: steepest grade, how far their shoulders reach and over how much they ease
## into the ground. No sheer cuttings: a road that cuts into a hill gets sloped sides.
const ROAD_GRADE := 0.10
const PATH_GRADE := 0.14
const ROAD_SHOULDER := 26.0
const PATH_SHOULDER := 16.0
## Where the road router (a least-cost path over a ROUTE_CELL m grid) prefers to go: cost grows
## with the slope squared; water, the quarry pit and hand-placed things are all but walls.
const ROUTE_CELL := 4
const ROUTE_SLOPE_COST := 160.0
const ROUTE_WATER_COST := 300.0
const ROUTE_CREEK_COST := 25.0
const ROUTE_BANK_COST := 8.0  # (on its banks: a road there leaves a ledge above the water)
## The lines the roads were laid on, for the game (WorldMap.roads()), the layout read and the record
## of what the land was made from: the map's (Maps, plans/map-maker.md; `-- --map=<id>` picks one).
var ROADS_OUT := Maps.path("roads")
var LAYOUT := Maps.layout()
var TERRAIN_APPLIED := Maps.path("applied")
## A flat's or a hill's edge eases into the land over this much (m), unless it says otherwise.
const SHAPE_SOFT := 10.0
## A cliff's wall (plans/frostveil.md): the land eases from its top down to the cut floor over this
## much (m) unless it says: near sheer. Rock pieces dress it (the bake: Cliffs).
const CLIFF_SOFT := 1.5
## How far past a cliff's soft edge (m) its lip is kept from the relax pass (which would wear the
## top of the wall back into a slope).
const CLIFF_KEEP := 3.0

## Hand-placed things other than the resource nodes (buildings, props, ruins) stand on the flats
## at height 0; the run lists any whose ground is off by more than this.
const MOVED_TOLERANCE := 0.05
## Scenes placed on the terrain at runtime (quarry props, spawners...): not checked.
const BIOME_SCENES := "res://scenes/biomes/"
## main.tscn's resource nodes (children of "Nodes"): their Y is rewritten to the new ground.
const MAIN_SCENE := "res://scenes/main.tscn"

var _noise := FastNoiseLite.new()
var _warp_x := FastNoiseLite.new()  # push the hills' noise around, so ridges wander
var _warp_y := FastNoiseLite.new()
var _fine := FastNoiseLite.new()    # a gentle swell, nothing like lumps
var _shore := FastNoiseLite.new()  # makes the pond outlines irregular
var _rings := FastNoiseLite.new()  # makes the quarry's walls wander
var _swell := FastNoiseLite.new()  # the field's rolling swells
var _edge := FastNoiseLite.new()   # ragged biome borders
var _creek_mask := PackedByteArray()  # 1 on the creek's channel and inner banks (and the rivers')
var _pond_mask := PackedByteArray()  # 1 in the layout's ponds (dug again after the relax pass)
## The layout's cliffs (plans/frostveil.md): 1 on a cliff's wall, 2 on the floor it was cut down to,
## 3 on the land just past its top (CLIFF_KEEP). The relax pass leaves all three alone; raised water
## never fills in a wall or a floor.
var _cliff_mask := PackedByteArray()
var _ramp_top: Array[float] = []   # per quarry wall: angle of its ramp's top end
var _ramp_span: Array[float] = []  # per quarry wall: angle its ramp covers
var _layout_terrain: Array = []  # the map editor's terrain shapes
var _layout_caves: Array = []  # the layout's caves (plans/frostveil.md): their mouths are cut out of the land
var _layout_roads: Array = []    # ...its roads and paths, as WorldMap.road_spec makes them
## The long valley's land (plans/valley.md: the layout's `valley`): on such a map it is the base the
## shapes go on, in place of Hearthvale's bowl, hills, peak, rim and biome lifts. Null elsewhere.
const VALLEY_LAND := preload("res://scripts/valley_land.gd")
var _valley: RefCounted = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--layout="):
			_layout_path = arg.trim_prefix("--layout=")
			LayoutAnchors.use_file(_layout_path)
			LayoutWater.use_file(_layout_path)
		elif arg == "--dry-run":
			_dry = true
	SP = Maps.spacing(_layout_path)  # (the layout's own world: another file's may differ from the map's)
	MX = Maps.size(_layout_path).x
	MZ = Maps.size(_layout_path).y
	SX = roundi(MX / SP)
	SZ = roundi(MZ / SP)
	ORIGIN = Vector3(Maps.origin(_layout_path).x, 0, Maps.origin(_layout_path).y)
	_read_areas()
	_green_angle = LayoutAnchors.yaw(&"green")
	var terrain := Terrain3D.new()
	terrain.vertex_spacing = SP  # (the map's: the images, the paint and the holes go in at world positions)
	root.add_child(terrain)
	print("Map %s: %d x %d m at %.2f m a vertex (%d x %d)" % [Maps.current(), MX, MZ, SP, SX, SZ])
	await process_frame
	_setup()
	_read_scene()

	var base := PackedFloat32Array()
	base.resize(SX * SZ)
	var h := PackedFloat32Array()
	h.resize(SX * SZ)
	var ids := PackedByteArray()
	ids.resize(SX * SZ)
	for y in SZ:
		for x in SX:
			var w := _world(x, y)
			var i := y * SX + x
			base[i] = _height(w)
			ids[i] = _biome_id(w + Vector2(0.5, 0.5) * SP)  # the cell's centre
			if _on_path(w + Vector2(0.5, 0.5) * SP):
				ids[i] = PATH_TEXTURE
	for y in SZ:
		for x in SX:
			var w := _world(x, y)
			h[y * SX + x] = base[y * SX + x] if _valley else _biomes(w, base[y * SX + x]) + (_peak(w) + _rim(w)) * _off_quarry(w)
	if _valley == null:
		_glades(h)
	_cliff_mask.resize(SX * SZ)
	_layout_shapes(h)
	_level_pads(h)
	_relax(h)
	_carve_creek(h)
	_redig_ponds(h)

	var baked := _baked_points()
	var laid := _lay_roads(h, ids, baked)
	_relax(h)  # again: smooths any seam where two roads' banks (or a hairpin's legs) meet
	_report_water(h)

	var img := Image.create_empty(SX, SZ, false, Image.FORMAT_RF)
	for y in SZ:
		for x in SX:
			img.set_pixel(x, y, Color(h[y * SX + x], 0, 0))
	var images: Array[Image] = []
	images.resize(Terrain3DRegion.TYPE_MAX)
	images[Terrain3DRegion.TYPE_HEIGHT] = img
	terrain.data.import_images(images, ORIGIN, 0.0, 1.0)
	var mid := Vector2i(SX / 2 + 1, SZ / 2 + 1)  # (the land went in where it was made, at the map's spacing)
	var mw := _world(mid.x, mid.y)
	var got: float = terrain.data.get_height(Vector3(mw.x, 0, mw.y))
	if not absf(got - h[mid.y * SX + mid.x]) < 0.01:
		push_error("the terrain's height at %s is %.3f, not the %.3f made there: its vertex spacing (%.2f) or origin is off" % [mw, got, h[mid.y * SX + mid.x], SP])

	var painted := 0
	for y in SZ:
		for x in SX:
			var id := ids[y * SX + x]
			if id != WorldMap.TEX_DEFAULT:
				var w := _world(x, y)
				terrain.data.set_control_base_id(Vector3(w.x, 0, w.y), id)
				painted += 1
	for cave in _layout_caves:  # (a cave's mouth: the wall cut away where its tunnel runs in; VeiledHollow frames it. Its `hole` lists vertices: on a finer map, every SP m)
		for v in cave.get("mouth", {}).get("hole", []):
			terrain.data.set_control_hole(Vector3(float(v[0]), 0, float(v[1])), true)
	_report_moved(baked, h)
	_report_slopes(h, ids)
	_report_pads(h)
	_check_mill()
	_report["ponds"] = []
	for pond in _ponds:
		_report["ponds"].append([pond["center"].x, pond["center"].y])
	if not _dry:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ROADS_OUT.get_base_dir()))
		_write_roads(laid)
		if Maps.current() == Maps.DEFAULT:  # (main.tscn's own resource nodes are Hearthvale's)
			_rebake_nodes(h)
		var applied := FileAccess.open(TERRAIN_APPLIED, FileAccess.WRITE)  # (the editor re-runs this when either changes)
		var record := {"terrain": _layout_terrain, "caves": _layout_caves, "anchors": LayoutAnchors.anchors(), "areas": WorldMap.areas(),
				"walkways": VillagePaths.walkways(_layout_path)}
		if Maps.current() != Maps.DEFAULT:  # (the ground under each anchored thing: LayoutAnchors stands it there before it's ready)
			var heights := {}
			for a in LayoutAnchors.anchors():
				var y: float = terrain.data.get_height(Vector3(float(a["at"][0]), 0, float(a["at"][1])))
				if not is_nan(y):
					heights[String(a["id"])] = snappedf(y, 0.01)
			record["heights"] = heights
		applied.store_string(JSON.stringify(record))
		applied.close()
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DATA_DIR))
		terrain.data.save_directory(DATA_DIR)
		print("Saved terrain to ", DATA_DIR, " (", painted, " painted cells)")
	else:
		print("Dry run: nothing written (", painted, " painted cells)")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--preview="):
			_write_preview(arg.trim_prefix("--preview="), h, ids)
		elif arg.begins_with("--report="):
			var f := FileAccess.open(arg.trim_prefix("--report="), FileAccess.WRITE)
			f.store_string(JSON.stringify(_report, "\t"))
			f.close()
		elif arg.begins_with("--dump="):  # (the heights and ground ids as they are, to compare two runs)
			var f := FileAccess.open(arg.trim_prefix("--dump="), FileAccess.WRITE)
			f.store_32(SX)
			f.store_32(SZ)
			f.store_buffer(h.to_byte_array())
			f.store_buffer(ids)
			f.store_float(SP)  # (last: m a pixel, so older dumps read the same)
			f.close()
		elif arg == "--hash":  # (a fingerprint of the land: the same map should always come out the same)
			print("terrain hash: heights %s ids %s roads %s" % [h.to_byte_array().hex_encode().md5_text(),
					ids.hex_encode().md5_text(), JSON.stringify(laid).md5_text()])
	quit()


## The map's areas (WorldMap's), for the run.
func _read_areas() -> void:
	_has_village = WorldMap.has_area(&"village")
	VILLAGE_CENTER = WorldMap.village_center() if _has_village else WorldMap.NOWHERE
	CLEARING_CENTER = WorldMap.clearing_center()
	CLEARING_RADIUS = WorldMap.area_size(&"clearing", "radius")
	PEAK_CENTER = WorldMap.peak_center()
	PEAK_RADIUS = WorldMap.area_size(&"frostpeak", "radius")
	LAKE_BASIN["center"] = WorldMap.lake_center()
	LAKE_BASIN["radius"] = WorldMap.area_size(&"lake", "radius")
	_quarry_c = WorldMap.quarry_center()
	_field_c = WorldMap.field_center()
	_field_r = WorldMap.field_radius()
	_field_yaw = WorldMap.area_yaw(&"goldmeadow")
	_forest_c = WorldMap.forest_center()
	_forest_r = WorldMap.forest_radii()
	_forest_yaw = WorldMap.area_yaw(&"pinewood")
	_haven_c = WorldMap.haven_center() if LayoutAnchors.find(&"haven").get("placed", true) else WorldMap.NOWHERE
	_creek_pts = WorldMap.creek_points()
	var scale := PEAK_RADIUS / 76.0  # (its ridges grow with it)
	_ridges = []
	if WorldMap.has_area(&"frostpeak"):
		for r in PEAK_RIDGES:
			var a: Vector2 = WorldMap.from_home(&"frostpeak", r[0])
			var b: Vector2 = WorldMap.from_home(&"frostpeak", r[1])
			if scale != 1.0:
				a = PEAK_CENTER + (a - PEAK_CENTER) * scale
				b = PEAK_CENTER + (b - PEAK_CENTER) * scale
			_ridges.append([a, b, r[2], r[3], r[4], r[5]])


func _setup() -> void:
	var layout: Variant = JSON.parse_string(FileAccess.get_file_as_string(_layout_path)) if FileAccess.file_exists(_layout_path) else null
	if layout is Dictionary:
		_layout_terrain = layout.get("terrain", [])
		_layout_caves = layout.get("caves", [])
		_valley = VALLEY_LAND.new()
		if not _valley.setup(layout.get("valley", {}), Vector2(ORIGIN.x, ORIGIN.z), Vector2(MX, MZ)):
			_valley = null
		for p in LayoutWater.ponds():  # (a built-in pond the layout has: as the layout has it)
			for k in _ponds.size():
				if _ponds[k]["id"] == p.get("id"):
					_ponds[k] = {"id": p["id"], "center": p["centre"], "radius": p.get("radius", p["reach"]),
							"depth": float(p.get("depth", 1.0)), "outline": p["outline"], "shelf": p.get("shelf", LayoutWater.SHELF)}
					if p.has("level"):  # (a lake up the valley: its water isn't at WATER_LEVEL)
						_ponds[k]["level"] = p["level"]
		_ponds = _ponds.filter(func(p: Dictionary) -> bool:  # (a built-in pond goes with its area)
			return p.has("outline") or (WorldMap.has_area(POND_AREA[p["id"]]) and (p["id"] != "village_pond" or WorldMap.village_pond())))
		for s in _layout_terrain:
			if s.get("type", "") in ["road", "path"] and s.get("points", []).size() >= 2:
				var spec := WorldMap.road_spec(s)
				_layout_roads.append(spec)
				if spec.get("valley", false):
					_valleys.append(_v2s(s["points"]))
				if spec.get("pass", false):
					_passes.append(_v2s(s["points"]))
				if spec.get("spoke", false):
					_spokes.append(_v2s(s["points"])[-1])
	_noise.seed = 7
	_noise.frequency = 0.0065
	_noise.fractal_octaves = 3
	_noise.fractal_gain = 0.42
	_warp_x.seed = 31
	_warp_x.frequency = 0.004
	_warp_y.seed = 32
	_warp_y.frequency = 0.004
	_fine.seed = 21
	_fine.frequency = 0.02
	_fine.fractal_octaves = 1
	_shore.seed = 5
	_shore.frequency = 0.15
	_rings.seed = 11
	_rings.frequency = 0.05
	_swell.seed = 3
	_swell.frequency = 0.018
	_swell.fractal_octaves = 2
	_edge.seed = 17
	_edge.frequency = 0.03
	# the haul road spirals down: each ramp's top starts just past where the one above ended
	var top := WorldMap.quarry_road_angle()
	for b in WorldMap.QUARRY_WALLS:
		var r := b - RAMP_WIDTH * 0.5
		var span := RAMP_LENGTH / r
		_ramp_top.append(top)
		_ramp_span.append(span)
		top = top - span - RAMP_GAP / r


## Pixel (x, y)'s world position (its vertex).
func _world(x: int, y: int) -> Vector2:
	return Vector2(x * SP + ORIGIN.x, y * SP + ORIGIN.z)


## The land before the biomes (Frostpeak and the rim go on after them): rolling hills that ease
## down to the clearing, the village and the lake basin, valleys along the paths between them,
## and the ponds.
func _height(w: Vector2) -> float:
	if _valley:
		var v: float = _valley.height(w)
		for pond in _ponds:
			v = _pond(w, v, pond, _shore)
		return v
	# a product, not a min: where two places' rims meet there's no crease
	var outside := _rise(w, CLEARING_CENTER, CLEARING_RADIUS, HILL_RAMP) 			* _rise(w, VILLAGE_CENTER, VILLAGE_RADIUS, VILLAGE_RAMP) 			* _rise(w, LAKE_BASIN["center"], LAKE_BASIN["radius"], LAKE_BASIN["ramp"])
	for path in _valleys:
		var v := smoothstep(VALLEY_HALF, VALLEY_HALF + VALLEY_RAMP, _polyline_distance(w, path))
		outside *= lerpf(VALLEY_FLOOR, 1.0, v)
	for to in _spokes:
		var v := smoothstep(VALLEY_HALF, VALLEY_HALF + VALLEY_RAMP, _polyline_distance(w, [VILLAGE_CENTER, to]))
		outside *= lerpf(SPOKE_FLOOR, 1.0, v)
	var c := smoothstep(WorldMap.CREEK_HALF_WIDTH, CREEK_VALE, _polyline_distance(w, _creek_pts))
	outside *= lerpf(CREEK_VALE_FLOOR, 1.0, c)
	var rim := _bowl(w)  # (no village, no bowl: open rolling hills)
	var h := outside * ((rim * WorldMap.BOWL_RIM_HEIGHT if _has_village else 0.0) + _hills(w) * lerpf(BOWL_HILLS, 1.0, rim))
	for pond in _ponds:
		h = _pond(w, h, pond, _shore)
	return h


## The bowl: 0 on its floor out to WorldMap.BOWL_FLOOR, rising smoothly to 1 on its rim by
## WorldMap.BOWL_RIM, the rim wandering in and out so it isn't a circle.
func _bowl(w: Vector2) -> float:
	var r := w.distance_to(VILLAGE_CENTER) + _warp_y.get_noise_2dv(w * 1.7) * BOWL_WANDER
	var t := clampf((r - WorldMap.BOWL_FLOOR) / (WorldMap.BOWL_RIM - WorldMap.BOWL_FLOOR), 0.0, 1.0)
	return t * t * t * (t * (t * 6.0 - 15.0) + 10.0)


## 0 on a place's flat (its edge wandering out by up to FLAT_GROW), easing to 1 over `ramp`.
func _rise(w: Vector2, center: Vector2, radius: float, ramp: float) -> float:
	var lobes := _warp_x.get_noise_2dv(w * 6.0) * 0.6 + _warp_y.get_noise_2dv(w * 2.5) * 0.4  # big lobes and smaller ones
	var grow := clampf(lobes * 0.5 + 0.5, 0.0, 1.0) * FLAT_GROW
	var t := clampf((w.distance_to(center) - radius - grow) / ramp, 0.0, 1.0)
	return t * t * t * (t * (t * 6.0 - 15.0) + 10.0)  # smootherstep: no crease at either end


## The open hills: warped low-frequency noise with soft crests and hollows.
func _hills(w: Vector2) -> float:
	var q := w + Vector2(_warp_x.get_noise_2dv(w), _warp_y.get_noise_2dv(w)) * WARP
	var n := clampf(_noise.get_noise_2dv(q) * 0.5 + 0.5, 0.0, 1.0)
	n = n * n * (3.0 - 2.0 * n)
	return HILL_BASE + n * HILL_RANGE + _fine.get_noise_2dv(w) * 0.6


## 0 in the quarry and on its apron, easing to 1 down its mountainside: the peak and the rim
## don't tilt the pit.
func _off_quarry(w: Vector2) -> float:
	var outer: float = WorldMap.QUARRY_WALLS[0] + WorldMap.QUARRY_APRON
	return smoothstep(outer, outer + WorldMap.QUARRY_SLOPE, w.distance_to(_quarry_c))


## Frostpeak: its ridges (PEAK_RIDGES) melted together, over a broad base so the valleys between
## the spurs don't fall to nothing, with gullies down the flanks; faded out at its foot.
func _peak(w: Vector2) -> float:
	var d0 := w.distance_to(PEAK_CENTER)
	if d0 > PEAK_RADIUS * 1.3:
		return 0.0
	var h := 26.0 * (1.0 - smoothstep(0.0, PEAK_RADIUS, d0))  # the massif under it all
	for r in _ridges:
		var a: Vector2 = r[0]
		var b: Vector2 = r[1]
		var ab := b - a
		var t := 0.0 if ab.length_squared() < 0.01 else clampf((w - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var d := w.distance_to(a + ab * t)
		var crest := lerpf(r[2], r[3], t)
		var side := lerpf(r[4], r[5], t)
		var ridge := crest - side * (sqrt(d * d + PEAK_CREST * PEAK_CREST) - PEAK_CREST)
		h = h + log(1.0 + exp(0.35 * (ridge - h))) / 0.35  # a soft max: ridges merge without creases
	# gullies running down the flanks, deepest high up
	var dir := (w - PEAK_CENTER) / maxf(d0, 0.001)  # (by direction, not angle: no seam where it wraps)
	var down := _noise.get_noise_3d(dir.x * 900.0, dir.y * 900.0, d0 * 1.5)
	h -= absf(down) * 6.0 * clampf(h / PEAK_HEIGHT, 0.0, 1.0)
	return maxf(h, 0.0) * (1.0 - smoothstep(PEAK_RADIUS * 0.85, PEAK_RADIUS * 1.3, d0))


## The edge of the world rising into high hills (wandering, so it isn't a straight wall).
func _rim(w: Vector2) -> float:
	var half := Vector2(MX, MZ) * 0.5
	var inner := half - Vector2(RIM_WIDTH, RIM_WIDTH)
	var c := (w - Vector2(ORIGIN.x, ORIGIN.z) - half).abs()
	var past := Vector2(maxf(c.x - inner.x, 0.0), maxf(c.y - inner.y, 0.0)).length()  # rounded corners
	past += _warp_x.get_noise_2dv(w * 1.3) * 18.0
	var t := clampf(past / RIM_WIDTH, 0.0, 1.0)
	# the passes the roads out (the road east) climb through: the rim dips to a saddle along them
	var near := INF
	for p in _passes:
		near = minf(near, _polyline_distance(w, p))
	var saddle := 1.0 - smoothstep(6.0, 45.0, near)
	return RIM_HEIGHT * t * t * (1.0 - 0.6 * saddle)


## Eases every slope steeper than MAX_SLOPE back toward it, a little at a time from both sides, so
## the hills keep their shape but lose their ledges. The flats stay put: nothing there is steep.
## (The limits are rises per metre: between neighbouring pixels SP m apart, SP times that. On a
## finer grid it takes more passes to ease a slope over the same distance.)
func _relax(h: PackedFloat32Array) -> void:
	var limit := PackedFloat32Array()  # per cell, the most it may differ from its neighbours (m); 0 = leave it alone
	limit.resize(SX * SZ)
	for y in SZ:
		for x in SX:
			var w := _world(x, y)
			var crags := 1.0 - smoothstep(PEAK_RADIUS * 0.6, PEAK_RADIUS * 1.0, w.distance_to(PEAK_CENTER))
			var i := y * SX + x
			var keep := _in_pit(w) or (not _creek_mask.is_empty() and _creek_mask[i] == 1) or (not _pond_mask.is_empty() and _pond_mask[i] == 1) \
					or (not _cliff_mask.is_empty() and _cliff_mask[i] != 0)
			var steepest := MAX_SLOPE + crags * PEAK_SLOPE
			if _valley:
				steepest = _valley.steepest(w)
				keep = keep or (not _road_mask.is_empty() and _road_mask[i] == 1)  # (a road's level bed and its banks: worn back to bare hillside otherwise)
			limit[i] = 0.0 if keep else steepest * SP
	for pass_i in roundi(RELAX_PASSES / SP):
		var changed := 0
		for y in SZ - 1:
			for x in SX - 1:
				var i := y * SX + x
				if limit[i] == 0.0:
					continue
				for j in [i + 1, i + SX]:
					if _valley and limit[j] == 0.0:
						continue
					var d: float = h[j] - h[i]
					var excess := absf(d) - limit[i]
					if excess > 0.0:
						var move := signf(d) * excess * 0.5
						h[i] += move
						h[j] -= move
						changed += 1
		if changed == 0:
			break


## No hills right next to the water, then a shallow bowl with a gently sloping shore.
## A pond is a built-in one ({center, radius, depth}) or the layout's (LayoutWater.ponds(): a circle
## or an outline).
func _pond(w: Vector2, h: float, pond: Dictionary, shore: FastNoiseLite) -> float:
	if w.distance_to(_pond_centre(pond)) > float(pond.get("reach", pond.get("radius"))) + 12.0:
		return h  # (well clear of it: the shore's noise is 2 m at most, the land eases over 8)
	var e := _shore_edge(pond, w, shore)
	var rim := _rim_height(pond)  # (0 at the water line)
	var eased := rim + (h - rim) * smoothstep(2.0, 8.0, e.x)
	# (a raised pond's land is only lifted into a rim: higher ground round it, a cliff over a pool,
	# stays; a flat shape under it gives it gentle shores)
	h = maxf(h, eased) if LayoutWater.raised(pond) else eased
	var bed := _bed(pond, e)
	return minf(h, bed) if not is_nan(bed) else h


## The bed under a pond at `e` (_shore_edge): a shallow bowl down to its depth, or, for water too
## deep to wade (plans/water.md), a wadeable shelf round the shore first, then the drop to the
## deep middle. NAN past the shore.
static func _bed(pond: Dictionary, e: Vector2) -> float:
	var bowl := 1.0 - smoothstep(-e.y, 1.5, e.x)  # 1 mid-pond, 0 past the shore
	if bowl <= 0.0:
		return NAN
	var rim := _rim_height(pond)
	var depth := float(pond["depth"])
	if depth <= SHELF_DEPTH:
		return rim + (WATER_LEVEL - depth) * bowl
	var shelf := minf(SHORE_SHELF, e.y * 0.5)  # (a small pond's shelf is narrower)
	var wade := 1.0 - smoothstep(-shelf, 1.5, e.x)
	var drop := 1.0 - smoothstep(-e.y, -shelf, e.x)
	return rim + (WATER_LEVEL - SHELF_DEPTH) * wade - (depth - SHELF_DEPTH) * drop


## The height of the land at a pond's shore: 0 for water at WATER_LEVEL, a raised pond's own
## (LayoutWater `level`) a little above its water.
static func _rim_height(pond: Dictionary) -> float:
	return float(pond.get("level", WATER_LEVEL)) - WATER_LEVEL


## How far `w` is out from the pond's (wandering) shore, m (negative inside), and how far in from
## it the pond is deepest.
func _shore_edge(pond: Dictionary, w: Vector2, shore: FastNoiseLite) -> Vector2:
	var noise := shore.get_noise_2dv(w) * 2.0
	var outline: PackedVector2Array = pond.get("outline", PackedVector2Array())
	if not outline.is_empty():
		return Vector2(LayoutWater.shore_distance(pond, w) + noise, float(pond.get("shelf", LayoutWater.SHELF)))
	var r := float(pond["radius"])
	return Vector2(w.distance_to(_pond_centre(pond)) - r + noise, r * 0.7)


## A built-in pond's centre, or a layout one's (LayoutWater's `centre`: its `center` is as written).
static func _pond_centre(pond: Dictionary) -> Vector2:
	return pond["centre"] if pond.has("centre") else pond["center"]


## The layout's ponds dug again after the relax pass (which fills a bowl dug into a hillside), and
## kept from the next one (_pond_mask).
func _redig_ponds(h: PackedFloat32Array) -> void:
	_pond_mask.resize(SX * SZ)
	for pond in LayoutWater.ponds():
		var raised := LayoutWater.raised(pond)
		_for_pixels_near(pond["centre"], float(pond["reach"]) + 4.0, func(i: int, w: Vector2) -> void:
			var e := _shore_edge(pond, w, _shore)
			var bed := _bed(pond, e)
			if not is_nan(bed):
				h[i] = minf(h[i], bed)
				_pond_mask[i] = 1
			elif raised and e.x < 2.5 and _creek_mask[i] == 0:  # (its rim, which the relax pass may have worn down: water must not spill; not across a stream running in or out)
				h[i] = maxf(h[i], _rim_height(pond))
				_pond_mask[i] = 1)


# --- biomes -----------------------------------------------------------------------------------

## The quarry's mountain shoulder and pit, and the field's swells, on top of the base height.
func _biomes(w: Vector2, h: float) -> float:
	var q := _quarry_c
	h += _bump(w, q, 120.0) * 8.0  # the shoulder the quarry is cut into
	var outer: float = WorldMap.QUARRY_WALLS[0] + WorldMap.QUARRY_APRON
	var d := w.distance_to(q)
	if d < outer:
		h = _quarry_height(w, d)
	elif d < outer + WorldMap.QUARRY_SLOPE + 30.0:
		# the mountainside falls away from the apron over a wandering distance, not a ring
		var dw := d + (_biome_warp(w).distance_to(q) - d) * smoothstep(outer, outer + 15.0, d)
		var lifted := lerpf(WorldMap.QUARRY_RIM_HEIGHT, h, smoothstep(outer, outer + WorldMap.QUARRY_SLOPE, dw))
		# (its long hillside never lifts the flats: the clearing's ruins and the village stay at 0)
		h += (lifted - h) * _rise(w, CLEARING_CENTER, CLEARING_RADIUS, HILL_RAMP) * _rise(w, VILLAGE_CENTER, VILLAGE_RADIUS, VILLAGE_RAMP)
	var fd := _biome_warp(w).distance_to(_field_c)
	var inside := 1.0 - smoothstep(_field_r - 10.0, _field_r + FIELD_RAMP, fd)
	inside *= smoothstep(VILLAGE_RADIUS + FLAT_GROW, VILLAGE_RADIUS + FLAT_GROW + 25.0, w.distance_to(VILLAGE_CENTER))  # (not on the village's flat)
	if inside > 0.0:
		h = lerpf(h, FIELD_BASE + 0.8 + (_swell.get_noise_2dv(w) * 0.5 + 0.5) * 3.5, inside)
	return h


## Rim height, minus one level for every wall this spot is inside.
func _quarry_height(w: Vector2, d: float) -> float:
	var dn := d + _rings.get_noise_2dv(w) * 1.5
	var theta := (w - _quarry_c).angle()
	var walls := WorldMap.QUARRY_WALLS
	var above := 0.0  # how many walls this spot is on the outer (higher) side of
	for i in walls.size():
		above += _wall_step(i, dn, theta)
	return WorldMap.QUARRY_RIM_HEIGHT - WorldMap.QUARRY_LEVEL_DROP * (walls.size() - above)


## 1 on the outer side of wall i, 0 on the inner side; in between on its ramp.
func _wall_step(i: int, dn: float, theta: float) -> float:
	var b: float = WorldMap.QUARRY_WALLS[i]
	var s := _sharp(dn - b)
	if dn > b - RAMP_WIDTH and dn <= b:
		var t := _ramp_t(i, theta)
		if t >= 0.0:
			return t
	return s


## A drop over a single vertex: the pit's walls are cut stone faces (the ore walls stand on them).
func _sharp(x: float) -> float:
	return smoothstep(-0.2, 0.2, x)


## How far up wall i's ramp `theta` is (0 bottom, 1 top), or -1 off the ramp.
func _ramp_t(i: int, theta: float) -> float:
	var a := fposmod(theta - (_ramp_top[i] - _ramp_span[i]), TAU)
	return a / _ramp_span[i] if a <= _ramp_span[i] else -1.0


func _on_haul_road(w: Vector2) -> bool:
	var d := w.distance_to(_quarry_c) + _rings.get_noise_2dv(w) * 1.5
	var theta := (w - _quarry_c).angle()
	for i in WorldMap.QUARRY_WALLS.size():
		var b: float = WorldMap.QUARRY_WALLS[i]
		if d > b - RAMP_WIDTH and d <= b and _ramp_t(i, theta) >= 0.0:
			return true
	return false


## Which surface a cell gets from the biome it's in (roads and paths are painted on top later).
func _biome_id(w: Vector2) -> int:
	var q := _biome_warp(w)
	var pit: float = WorldMap.QUARRY_WALLS[0]
	var qd := q.distance_to(_quarry_c)
	var apron := pit + WorldMap.QUARRY_APRON
	if w.distance_to(_quarry_c) < pit + 1.0:
		return PATH_TEXTURE if _on_haul_road(w) else WorldMap.TEX_QUARRY
	if _dither(w, qd, apron, apron + BORDER_BELT):
		return WorldMap.TEX_QUARRY
	var fd := q.distance_to(_field_c)
	if fd < _field_r - 6.0:
		return _crop_id(w, q)
	if _dither(w, fd, _field_r + 6.0, _field_r + 6.0 + BORDER_BELT):
		return WorldMap.TEX_FIELD
	var hd := w.distance_to(_haven_c)  # the hidden haven: open grass in the forest
	if hd < WorldMap.HAVEN_RADIUS - 3.0 or _dither(w, hd, WorldMap.HAVEN_RADIUS - 3.0, WorldMap.HAVEN_RADIUS + 1.0):
		return WorldMap.TEX_DEFAULT
	var f := ((q - _forest_c).rotated(_forest_yaw) / _forest_r).length() * _forest_r.y
	var r := _forest_r.y
	if _dither(w, f, r - BORDER_BELT * 0.6, r + BORDER_BELT * 0.4) and qd > apron + WorldMap.QUARRY_SLOPE \
			and w.distance_to(PEAK_CENTER) > 35.0:
		return WorldMap.TEX_FOREST
	return WorldMap.TEX_DEFAULT


## Where the biomes' outlines are measured from: pushed around by two sizes of noise, so no border
## is an ellipse or a circle.
func _biome_warp(w: Vector2) -> Vector2:
	return WorldMap.biome_warp(w)  # (shared with the Biome autoload, so its cards follow the ground)


## True inside `inner`, false past `outer`, and in between a scatter of cells that thins out
## (clumped a little, so the edge breaks into patches rather than noise).
func _dither(w: Vector2, d: float, inner: float, outer: float) -> bool:
	if d <= inner:
		return true
	if d >= outer:
		return false
	var t := (d - inner) / (outer - inner)
	var clump := _edge.get_noise_2dv(w * 2.3) * 0.35 + _hash(w.floor()) * 0.65
	return clump > t * 0.9 + 0.05


## The field's patchwork: squares on a gently curving grid (the tracks bend with the land), most
## sown, some left to meadow; the outer ring of squares only partly sown.
func _crop_id(w: Vector2, q: Vector2) -> int:
	const CELL := 22.0
	const TRACK := 3.0
	var local := (w - _field_c).rotated(0.35 + _field_yaw)
	local += Vector2(_swell.get_noise_2dv(w * 0.4), _swell.get_noise_2dv(w * 0.4 + Vector2(40, 0))) * 7.0
	var fu := fposmod(local.x, CELL)
	var fv := fposmod(local.y, CELL)
	if fu < TRACK or fv < TRACK:
		return PATH_TEXTURE
	var square := Vector2(floorf(local.x / CELL), floorf(local.y / CELL))
	var edge := smoothstep(_field_r - 30.0, _field_r - 6.0, q.distance_to(_field_c))
	return WorldMap.TEX_CROP if _hash(square) < 0.75 - edge * 0.5 else WorldMap.TEX_FIELD


func _hash(p: Vector2) -> float:
	return fposmod(sin(p.dot(Vector2(127.1, 311.7))) * 43758.5453, 1.0)


## Flattens each forest glade to the height of its middle.
func _glades(h: PackedFloat32Array) -> void:
	var glades: Array = []
	for g in WorldMap.glades():
		glades.append([g, WorldMap.GLADE_RADIUS])
	if _haven_c != WorldMap.NOWHERE:
		glades.append([_haven_c, WorldMap.HAVEN_RADIUS])  # (the hidden haven, plans/world-pass.md)
	for gr in glades:
		var g: Vector2 = gr[0]
		var r: float = gr[1]
		var gh := _sample(h, g)
		_for_pixels_near(g, r + 7.0, func(i: int, w: Vector2) -> void:
			h[i] = lerpf(gh, h[i], smoothstep(r, r + 7.0, w.distance_to(g))))
	_haven_pool(h)


## The hidden haven's spring pool, dug into its glade at the glade's own height (up in the forest:
## not a pond at the bowl's water level). Haven lifts its water to match.
func _haven_pool(h: PackedFloat32Array) -> void:
	if _haven_c == WorldMap.NOWHERE:
		return
	var pool: Dictionary = WorldMap.HAVEN_POOL
	var c := WorldMap.haven_pool_center()
	var r: float = pool["radius"]
	var top := _sample(h, WorldMap.haven_center())
	_for_pixels_near(c, r + 2.0, func(i: int, w: Vector2) -> void:
		var d := w.distance_to(c)
		if d < r:
			h[i] = minf(h[i], top - 0.12 - float(pool["depth"]) * (1.0 - (d / r) * (d / r)))
		else:
			h[i] = minf(h[i], lerpf(top - 0.06, h[i], smoothstep(r, r + 2.0, d))))


# --- routes -----------------------------------------------------------------------------------

## A graded route: samples about 1 m apart along a Catmull-Rom spline through `ctrl`, each with a
## road height (the ground along it, smoothed, then cut down wherever it would climb or fall
## faster than `grade`), a half width and a bank.
func _make_route(ctrl: Array, loop: bool, half: float, grade: float, smooth_m: float, h: PackedFloat32Array) -> Dictionary:
	var pts := WorldMap.spline(ctrl, loop)
	var n := pts.size()
	var dirs := PackedVector2Array()
	dirs.resize(n)
	for i in n:
		var a := pts[(i - 1 + n) % n] if loop else pts[maxi(i - 1, 0)]
		var b := pts[(i + 1) % n] if loop else pts[mini(i + 1, n - 1)]
		dirs[i] = (b - a).normalized()
	var ground := PackedFloat32Array()
	ground.resize(n)
	for i in n:
		var side := Vector2(-dirs[i].y, dirs[i].x) * half
		ground[i] = (_sample(h, pts[i]) + _sample(h, pts[i] + side) + _sample(h, pts[i] - side)) / 3.0
	var heights := _smooth(ground, int(smooth_m), loop)
	var g := grade
	if loop:
		_limit_grade(heights, pts, grade, loop)
	else:
		# both ends on the ground; a road that must climb further than its grade allows climbs
		# evenly a little steeper, instead of meeting the ground in a step
		var length := 0.0
		for i in range(1, n):
			length += pts[i].distance_to(pts[i - 1])
		g = maxf(grade, absf(ground[n - 1] - ground[0]) / maxf(length, 1.0) * 1.25)
		heights[0] = ground[0]
		heights[n - 1] = ground[n - 1]
		_clamp_grade(heights, pts, g)
	heights = _smooth(heights, 4, loop)
	if not loop:  # meet the ground (or the road it starts from) exactly at both ends
		heights[0] = ground[0]
		heights[n - 1] = ground[n - 1]
		_clamp_grade(heights, pts, g * 1.1)
	var halfs := PackedFloat32Array()
	halfs.resize(n)
	halfs.fill(half)
	var bank := PackedFloat32Array()
	bank.resize(n)
	return {"pts": pts, "dirs": dirs, "h": heights, "half": halfs, "bank": bank, "loop": loop}


func _smooth(a: PackedFloat32Array, radius: int, loop: bool) -> PackedFloat32Array:
	var n := a.size()
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var sum := 0.0
		var count := 0
		for k in range(-radius, radius + 1):
			var j := i + k
			if loop:
				j = posmod(j, n)
			elif j < 0 or j >= n:
				continue
			sum += a[j]
			count += 1
		out[i] = sum / count
	return out


## Keeps every step along an open route within `grade`, up or down, from its two pinned ends
## inward: hills are cut and hollows filled about evenly.
func _clamp_grade(a: PackedFloat32Array, pts: PackedVector2Array, grade: float) -> void:
	var n := a.size()
	for _pass in 64:
		var changed := false
		for dir in [1, -1]:
			for k in range(1, n - 1):
				var i: int = k if dir == 1 else n - 1 - k
				var prev: int = i - dir
				var d := grade * pts[i].distance_to(pts[prev])
				var v := clampf(a[i], a[prev] - d, a[prev] + d)
				if absf(v - a[i]) > 0.001:
					a[i] = v
					changed = true
		if not changed:
			return


## Lowers the route wherever it climbs faster than `grade` in either direction: hills become
## cuttings, and valleys keep their depth with the road easing down into them.
func _limit_grade(a: PackedFloat32Array, pts: PackedVector2Array, grade: float, loop: bool) -> void:
	var n := a.size()
	for _pass in 64:
		var changed := false
		for dir in [1, -1]:
			for k in range(1, n + (n if loop else 0)):
				var i: int = posmod(k * dir, n) if loop else (k if dir == 1 else n - 1 - k)
				var prev: int = posmod(i - dir, n) if loop else i - dir
				if prev < 0 or prev >= n:
					continue
				var limit := a[prev] + grade * pts[i].distance_to(pts[prev])
				if a[i] > limit + 0.001:
					a[i] = limit
					changed = true
		if not changed:
			return


## Lays the route into the terrain: flat (or banked) across its width, with shoulders that ease
## into the ground over `gentle` m, sheer walls where it cuts deeper than `wall_cut`, and
## embankments where it runs above the ground (only if `fill`). Paints `tex` across its width.
func _apply_route(r: Dictionary, h: PackedFloat32Array, ids: PackedByteArray, tex: int,
		shoulder: float, wall_cut: float, gentle: float, fill: bool) -> void:
	var pts: PackedVector2Array = r["pts"]
	var dirs: PackedVector2Array = r["dirs"]
	var half: PackedFloat32Array = r["half"]
	var nearest: Dictionary[int, Vector3] = {}  # pixel -> (distance, sample, lateral offset)
	for s in pts.size():
		var p := pts[s]
		var left := Vector2(-dirs[s].y, dirs[s].x)
		_for_pixels_near(p, half[s] + shoulder, func(i: int, w: Vector2) -> void:
			var off := w - p
			var d := off.length()
			if not nearest.has(i) or d < nearest[i].x:
				nearest[i] = Vector3(d, s, off.dot(left)))
	var heights: PackedFloat32Array = r["h"]
	var bank: PackedFloat32Array = r["bank"]
	for i in nearest:
		var v := nearest[i]
		var s := int(v.y)
		var hw := half[s]
		var road := heights[s] + bank[s] * clampf(v.z / hw, -1.0, 1.0)
		var w := _world(i % SX, i / SX)
		if _in_pit(w) or _creek_mask[i] == 1:
			continue  # the quarry keeps its walls; the creek runs on under a path (a ford)
		if _cliff_mask[i] == 2:  # (a cliff's floor stays level: the path just runs across it)
			if v.x <= hw and (tex == WorldMap.TEX_ROAD or ids[i] != WorldMap.TEX_ROAD):
				ids[i] = tex
			continue
		if v.x <= hw:
			h[i] = road
			if tex == WorldMap.TEX_ROAD or ids[i] != WorldMap.TEX_ROAD:
				ids[i] = tex
			continue
		var e := v.x - hw
		var diff := h[i] - road
		if diff < 0.0 and not fill:
			continue
		var width := (1.0 if diff > wall_cut else clampf(diff * 2.4, gentle, shoulder)) if diff > 0.0 				else clampf(-diff * 1.5, 2.0, shoulder)
		h[i] = lerpf(road, h[i], smoothstep(0.0, width, e))


func _in_pit(w: Vector2) -> bool:
	return w.distance_to(_quarry_c) < WorldMap.QUARRY_WALLS[0] + 2.0


func _nearest_sample(r: Dictionary, to: Vector2) -> int:
	var pts: PackedVector2Array = r["pts"]
	var best := 0
	for i in pts.size():
		if pts[i].distance_squared_to(to) < pts[best].distance_squared_to(to):
			best = i
	return best


# --- protecting hand-placed nodes -------------------------------------------------------------

## Where everything placed by hand in main.tscn stands (ruins, buildings, props, water), leaving
## out the biome scenes and the resource nodes.
func _baked_points() -> Array[Vector2]:
	var out: Array[Vector2] = _scene_points.duplicate()  # (read by _read_scene, as the anchors stand them)
	var layout: Variant = JSON.parse_string(FileAccess.get_file_as_string(_layout_path)) if FileAccess.file_exists(_layout_path) else null
	if layout is Dictionary:  # the map editor's points: things put where they are on purpose
		for pt in layout.get("points", []):
			out.append(Vector2(float(pt["at"][0]), float(pt["at"][1])))
	return out


func _collect(node: Node, xform: Transform3D, depth: int, out: Array[Vector2]) -> void:
	for child in node.get_children():
		if not child is Node3D or child is Terrain3D or child is Light3D or child.name == "Scenery":
			continue
		if child.scene_file_path.begins_with(BIOME_SCENES) or child.name == "Nodes" or child.name == "Layout":
			continue  # built on the new ground at runtime / moved onto it by _rebake_nodes / rebaked by tools/bake_layout.gd
		var t := xform * (child as Node3D).transform
		out.append(Vector2(t.origin.x, t.origin.z))
		if depth < 2 or _anchored_nodes.has(child):  # (an anchored thing's own pieces too: a yard's ricks, the allotments' beds)
			_collect(child, t, depth + 1, out)


## The creek's channel along its vale, and the layout's rivers' (plans/terrain-editing.md).
func _carve_creek(h: PackedFloat32Array) -> void:
	_creek_mask.resize(SX * SZ)
	var fords := _creek_fords()
	_carve_channel(h, WorldMap.creek(), WorldMap.CREEK_HALF_WIDTH, CREEK_BANK, func(w: Vector2) -> float:
		var t := 1.0
		for f in fords:
			t = minf(t, smoothstep(FORD_REACH * 0.35, FORD_REACH, w.distance_to(f)))
		return lerpf(FORD_DEPTH, CREEK_DEPTH, t))
	# the pools: a round bowl wider than the channel, its rim easing in flat so the banks don't
	# drop away at the water's edge
	for pool in WorldMap.creek_pools():
		_for_pixels_near(pool, WorldMap.CREEK_POOL_RADIUS, func(i: int, w: Vector2) -> void:
			var u := minf(w.distance_to(pool) / WorldMap.CREEK_POOL_RADIUS, 1.0)
			h[i] = minf(h[i], WATER_LEVEL - CREEK_POOL_DEPTH * (1.0 - u * u) * (1.0 - u * u))
			_creek_mask[i] = 1)
	for r in LayoutWater.rivers():
		var depth := float(r.get("depth", 1.6))
		_carve_channel(h, r["pts"], r["half"], RIVER_BANK, func(_w: Vector2) -> float: return depth,
				r["levels_pts"], LayoutWater.raised(r))
		print("terrain shape %s (river) carved" % r.get("id", "?"))


## Where each path (not a road) crosses the creek: its fords.
func _creek_fords() -> PackedVector2Array:
	var creek := WorldMap.creek()
	var fords := PackedVector2Array()
	for r in WorldMap.roads():
		if r["kind"] == &"road":
			continue
		var best := Vector2.INF
		var best_d := 4.0  # (within 2 m)
		for p: Vector2 in r["pts"]:
			for k in range(0, creek.size(), 2):
				var d := p.distance_squared_to(creek[k])
				if d < best_d:
					best_d = d
					best = creek[k]
		if best != Vector2.INF:
			fords.append(best)
			print("creek ford for %s at %s" % [r["id"], best])
	return fords


## A channel along `pts`: a rounded bed under the water (`depth(w)` deep in the middle), soft banks
## easing up to the ground over `bank` m. Level water the whole way, so the bed only ever goes down.
## The channel and its inner banks go in the creek's mask (the relax pass and the roads leave them).
## Its water sits at WATER_LEVEL, or `levels` (one a point: LayoutWater `levels_pts`, a stream that
## steps down takes the height of its nearest point); `raised` (a stream at its own height) also
## lifts banks that are lower than its water, so it can't spill (never into a cliff's cut).
func _carve_channel(h: PackedFloat32Array, pts: PackedVector2Array, half: float, bank: float, depth: Callable,
		levels := PackedFloat32Array(), raised := false) -> void:
	var nearest: Dictionary[int, Vector2] = {}  # cell -> (distance, nearest point)
	for k in pts.size():
		var p := pts[k]
		_for_pixels_near(p, half + bank, func(i: int, w: Vector2) -> void:
			var d := w.distance_to(p)
			if d < nearest.get(i, Vector2.INF).x:
				nearest[i] = Vector2(d, k))
	var lifts := _step_lifts(levels, pts)
	var taken := {}  # (the cells an earlier stream has)
	for i in nearest:
		if _creek_mask[i] == 1:
			taken[i] = true
	for i in nearest:
		var d: float = nearest[i].x
		if _valley and _creek_mask[i] == 1 and taken.has(i):
			if d < half:  # (where it runs into another stream: only ever dug there, its banks don't dam it)
				h[i] = minf(h[i], (WATER_LEVEL if levels.is_empty() else levels[int(nearest[i].y)]) - 0.3)
			continue
		var w := _world(i % SX, i / SX)
		var level := WATER_LEVEL if levels.is_empty() else _level_near(levels, pts, int(nearest[i].y), w)
		if d < half + 2.5:
			_creek_mask[i] = 1
		if d < half:
			var u := d / half
			h[i] = minf(h[i], level - float(depth.call(w)) * (0.5 + 0.5 * cos(PI * u)))  # (easing in flat at its edges: no ledge)
		else:
			var t := smoothstep(half, half + bank, d)
			var top := level + 0.15 + (d - half) * 0.15 + _lift_at(lifts, levels, int(nearest[i].y), level, d - half)
			var eased := lerpf(top, h[i], t)
			if _cliff_mask[i] != 2:  # (a cliff's floor stays level beside it)
				h[i] = eased if raised and _cliff_mask[i] in [0, 3] else minf(h[i], eased)


## A stepped river's water height for a cell nearest its point `k`: a lip point (where the level
## steps down) is the lower stretch's only on its downstream side; upstream of it, still the upper
## one (else the lip gets notched down to the pool below).
static func _level_near(levels: PackedFloat32Array, pts: PackedVector2Array, k: int, w: Vector2) -> float:
	if k > 0 and k + 1 < pts.size() and levels[k] < levels[k - 1] and (w - pts[k]).dot(pts[k + 1] - pts[k - 1]) < 0.0:
		return levels[k - 1]
	return levels[k]


## How much higher than its water a stepped stream's banks stay at each of its points: the height of
## the step just above it, easing off over STEP_EASE m (valley only; none by a waterfall).
func _step_lifts(levels: PackedFloat32Array, pts: PackedVector2Array) -> PackedFloat32Array:
	var lifts := PackedFloat32Array()
	if _valley == null or levels.is_empty():
		return lifts
	lifts.resize(pts.size())
	for k in range(1, pts.size()):
		var drop := levels[k - 1] - levels[k]
		if drop < 0.05 or drop > STEP_EASED:
			continue
		var along := 0.0
		for j in range(k, pts.size()):
			if j > k:
				along += pts[j].distance_to(pts[j - 1])
			if along > STEP_EASE or (j > k and levels[j] < levels[j - 1] - 0.05):
				break
			lifts[j] = maxf(lifts[j], drop * (1.0 - smoothstep(0.0, STEP_EASE, along)))
	return lifts


## `lifts` for a cell `out` m past the channel's edge, nearest point k, by water at `level` (nothing
## right at the water's edge, nor for a cell above the step: its level is already the upper one).
static func _lift_at(lifts: PackedFloat32Array, levels: PackedFloat32Array, k: int, level: float, out: float) -> float:
	return 0.0 if lifts.is_empty() or level > levels[k] + 0.01 else lifts[k] * smoothstep(0.0, 2.0, out)


## Whether `w` is on a layout river's channel or banks (by its points: near enough for the router).
func _near_river(w: Vector2) -> bool:
	for r in LayoutWater.rivers():
		if _polyline_distance(w, r["ctrl"]) < float(r["half"]) + RIVER_BANK:
			return true
	return false


## A river's vale (before the relax pass): the land along it eased down to just above the water
## over its `vale` m each side, so it runs through hills the way the creek runs through the rim.
## Only ever lowers, unless it sits at its own `level` (then the land is eased to it both ways).
func _river_vale(h: PackedFloat32Array, r: Dictionary) -> void:
	var half: float = r["half"]
	var vale := float(r.get("vale", LayoutWater.VALE))
	var pts: PackedVector2Array = r["pts"]
	var levels: PackedFloat32Array = r["levels_pts"]
	var nearest: Dictionary[int, Vector2] = {}  # cell -> (distance, nearest point)
	for k in range(0, pts.size(), 2):  # (every other point: plenty this far out)
		var p := pts[k]
		_for_pixels_near(p, half + vale, func(i: int, w: Vector2) -> void:
			var d := w.distance_to(p)
			if d < nearest.get(i, Vector2.INF).x:
				nearest[i] = Vector2(d, k))
	var raised := LayoutWater.raised(r)
	var lifts := _step_lifts(levels, pts)
	for i in nearest:
		var level := _level_near(levels, pts, int(nearest[i].y), _world(i % SX, i / SX))
		var top := level + 0.25 + _lift_at(lifts, levels, int(nearest[i].y), level, nearest[i].x - half)
		var eased := lerpf(top, h[i], smoothstep(half, half + vale, nearest[i].x))
		if _cliff_mask[i] != 2 or nearest[i].x < half:  # (a cliff's floor stays level beside it)
			h[i] = eased if raised and _cliff_mask[i] in [0, 3] else minf(h[i], eased)


## What the water came out like, for the report (and test_terrain_shapes): each river's bed down
## its middle (shallowest and deepest under the water), each layout pond's deepest point.
func _report_water(h: PackedFloat32Array) -> void:
	var rivers := {}
	for r in LayoutWater.rivers():
		var lo := INF
		var hi := -INF
		var levels: PackedFloat32Array = r["levels_pts"]
		var drops: PackedInt32Array = r["drops"]
		var bank := INF  # (the lowest bank just past the channel, over its water: below 0 it spills)
		var pts: PackedVector2Array = r["pts"]
		for k in pts.size():
			var p := pts[k]
			var level := levels[k]
			var b := level - _sample(h, p)
			var near_drop := false  # (right at a step the bed is the lip: not counted, nor the banks there)
			for dk in drops:
				near_drop = near_drop or absi(k - dk) < 3
			if not near_drop:
				lo = minf(lo, b)
				hi = maxf(hi, b)
			if k > 3 and k < pts.size() - 4 and not near_drop and not LayoutWater.in_pond(p, float(r["half"]) + 2.0):
				var along := (pts[k + 1] - pts[k - 1]).normalized()
				var side := Vector2(-along.y, along.x) * (float(r["half"]) + 1.0)
				bank = minf(bank, minf(_sample(h, p + side), _sample(h, p - side)) - level)
		rivers[String(r.get("id", "?"))] = {"shallowest": snappedf(lo, 0.01), "deepest": snappedf(hi, 0.01), "bank": snappedf(bank, 0.01)}
	var ponds := {}
	for p in LayoutWater.ponds():
		var deepest := [0.0]  # (an Array: the lambda sets it)
		var level := LayoutWater.level_of(p)
		var rim := [INF]  # (the lowest land just past its shore, over its water: below 0 it spills)
		_for_pixels_near(p["centre"], float(p["reach"]) + 4.0, func(i: int, w: Vector2) -> void:
			var e := _shore_edge(p, w, _shore).x
			if LayoutWater.shore_distance(p, w) < 0.0:
				deepest[0] = maxf(deepest[0], level - h[i])
			elif e > 1.6 and e < 2.4 and _creek_mask[i] == 0:  # (not where a stream runs in or out)
				rim[0] = minf(rim[0], h[i] - level))
		ponds[String(p.get("id", "?"))] = {"deepest": snappedf(deepest[0], 0.01), "rim": snappedf(rim[0], 0.01)}
	_report["rivers"] = rivers
	_report["layout_ponds"] = ponds


## Lays the layout's roads and paths in order (WorldMap.road_spec): each along its fixed line or a
## least-cost route over the land, graded, then pressed into the ground with sloped shoulders.
## Returns {id: laid route}.
func _lay_roads(h: PackedFloat32Array, ids: PackedByteArray, baked: Array[Vector2]) -> Dictionary:
	var grid := _road_grid(h, baked)
	var laid := {}
	for spec in _layout_roads:
		var ctrl: Array = spec.get("ctrl", [])
		if ctrl.is_empty():
			var from: Vector2 = spec["from"]
			var to: Vector2 = spec["to"]
			var moved_place := false
			if spec.has("place"):  # (its end in the place's frame: where the place stands now)
				to = WorldMap.in_frame(spec["place"], to)
				moved_place = WorldMap.site(spec["place"]).distance_to(spec.get("drawn_at", WorldMap.site(spec["place"]))) > 1.0
			if from.distance_to(GREEN_HOME) < WorldMap.VILLAGE_RADIUS + 5.0:  # (a spoke out of the village: from the green's lane)
				from = _on_green(from)
			if moved_place:  # (the place moved away: off whichever road passes nearest it now)
				var best := INF
				for id in laid:
					var near := _nearest_on(laid[id], to)
					if near.distance_to(to) < best:
						best = near.distance_to(to)
						from = near
			elif spec.has("join") and laid.has(spec["join"]):
				from = _nearest_on(laid[spec["join"]], from)
			if spec.has("join_end") and laid.has(spec["join_end"]):
				to = _nearest_on(laid[spec["join_end"]], to)
			var stops: Array = [from] + spec.get("via", []) + [to]
			var own: Array = _pad_cells.get(String(spec.get("place", "")), [])  # (a path may come onto its own place's ground)
			for c in own:
				grid.set_point_weight_scale(c, grid.get_point_weight_scale(c) - ROUTE_WATER_COST)
			ctrl = []
			for k in stops.size() - 1:
				var leg := _route(grid, stops[k], stops[k + 1])
				ctrl.append_array(leg if k == 0 else leg.slice(1))
			for c in own:
				grid.set_point_weight_scale(c, grid.get_point_weight_scale(c) + ROUTE_WATER_COST)
		var road: bool = spec["kind"] == &"road"
		var half := WorldMap.road_half_width(spec)
		var before := h.duplicate()
		if _road_mask.is_empty():
			_road_mask.resize(SX * SZ)
		var r := _make_route(ctrl, false, half, ROAD_GRADE if road else PATH_GRADE, 24.0 if road else 10.0, h)
		_apply_route(r, h, ids, WorldMap.TEX_ROAD if road else PATH_TEXTURE,
				ROAD_SHOULDER if road else PATH_SHOULDER, 99.0, 10.0 if road else 6.0, true)
		laid[spec["id"]] = r
		for i in h.size():
			if absf(h[i] - before[i]) > 0.01:
				_road_mask[i] = 1
		_report_road(spec, r, before)
		var pts: PackedVector2Array = r["pts"]
		if pts.size() > 1:
			_report["roads"][String(spec["id"])] = [[pts[0].x, pts[0].y], [pts[-1].x, pts[-1].y]]
	return laid


## The router's grid: one cell per ROUTE_CELL m, weighted by how hard the ground is to build on.
func _road_grid(h: PackedFloat32Array, baked: Array[Vector2]) -> AStarGrid2D:
	var nx := MX / ROUTE_CELL  # (metres: the router's grid is the same whatever the map's spacing)
	var nz := MZ / ROUTE_CELL
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(0, 0, nx, nz)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	for cy in nz:
		for cx in nx:
			var w := _cell_world(Vector2i(cx, cy))
			var r := ROUTE_CELL * 0.5
			var g := Vector2(_sample(h, w + Vector2(r, 0)) - _sample(h, w - Vector2(r, 0)),
					_sample(h, w + Vector2(0, r)) - _sample(h, w - Vector2(0, r))).length() / ROUTE_CELL
			var cost := 1.0 + ROUTE_SLOPE_COST * g * g
			# (under the water line: the bowl's floor and the flats sit at 0, just above it)
			# (a raised pond, up a hill, is water too: its mask says so)
			if (_sample(h, w) < WATER_LEVEL - 0.05 or _pond_mask[_pixel(w)] == 1) and _creek_mask[_pixel(w)] == 0:
				cost += ROUTE_WATER_COST
			elif _creek_mask[_pixel(w)] == 1:
				cost += ROUTE_CREEK_COST  # (crossing it is fine: a bridge or a ford; running along it isn't)
			elif _polyline_distance(w, _creek_pts) < WorldMap.CREEK_HALF_WIDTH + CREEK_BANK or _near_river(w):
				cost += ROUTE_BANK_COST
			if w.distance_to(_quarry_c) < WorldMap.QUARRY_WALLS[0] + 1.0:
				cost += ROUTE_WATER_COST
			cost += _rim(w) * 4.0
			if _on_cliff_wall(w, r):  # (a cliff's wall is no way up or down: plans/frostveil.md)
				cost += ROUTE_WATER_COST
			grid.set_point_weight_scale(Vector2i(cx, cy), cost)
	for p in baked:
		var c := _world_cell(p)
		if grid.is_in_boundsv(c):
			grid.set_point_weight_scale(c, grid.get_point_weight_scale(c) + ROUTE_WATER_COST)
	_pad_cells.clear()
	for pad in _pads:  # a building's whole ground, not only its middle: a road's middle goes round it
		var reach: float = pad["r"]
		var cells: Array[Vector2i] = []
		_pad_cells[pad["id"]] = cells
		var lo := _world_cell(pad["at"] - Vector2(reach, reach))
		var hi := _world_cell(pad["at"] + Vector2(reach, reach))
		for cy in range(lo.y, hi.y + 1):
			for cx in range(lo.x, hi.x + 1):
				var c := Vector2i(cx, cy)
				if grid.is_in_boundsv(c) and _cell_world(c).distance_to(pad["at"]) < reach:
					grid.set_point_weight_scale(c, grid.get_point_weight_scale(c) + ROUTE_WATER_COST)
					cells.append(c)
	return grid


## The cheapest way from `from` to `to`, as spline control points about three cells apart, with
## both ends exact.
func _route(grid: AStarGrid2D, from: Vector2, to: Vector2) -> Array:
	var cells := grid.get_id_path(_world_cell(from), _world_cell(to))
	var ctrl: Array = [from]
	for k in range(3, cells.size() - 2, 3):
		ctrl.append(_cell_world(cells[k]))
	ctrl.append(to)
	return ctrl


func _cell_world(c: Vector2i) -> Vector2:
	return Vector2(ORIGIN.x + (c.x + 0.5) * ROUTE_CELL, ORIGIN.z + (c.y + 0.5) * ROUTE_CELL)


func _world_cell(w: Vector2) -> Vector2i:
	return Vector2i(floori((w.x - ORIGIN.x) / ROUTE_CELL), floori((w.y - ORIGIN.z) / ROUTE_CELL))


## The index of the pixel `w` is in (the one whose vertex is at or just before it).
func _pixel(w: Vector2) -> int:
	return clampi(int((w.y - ORIGIN.z) / SP), 0, SZ - 1) * SX + clampi(int((w.x - ORIGIN.x) / SP), 0, SX - 1)


func _nearest_on(r: Dictionary, to: Vector2) -> Vector2:
	return r["pts"][_nearest_sample(r, to)]


## The roads' lines as laid, for the game: a GDScript file of constants (exports leave out plain
## data files), WorldMap.roads() reads it.
func _write_roads(laid: Dictionary) -> void:
	var lines := PackedStringArray()
	lines.append("extends RefCounted")
	lines.append("## Written by tools/generate_test_terrain.gd: the lines the roads were laid on (WorldMap.roads()).")
	lines.append("## Don't edit by hand; draw them in the map editor and regenerate.")
	lines.append("")
	lines.append("const LINES := {")
	for spec in _layout_roads:
		var pts: PackedVector2Array = laid[spec["id"]]["pts"].duplicate()
		if spec.get("reverse", false):
			pts.reverse()
		var nums := PackedStringArray()
		for p in pts:
			nums.append("Vector2(%.2f, %.2f)" % [p.x, p.y])
		lines.append("\t&\"%s\": [%s]," % [spec["id"], ", ".join(nums)])
	lines.append("}")
	lines.append("")
	lines.append("## The roads and paths as drawn (the layout's, WorldMap.road_spec), in the order they were laid.")
	lines.append("const EXTRA := [")
	for spec in _layout_roads:
		var plain := {}  # (typed arrays don't write as constants: plain ones do)
		for k in spec:
			if spec[k] is Array:
				plain[k] = []
				plain[k].assign(spec[k])
			else:
				plain[k] = spec[k]
		lines.append("\t%s," % var_to_str(plain).replace("\n", " "))
	lines.append("]")
	lines.append("")
	var f := FileAccess.open(ROADS_OUT, FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()


## Rewrites the Y of main.tscn's resource nodes (children of "Nodes") to the new ground: a text
## edit of their `position` lines only, so nothing else in the scene is touched.
func _rebake_nodes(h: PackedFloat32Array) -> void:
	const KEY := "\nposition = Vector3("
	var blocks := FileAccess.get_file_as_string(MAIN_SCENE).split("\n[node ")
	var moved := 0
	for b in range(1, blocks.size()):
		var block := blocks[b]
		var at := block.find(KEY)
		if not block.contains("parent=\"Nodes\"") or at < 0:
			continue
		var start := at + KEY.length()
		var end := block.find(")", start)
		var xyz := block.substr(start, end - start).split(",")
		var x := xyz[0].strip_edges()
		var z := xyz[2].strip_edges()
		var y := snappedf(_sample(h, Vector2(x.to_float(), z.to_float())), 0.01)
		if absf(y - xyz[1].strip_edges().to_float()) < 0.005:
			continue
		moved += 1
		var ys := str(int(y)) if y == roundf(y) else str(y)
		blocks[b] = block.substr(0, start) + "%s, %s, %s" % [x, ys, z] + block.substr(end)
	var f := FileAccess.open(MAIN_SCENE, FileAccess.WRITE)
	f.store_string("\n[node ".join(blocks))
	f.close()
	print("Resource nodes in main.tscn: %d moved onto the new ground" % moved)


# --- helpers ----------------------------------------------------------------------------------

## Calls fn(pixel index, pixel world position) for every pixel within `radius` of `at`.
func _for_pixels_near(at: Vector2, radius: float, fn: Callable) -> void:
	var cx := (at.x - ORIGIN.x) / SP  # (in pixels)
	var cy := (at.y - ORIGIN.z) / SP
	var rp := radius / SP
	for y in range(maxi(0, floori(cy - rp)), mini(SZ, ceili(cy + rp) + 1)):
		for x in range(maxi(0, floori(cx - rp)), mini(SX, ceili(cx + rp) + 1)):
			var w := _world(x, y)
			if w.distance_to(at) <= radius:
				fn.call(y * SX + x, w)


## Bilinear height from the buffer at a world position.
func _sample(h: PackedFloat32Array, w: Vector2) -> float:
	var fx := clampf((w.x - ORIGIN.x) / SP, 0.0, SX - 1.001)  # (in pixels)
	var fy := clampf((w.y - ORIGIN.z) / SP, 0.0, SZ - 1.001)
	var x := int(fx)
	var y := int(fy)
	var tx := fx - x
	var ty := fy - y
	var top := lerpf(h[y * SX + x], h[y * SX + x + 1], tx)
	var bottom := lerpf(h[(y + 1) * SX + x], h[(y + 1) * SX + x + 1], tx)
	return lerpf(top, bottom, ty)


func _on_path(w: Vector2) -> bool:
	if _has_village and w.distance_to(VILLAGE_CENTER) < WorldMap.market_length() and WorldMap.in_market(w):
		return true
	for lane in _lanes:
		if _polyline_distance(w, lane) < LANE_HALF_WIDTH:
			return true
	return false


func _polyline_distance(w: Vector2, points: Array) -> float:
	var best := INF
	for i in points.size() - 1:
		var p := Geometry2D.get_closest_point_to_segment(w, points[i], points[i + 1])
		best = minf(best, w.distance_to(p))
	return best


## 1 at `center`, smoothly 0 at `radius`.
func _bump(w: Vector2, center: Vector2, radius: float) -> float:
	return 1.0 - smoothstep(0.0, radius, w.distance_to(center))


# --- reports ----------------------------------------------------------------------------------

## A road's length, steepest grade and deepest cutting (how far below the old ground it runs).
func _report_road(spec: Dictionary, r: Dictionary, before: PackedFloat32Array) -> void:
	var pts: PackedVector2Array = r["pts"]
	var heights: PackedFloat32Array = r["h"]
	var length := 0.0
	var steepest := 0.0
	var cut := 0.0
	var cut_at := Vector2.ZERO
	for i in pts.size():
		if _sample(before, pts[i]) - heights[i] > cut:
			cut = _sample(before, pts[i]) - heights[i]
			cut_at = pts[i]
		if i > 0:
			var d := pts[i].distance_to(pts[i - 1])
			length += d
			steepest = maxf(steepest, absf(heights[i] - heights[i - 1]) / maxf(d, 0.01))
	print("%-14s %4.0f m, steepest grade %.3f, deepest cut %.1f m (at %s)" % [spec["id"], length, steepest, cut, cut_at.round()])


## Lists hand-placed things (not the resource nodes: _rebake_nodes moves those) whose ground isn't
## at height 0: they were placed on the flats.
func _report_moved(points: Array[Vector2], h: PackedFloat32Array) -> void:
	var moved := 0
	for p in points:
		var g := _sample(h, p)
		if absf(g) > MOVED_TOLERANCE and not _in_water(p):
			moved += 1
			print("  ground at %.2f m under the thing at (%.1f, %.1f)" % [g, p.x, p.y])
	print("Hand-placed things: %d checked, %d off the flats" % [points.size(), moved])


func _in_water(p: Vector2) -> bool:
	for pond in _ponds:
		if p.distance_to(pond["center"]) < float(pond["radius"]) + 2.0:
			return true
	return LayoutWater.in_pond(p, 2.0)


## How steep the land is, leaving out the peak and the rim: shares of the cells by slope, and
## the sheer ones off the roads and the quarry pit.
func _report_slopes(h: PackedFloat32Array, ids: PackedByteArray) -> void:
	var counts := [0, 0, 0, 0]  # < 15°, < 30°, < 45°, steeper
	var sheer := 0
	var total := 0
	for y in SZ - 1:
		for x in SX - 1:
			var w := _world(x, y)
			if w.distance_to(PEAK_CENTER) < PEAK_RADIUS or _rim(w) > 2.0:
				continue
			var i := y * SX + x
			var g := Vector2(h[i + 1] - h[i], h[i + SX] - h[i]).length() / SP  # (rise per metre)
			counts[0 if g < 0.268 else 1 if g < 0.577 else 2 if g < 1.0 else 3] += 1
			total += 1
			if g > 2.0 and ids[i] != WorldMap.TEX_ROAD and not _in_pit(w):
				sheer += 1
	print("Slopes (outside peak and rim): %.1f%% under 15°, %.1f%% 15-30°, %.1f%% 30-45°, %.1f%% steeper; %d sheer cells off the roads and the pit" % [
			100.0 * counts[0] / total, 100.0 * counts[1] / total, 100.0 * counts[2] / total,
			100.0 * counts[3] / total, sheer])


## A top-down picture of the result: one colour per surface id, shaded by slope.
func _write_preview(path: String, h: PackedFloat32Array, ids: PackedByteArray) -> void:
	var colors := {
		WorldMap.TEX_DEFAULT: Color(0.40, 0.58, 0.32), PATH_TEXTURE: Color(0.66, 0.52, 0.38),
		WorldMap.TEX_ROAD: Color(0.85, 0.83, 0.78), WorldMap.TEX_FOREST: Color(0.18, 0.36, 0.20),
		WorldMap.TEX_FIELD: Color(0.60, 0.70, 0.32), WorldMap.TEX_QUARRY: Color(0.70, 0.66, 0.60),
		WorldMap.TEX_CROP: Color(0.88, 0.74, 0.36),
	}
	var img := Image.create_empty(SX, SZ, false, Image.FORMAT_RGB8)
	for y in SZ:
		for x in SX:
			var i := y * SX + x
			var c: Color = colors.get(ids[i], Color.MAGENTA)
			var hx := (h[mini(i + 1, h.size() - 1)] - h[i]) / SP  # (rises per metre)
			var hy := (h[mini(i + SX, h.size() - 1)] - h[i]) / SP
			var light := clampf(1.0 - (hx + hy) * 0.35, 0.35, 1.4)
			if h[i] < WATER_LEVEL:
				c = Color(0.25, 0.45, 0.65)
			if absf(hx) > 2.0 or absf(hy) > 2.0:
				c = Color(0.25, 0.22, 0.2)  # sheer drops
			img.set_pixel(x, y, c * light)
	img.save_png(path)
	print("Preview written to ", path)


# --- the map editor's terrain shapes ------------------------------------------------------------------

static func _v2s(a: Array) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for q in a:
		out.append(Vector2(float(q[0]), float(q[1])))
	return out


## How much of shape `s` is at `w`: 1 inside, easing to 0 over `soft` m outside its edge.
func _shape_weight(s: Dictionary, w: Vector2, soft: float) -> float:
	var out := 0.0
	if s.get("shape", "polygon") == "circle":
		out = w.distance_to(Vector2(float(s["center"][0]), float(s["center"][1]))) - float(s["radius"])
	else:
		var poly := PackedVector2Array(_v2s(s["points"]))
		if Geometry2D.is_point_in_polygon(w, poly):
			return 1.0
		out = INF
		for i in poly.size():
			out = minf(out, w.distance_to(Geometry2D.get_closest_point_to_segment(w, poly[i], poly[(i + 1) % poly.size()])))
	return 1.0 if out <= 0.0 else 1.0 - smoothstep(0.0, maxf(soft, 0.01), out)


## The box (in cells) a shape reaches, with its soft edge.
func _shape_cells(s: Dictionary, soft: float) -> Rect2i:
	var box: Rect2
	if s.get("shape", "polygon") == "circle":
		var r := float(s["radius"])
		box = Rect2(Vector2(float(s["center"][0]), float(s["center"][1])) - Vector2(r, r), Vector2(r, r) * 2.0)
	else:
		var pts := _v2s(s["points"])
		box = Rect2(pts[0], Vector2.ZERO)
		for q in pts:
			box = box.expand(q)
	box = box.grow(soft + 1.0)
	var a := Vector2i(((box.position - Vector2(ORIGIN.x, ORIGIN.z)) / SP).floor())  # (in pixels)
	var b := Vector2i(((box.end - Vector2(ORIGIN.x, ORIGIN.z)) / SP).ceil())
	return Rect2i(a.clamp(Vector2i.ZERO, Vector2i(SX, SZ)), Vector2i.ZERO).expand(b.clamp(Vector2i.ZERO, Vector2i(SX, SZ)))


## Flats (the land eased to a height), hills and hollows (raised or lowered: a dome in a circle, a
## plateau in a polygon), smoothed ground (blurred over `strength` m), ponds (dug to below the water:
## the bake adds their water) and rivers' vales (their channels are carved after the relax pass,
## with the creek's), in order.
func _layout_shapes(h: PackedFloat32Array) -> void:
	for s in _layout_terrain:
		var type: String = s.get("type", "")
		if type == "river":
			for r in LayoutWater.rivers():
				if r.get("id") == s.get("id"):
					_river_vale(h, r)
			continue
		if type not in ["flat", "raise", "pond", "smooth", "cliff"]:
			continue
		if (s.get("shape", "polygon") == "circle" and not s.has("center")) or (s.get("shape", "polygon") != "circle" and s.get("points", []).size() < 3):
			continue
		var pond := {}
		if type == "pond":
			if PONDS.any(func(b: Dictionary) -> bool: return b["id"] == s.get("id")):
				continue  # (dug with the land: _height)
			for p in LayoutWater.ponds():
				if p.get("id") == s.get("id"):
					pond = p
		var soft := float(s.get("soft", CLIFF_SOFT if type == "cliff" else SHAPE_SOFT))
		var cells := _shape_cells(s, 10.0 if type == "pond" else soft + CLIFF_KEEP if type == "cliff" else soft)
		var dome: bool = type == "raise" and s.get("shape", "polygon") == "circle"
		var blurred := PackedFloat32Array()
		var rough := 0.0
		var tallest := 0.0  # (a cliff's highest wall)
		if type == "smooth":
			blurred = _blurred(h, cells, maxi(int(round(float(s.get("strength", 4.0)) / SP)), 1))  # (its strength in m, the blur in pixels)
			rough = _roughness(h, s)
		for y in range(cells.position.y, cells.end.y):
			for x in range(cells.position.x, cells.end.x):
				var w := _world(x, y)
				var i := y * SX + x
				match type:
					"cliff":  # (cut down to its floor, only ever lowering: a sheer wall where the land was higher)
						var k := _shape_weight(s, w, soft)
						var cut := h[i] - lerpf(h[i], float(s.get("height", 0.0)), k)
						if cut < 0.0 and k >= 1.0 and s.get("fill", false):  # (`fill`: a level floor, raised where the land dips under it)
							h[i] -= cut
							_cliff_mask[i] = 2
						elif cut > 0.0:
							h[i] -= cut
							tallest = maxf(tallest, cut)
							if cut > 0.3 or k >= 1.0:
								_cliff_mask[i] = 2 if k >= 1.0 else 1
						if _cliff_mask[i] == 0 and _shape_weight(s, w, soft + CLIFF_KEEP) > 0.0:
							_cliff_mask[i] = 3  # (its lip: kept sharp)
					"flat":
						h[i] = lerpf(h[i], float(s.get("height", 0.0)), _shape_weight(s, w, soft))
					"raise":
						var k := 0.0
						if dome:
							var c := Vector2(float(s["center"][0]), float(s["center"][1]))
							k = 1.0 - smoothstep(0.0, float(s["radius"]) + soft, w.distance_to(c))
						else:
							k = _shape_weight(s, w, soft)
						h[i] += float(s.get("height", 5.0)) * k
					"pond":
						if pond:
							h[i] = _pond(w, h[i], pond, _shore)
					"smooth":
						var b := blurred[(y - cells.position.y) * cells.size.x + (x - cells.position.x)]
						h[i] = lerpf(h[i], b, _shape_weight(s, w, soft))
		if type == "cliff":  # (how tall its walls came out: test_terrain_shapes)
			if not _report.has("cliffs"):
				_report["cliffs"] = {}
			_report["cliffs"][String(s.get("id", "?"))] = {"tallest": snappedf(tallest, 0.01)}
		if type == "smooth":  # (how bumpy it was and is: test_terrain_shapes)
			if not _report.has("smoothed"):
				_report["smoothed"] = {}
			_report["smoothed"][String(s.get("id", "?"))] = {"before": snappedf(rough, 0.001), "after": snappedf(_roughness(h, s), 0.001)}
		print("terrain shape %s (%s) applied" % [s.get("id", "?"), type])


## The heights over `cells` blurred over about `r` pixels (a box blur, twice each way: near a
## Gaussian), from the land round them too. One value a cell, row by row.
func _blurred(h: PackedFloat32Array, cells: Rect2i, r: int) -> PackedFloat32Array:
	var big := cells.grow(r * 2).intersection(Rect2i(0, 0, SX, SZ))
	var w := big.size.x
	var buf := PackedFloat32Array()
	buf.resize(w * big.size.y)
	for y in big.size.y:
		for x in w:
			buf[y * w + x] = h[(big.position.y + y) * SX + big.position.x + x]
	for pass_i in 4:  # x, y, x, y
		var along_x := pass_i % 2 == 0
		var out := buf.duplicate()
		var n := w if along_x else big.size.y
		var lines := big.size.y if along_x else w
		for l in lines:
			for k in n:
				var sum := 0.0
				var cnt := 0
				for d in range(-r, r + 1):
					var j := k + d
					if j < 0 or j >= n:
						continue
					sum += buf[l * w + j] if along_x else buf[j * w + l]
					cnt += 1
				out[(l * w + k) if along_x else (k * w + l)] = sum / cnt
		buf = out
	var res := PackedFloat32Array()
	res.resize(cells.size.x * cells.size.y)
	for y in cells.size.y:
		for x in cells.size.x:
			res[y * cells.size.x + x] = buf[(cells.position.y - big.position.y + y) * w + cells.position.x - big.position.x + x]
	return res


## How bumpy the land is inside shape `s`: the mean of how far each cell is off its four
## neighbours' average (m).
func _roughness(h: PackedFloat32Array, s: Dictionary) -> float:
	var cells := _shape_cells(s, 0.0)
	var sum := 0.0
	var n := 0
	for y in range(maxi(cells.position.y, 1), mini(cells.end.y, SZ - 1)):
		for x in range(maxi(cells.position.x, 1), mini(cells.end.x, SX - 1)):
			if _shape_weight(s, _world(x, y), 0.0) < 1.0:
				continue
			var i := y * SX + x
			sum += absf(h[i] - (h[i - 1] + h[i + 1] + h[i - SX] + h[i + SX]) * 0.25)
			n += 1
	return sum / maxi(n, 1)


# --- the layout's anchors (plans/map-editor-places.md) -------------------------------------------

## Reads main.tscn as the anchors stand it: where every hand-placed thing is (for the road router and
## the moved-ground report), the doors (for the lanes in to them), the village pond, the mill's wheel,
## and the pads.
func _read_scene() -> void:
	var main := (load(MAIN_SCENE) as PackedScene).instantiate()
	LayoutAnchors.apply(main)
	for a in LayoutAnchors.anchors():
		var an := main.get_node_or_null(NodePath(String(a["node"])))
		if an:
			_anchored_nodes[an] = true
	_collect(main, Transform3D.IDENTITY, 0, _scene_points)
	_anchored_nodes.clear()
	var doors := PackedVector2Array()
	var village := main.get_node_or_null("Village")
	for b in (village.get_children() if village else []):
		var door := b.get_node_or_null("Spots/Door") as Node3D
		if door:
			var p := _global(door)
			doors.append(Vector2(p.x, p.z))
	var pond := main.get_node_or_null("Village/Green/VillagePond") as Node3D
	if pond:
		var p := _global(pond)
		for b in _ponds:  # (the village's, if the map has the village)
			if b["id"] == "village_pond":
				b["center"] = Vector2(p.x, p.z)
	var wheel := main.get_node_or_null("Places/Watermill/MillWheel") as Node3D
	if wheel:
		var p := _global(wheel)
		_report["mill_wheel"] = [p.x, p.z]
	main.free()
	for lane in (ROAD_LANES if _has_village and not Maps.old_town() else []):  # (Hearthvale's own: the old town's lanes are roads and walkways, and houses stand where these ran)
		var pts: Array = []
		for p in lane:
			pts.append(_on_green(p))
		_lanes.append(pts)
	var g := VillagePaths.graph(VillagePaths.walkways(_layout_path), doors)
	var gp: PackedVector2Array = g["points"]
	for l in g["links"]:
		_lanes.append([gp[l[0]], gp[l[1]]])
	for d in doors:  # the last step from the network onto each door
		var best := INF
		var near := Vector2.ZERO
		for l in g["links"]:
			var q := Geometry2D.get_closest_point_to_segment(d, gp[l[0]], gp[l[1]])
			if q.distance_to(d) < best:
				best = q.distance_to(d)
				near = q
		if best < INF and best > 0.1:
			_lanes.append([near, d])
	for a in LayoutAnchors.anchors():
		if float(a.get("pad", 0.0)) > 0.0:
			_pads.append({"id": String(a["id"]), "at": Vector2(float(a["at"][0]), float(a["at"][1])), "r": float(a["pad"])})


func _global(n: Node3D) -> Vector3:
	var t := n.transform
	var p := n.get_parent()
	while p is Node3D:
		t = (p as Node3D).transform * t
		p = p.get_parent()
	return t.origin


## A point drawn with the green at GREEN_HOME, unturned: where it is with the green at its anchor.
func _on_green(p: Vector2) -> Vector2:
	return WorldMap.in_frame(&"green", p - GREEN_HOME)


## Level ground under each anchored thing with a pad: at the land's height at its middle, easing into
## the land round it. Ponds are left alone (a hut on the bank doesn't fill the water in).
func _level_pads(h: PackedFloat32Array) -> void:
	for pad in _pads:
		var c: Vector2 = pad["at"]
		var r: float = pad["r"]
		var top := _sample(h, c)
		_for_pixels_near(c, r + PAD_SOFT, func(i: int, w: Vector2) -> void:
			if _in_pond(w):
				return
			var k := 1.0 - smoothstep(r, r + PAD_SOFT, w.distance_to(c))
			h[i] = lerpf(h[i], top, k))


## How level each pad came out after everything (roads, the creek and the relax pass have been at
## it): the most the dry ground under its middle (70% of its radius; not a pond or the creek) is off
## its own mean, and whether a road or path was laid across it. A pad a road spoilt is warned about.
func _report_pads(h: PackedFloat32Array) -> void:
	for pad in _pads:
		var c: Vector2 = pad["at"]
		var core: float = pad["r"] * 0.7
		var heights := []
		var crossed := [false]  # (an Array: the lambda sets it)
		_for_pixels_near(c, core, func(i: int, w: Vector2) -> void:
			if w.distance_to(c) >= core or (not _creek_mask.is_empty() and _creek_mask[i] == 1) or _in_pond(w):
				return
			heights.append(h[i])
			if not _road_mask.is_empty() and _road_mask[i] == 1:
				crossed[0] = true)
		if heights.is_empty():
			continue
		var mean := 0.0
		for v in heights:
			mean += v
		mean /= heights.size()
		var worst := 0.0
		for v in heights:
			worst = maxf(worst, absf(v - mean))
		_report["pads"][pad["id"]] = {"at": [c.x, c.y], "r": pad["r"], "height": snappedf(mean, 0.01), "off": snappedf(worst, 0.01), "road": crossed[0]}
		if crossed[0] and worst > 0.15:
			var msg := "a road runs across %s's ground (%.1f m off level): move one of them" % [pad["id"], worst]
			_report["warnings"].append({"msg": msg, "at": [c.x, c.y], "ref": pad["id"]})
			print("WARNING: " + msg)


func _in_pond(w: Vector2) -> bool:
	for pond in _ponds:
		if w.distance_to(pond["center"]) < float(pond["radius"]) + 1.0:
			return true
	return LayoutWater.in_pond(w, 1.0)


## The mill's wheel turns in the creek: say so when it's been put somewhere dry.
func _check_mill() -> void:
	if not _report.has("mill_wheel"):
		return
	var at := Vector2(_report["mill_wheel"][0], _report["mill_wheel"][1])
	var d := _polyline_distance(at, Array(WorldMap.creek()))
	for s in _layout_terrain:  # (or one of the layout's rivers: the valley's mill is on its river)
		if s.get("type", "") == "river" and s.get("points", []).size() >= 2:
			var half := float(s.get("width", 4.0)) * 0.5
			d = minf(d, _polyline_distance(at, _v2s(s["points"])) - half + WorldMap.CREEK_HALF_WIDTH)
	_report["mill_wheel_from_creek"] = snappedf(d, 0.1)
	if d > WorldMap.CREEK_HALF_WIDTH + WHEEL_REACH:
		var msg := "the mill's wheel is %.0f m from the creek: it won't turn in water there" % (d - WorldMap.CREEK_HALF_WIDTH)
		_report["warnings"].append({"msg": msg, "at": [at.x, at.y], "ref": "watermill"})
		print("WARNING: " + msg)


## True if any of a route cell (`w` its middle, `r` half its side) is a cliff's wall.
func _on_cliff_wall(w: Vector2, r: float) -> bool:
	if _cliff_mask.is_empty():
		return false
	for dz in [-r, 0.0, r]:
		for dx in [-r, 0.0, r]:
			var p := _pixel(w + Vector2(dx, dz))
			if p >= 0 and p < _cliff_mask.size() and _cliff_mask[p] == 1:
				return true
	return false
