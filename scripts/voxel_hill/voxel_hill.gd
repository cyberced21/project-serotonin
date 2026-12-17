extends Node3D
## The test hill (plans/voxel-world.md, phase 1): a meadow and a hill of smooth voxels (Voxel Tools,
## Transvoxel) that you can dig anywhere with the pickaxe. The ground is in layers by depth
## (HillGenerator): soil, sandstone, limestone, granite, each needing a better pick (LAYERS), so
## tool tiers become how deep you can go. Built on the voxel spike's mine level
## (scripts/voxel_spike/voxel_mine_level.gd): the same ragged bites, bits, gravel, dust, sounds and
## fresh paler stone round every bite, and the player finds it the same way (the collider's
## "voxel_rock" meta: dig(), aim_at(), aim_text(), last_impact).
##
## Saved per hill folder (Worlds.root/hill/): the dug ground as modified voxel blocks in a SQLite
## stream (voxels.sqlite, written on every save), and the rest (skills, tools, inventory, this
## node's stone progress) in save.json through SaveGame, like a world of the game.
## Command line: --fresh-hill wipes both first.

const VOXEL := 0.5
const GENERATOR := preload("res://scripts/voxel_hill/hill_generator.gd")
const SHADER := preload("res://shaders/voxel_hill.gdshader")
const HIT_FX := preload("res://scenes/fx/hit_fx.tscn")
const HIT := preload("res://audio/mining/pickaxe_hit.tres")
const DEBRIS := preload("res://audio/mining/debris_stone.tres")
const DEFLECT := preload("res://audio/stone_hit.tres")
const PICKUP_SCENE := preload("res://scenes/pickup.tscn")
const SEED := 2026

## The ground the voxels cover (m). Outside it a flat meadow plane carries on into the fog.
const AREA := AABB(Vector3(-96, -24, -96), Vector3(192, 64, 192))
const BEDROCK_Y := -20.0
const SPAWN := Vector2(-40.0, 6.0)

## Each layer and ore (HillGenerator's indices): its name, the pick tier it needs, XP a bite, the
## colour its chips and bits fly in, what digging it gives and how many of its voxels make one
## (per 0: nothing). Ores (phase 2) give their ore, and ring when struck nearby (ORE_RING).
const LAYERS := [
	{"name": "Soil", "tier": 0, "xp": 1, "chip": Color(0.36, 0.27, 0.19), "item": &"stone", "per": 0},
	{"name": "Sandstone", "tier": 0, "xp": 2, "chip": Color(0.74, 0.6, 0.42), "item": &"stone", "per": 14},
	{"name": "Limestone", "tier": 1, "xp": 4, "chip": Color(0.72, 0.7, 0.64), "item": &"stone", "per": 12},
	{"name": "Granite", "tier": 2, "xp": 6, "chip": Color(0.46, 0.46, 0.49), "item": &"stone", "per": 10},
	{"name": "Coal", "tier": 0, "xp": 4, "chip": Color(0.12, 0.12, 0.13), "item": &"coal", "per": 3, "sound": "coal"},
	{"name": "Copper ore", "tier": 0, "xp": 5, "chip": Color(0.35, 0.6, 0.45), "item": &"ore", "per": 3, "sound": "iron"},
	{"name": "Iron ore", "tier": 1, "xp": 8, "chip": Color(0.55, 0.3, 0.18), "item": &"iron", "per": 3, "sound": "iron"},
	{"name": "Gold ore", "tier": 2, "xp": 12, "chip": Color(0.9, 0.72, 0.28), "item": &"gold", "per": 3, "sound": "gold"},
	{"name": "Crystal", "tier": 2, "xp": 14, "chip": Color(0.65, 0.84, 0.98), "item": &"crystal", "per": 4, "sound": "crystal"},
]
const FIRST_ORE := 4
## Added to an index round every bite: freshly dug ground (the shader draws it bare).
const FRESH := 16
## The ore ring: a strike within this far (m) of a vein rings brighter, louder the nearer it is.
const ORE_RING := 2.5
## Careful digging (hold R): a flat-faced block this wide and tall (m), CAREFUL_DEEP deep, snapped to
## a CAREFUL_GRID grid along the way you're digging, so tunnels come out straight and square.
const CAREFUL_SIZE := 1.0
const CAREFUL_DEEP := 0.5
const CAREFUL_GRID := 0.5
## A bite's radius (m) with the tier a layer needs, and how much more each tier above it.
const BITE := 0.45
const TIER_BITE := 0.08
const DEFLECT_COLOR := Color("ff8a7a")
## Lamps you put down anywhere (T): on the floor a post with the lantern on its arm, on a wall a
## bracket, under a roof hanging. Free here, no limit; T on a lamp takes it up again. Lit always.
const LANTERN := preload("res://models/lantern.glb")
const LAMP_LAYER := 1 << 10  # (only your crosshair finds them: you, the dog and the ground's rays don't)
const LAMP_REACH := 4.5
const LAMP_LIGHT := Color(1.0, 0.72, 0.45)
const POST_COLOR := Color(0.36, 0.25, 0.16)

var terrain: VoxelTerrain
var _gen: Object  # main-thread copy of the generator, for heights and layers
var _tool: VoxelTool
var _viewer: VoxelViewer
var _player: Node3D
var _held := true  # the player waits in the air until the ground under the spawn has collision
var _stone_dug: Dictionary[int, int] = {}  # voxels of each kind dug toward its next drop
var _ring_sounds: Dictionary[String, SoundLayers] = {}
var _gravel: Crumble.Gravel
var _aim: Decal
var _aim_frame := -100
var _aim_ring: GradientTexture2D
var _aim_square: GradientTexture2D
var _bit_meshes: Array[Mesh] = []
var _bit_mats: Dictionary[int, Material] = {}
var _warmed := false
## For the player's feel (Player._impact_feel), tests and benches.
var last_impact := 1.0
var last_dig_usec := 0
var digs := 0
var stones_dropped := 0
var drops: Dictionary[StringName, int] = {}  # everything dug out, by item (tests, shots)
## The last strike's ore ring: 0 none, up to 1 right beside a vein; and its ore index.
var last_ring := 0.0
var last_ring_ore := -1
var last_careful := false
var folder := ""
var lamps: Array[Node3D] = []
var dog: Node3D
static var _wiped := false


