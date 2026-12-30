extends Node3D
## The test hill (plans/voxel-world.md, phase 1): a meadow and a hill of smooth voxels (Voxel Tools,
## Transvoxel) that you can dig anywhere with the pickaxe. The ground is in layers by depth
## (HillGenerator): soil, sandstone, limestone, granite, each needing a better pick (LAYERS), so
## tool tiers become how deep you can go. Built on the voxel spike's mine level (since retired):
## the same ragged bites, bits, gravel, dust, sounds and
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
## (per 0: nothing). Ores (phase 2) give their ore, and ring when struck nearby (ORE_RING). Stone's
## "per" set by tools/bench_dig_pace.gd (H2): about 7 swings a stone with the pick a layer needs,
## about one with the best.
const LAYERS := [
	{"name": "Soil", "tier": 0, "xp": 1, "chip": Color(0.36, 0.27, 0.19), "item": &"stone", "per": 0},
	{"name": "Sandstone", "tier": 0, "xp": 2, "chip": Color(0.74, 0.6, 0.42), "item": &"stone", "per": 8},
	{"name": "Limestone", "tier": 1, "xp": 4, "chip": Color(0.72, 0.7, 0.64), "item": &"stone", "per": 8},
	{"name": "Granite", "tier": 2, "xp": 6, "chip": Color(0.46, 0.46, 0.49), "item": &"stone", "per": 7},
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
## The same ore this near (m) to where it was heard is the same vein: it doesn't chime again.
const SAME_VEIN := 12.0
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

var terrain: Node3D  # VoxelTerrain here; QuarryBasin's is a VoxelLodTerrain
## The ground's box (m) and the deepest you can dig: AREA and BEDROCK_Y here (QuarryBasin's own).
var area := AREA
## The voxels' size (m). A hill can set its own in _enter_tree (the playground tries finer ground).
var voxel := VOXEL
## A bite: its radius (m) with the tier a layer needs and how much more a tier above, and its
## shape: &"lumpy" (a ball and two or three smaller ones round it: the hill and the canyon today)
## or &"round" (one clean ball, sunk a third into the wall: plans/fundamentals.md's digging).
## Drops keep pace whatever the size (a bigger bite, more rock to a stone).
var bite := BITE
var tier_bite := TIER_BITE
var bite_shape := &"lumpy"
var bedrock_y := BEDROCK_Y
## This node's key in the save.
var save_key := &"voxel_hill"
var _gen: Object  # main-thread copy of the generator, for heights and layers
var _tool: VoxelTool
var _viewer: VoxelViewer
var _player: Node3D
var _held := true  # the player waits in the air until the ground under the spawn has collision
var _stone_dug: Dictionary[int, float] = {}  # rock of each kind dug toward its next drop (0.5 m voxels' worth, per bite size)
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
## Whether the last strike chimed, and where veins have been heard (x, y, z, ore) since you came.
var last_chimed := false
var _heard: Array[Vector4] = []
var last_careful := false
var folder := ""
var lamps: Array[Node3D] = []
var dog: Node3D
var ground_mat: ShaderMaterial
## Geodes and fossils come twice as often here with the prospector's assay table (the canyon).
var assay_here := false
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
	_gen = _make_generator()
	_gravel = Crumble.Gravel.new()
	add_child(_gravel)
	_make_bits()
	_make_aim()
	_build()
	_place_player()
	SaveGame.register(save_key, self)
	SaveGame.saving.connect(save_ground)
	DayNight.day_broke.connect(func() -> void: pasty_used = 0)
	Skills.talents.changed.connect(func(_skill: StringName) -> void: _talents_changed())
	_talents_changed.call_deferred()


## A generator set up for this ground (one for the main thread, one for the terrain's threads).
func _make_generator() -> Object:
	var gen: Object = GENERATOR.new()
	gen.call("setup", SEED)
	gen.set("voxel_size", voxel)
	return gen


## The meadow round the hill, the player on the hill and the voxel viewer on the player.
func _place_player() -> void:
	_meadow_beyond()
	_player = get_parent().get_node_or_null("Player") as Node3D
	if _player:
		if not SaveGame.has(&"player"):  # (else the player puts itself back where it was)
			_player.position = Vector3(SPAWN.x, height(SPAWN.x, SPAWN.y) + 1.2, SPAWN.y)
			_player.rotation = Vector3(0, -PI / 2, 0)  # facing the hill (east)
		_player.process_mode = Node.PROCESS_MODE_DISABLED
		_viewer.reparent(_player, false)
		_viewer.position = Vector3.ZERO
	Ground.voxels = self  # (the dog walks on it: Ground.floor_or_nan)


func _physics_process(_delta: float) -> void:
	if _held and _player and ground_ready(_player.global_position):
		_held = false
		_player.process_mode = Node.PROCESS_MODE_INHERIT
		_bring_dog()
	if not _held and not _cave_grown and Engine.get_physics_frames() % 15 == 0:
		# crystals on the veins the cave cuts through, once its ground is loaded (then saved)
		var box: AABB = _gen.get("_cave_box")
		box = box.grow(0.5)
		if _tool.is_area_editable(AABB((box.position / voxel).floor(), (box.size / voxel).ceil())):
			var t0 := Time.get_ticks_msec()
			_grow_box(box)
			_cave_grown = true
			print("VoxelHill: %d crystal clusters on the cave's veins (%d ms)" % [clusters.size(), Time.get_ticks_msec() - t0])


func _process(_delta: float) -> void:
	if _aim and _aim.visible and Engine.get_process_frames() - _aim_frame > 1:
		_aim.visible = false
	if not _warmed and not _held:
		_warmed = true
		_warm_up()
	if not _held and Input.is_action_just_pressed("place_lamp") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		lamp_at_crosshair()
	if not _held:
		_sense_veins(_delta)
		_twinkle(_delta)


func _notification(what: int) -> void:
	if (what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE) and is_instance_valid(terrain):
		save_ground(true)


# --- the ground ---------------------------------------------------------------------------------

func _build() -> void:
	var gen := _make_generator()
	var t := VoxelTerrain.new()
	terrain = t
	terrain.name = "Ground"
	terrain.scale = Vector3.ONE * voxel
	var mesher := VoxelMesherTransvoxel.new()
	mesher.texturing_mode = VoxelMesherTransvoxel.TEXTURES_SINGLE_S4
	mesher.textures_ignore_air_voxels = true
	t.mesher = mesher
	var format := VoxelFormat.new()
	format.indices_depth = VoxelBuffer.DEPTH_8_BIT
	t.format = format
	t.generator = gen
	var stream := VoxelStreamSQLite.new()
	stream.database_path = ProjectSettings.globalize_path(folder.path_join("voxels.sqlite"))
	t.stream = stream
	t.generate_collisions = true
	t.collision_layer = 1
	t.collision_mask = 0
	t.bounds = AABB((area.position / voxel).floor(), (area.size / voxel).ceil())
	t.max_view_distance = 1024
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	ground_mat = mat
	terrain.material_override = mat
	terrain.set_meta("voxel_rock", self)
	add_child(terrain)
	_tool = t.get_voxel_tool()
	_viewer = VoxelViewer.new()
	_viewer.name = "VoxelViewer"
	_viewer.view_distance = 640  # (the whole area from any corner: 256 loaded only ~64 m round you)
	add_child(_viewer)


## A flat meadow under and round the voxel ground, so its edge fades into the fog, not the void.
func _meadow_beyond() -> void:
	# four strips round the voxels' square, level with its flat edge (HillGenerator.edge_flat)
	var m: Material = terrain.material_override  # (no indices on a plain mesh: it draws as grass)
	var inner := area.size.x / 2.0 - 3.0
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


## This ground is under `p` (world), not Terrain3D (Ground.voxels_at): all of the test hill.
func covers(_p: Vector3) -> bool:
	return true


## The untouched ground's height at (x, z), m.
func height(x: float, z: float) -> float:
	return _gen.call("height", x, z)


## The ground under `p` has collision (its blocks are loaded and meshed).
func ground_ready(p: Vector3) -> bool:
	if not _tool.is_area_editable(AABB((p / voxel).floor() - Vector3(8, 64, 8), Vector3(16, 128, 16))):
		return false
	var top := Vector3(p.x, height(p.x, p.z) + 4.0, p.z)
	return ground_under(get_world_3d(), PhysicsRayQueryParameters3D.create(top, top + Vector3.DOWN * 10.0))


## Whether ray `q` finds ground: anything standing still, not a character or a moving body (held
## on the spot while the ground loads, the player was what the ray hit: "ready", and they fell
## through, 1.4 m down, once in three runs under load).
static func ground_under(world: World3D, q: PhysicsRayQueryParameters3D) -> bool:
	var space := world.direct_space_state
	for i in 4:
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return false
		if hit["collider"] is CharacterBody3D or hit["collider"] is RigidBody3D:
			q.exclude = q.exclude + [hit["rid"]]
			continue
		return true
	return false


## Writes the dug ground to its stream. `wait`: block until it's on disk (quitting).
func save_ground(wait := false) -> void:
	if not is_instance_valid(terrain):
		return
	var tracker: VoxelSaveCompletionTracker = terrain.call("save_modified_blocks")
	if wait and tracker:
		var until := Time.get_ticks_msec() + 3000
		while not tracker.is_complete() and Time.get_ticks_msec() < until:
			OS.delay_msec(10)


func _voxel(p: Vector3) -> Vector3i:
	return Vector3i((p / voxel).round())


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
	if p.y < bedrock_y:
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
	if layer >= FIRST_ORE:
		var pried := _pry(info, inside, layer)
		last_dig_usec = Time.get_ticks_usec() - t0
		return pried
	var above := Tools.tiers_above(&"pickaxe", int(LAYERS[layer]["tier"]))
	var r := bite + tier_bite * above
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
		var grow := bite_boost(inside)
		if pasty_left() > 0:
			pasty_used += 1
		r *= pow(grow * GatherSkill.beat_scale(info.beat), 1.0 / 3.0) * (HEAVY_WIDE if info.power else 1.0)
		spheres = _bite_spheres(at, nrm, r, hash(_voxel(at)) ^ digs)
		last_slide = info.power and Skills.talents.has(&"rockslide") and absf(nrm.y) < 0.6
		if last_slide:
			spheres.append_array(_slide_spheres(at, nrm, r))
		dug = _sample(spheres)
		# (the bite takes the rock and leaves the ore standing; a rockslide brings it all down)
		var keep := {} if last_slide else _ore_in(spheres)
		for s in spheres:
			_tool.mode = VoxelTool.MODE_REMOVE
			_tool.channel = VoxelBuffer.CHANNEL_SDF
			_tool.do_sphere(Vector3(s.x, s.y, s.z) / voxel, s.w / voxel)
		_tool.channel = VoxelBuffer.CHANNEL_SDF
		for v: Vector3i in keep:
			_tool.set_voxel_f(v, keep[v])
	_paint_fresh(spheres)
	_settle_lamps(spheres)
	if last_slide:
		for sp in spheres:
			_drop_clusters(Vector3(sp.x, sp.y, sp.z), sp.w + 0.3)
	_grow_clusters(Vector3(spheres[0].x, spheres[0].y, spheres[0].z), spheres[0].w + 2.0 * voxel)  # (new ore faces: just round the bite)
	digs += 1
	dug_at(info.position)
	last_dig_usec = Time.get_ticks_usec() - t0
	SaveGame.mark_dirty()
	_dig_effects(info, r, layer, dug)
	if layer == LIMESTONE and randf() < FOSSIL_CHANCE * finds():
		Trophies.found(&"fossil", info.position)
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
	var h := voxel * 0.5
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
	for z in range(vb[0].z - 1, vb[1].z + 2):
		for y in range(vb[0].y - 1, vb[1].y + 2):
			for x in range(vb[0].x - 1, vb[1].x + 2):
				var v := Vector3i(x, y, z)
				_tool.channel = VoxelBuffer.CHANNEL_INDICES
				var ore := layer_of(_tool.get_voxel(v)) >= FIRST_ORE
				_tool.channel = VoxelBuffer.CHANNEL_SDF
				var old := _tool.get_voxel_f(v)
				var inside := x >= vb[0].x and x <= vb[1].x and y >= vb[0].y and y <= vb[1].y and z >= vb[0].z and z <= vb[1].z
				if ore and old <= 0.0:
					continue  # (the ore stays: pry it loose)
				if inside:
					_tool.set_voxel_f(v, maxf(old, 0.5))
				elif old < -0.5:
					_tool.set_voxel_f(v, -0.5)


## The voxels whose middles are inside `box` (local m): its first and last, inclusive.
func _box_voxels(box: AABB) -> Array[Vector3i]:
	return [Vector3i((box.position / voxel).ceil()), Vector3i((box.end / voxel).floor())]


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
				if k < FIRST_ORE:  # (ore isn't dug: it's pried)
					dug[k] = dug.get(k, 0) + 1
	return dug


## A ragged bite: a sphere sunk a little into the face, and two or three smaller ones round it.
func _bite_spheres(at: Vector3, nrm: Vector3, r: float, seed_: int) -> Array[Vector4]:
	if bite_shape == &"round":
		var o := at - nrm * r * 0.35
		return [Vector4(o.x, o.y, o.z, r)]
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
		var c := Vector3(s.x, s.y, s.z) / voxel
		var rv := s.w / voxel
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
					if k < FIRST_ORE:
						dug[k] = dug.get(k, 0) + 1
	return dug


## The solid ore voxels a bite's spheres could touch (with a voxel's margin: the sphere's edge
## softens the voxels just outside it too), and their distance values, to put back after it.
func _ore_in(spheres: Array[Vector4]) -> Dictionary:
	var keep: Dictionary[Vector3i, float] = {}
	for s in spheres:
		var c := Vector3(s.x, s.y, s.z) / voxel
		var rv := s.w / voxel + 1.5
		var lo := Vector3i((c - Vector3.ONE * rv).floor())
		var hi := Vector3i((c + Vector3.ONE * rv).ceil())
		for z in range(lo.z, hi.z + 1):
			for y in range(lo.y, hi.y + 1):
				for x in range(lo.x, hi.x + 1):
					var v := Vector3i(x, y, z)
					if keep.has(v) or Vector3(v).distance_to(c) > rv:
						continue
					_tool.channel = VoxelBuffer.CHANNEL_SDF
					var d := _tool.get_voxel_f(v)
					if d > 0.0:
						continue
					_tool.channel = VoxelBuffer.CHANNEL_INDICES
					if layer_of(_tool.get_voxel(v)) >= FIRST_ORE:
						keep[v] = d
	return keep


## The ground round the bite turns fresh (bare earth, paler stone), so what you've dug shows.
func _paint_fresh(spheres: Array[Vector4]) -> void:
	var s := spheres[0]
	var c := Vector3(s.x, s.y, s.z) / voxel
	var rv := (s.w + 0.6) / voxel
	for sp in spheres.slice(1):
		rv = maxf(rv, (Vector3(sp.x, sp.y, sp.z) / voxel).distance_to(c) + (sp.w + 0.4) / voxel)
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
	var total := 0
	for k: int in dug:
		total += dug[k]
	if bite_shape == &"round":
		_big_bite_effects(info, r, layer, total * voxel * voxel * voxel)
	else:
		_hit_fx(at, info.normal, -info.away(), chip)
	for i in (0 if bite_shape == &"round" else clampi(total / 2, 2, 6)):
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
	if bite_shape == &"round":
		last_impact += 0.35  # (a big bite lands harder)
	if info.power:
		last_impact += 0.4
	if last_slide:
		Sfx.play_at(DEBRIS, at + Vector3.UP * 1.5, randf_range(0.7, 0.8))
		_gravel.add(at + info.normal * 0.5 + Vector3.UP, 10, chip.darkened(0.2))
		last_impact = 1.9
	_ring(at, layer)
	# what comes away: a stone for every so many voxels of rock, an ore for every few of a vein
	var dropped := 0
	for k: int in dug:
		var per: int = LAYERS[k]["per"]
		if per <= 0:
			continue
		_stone_dug[k] = _stone_dug.get(k, 0.0) + dug[k] * _drop_scale()
		while _stone_dug[k] >= per:
			_stone_dug[k] -= per
			var item: StringName = LAYERS[k]["item"]
			_drop(item, _slide_feet(info) if last_slide else at + info.normal * 0.25, info, dropped)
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


## A big bite (plans/fundamentals.md's digging, to the Deep Rock Galactic bar): the hole's worth
## of rock bursts out as fist-sized chunks that tumble down and crumble, two clouds of chips and
## dust across the hole, a crunch on top of the strike and the rubble trickling after.
## `volume`: the rock that came away (m³).
func _big_bite_effects(info: HitInfo, r: float, layer: int, volume: float) -> void:
	var chip: Color = LAYERS[layer]["chip"]
	var at := info.position
	var n := info.normal
	var t := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
	var swing := -info.away()
	_hit_fx(at, n, swing, chip, 2.2)
	var side := t.rotated(n, randf() * TAU) * r * 0.45
	_hit_fx(at + side, n, swing, chip, 1.4)
	for i in clampi(int(volume * 5.0), 3, BIG_CHUNKS):
		var a := randf() * TAU
		var off := (t * cos(a) + n.cross(t) * sin(a)) * r * randf_range(0.1, 0.6)
		var m := MeshInstance3D.new()
		m.mesh = _bit_meshes.pick_random()
		m.material_override = _bit_material(layer)
		var size := randf_range(1.2, 2.6) if i < 3 else randf_range(0.8, 1.6)
		var xf := Transform3D(Basis.from_euler(Vector3(randf(), randf(), randf()) * TAU).scaled(Vector3.ONE * size),
			at + n * 0.15 + off)
		Crumble.bit(self, m, xf, n * randf_range(1.0, 2.2) + off * 1.5 + Vector3.UP * 0.4, _rock_fx, chip,
			Color(0, 0, 0, 0), 0.5 if i < 3 else 0.0)
	Sfx.play_at(CRUNCH, at, randf_range(0.9, 1.05) - mini(layer, 3) * 0.04, -4.0)
	get_tree().create_timer(0.14).timeout.connect(func() -> void:
		if is_inside_tree():
			Sfx.play_at(DEBRIS, at + Vector3.DOWN * 0.4, randf_range(0.9, 1.1), -8.0)
			_gravel.add(at + n * 0.35 + Vector3.DOWN * 0.2, 5, chip.darkened(0.2)))


const CRUNCH := preload("res://audio/mining/split.tres")
const BIG_CHUNKS := 9


## How much one dug voxel counts toward a drop: 1 for a 0.5 m voxel and today's bite; less for
## finer voxels and for bigger bites, so a swing gives about as much whatever they are.
func _drop_scale() -> float:
	return pow(voxel / VOXEL, 3.0) / pow(bite / BITE, 3.0) * (1.0 if bite_shape == &"lumpy" else ROUND_PER_LUMPY)


## A lumpy bite (a ball and its smaller neighbours) holds about this much more than a round one
## of the same radius.
const ROUND_PER_LUMPY := 1.3


# --- ore: crystals and chunks -------------------------------------------------------------------
# Ore isn't dug like stone (the user, 2026-12-17: "extracting ore chunks instead of just mining
# stone"). A bite takes the rock round a vein and leaves the ore standing; wherever ore meets the
# air a cluster of its crystals grows (OreCrystals: each ore its own habit); striking ore cracks it,
# and after a few strikes (ORE_STRIKES) a chunk breaks free: the ore within PRY_RADIUS comes away,
# its clusters with it, and one to three chunks of it tumble out to pick up.

const ORE_CRYSTALS := preload("res://scripts/voxel_hill/ore_crystals.gd")
## Strikes an ore spot takes, by index (with the pick it needs; one fewer a tier above, two at least).
const ORE_STRIKES := [0, 0, 0, 0, 3, 3, 4, 5, 5]
const PRY_RADIUS := 0.7
var clusters: Dictionary[Vector3i, Node3D] = {}  # by the ore voxel each grows from
var ore_chunks := 0  # chunks pried loose (tests, shots)
var _pry_hits: Dictionary[Vector3i, int] = {}
var _cave_grown := false


## A strike on ore (`inside`: just inside the struck face). Always bites: a crack, or a chunk loose.
func _pry(info: HitInfo, inside: Vector3, layer: int) -> bool:
	var c := to_local(inside)
	var key := Vector3i((c / PRY_RADIUS).floor())
	var split := Skills.talents.has(&"split_shot")
	var need := maxi(int(ORE_STRIKES[layer]) - Tools.tiers_above(&"pickaxe", int(LAYERS[layer]["tier"])) - (1 if split else 0),
			1 if split else 2)
	var hits: int = _pry_hits.get(key, 0) + 1
	var chip: Color = LAYERS[layer]["chip"]
	var at := info.position
	var metal := layer in [5, 6, 7]
	last_careful = false
	_ring(at, layer)
	if hits < need:
		_pry_hits[key] = hits
		_hit_fx(at, info.normal, -info.away(), chip, 0.45, 4 if metal else 0)
		Sfx.play_at(HIT, at, randf_range(1.08, 1.16))
		last_impact = 1.15
		_shake_clusters(c, PRY_RADIUS + 0.4, float(hits) / need)
		return true
	_pry_hits.erase(key)
	var gem := _gem_near(c)
	var taken := _take_ore(c)
	var sphere: Array[Vector4] = [Vector4(c.x, c.y, c.z, PRY_RADIUS)]
	_paint_fresh(sphere)
	_settle_lamps(sphere)
	_drop_clusters(c, PRY_RADIUS + 0.6)
	_grow_clusters(c, PRY_RADIUS + 1.0)
	digs += 1
	ore_chunks += 1
	dug_at(info.position)
	SaveGame.mark_dirty()
	# what comes away: a chunk for every so many ore voxels, one to three; Split shot and the smithy's
	# ore sorter now and then one more
	var item: StringName = LAYERS[layer]["item"]
	var n := clampi(ceili(taken / float(LAYERS[layer]["per"])), 1, 3)
	if split and randf() < SPLIT_SECOND:
		n += 1
	if randf() < Village.stat(&"mine_ore"):
		n += 1
	for i in n:
		_drop(item, at + info.normal * 0.25, info, i)
		drops[item] = drops.get(item, 0) + 1
	if gem != Vector3i.MAX:  # (Gem eye: pried on the glint)
		gems += 1
		if _in_granite(inside):
			Trophies.found(&"geode", at)
		else:
			_drop(&"crystal", at + info.normal * 0.25, info, n)
			drops[&"crystal"] = drops.get(&"crystal", 0) + 1
	elif item in Trophies.GEODE_ORES and randf() < Trophies.GEODE_CHANCE * finds():
		Trophies.found(&"geode", at)
	_hit_fx(at, info.normal, -info.away(), chip, 1.5, 8 if metal else 0)
	HitFx.star(self, at + info.normal * 0.1, chip.lightened(0.3), 0.6)
	for i in 3:
		var m := MeshInstance3D.new()
		m.mesh = _bit_meshes.pick_random()
		m.material_override = _bit_material(layer)
		var off := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.2
		Crumble.bit(self, m, Transform3D(Basis.from_euler(Vector3(randf(), randf(), randf()) * TAU), at + info.normal * 0.15 + off),
			info.normal + off, _rock_fx, chip, Color(0, 0, 0, 0), 0.3)
	Sfx.play_at(DEBRIS, at, randf_range(0.9, 1.0))
	Sfx.play_at(HIT, at, randf_range(0.8, 0.88))
	last_impact = 1.5
	var gained := Skills.add_xp(&"mining", int(LAYERS[layer]["xp"]) * 2 + n * 2)
	if gained > 0:
		_xp_tally(at + info.normal * 0.3 + Vector3.UP * 0.35, gained)
	return true


## Takes the solid ore within PRY_RADIUS of `c` (local) out of the ground; how many voxels.
func _take_ore(c: Vector3) -> int:
	var cv := c / voxel
	var rv := PRY_RADIUS / voxel
	var lo := Vector3i((cv - Vector3.ONE * rv).floor())
	var hi := Vector3i((cv + Vector3.ONE * rv).ceil())
	var taken := 0
	for z in range(lo.z, hi.z + 1):
		for y in range(lo.y, hi.y + 1):
			for x in range(lo.x, hi.x + 1):
				var v := Vector3i(x, y, z)
				if Vector3(v).distance_to(cv) > rv:
					continue
				_tool.channel = VoxelBuffer.CHANNEL_SDF
				if _tool.get_voxel_f(v) > 0.0:
					continue
				_tool.channel = VoxelBuffer.CHANNEL_INDICES
				if layer_of(_tool.get_voxel(v)) < FIRST_ORE:
					continue
				_tool.channel = VoxelBuffer.CHANNEL_SDF
				_tool.set_voxel_f(v, 0.6)
				taken += 1
	if taken == 0:  # (the struck voxel's neighbours were all that showed: take a small scoop)
		_tool.mode = VoxelTool.MODE_REMOVE
		_tool.channel = VoxelBuffer.CHANNEL_SDF
		_tool.do_sphere(cv, 0.35 / voxel)
		taken = 1
	return taken


## Clusters on ore that's newly open to the air within `r` of `c` (local). Growing along a line, one
## step's reach overlaps the next's: `tried` (voxel -> true) keeps what's been looked at already.
func _grow_clusters(c: Vector3, r: float, tried := {}) -> void:
	var cv := c / voxel
	var rv := r / voxel
	var lo := Vector3i((cv - Vector3.ONE * rv).floor())
	var hi := Vector3i((cv + Vector3.ONE * rv).ceil())
	for z in range(lo.z, hi.z + 1):
		for y in range(lo.y, hi.y + 1):
			for x in range(lo.x, hi.x + 1):
				var v := Vector3i(x, y, z)
				if Vector3(v).distance_to(cv) <= rv and not tried.has(v):
					tried[v] = true
					_try_cluster(v)


## Clusters on every open ore face inside `box` (local m): the veins the cave cuts through.
func _grow_box(box: AABB) -> void:
	var lo := Vector3i((box.position / voxel).floor())
	var hi := Vector3i((box.end / voxel).ceil())
	for z in range(lo.z, hi.z + 1):
		for y in range(lo.y, hi.y + 1):
			for x in range(lo.x, hi.x + 1):
				_try_cluster(Vector3i(x, y, z))


const _SIDES: Array[Vector3i] = [Vector3i.UP, Vector3i.DOWN, Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK]


func _try_cluster(v: Vector3i) -> void:
	if clusters.has(v):
		return
	_tool.channel = VoxelBuffer.CHANNEL_SDF
	if _tool.get_voxel_f(v) > 0.0:
		return
	_tool.channel = VoxelBuffer.CHANNEL_INDICES
	var k := layer_of(_tool.get_voxel(v))
	if k < FIRST_ORE:
		return
	_tool.channel = VoxelBuffer.CHANNEL_SDF
	var open := false
	for d in _SIDES:
		if _tool.get_voxel_f(v + d) > 0.0:
			open = true
			break
	if not open:
		return
	var apart := maxi(1, roundi(VOXEL / voxel))  # (finer ground: still about a metre apart)
	for d in _SIDES:  # (not right beside another: about a metre apart, or diagonal)
		for i in range(1, apart + 1):
			if clusters.has(v + d * i):
				return
	var p := to_global(Vector3(v) * voxel)
	var e := 0.25
	var n := Vector3(sdf_at(p + Vector3.RIGHT * e) - sdf_at(p + Vector3.LEFT * e),
		sdf_at(p + Vector3.UP * e) - sdf_at(p + Vector3.DOWN * e),
		sdf_at(p + Vector3.BACK * e) - sdf_at(p + Vector3.FORWARD * e))
	if n.length() < 0.0001:
		return
	n = n.normalized()
	var s := p
	for i in 16:
		if sdf_at(s) > 0.0:
			break
		s += n * 0.05
	var h := absi(hash(v))
	_add_cluster(v, k, h % ORE_CRYSTALS.VARIANTS, s - n * 0.03, n, float(h % 628) / 100.0, 0.8 + float(h % 45) / 100.0)


func _add_cluster(v: Vector3i, ore: int, variant: int, pos: Vector3, n: Vector3, twist: float, size: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = ORE_CRYSTALS.cluster(ore, variant)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var up := Basis(Vector3.RIGHT, PI) if n.dot(Vector3.UP) < -0.999 else Basis(Quaternion(Vector3.UP, n))
	mi.global_transform = Transform3D((up * Basis(Vector3.UP, twist)).scaled(Vector3.ONE * size), pos)
	mi.set_meta("home", mi.position)
	mi.set_meta("saved", [v.x, v.y, v.z, ore, variant, pos.x, pos.y, pos.z, n.x, n.y, n.z, twist, size])
	clusters[v] = mi
	if is_gem_pocket(v):
		_add_glint(mi, pos + n * 0.12)


## The clusters within `r` of `c` (local) whose ore is gone pop off.
func _drop_clusters(c: Vector3, r: float) -> void:
	for v: Vector3i in clusters.keys():
		var mi := clusters[v]
		if mi.position.distance_to(c) > r:
			continue
		_tool.channel = VoxelBuffer.CHANNEL_SDF
		var gone := _tool.get_voxel_f(v) > 0.0
		_tool.channel = VoxelBuffer.CHANNEL_INDICES
		if not gone and layer_of(_tool.get_voxel(v)) >= FIRST_ORE:
			continue
		clusters.erase(v)
		var t := mi.create_tween()
		t.tween_property(mi, "scale", Vector3.ZERO, 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.tween_callback(mi.queue_free)


## The clusters round a strike shiver, more as the crack grows.
func _shake_clusters(c: Vector3, r: float, crack: float) -> void:
	for mi: Node3D in clusters.values():
		if mi.position.distance_to(c) > r:
			continue
		var home: Vector3 = mi.get_meta("home")
		var t := mi.create_tween()
		t.tween_property(mi, "position", home + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.012 * (1.0 + crack * 2.0), 0.04)
		t.tween_property(mi, "position", home, 0.08)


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
## little brighter, the ore's own pitch, louder and higher the nearer it is. Once for each vein, as you
## come on it, then it's quiet (on every swing it was unbearable: playtest, 2026-12-30); struck ore
## itself, which you can see, never. Settings has it off altogether ("Ore chime").
func _ring(at: Vector3, layer: int) -> void:
	var near: Vector2 = _gen.call("nearest_vein", at)
	var d := maxf(near.x, 0.0)
	last_ring = 0.0
	last_ring_ore = -1
	last_chimed = false
	if layer >= FIRST_ORE:
		near = Vector2(0.0, layer)
		d = 0.0
	var reach := ring_reach()
	if d > reach or near.y < 0:
		return
	last_ring = 1.0 - d / reach
	last_ring_ore = int(near.y)
	var known := _heard.any(func(h: Vector4) -> bool:
		return int(h.w) == last_ring_ore and Vector3(h.x, h.y, h.z).distance_to(at) < SAME_VEIN)
	if known:
		return
	_heard.append(Vector4(at.x, at.y, at.z, last_ring_ore))  # (struck ore too: you've found it)
	if layer >= FIRST_ORE or not Settings.ore_chime():
		return
	last_chimed = true
	# a chime on top of the pick (audio/mining/vein): not a second pick hit, which sounded like
	# someone digging under you; the ore's own pitch, higher the nearer
	Sfx.play_at(VEIN_CHIME, at, ore_pitch(last_ring_ore) * (1.0 + last_ring * 0.15), lerpf(-18.0, -9.0, last_ring))


## Each ore's pitch for its chime and hum: coal lowest, crystal highest.
static func ore_pitch(ore: int) -> float:
	return 0.85 + 0.07 * float(maxi(ore - FIRST_ORE, 0))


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


## What lies a metre behind the rock under the crosshair, with the prospector's lamp room: "1 m in:
## Iron ore", or "" (the same as here, or no lamp room).
func hint_text(point: Vector3, normal: Vector3) -> String:
	if Village.stat(&"mine_hint") <= 0.0:
		return ""
	var here := material_at(point - normal * 0.2)
	var behind := material_at(point - normal * 1.2)
	if behind < 0:
		return "1 m in: open air"
	if here >= 0 and layer_of(behind) == layer_of(here):
		return ""
	return "1 m in: %s" % LAYERS[layer_of(behind)]["name"]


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
	spot.position = Vector3(area.get_center().x, area.position.y - 8.0, area.get_center().z)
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
		PaletteMaterial.apply(mesh)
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
			return to_global(Vector3(v) * voxel).y + t * voxel
		q.y -= voxel * 0.5
	return NAN


## Solid ground at `p` (world): the dog doesn't walk into it. From the distance field blended
## between the eight voxels round `p`, so it's where the drawn ground is (material_at's nearest
## voxel, half a metre apart, can be under a sloping floor a hand above it).
func blocked(p: Vector3) -> bool:
	return sdf_at(p) <= 0.0


## The ground's distance field at `p` (world), blended between voxels: > 0 in the air.
func sdf_at(p: Vector3) -> float:
	var g := to_local(p) / voxel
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
		"lamps": lit, "clusters": clusters.values().map(func(mi: Node3D) -> Array: return mi.get_meta("saved")),
		"cave_grown": _cave_grown, "pasty_used": pasty_used,
		"dug_cells": dug_cells.keys().map(func(c: Vector2i) -> Array: return [c.x, c.y])}


func from_dict(d: Dictionary) -> void:
	digs = int(d.get("digs", 0))
	_stone_dug.clear()
	for a: Array in d.get("stone", []):
		_stone_dug[int(a[0])] = float(a[1])
	for lamp in lamps:
		lamp.queue_free()
	lamps.clear()
	for a: Array in d.get("lamps", []):
		place_lamp(Vector3(a[0], a[1], a[2]), Vector3(a[3], a[4], a[5]))
	for mi: Node3D in clusters.values():
		mi.queue_free()
	clusters.clear()
	for a: Array in d.get("clusters", []):
		_add_cluster(Vector3i(int(a[0]), int(a[1]), int(a[2])), int(a[3]), int(a[4]), Vector3(a[5], a[6], a[7]),
			Vector3(a[8], a[9], a[10]), float(a[11]), float(a[12]))
	_cave_grown = bool(d.get("cave_grown", false))
	pasty_used = int(d.get("pasty_used", 0))
	dug_cells.clear()
	for a: Array in d.get("dug_cells", []):
		dug_cells[Vector2i(int(a[0]), int(a[1]))] = true


# --- the mining talents and the village's help (plans/voxel-world.md, H2) --------------------------
# Breaker: Shatter (bites a quarter bigger), Heavy blow (hold to charge: a bite twice as wide),
# Rockslide (a charged blow into a wall brings the face above down). Prospector: Feel the grain
# (ore rings from twice as far), Fault sight (layer lines on cut walls; a bite on one takes twice as
# much), Vein sense (ore within 10 m hums; veins within 6 m show through the rock), Gem eye (ore
# holds glinting gem pockets: a crystal, or deep in the granite a geode). Split shot (ore loose a
# strike sooner, 1 in 4 pries a second chunk) sits with the pry. The village: the smithy's tool rack
# (dig_speed) and ore sorter (mine_ore), the baker's pasty (the day's first bites bigger), the
# prospector's lamp room (mine_hint: hint_text), assay table (mine_finds: finds) and survey board
# (mine_survey: the map's veins near where you've dug, surveyed_veins).

const LIMESTONE := 2
const CRYSTAL := 8
const HEAVY_WIDE := 2.0
const SPLIT_SECOND := 0.25
const FAULT_BITE := 2.0
const SHATTER_BITE := 1.25
const PASTY_BITES := 40
const PASTY_BITE := 1.5
const FOSSIL_CHANCE := 1.0 / 250.0
## Gem eye: one ore cluster in this many holds a gem pocket.
const GEM_EVERY := 7
const GLINT := Color(1.0, 0.95, 0.8)
## Vein sense: hums within this far (m), shows veins within this far.
const SENSE_HUM := 10.0
const SENSE_SHOW := 6.0
## The survey board: the map shows veins this near (m) a place you've dug; dug places kept by cell.
const SURVEY_NEAR := 14.0
const DUG_CELL := 8.0

var pasty_used := 0
var last_slide := false
var gems := 0
var dug_cells: Dictionary[Vector2i, bool] = {}
var _veins: Array = []
var _sense_in := 0.0
## The ore hum (vein sense): one looping player that sits on the nearest vein, louder nearer.
var _hum: AudioStreamPlayer3D
const VEIN_CHIME := preload("res://audio/mining/vein/chime.tres")
const VEIN_HUM := preload("res://audio/mining/vein/hum.mp3")
var _vein_lines: MeshInstance3D
var _glints: Array[Node3D] = []
var _glint_t := 0.0
var _survey: Array = []
var _survey_dirty := true


## How much more a bite takes here (a share of its volume): Shatter, the tool rack, the pasty, a
## layer line with Fault sight.
func bite_boost(inside: Vector3) -> float:
	var k := 1.0 + Village.stat(&"dig_speed")
	if Skills.talents.has(&"shatter"):
		k *= SHATTER_BITE
	if pasty_left() > 0:
		k *= PASTY_BITE
	if Skills.talents.has(&"fault_sight") and on_layer_line(inside):
		k *= FAULT_BITE
	return k


## The baker's pasty: bites left today that take half again as much (0 without it).
func pasty_left() -> int:
	return maxi(PASTY_BITES - pasty_used, 0) if Village.stat(&"pasty") > 0.0 else 0


## Where one layer of rock meets the next (sandstone, limestone, granite; as the ground's shader
## draws them), within half a metre above or below `p`.
func on_layer_line(p: Vector3) -> bool:
	var a := material_at(p + Vector3.UP * 0.5)
	var b := material_at(p - Vector3.UP * 0.5)
	if a < 0 or b < 0:
		return false
	var la := layer_of(a)
	var lb := layer_of(b)
	return la != lb and la > 0 and lb > 0 and la < FIRST_ORE and lb < FIRST_ORE  # (rock: not the soil)


## A rockslide's spheres: the face above the blow, up to three metres, coming down.
func _slide_spheres(at: Vector3, nrm: Vector3, r: float) -> Array[Vector4]:
	var out: Array[Vector4] = []
	var flat := Vector3(nrm.x, 0.0, nrm.z).normalized()
	for k in range(1, 5):
		var c := at - flat * r * 0.5 + Vector3.UP * (k * 0.75)
		out.append(Vector4(c.x, c.y, c.z, r * (0.95 - k * 0.08)))
	return out


## Where a rockslide's stone lands: at your feet.
func _slide_feet(info: HitInfo) -> Vector3:
	return (_player.global_position if _player else info.from) + Vector3.UP * 0.6


## How far (m) a strike hears ore ringing: Feel the grain doubles it.
func ring_reach() -> float:
	return ORE_RING * (2.0 if Skills.talents.has(&"feel_the_grain") else 1.0)


## Geodes and fossils: more often here with the assay table.
func finds() -> float:
	return 1.0 + (Village.stat(&"mine_finds") if assay_here else 0.0)


## Is granite round `p` (world): the deep rock a gem pocket gives a geode in.
func _in_granite(p: Vector3) -> bool:
	for d: Vector3 in [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		var k := material_at(p + d * 1.0)
		if k >= 0 and layer_of(k) == 3:
			return true
	return false


## Gem eye: whether the cluster on ore voxel `v` holds a gem pocket.
static func is_gem_pocket(v: Vector3i) -> bool:
	return absi(hash(v * 7919)) % GEM_EVERY == 0


## A glinting gem pocket within reach of a pry at `c` (local), with Gem eye: its voxel, or MAX.
func _gem_near(c: Vector3) -> Vector3i:
	if not Skills.talents.has(&"gem_eye"):
		return Vector3i.MAX
	for v: Vector3i in clusters:
		if is_gem_pocket(v) and (Vector3(v) * voxel).distance_to(c) < PRY_RADIUS + 0.35:
			return v
	return Vector3i.MAX


func _add_glint(cluster: Node3D, at: Vector3) -> void:
	var g := MeshInstance3D.new()
	g.name = "Glint"
	var q := QuadMesh.new()
	q.size = Vector2(0.22, 0.22)
	g.mesh = q
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_texture = _glint_tex()
	m.albedo_color = GLINT
	g.material_override = m
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.top_level = true
	cluster.add_child(g)
	g.global_position = at
	g.visible = Skills.talents.has(&"gem_eye")
	_glints.append(g)


static var _glint_texture: Texture2D


static func _glint_tex() -> Texture2D:
	if _glint_texture == null:
		var gt := GradientTexture2D.new()
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		var gr := Gradient.new()
		gr.set_color(0, Color(1, 1, 1, 1))
		gr.set_color(1, Color(1, 1, 1, 0))
		gr.add_point(0.25, Color(1, 1, 1, 0.5))
		gt.gradient = gr
		gt.width = 32
		gt.height = 32
		_glint_texture = gt
	return _glint_texture


## The glints twinkle (and go with their clusters).
func _twinkle(delta: float) -> void:
	if _glints.is_empty():
		return
	_glint_t += delta
	for i in range(_glints.size() - 1, -1, -1):
		var g := _glints[i]
		if not is_instance_valid(g):
			_glints.remove_at(i)
			continue
		if g.visible:
			var s := 0.6 + 0.6 * maxf(sin(_glint_t * 2.3 + i * 1.7), 0.0) ** 4.0
			g.scale = Vector3.ONE * s


func _talents_changed() -> void:
	var gem_eye := Skills.talents.has(&"gem_eye")
	for g in _glints:
		if is_instance_valid(g):
			g.visible = gem_eye
	if ground_mat:
		ground_mat.set_shader_parameter("fault_sight", 1.0 if Skills.talents.has(&"fault_sight") else 0.0)
	if _vein_lines and not Skills.talents.has(&"vein_sense"):
		_vein_lines.visible = false


## Vein sense: the nearest vein within SENSE_HUM hums (the ore's ring, soft, louder nearer), and the
## veins within SENSE_SHOW show faintly through the rock.
func _sense_veins(delta: float) -> void:
	if _player == null or not Skills.talents.has(&"vein_sense"):
		return
	_sense_in -= delta
	if _sense_in > 0.0:
		return
	_sense_in = 0.4
	if _veins.is_empty():
		_veins = _gen.call("veins")
	var me := _player.global_position + Vector3.UP
	var lp := to_local(me)
	var best := INF
	var best_at := Vector3.ZERO
	var best_ore := -1
	var near: Array = []
	for v: Array in _veins:
		var a: Vector3 = v[0]
		var b: Vector3 = v[1]
		var ab := b - a
		var t := clampf((lp - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		var q := a + ab * t
		var d := lp.distance_to(q) - float(v[2])
		if d < best:
			best = d
			best_at = q
			best_ore = int(v[3])
		if d < SENSE_SHOW:
			near.append(v)
	_hum_follow(Settings.ore_chime() and best < SENSE_HUM and best_ore >= FIRST_ORE, to_global(best_at), best_ore,
		1.0 - clampf(best / SENSE_HUM, 0.0, 1.0))
	_draw_veins(near)


## The ore hum: a soft crystal loop from the nearest vein in the rock (audio/mining/vein), its
## pitch the ore's, louder the nearer (`close` 0..1); fades away when there's none in reach.
func _hum_follow(on: bool, at: Vector3, ore: int, close: float) -> void:
	if _hum == null:
		var loop := VEIN_HUM.duplicate() as AudioStreamMP3
		loop.loop = true
		_hum = AudioStreamPlayer3D.new()
		_hum.name = "VeinHum"
		_hum.stream = loop
		_hum.bus = &"Effects"
		_hum.unit_size = 4.0
		_hum.max_distance = SENSE_HUM * 2.0
		_hum.volume_db = -60.0
		add_child(_hum)
	var target := lerpf(-28.0, -12.0, close) if on else -60.0
	if on:
		_hum.global_position = at
		_hum.pitch_scale = ore_pitch(ore) * 0.9
		if not _hum.playing:
			_hum.play(randf() * 4.0)
	create_tween().tween_property(_hum, "volume_db", target, 0.4)
	if not on and _hum.playing and _hum.volume_db < -55.0:
		_hum.stop()


func _draw_veins(near: Array) -> void:
	if _vein_lines == null:
		_vein_lines = MeshInstance3D.new()
		_vein_lines.name = "VeinSense"
		_vein_lines.mesh = ImmediateMesh.new()
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.vertex_color_use_as_albedo = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.no_depth_test = true
		_vein_lines.material_override = m
		_vein_lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_vein_lines)
	var im := _vein_lines.mesh as ImmediateMesh
	im.clear_surfaces()
	_vein_lines.visible = not near.is_empty()
	if near.is_empty():
		return
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	for v: Array in near:
		var c: Color = LAYERS[int(v[3])]["chip"].lightened(0.3)
		c.a = 0.3
		var a: Vector3 = v[0]
		var b: Vector3 = v[1]
		var r := float(v[2])
		var dir := (b - a).normalized()
		var side := dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT).normalized()
		var up := dir.cross(side)
		for o: Vector3 in [Vector3.ZERO, side * r * 0.6, -side * r * 0.6, up * r * 0.6, -up * r * 0.6]:
			im.surface_set_color(c)
			im.surface_add_vertex(a + o)
			im.surface_set_color(c)
			im.surface_add_vertex(b + o)
	im.surface_end()


## A place dug (for the survey board): its cell noted.
func dug_at(p: Vector3) -> void:
	var cell := Vector2i(floori(p.x / DUG_CELL), floori(p.z / DUG_CELL))
	if not dug_cells.has(cell):
		dug_cells[cell] = true
		_survey_dirty = true


## The survey board: the veins near where you've dug, for the map: [[world x z, ore colour], ...].
func surveyed_veins() -> Array:
	if Village.stat(&"mine_survey") <= 0.0:
		return []
	if _survey_dirty:
		_survey_dirty = false
		_survey.clear()
		if _veins.is_empty():
			_veins = _gen.call("veins")
		for v: Array in _veins:
			var mid := to_global((v[0] as Vector3).lerp(v[1], 0.5))
			var cell := Vector2i(floori(mid.x / DUG_CELL), floori(mid.z / DUG_CELL))
			var reach := ceili(SURVEY_NEAR / DUG_CELL)
			var seen := false
			for dx in range(-reach, reach + 1):
				for dz in range(-reach, reach + 1):
					var cc := cell + Vector2i(dx, dz)
					if dug_cells.has(cc) and Vector2((cc.x + 0.5) * DUG_CELL, (cc.y + 0.5) * DUG_CELL).distance_to(Vector2(mid.x, mid.z)) < SURVEY_NEAR + DUG_CELL * 0.7:
						seen = true
						break
				if seen:
					break
			if seen and int(v[3]) >= FIRST_ORE:
				_survey.append([Vector2(mid.x, mid.z), LAYERS[int(v[3])]["chip"]])
	return _survey