func _enter_tree() -> void:
	folder = Worlds.root.path_join("hill")
	DirAccess.make_dir_recursive_absolute(folder)
	if "--fresh-hill" in OS.get_cmdline_user_args() and not _wiped:
		_wiped = true  # (once a run: a test reloads the scene to check the save)
		for f in ["voxels.sqlite", "voxels.sqlite-wal", "voxels.sqlite-shm", "save.json"]:
			var p := ProjectSettings.globalize_path(folder.path_join(f))
			if FileAccess.file_exists(p) and DirAccess.remove_absolute(p) != OK:
				push_warning("VoxelHill: couldn't wipe %s" % p)
	SaveGame.use_file(folder.path_join("save.json"))


func _ready() -> void:
	_gen = GENERATOR.new()
	_gen.call("setup", SEED)
	_gen.set("voxel_size", VOXEL)
	_gravel = Crumble.Gravel.new()
	add_child(_gravel)
	_make_bits()
	_make_aim()
	_build()
	_meadow_beyond()
	_player = get_parent().get_node_or_null("Player") as Node3D
	if _player:
		if not SaveGame.has(&"player"):  # (else the player puts itself back where it was)
			_player.position = Vector3(SPAWN.x, height(SPAWN.x, SPAWN.y) + 1.2, SPAWN.y)
			_player.rotation = Vector3(0, -PI / 2, 0)  # facing the hill (east)
		_player.process_mode = Node.PROCESS_MODE_DISABLED
		_viewer.reparent(_player, false)
		_viewer.position = Vector3.ZERO
	add_to_group("voxel_ground")  # (the dog walks on it: Dog._ground_or_nan)
	SaveGame.register(&"voxel_hill", self)
	SaveGame.saving.connect(save_ground)


func _physics_process(_delta: float) -> void:
	if _held and _player and ground_ready(_player.global_position):
		_held = false
		_player.process_mode = Node.PROCESS_MODE_INHERIT
		_bring_dog()


func _process(_delta: float) -> void:
	if _aim and _aim.visible and Engine.get_process_frames() - _aim_frame > 1:
		_aim.visible = false
	if not _warmed and not _held:
		_warmed = true
		_warm_up()
	if not _held and Input.is_action_just_pressed("place_lamp") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		lamp_at_crosshair()


func _notification(what: int) -> void:
	if (what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE) and is_instance_valid(terrain):
		save_ground(true)


# --- the ground ---------------------------------------------------------------------------------

func _build() -> void:
	var gen: Object = GENERATOR.new()
	gen.call("setup", SEED)
	gen.set("voxel_size", VOXEL)
	terrain = VoxelTerrain.new()
	terrain.name = "Ground"
	terrain.scale = Vector3.ONE * VOXEL
	var mesher := VoxelMesherTransvoxel.new()
	mesher.texturing_mode = VoxelMesherTransvoxel.TEXTURES_SINGLE_S4
	mesher.textures_ignore_air_voxels = true
	terrain.mesher = mesher
	var format := VoxelFormat.new()
	format.indices_depth = VoxelBuffer.DEPTH_8_BIT
	terrain.format = format
	terrain.generator = gen
	var stream := VoxelStreamSQLite.new()
	stream.database_path = ProjectSettings.globalize_path(folder.path_join("voxels.sqlite"))
	terrain.stream = stream
	terrain.generate_collisions = true
	terrain.collision_layer = 1
	terrain.collision_mask = 0
	terrain.bounds = AABB((AREA.position / VOXEL).floor(), (AREA.size / VOXEL).ceil())
	terrain.max_view_distance = 1024
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	terrain.material_override = mat
	terrain.set_meta("voxel_rock", self)
	add_child(terrain)
	_tool = terrain.get_voxel_tool()
	_viewer = VoxelViewer.new()
	_viewer.name = "VoxelViewer"
	_viewer.view_distance = 640  # (the whole area from any corner: 256 loaded only ~64 m round you)
	add_child(_viewer)


## A flat meadow under and round the voxel ground, so its edge fades into the fog, not the void.
func _meadow_beyond() -> void:
	# four strips round the voxels' square, level with its flat edge (HillGenerator.edge_flat)
	var m: Material = terrain.material_override  # (no indices on a plain mesh: it draws as grass)
	var inner := AREA.size.x / 2.0 - 3.0
	var outer := 600.0
	for side in 4:
		var plane := PlaneMesh.new()
		plane.size = Vector2(outer * 2.0, outer - inner)
		var mi := MeshInstance3D.new()
		mi.name = "MeadowBeyond%d" % side
		mi.mesh = plane
		mi.material_override = m
		var mid := (outer + inner) / 2.0
		mi.transform = Transform3D(Basis(Vector3.UP, side * PI / 2.0), Vector3(0, -0.02, 0)) \
			* Transform3D(Basis(), Vector3(0, 0, mid))
		add_child(mi)


## The untouched ground's height at (x, z), m.
func height(x: float, z: float) -> float:
	return _gen.call("height", x, z)


## The ground under `p` has collision (its blocks are loaded and meshed).
func ground_ready(p: Vector3) -> bool:
	if not _tool.is_area_editable(AABB((p / VOXEL).floor() - Vector3(8, 64, 8), Vector3(16, 128, 16))):
		return false
	var top := Vector3(p.x, height(p.x, p.z) + 4.0, p.z)
	var q := PhysicsRayQueryParameters3D.create(top, top + Vector3.DOWN * 10.0)
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Writes the dug ground to its stream. `wait`: block until it's on disk (quitting).
func save_ground(wait := false) -> void:
	if not is_instance_valid(terrain):
		return
	var tracker := terrain.save_modified_blocks()
	if wait and tracker:
		var until := Time.get_ticks_msec() + 3000
		while not tracker.is_complete() and Time.get_ticks_msec() < until:
			OS.delay_msec(10)


func _voxel(p: Vector3) -> Vector3i:
	return Vector3i((p / VOXEL).round())


## What the ground is at `p` (world space): -1 air, else its index (a layer, + FRESH if dug round).
func material_at(p: Vector3) -> int:
	var v := _voxel(to_local(p))
	_tool.channel = VoxelBuffer.CHANNEL_SDF
	if _tool.get_voxel_f(v) > 0.0:
		return -1
	_tool.channel = VoxelBuffer.CHANNEL_INDICES
	return _tool.get_voxel(v)


## What a voxel index is made of (its LAYERS entry), fresh or not.
static func layer_of(index: int) -> int:
	return clampi(index % FRESH, 0, LAYERS.size() - 1)


## Why the pick won't bite at `p` (world space, just inside the ground), or "".
func _too_hard(p: Vector3, k: int) -> String:
	if p.y < BEDROCK_Y:
		return "Bedrock"
	if k < 0:
		return ""
	var tier: int = LAYERS[layer_of(k)]["tier"]
	if not Tools.can_work(&"pickaxe", tier):
		return "%s: needs %s" % [LAYERS[layer_of(k)]["name"], Tools.display_name(&"pickaxe", tier)]
	return ""


# --- digging ------------------------------------------------------------------------------------

## A pickaxe swing landed (Player._swing). False: it rang off (rock your pick isn't up to, or
## bedrock), and nothing came away.
func dig(info: HitInfo) -> bool:
	var t0 := Time.get_ticks_usec()
	var nrm := info.normal.normalized()
	var inside := info.position - nrm * 0.2
	var struck := material_at(inside)
	var why := _too_hard(inside, struck)
	if why != "":
		_deflect(info, why)
		last_dig_usec = Time.get_ticks_usec() - t0
		return false
	var layer := layer_of(maxi(struck, 0))
	var above := Tools.tiers_above(&"pickaxe", int(LAYERS[layer]["tier"]))
	var r := BITE + TIER_BITE * above
	var at := to_local(info.position)
	last_careful = Input.is_action_pressed("careful_dig")
	var spheres: Array[Vector4]
	var dug: Dictionary
	if last_careful:
		var box := careful_box(info.position, info.from)
		spheres = [Vector4(box.get_center().x, box.get_center().y, box.get_center().z, box.size.length() * 0.5)]
		dug = _sample_box(box)
		if dug.is_empty():
			last_dig_usec = Time.get_ticks_usec() - t0
			return false  # (nothing left in that block: dig on into the next)
		_carve_box(box)
	else:
		spheres = _bite_spheres(at, nrm, r, hash(_voxel(at)) ^ digs)
		dug = _sample(spheres)
		for s in spheres:
			_tool.mode = VoxelTool.MODE_REMOVE
			_tool.channel = VoxelBuffer.CHANNEL_SDF
			_tool.do_sphere(Vector3(s.x, s.y, s.z) / VOXEL, s.w / VOXEL)
	_paint_fresh(spheres)
	_settle_lamps(spheres)
	digs += 1
	last_dig_usec = Time.get_ticks_usec() - t0
	SaveGame.mark_dirty()
	_dig_effects(info, r, layer, dug)
	return true


## Careful digging's block for a strike at `at` (world) seen from `from`: CAREFUL_SIZE across the
## way you're looking (snapped to whole cells), CAREFUL_DEEP along it, starting at the cell
## you struck. Along the main axis of your look: straight in, or straight down a shaft.
func careful_box(at: Vector3, from: Vector3) -> AABB:
	var look := at - from
	var axis := 0
	for i in 3:
		if absf(look[i]) > absf(look[axis]):
			axis = i
	var into := signf(look[axis])
	var p := to_local(at)
	var size := Vector3.ONE * CAREFUL_SIZE
	size[axis] = CAREFUL_DEEP
	# the grid's lines run halfway between voxels, so the voxels inside the box are exactly its shape
	var h := VOXEL * 0.5
	var start := ((p - Vector3.ONE * h) / CAREFUL_SIZE).floor() * CAREFUL_SIZE + Vector3.ONE * h  # across: the cell struck
	# along: from the grid line at the face you struck, CAREFUL_DEEP in
	var g := CAREFUL_GRID
	var face := floorf((p[axis] - h) / g + 0.001) * g + h if into > 0.0 else ceilf((p[axis] - h) / g - 0.001) * g + h
	start[axis] = face if into > 0.0 else face - CAREFUL_DEEP
	return AABB(start, size)


## Takes out the voxels inside `box` (local m) with crisp flat walls: they turn to air just past
## the surface, and the solid voxels round them to rock just inside it, so the faces sit halfway
## between, exactly on the box. (VoxelTool.do_box left the ground as it was.)
func _carve_box(box: AABB) -> void:
	var vb := _box_voxels(box)
	_tool.channel = VoxelBuffer.CHANNEL_SDF
	for z in range(vb[0].z - 1, vb[1].z + 2):
		for y in range(vb[0].y - 1, vb[1].y + 2):
			for x in range(vb[0].x - 1, vb[1].x + 2):
				var v := Vector3i(x, y, z)
				var old := _tool.get_voxel_f(v)
				var inside := x >= vb[0].x and x <= vb[1].x and y >= vb[0].y and y <= vb[1].y and z >= vb[0].z and z <= vb[1].z
				if inside:
					_tool.set_voxel_f(v, maxf(old, 0.5))
				elif old < -0.5:
					_tool.set_voxel_f(v, -0.5)


## The voxels whose middles are inside `box` (local m): its first and last, inclusive.
static func _box_voxels(box: AABB) -> Array[Vector3i]:
	return [Vector3i((box.position / VOXEL).ceil()), Vector3i((box.end / VOXEL).floor())]


## The solid voxels inside a box (local m), by layer: {layer: count}.
func _sample_box(box: AABB) -> Dictionary:
	var dug: Dictionary[int, int] = {}
	var vb := _box_voxels(box)
	var lo := vb[0]
	var hi := vb[1]
	for z in range(lo.z, hi.z + 1):
		for y in range(lo.y, hi.y + 1):
			for x in range(lo.x, hi.x + 1):
				var v := Vector3i(x, y, z)
				_tool.channel = VoxelBuffer.CHANNEL_SDF
				if _tool.get_voxel_f(v) > 0.0:
					continue
				_tool.channel = VoxelBuffer.CHANNEL_INDICES
				var k := layer_of(_tool.get_voxel(v))
				dug[k] = dug.get(k, 0) + 1
	return dug


## A ragged bite: a sphere sunk a little into the face, and two or three smaller ones round it.
func _bite_spheres(at: Vector3, nrm: Vector3, r: float, seed_: int) -> Array[Vector4]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var t := nrm.cross(Vector3.UP if absf(nrm.y) < 0.9 else Vector3.RIGHT).normalized()
	var b := nrm.cross(t)
	var c := at - nrm * r * 0.3
	var out: Array[Vector4] = [Vector4(c.x, c.y, c.z, r)]
	for i in rng.randi_range(2, 3):
		var a := rng.randf() * TAU
		var p := c + (t * cos(a) + b * sin(a)) * r * rng.randf_range(0.55, 0.85) - nrm * r * rng.randf_range(0.0, 0.25)
		out.append(Vector4(p.x, p.y, p.z, r * rng.randf_range(0.4, 0.6)))
	return out


## The solid voxels inside the spheres, by layer: {layer: count}.
func _sample(spheres: Array[Vector4]) -> Dictionary:
	var dug: Dictionary[int, int] = {}
	var seen: Dictionary[Vector3i, bool] = {}
	for s in spheres:
		var c := Vector3(s.x, s.y, s.z) / VOXEL
		var rv := s.w / VOXEL
		var lo := Vector3i((c - Vector3.ONE * rv).floor())
		var hi := Vector3i((c + Vector3.ONE * rv).ceil())
		for z in range(lo.z, hi.z + 1):
			for y in range(lo.y, hi.y + 1):
				for x in range(lo.x, hi.x + 1):
					var v := Vector3i(x, y, z)
					if seen.has(v) or Vector3(v).distance_to(c) > rv:
						continue
					seen[v] = true
					_tool.channel = VoxelBuffer.CHANNEL_SDF
					if _tool.get_voxel_f(v) > 0.0:
						continue
					_tool.channel = VoxelBuffer.CHANNEL_INDICES
					var k := layer_of(_tool.get_voxel(v))
					dug[k] = dug.get(k, 0) + 1
	return dug


## The ground round the bite turns fresh (bare earth, paler stone), so what you've dug shows.
func _paint_fresh(spheres: Array[Vector4]) -> void:
	var s := spheres[0]
	var c := Vector3(s.x, s.y, s.z) / VOXEL
	var rv := (s.w + 0.6) / VOXEL
	for sp in spheres.slice(1):
		rv = maxf(rv, (Vector3(sp.x, sp.y, sp.z) / VOXEL).distance_to(c) + (sp.w + 0.4) / VOXEL)
	var lo := Vector3i((c - Vector3.ONE * rv).floor())
	var hi := Vector3i((c + Vector3.ONE * rv).ceil())
	_tool.channel = VoxelBuffer.CHANNEL_INDICES
	for z in range(lo.z, hi.z + 1):
		for y in range(lo.y, hi.y + 1):
			for x in range(lo.x, hi.x + 1):
				var v := Vector3i(x, y, z)
				if Vector3(v).distance_to(c) > rv:
					continue
				var k := _tool.get_voxel(v)
				if k < FRESH:
					_tool.set_voxel(v, k + FRESH)


# --- how it feels -------------------------------------------------------------------------------

func _dig_effects(info: HitInfo, r: float, layer: int, dug: Dictionary) -> void:
	var chip: Color = LAYERS[layer]["chip"]
	var at := info.position
	_hit_fx(at, info.normal, -info.away(), chip)
	var total := 0
	for k: int in dug:
		total += dug[k]
	for i in clampi(total / 2, 2, 6):
		var off := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * r * 0.5
		var m := MeshInstance3D.new()
		m.mesh = _bit_meshes.pick_random()
		m.material_override = _bit_material(layer)
		var xf := Transform3D(Basis.from_euler(Vector3(randf(), randf(), randf()) * TAU).scaled(Vector3.ONE * randf_range(0.7, 1.3)),
			at + info.normal * 0.12 + off)
		Crumble.bit(self, m, xf, info.normal * randf_range(0.6, 1.2) + off, _rock_fx, chip, Color(0, 0, 0, 0), 0.4 if i < 2 else 0.0)
	_gravel.add(at + info.normal * 0.3, 3, chip.darkened(0.2))
	Sfx.play_at(HIT, at, randf_range(0.95, 1.05) * (1.12 if layer == 0 else 1.0 - mini(layer, 3) * 0.04))
	last_impact = 0.8 if layer == 0 else 1.0 + mini(layer, 3) * 0.1
	_ring(at, layer)
	# what comes away: a stone for every so many voxels of rock, an ore for every few of a vein
	var dropped := 0
	for k: int in dug:
		var per: int = LAYERS[k]["per"]
		if per <= 0:
			continue
		_stone_dug[k] = _stone_dug.get(k, 0) + dug[k]
		while _stone_dug[k] >= per:
			_stone_dug[k] -= per
			var item: StringName = LAYERS[k]["item"]
			_drop(item, at + info.normal * 0.25, info, dropped)
			dropped += 1
			drops[item] = drops.get(item, 0) + 1
			if item == &"stone":
				stones_dropped += 1
	var xp := 0
	for k: int in dug:
		xp = maxi(xp, int(LAYERS[k]["xp"]))
	var gained := Skills.add_xp(&"mining", xp + dropped)
	if gained > 0:
		_xp_tally(at + info.normal * 0.3 + Vector3.UP * 0.35, gained)


# --- the XP tally ------------------------------------------------------------------------------
# Digging fast made a "+N" per bite, drawn over everything at a size fixed in the world: in a
# tunnel a wall of huge numbers right in front of you. Instead one number that counts up while
# you keep digging (TALLY_HOLD after the last bite), the same size on screen however near, kept a
# little way out from the eye, and gone gently once you stop.

const TALLY_HOLD := 1.4
const TALLY_NEAR := 1.4  # (m from the eye, at least)
var _tally: Label3D
var _tally_xp := 0
var _tally_tween: Tween
var _last_deflect := ""
var _last_deflect_ms := -100000


func _xp_tally(at: Vector3, gained: int) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam:
		var d := at - cam.global_position
		if d.length() < TALLY_NEAR:
			at = cam.global_position + d.normalized() * TALLY_NEAR
	var fresh := _tally == null or not is_instance_valid(_tally)
	if fresh:
		_tally = Label3D.new()
		_tally.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_tally.no_depth_test = true
		_tally.fixed_size = true
		_tally.pixel_size = 0.0011
		_tally.font_size = 40
		_tally.outline_size = 12
		_tally.modulate = Skills.color(&"mining")
		_tally.outline_modulate = Color(0, 0, 0, 0.5)
		_tally.render_priority = 10
		_tally.outline_render_priority = 9
		add_child(_tally)
		_tally.global_position = at
		_tally.modulate.a = 0.0
		_tally.outline_modulate.a = 0.0
		_tally_xp = 0
	_tally_xp += gained
	_tally.text = "+%d" % _tally_xp
	if _tally_tween:
		_tally_tween.kill()
	var label := _tally
	var t := label.create_tween()
	_tally_tween = t
	t.tween_property(label, "modulate:a", 1.0, 0.15)
	t.parallel().tween_property(label, "outline_modulate:a", 0.5, 0.15)
	t.parallel().tween_property(label, "global_position", at, 0.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if not fresh:  # (a little nod as it counts up)
		t.parallel().tween_property(label, "scale", Vector3.ONE, 0.18).from(Vector3.ONE * 1.15)
	t.tween_interval(TALLY_HOLD)
	t.tween_property(label, "global_position", at + Vector3.UP * 0.25, 0.5).set_trans(Tween.TRANS_SINE)
	t.parallel().tween_property(label, "modulate:a", 0.0, 0.5)
	t.parallel().tween_property(label, "outline_modulate:a", 0.0, 0.5)
	t.tween_callback(label.queue_free)


## The ore ring (plans/voxel-world.md §2.1, "hearing the vein"): rock struck near a vein rings a
## little brighter, the vein's own ore sound under the pick, louder and higher the nearer it is.
## Struck ore itself rings too, at its fullest.
func _ring(at: Vector3, layer: int) -> void:
	var near: Vector2 = _gen.call("nearest_vein", at)
	var d := maxf(near.x, 0.0)
	last_ring = 0.0
	last_ring_ore = -1
	if layer >= FIRST_ORE:
		near = Vector2(0.0, layer)
		d = 0.0
	if d > ORE_RING or near.y < 0:
		return
	last_ring = 1.0 - d / ORE_RING
	last_ring_ore = int(near.y)
	var sound := _ring_sound(String(LAYERS[last_ring_ore]["sound"]))
	if sound:
		Sfx.play_at(sound, at, 1.25 + last_ring * 0.35, lerpf(-16.0, -3.0, last_ring))


func _ring_sound(id: String) -> SoundLayers:
	if not _ring_sounds.has(id):
		var path := "res://audio/mining/%s/pickaxe_hit.tres" % id
		_ring_sounds[id] = load(path) as SoundLayers if ResourceLoader.exists(path) else null
	return _ring_sounds[id]


func _drop(item: StringName, at: Vector3, info: HitInfo, i: int) -> void:
	var p := PICKUP_SCENE.instantiate()
	p.item = item
	p.skill = &"mining"
	p.icon = Items.icon(item)
	add_child(p)
	var vel := -info.away() * randf_range(1.0, 2.0) + Vector3.UP * randf_range(2.5, 3.5) \
		+ Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * 0.6
	p.launch(at, vel, 0.05 + i * 0.08)


func _deflect(info: HitInfo, why: String) -> void:
	var a := AudioStreamPlayer3D.new()
	a.stream = DEFLECT
	a.bus = &"Effects"
	a.pitch_scale = randf_range(1.7, 1.9)
	add_child(a)
	a.global_position = info.position
	a.play()
	a.finished.connect(a.queue_free)
	var k := material_at(info.position - info.normal * 0.2)
	_hit_fx(info.position, info.normal, -info.away(), LAYERS[layer_of(maxi(k, 0))]["chip"], 0.5, 6)
	# (once while you keep at it, not on every bounce)
	var now := Time.get_ticks_msec()
	if why != _last_deflect or now - _last_deflect_ms > 2500:
		var at := info.position + info.normal * 0.3 + Vector3.UP * 0.3
		var cam := get_viewport().get_camera_3d()
		if cam and at.distance_to(cam.global_position) < TALLY_NEAR:
			at = cam.global_position + (at - cam.global_position).normalized() * TALLY_NEAR
		PopupText.spawn(self, at, why, DEFLECT_COLOR)
	_last_deflect = why
	_last_deflect_ms = now
	last_impact = 0.6
	_ring(info.position, layer_of(maxi(k, 0)))  # (a vein you can't reach yet still rings)


## The crosshair's on the ground (Player._update_target): a soft ring where the pick will land, the
## size of its bite; red where it won't bite.
func aim_at(point: Vector3, normal: Vector3) -> void:
	_aim_frame = Engine.get_process_frames()
	var inside := point - normal * 0.2
	var k := material_at(inside)
	var why := _too_hard(inside, k)
	var layer := layer_of(maxi(k, 0))
	var r := BITE + TIER_BITE * Tools.tiers_above(&"pickaxe", int(LAYERS[layer]["tier"]))
	_aim.visible = true
	var careful := Input.is_action_pressed("careful_dig")
	_aim.texture_albedo = _aim_square if careful else _aim_ring
	if careful and _player:  # the square that will come away, on the face
		var box := careful_box(point, (_player.get("camera") as Node3D).global_position)
		var face := normal.normalized()
		_aim.size = Vector3(CAREFUL_SIZE * 1.15, 0.6, CAREFUL_SIZE * 1.15)
		_aim.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, face)), point + (to_global(box.get_center()) - point).slide(face))
	else:
		_aim.size = Vector3(r * 2.6, 0.6, r * 2.6)
		_aim.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, normal.normalized())), point)
	_aim.modulate = Color(1.0, 0.45, 0.4, 0.55) if why != "" else Color(1, 1, 1, 0.32)


## What the hover label says for the ground under the crosshair: why it won't bite ("" when it will).
func aim_text(point: Vector3, normal: Vector3) -> String:
	var inside := point - normal * 0.2
	return _too_hard(inside, material_at(inside))


## The layer under the crosshair, for the HUD hint: its name, or "".
func layer_name(point: Vector3, normal: Vector3) -> String:
	var k := material_at(point - normal * 0.2)
	return "" if k < 0 else String(LAYERS[layer_of(k)]["name"])


func _make_aim() -> void:
	_aim = Decal.new()
	_aim.name = "Aim"
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.62, 0.78, 0.9, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.05), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.2), Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 128
	tex.height = 128
	_aim_ring = tex
	_aim_square = tex.duplicate()
	_aim_square.fill = GradientTexture2D.FILL_SQUARE
	_aim.texture_albedo = tex
	_aim.upper_fade = 0.3
	_aim.lower_fade = 0.3
	_aim.cull_mask = 1
	_aim.visible = false
	add_child(_aim)


func _make_bits() -> void:
	for v in 5:  # a few low lumps, each knocked about differently
		_bit_meshes.append(_lump(77 + v, Vector3(0.07, 0.06, 0.07), 5, 3, 0.3))
	# the hit effect's chips and shards (boxes and wedges in hit_fx.tscn, shared with the game) as
	# rough lumps and flakes of rock here; same size, same vertex-coloured material
	# (packed as the hill's own hit-effect scene: Crumble's landing puffs use it too)
	var fx := HIT_FX.instantiate()
	var chips := fx.get_node("Chips") as GPUParticles3D
	var mat := chips.draw_pass_1.surface_get_material(0)
	chips.draw_pass_1 = _lump(311, Vector3(0.04, 0.03, 0.035), 6, 4, 0.35, mat)
	(fx.get_node("Shards") as GPUParticles3D).draw_pass_1 = _lump(523, Vector3(0.03, 0.012, 0.025), 5, 3, 0.45, mat)
	_rock_fx = PackedScene.new()
	_rock_fx.pack(fx)
	fx.free()


var _rock_fx: PackedScene


## A low-poly rock lump: a sphere of `segs` x `rings` squashed to `radii`, every corner pushed in or
## out by up to `rough`, flat-shaded so its facets catch the light.
static func _lump(seed_: int, radii: Vector3, segs: int, rings: int, rough: float, mat: Material = null) -> Mesh:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = segs
	sphere.rings = rings
	var st := SurfaceTool.new()
	st.create_from(sphere, 0)
	var arrays := st.commit_to_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var moved: Dictionary[Vector3, Vector3] = {}  # (seam vertices move together)
	for i in verts.size():
		var key := verts[i].snapped(Vector3.ONE * 0.001)
		if not moved.has(key):
			moved[key] = verts[i] * radii * rng.randf_range(1.0 - rough, 1.0 + rough)
		verts[i] = moved[key]
	var st2 := SurfaceTool.new()
	st2.begin(Mesh.PRIMITIVE_TRIANGLES)
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for i in idx:
		st2.add_vertex(verts[i])
	st2.generate_normals()
	if mat:
		st2.set_material(mat)
	return st2.commit()


## HitFx.spawn with the hill's rock chips and shards.
func _hit_fx(at: Vector3, normal: Vector3, swing: Vector3, chip: Color, strength := 1.0, sparks := 0,
		parent: Node = self) -> void:
	HitFx.spawn(_rock_fx, parent, at, normal, swing, chip, Color(0, 0, 0, 0), strength, sparks)


func _bit_material(layer: int) -> Material:
	if _bit_mats.has(layer):
		return _bit_mats[layer]
	var m := StandardMaterial3D.new()
	m.albedo_color = (LAYERS[layer]["chip"] as Color) * 0.85
	m.roughness = 1.0
	_bit_mats[layer] = m
	return m


## Draw every effect a dig can make once, out of sight, so their shaders are built now and not on
## the first swing (the voxel spike's fix for 30–40 ms first-hit frames).
func _warm_up() -> void:
	var main := get_viewport()
	var vp := SubViewport.new()
	vp.size = Vector2i(64, 64)
	vp.msaa_3d = main.msaa_3d
	vp.screen_space_aa = main.screen_space_aa
	vp.use_hdr_2d = main.use_hdr_2d
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var spot := Node3D.new()
	add_child(spot)
	spot.position = Vector3(0, AREA.position.y - 8.0, 0)
	var cam := Camera3D.new()
	vp.add_child(cam)
	add_child(vp)
	cam.global_transform = Transform3D(Basis(), spot.global_position + Vector3(0, 0.3, 2.0)).looking_at(spot.global_position)
	cam.current = true
	var at := spot.global_position
	_hit_fx(at, Vector3.BACK, Vector3.FORWARD, LAYERS[1]["chip"], 1.0, 6, spot)
	for k in LAYERS.size():
		var m := MeshInstance3D.new()
		m.mesh = _bit_meshes[0]
		m.material_override = _bit_material(k)
		Crumble.bit(spot, m, Transform3D(Basis(), at + Vector3(randf_range(-0.4, 0.4), 0.3, 0)), Vector3.BACK, _rock_fx, LAYERS[k]["chip"])
	_gravel.add(at, 2, LAYERS[0]["chip"])
	PopupText.spawn(spot, at + Vector3.UP * 0.4, "+0123456789 Granite: needs Iron pick", Color.WHITE, 9)
	_aim.visible = true
	_aim.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, Vector3.BACK)), at)
	for i in 12:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	vp.queue_free()
	_aim.visible = false
	await get_tree().create_timer(3.0).timeout
	if is_instance_valid(spot):
		spot.queue_free()


# --- lamps --------------------------------------------------------------------------------------

## T: take up the lamp under the crosshair, or put one down where it points.
func lamp_at_crosshair() -> void:
	var cam := _player.get("camera") as Node3D if _player else null
	if cam == null:
		return
	var from := cam.global_position
	var q := PhysicsRayQueryParameters3D.create(from, from - cam.global_basis.z * LAMP_REACH, 1 | LAMP_LAYER)
	q.exclude = [(_player as CollisionObject3D).get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return
	var c: Object = hit["collider"]
	if c.has_meta("hill_lamp"):
		remove_lamp(c.get_meta("hill_lamp"))
	elif c == terrain:
		place_lamp(hit["position"], hit["normal"])


## A lamp fixed to the ground at `at` (world), on a face with `normal`.
func place_lamp(at: Vector3, normal: Vector3) -> Node3D:
	normal = normal.normalized()
	var lamp := Node3D.new()
	lamp.name = "Lamp%d" % lamps.size()
	add_child(lamp)
	lamp.global_position = at
	lamp.set_meta("anchor", [at, normal])
	var wood := StandardMaterial3D.new()
	wood.albedo_color = POST_COLOR
	wood.roughness = 1.0
	var hang: Vector3  # where the lantern's handle hangs from (local to the lamp)
	if normal.y > 0.6:  # a post with an arm
		var post := _part(lamp, _cyl(0.045, 1.35), wood, Vector3(0, 0.675, 0))
		post.rotation.y = randf() * TAU
		_part(lamp, _box(Vector3(0.36, 0.05, 0.05)), wood, Vector3(0.16, 1.3, 0))
		hang = Vector3(0.3, 1.27, 0)
	elif normal.y < -0.6:  # from the roof
		_part(lamp, _cyl(0.012, 0.35), wood, Vector3(0, -0.175, 0))
		hang = Vector3(0, -0.35, 0)
	else:  # a bracket on the wall
		var side := Vector3(normal.x, 0, normal.z).normalized()
		lamp.basis = Basis.looking_at(-side)
		_part(lamp, _box(Vector3(0.05, 0.05, 0.32)), wood, Vector3(0, 0.05, 0.16))
		_part(lamp, _box(Vector3(0.12, 0.2, 0.03)), wood, Vector3(0, 0.02, 0.01))
		hang = Vector3(0, 0.03, 0.3)
	var lantern := LANTERN.instantiate() as Node3D
	lamp.add_child(lantern)
	# the carried lantern's look (scripts/lantern.gd): palette colours, and the glass lit warm
	for m in lantern.find_children("*", "MeshInstance3D", true, false):
		var mesh := m as MeshInstance3D
		mesh.material_override = PaletteMaterial.for_mesh(mesh.mesh)
		if String(mesh.name).begins_with("Lamp"):
			mesh.set_instance_shader_parameter("glow", 1.0)
	_fit(lantern, 0.3)
	lantern.position = hang - Vector3(0, _top(lantern), 0)
	var light := OmniLight3D.new()
	light.light_color = Lamps.glass_color() if Lamps.has_method("glass_color") else LAMP_LIGHT
	light.light_energy = 1.5
	light.omni_range = 9.0
	light.omni_attenuation = 1.2
	light.shadow_enabled = false
	light.position = hang + Vector3(0, -0.16, 0)
	lamp.add_child(light)
	var body := StaticBody3D.new()
	body.collision_layer = LAMP_LAYER
	body.collision_mask = 0
	body.set_meta("hill_lamp", lamp)
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.28
	shape.shape = sphere
	shape.position = hang + Vector3(0, -0.15, 0)
	body.add_child(shape)
	if normal.y > 0.6:
		var post_shape := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.12
		cap.height = 1.35
		post_shape.shape = cap
		post_shape.position = Vector3(0, 0.675, 0)
		body.add_child(post_shape)
	lamp.add_child(body)
	lamps.append(lamp)
	SaveGame.mark_dirty()
	return lamp


func remove_lamp(lamp: Node3D) -> void:
	lamps.erase(lamp)
	lamp.queue_free()
	SaveGame.mark_dirty()


## After a dig: a lamp whose bit of ground was dug away comes down onto the floor below it.
func _settle_lamps(spheres: Array[Vector4]) -> void:
	for lamp: Node3D in lamps.duplicate():
		var anchor: Array = lamp.get_meta("anchor")
		var at: Vector3 = anchor[0]
		var nrm: Vector3 = anchor[1]
		var near := false
		for s in spheres:
			near = near or to_global(Vector3(s.x, s.y, s.z)).distance_to(at) < s.w + 0.8
		if not near or material_at(at - nrm * 0.3) >= 0:
			continue
		# (the dug ground's collision isn't rebuilt yet: find the floor in the voxels themselves)
		var y := _floor_below(lamp.global_position + Vector3.UP * 0.2)
		remove_lamp(lamp)
		if not is_nan(y):
			place_lamp(Vector3(at.x, y, at.z) + Vector3(nrm.x, 0, nrm.z) * 0.3, Vector3.UP)


func _part(parent: Node3D, mesh: Mesh, mat: Material, at: Vector3) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.position = at
	parent.add_child(m)
	return m


static func _cyl(r: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r * 1.15
	c.height = h
	c.radial_segments = 8
	c.rings = 1
	return c


static func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


## Scales `n` so its meshes stand `height` m tall.
static func _fit(n: Node3D, height_: float) -> void:
	var box := _bounds(n, Transform3D())
	if box.size.y > 0.001:
		n.scale = Vector3.ONE * height_ / box.size.y


## How far its meshes reach above its origin (m, scaled).
static func _top(n: Node3D) -> float:
	return _bounds(n, Transform3D()).end.y * n.scale.y


static func _bounds(n: Node, xf: Transform3D) -> AABB:
	var out := AABB()
	var first := true
	for c in n.get_children():
		if not c is Node3D:
			continue
		var cx: Transform3D = xf * (c as Node3D).transform
		var b := AABB()
		var has := false
		if c is MeshInstance3D and (c as MeshInstance3D).mesh:
			b = cx * (c as MeshInstance3D).mesh.get_aabb()
			has = true
		var sub := _bounds(c, cx)
		if sub.size != Vector3.ZERO:
			b = sub if not has else b.merge(sub)
			has = true
		if has:
			out = b if first else out.merge(b)
			first = false
	return out


# --- the dog ------------------------------------------------------------------------------------

## Your dog comes along on the hill (a terrier, if this hill's save has none yet).
func _bring_dog() -> void:
	if is_instance_valid(dog) or _player == null:
		return
	if not Companion.has_dog:
		Companion.adopt(&"terrier", &"wheaten", "Biscuit")
	var d := Dog.new()
	d.name = "Dog"
	d.setup(Companion.breed, Companion.coat, Companion.dog_name)
	add_child(d)
	var at := _player.global_position + _player.global_basis.x * 1.5
	var g := floor_near(at)
	d.global_position = Vector3(at.x, g if not is_nan(g) else at.y, at.z)
	d.reset_physics_interpolation()
	dog = d


## The floor under `p` (world), looking from a little above it, so in a tunnel it's the tunnel's
## floor, not the hill's top: its height, or NAN if there's none in reach (Dog._ground_or_nan).
func floor_near(p: Vector3) -> float:
	var top := p + Vector3.UP * 0.9
	if material_at(top) >= 0:
		top = p + Vector3.UP * 0.2  # (a low roof)
	var q := PhysicsRayQueryParameters3D.create(top, top + Vector3.DOWN * 8.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return NAN if hit.is_empty() else (hit["position"] as Vector3).y


## The top of the ground below `p` (world), from the voxels (no collision needed), or NAN.
func _floor_below(p: Vector3) -> float:
	var q := p
	for i in 160:
		if material_at(q) >= 0:
			# between this voxel and the air above it, where the distance field crosses zero
			var v := _voxel(to_local(q))
			_tool.channel = VoxelBuffer.CHANNEL_SDF
			var below := _tool.get_voxel_f(v)
			var above := _tool.get_voxel_f(v + Vector3i.UP)
			var t := clampf(below / minf(below - above, -0.001), 0.0, 1.0) if above > 0.0 else 1.0
			return to_global(Vector3(v) * VOXEL).y + t * VOXEL
		q.y -= VOXEL * 0.5
	return NAN


## Solid ground at `p` (world): the dog doesn't walk into it. From the distance field blended
## between the eight voxels round `p`, so it's where the drawn ground is (material_at's nearest
## voxel, half a metre apart, can be under a sloping floor a hand above it).
func blocked(p: Vector3) -> bool:
	return sdf_at(p) <= 0.0


## The ground's distance field at `p` (world), blended between voxels: > 0 in the air.
func sdf_at(p: Vector3) -> float:
	var g := to_local(p) / VOXEL
	var lo := Vector3i(g.floor())
	var f := g - Vector3(lo)
	_tool.channel = VoxelBuffer.CHANNEL_SDF
	var s := 0.0
	for i in 8:
		var o := Vector3i(i & 1, (i >> 1) & 1, (i >> 2) & 1)
		var w := (f.x if o.x else 1.0 - f.x) * (f.y if o.y else 1.0 - f.y) * (f.z if o.z else 1.0 - f.z)
		s += _tool.get_voxel_f(lo + o) * w
	return s


# --- saving -------------------------------------------------------------------------------------

func to_dict() -> Dictionary:
	var lit := []
	for lamp in lamps:
		var a: Array = lamp.get_meta("anchor")
		var at: Vector3 = a[0]
		var n: Vector3 = a[1]
		lit.append([at.x, at.y, at.z, n.x, n.y, n.z])
	return {"digs": digs, "stone": _stone_dug.keys().map(func(k: int) -> Array: return [k, _stone_dug[k]]),
		"lamps": lit}


func from_dict(d: Dictionary) -> void:
	digs = int(d.get("digs", 0))
	_stone_dug.clear()
	for a: Array in d.get("stone", []):
		_stone_dug[int(a[0])] = int(a[1])
	for lamp in lamps:
		lamp.queue_free()
	lamps.clear()
	for a: Array in d.get("lamps", []):
		place_lamp(Vector3(a[0], a[1], a[2]), Vector3(a[3], a[4], a[5]))
