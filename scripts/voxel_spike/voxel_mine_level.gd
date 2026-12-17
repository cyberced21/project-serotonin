extends MineLevel
## A mine level of smooth voxel rock (plans/voxel-spike.md, part 2), standing in for MineLevel:
## the same map (MineLayout), the same cells opening (Mine), the same frames, lamps and obstacles
## (MineLevel's dressing), but no box tunnels and no ore wall panels. The rock is one VoxelTerrain
## (Voxel Tools, Transvoxel), and you dig it anywhere with the pickaxe.
##
## How a swing feels (dig()): it takes a ragged bite where it lands (a sphere and a couple of
## smaller ones round it, bigger with a better pick); bits of rock pop out and fall, gravel
## settles, dust; the walls it leaves are fresh, paler stone. Ore is in the rock as voxels
## (VoxelMineGenerator): striking it rings and sparks, and every ORE_PER_DROP voxels of it dug out
## drop a piece. A vein your pick can't take stays standing as you dig the rock from round it.
## Keep working one spot and the rock cracks: every few bites there a slab comes away. Dig far
## enough into a hidden cell and the rest of it gives way: it opens (Mine.on_broke_through).
## Solid rock (the map's '#') only lets you so far in.
##
## Saved: every bite (spheres, level space) and how much of each ore is dug toward the next piece;
## the cells come from Mine. Loading makes the rock again and replays the bites.

const VOXEL := 0.5
const GENERATOR := preload("res://scripts/voxel_spike/voxel_mine_generator.gd")
const SHADER := preload("res://shaders/voxel_mine.gdshader")
const PALETTE := preload("res://art/palette.png")
const HIT_FX := preload("res://scenes/fx/hit_fx.tscn")
const HIT := preload("res://audio/mining/pickaxe_hit.tres")
const CRACK := preload("res://audio/mining/crack_tip.tres")
const SLAB := preload("res://audio/mining/slab.tres")
const SPLIT := preload("res://audio/mining/split.tres")
const DEBRIS := preload("res://audio/mining/debris_stone.tres")
const DEFLECT := preload("res://audio/stone_hit.tres")
const PICKUP_SCENE := preload("res://scenes/pickup.tscn")

## The index painted round a bite: fresh rock (voxel_mine.gdshader).
const FRESH := 8
## A bite's radius (m) with a stone pick, and how much more each tier above the rock's.
const BITE := 0.42
const TIER_BITE := 0.07
## How far into solid rock (the map's '#') you can dig, and the floor's limit (m).
const SEAM_DEPTH := 1.1
const FLOOR_DEPTH := -0.7
## How far into a hidden cell's rock you dig before the rest of it gives way (m).
const BREAK_DEPTH := 1.6
## Ore voxels dug out per piece dropped.
const ORE_PER_DROP := 3
## Bites on one spot (a metre's cell) before a slab comes away: from x to y, by the spot.
const SLAB_AFTER := Vector2i(4, 7)
const SLAB_RADIUS := 0.75
const XP_STONE := 2
const DEFLECT_COLOR := Color("ff8a7a")
const UNDER_COLOR := Color("ffc27a")

var terrain: VoxelTerrain
var _viewer: VoxelViewer
var _tool: VoxelTool
## Main-thread copy of the generator, for the shape of a cell as it gives way.
var _shape: Object
var _carved: Dictionary[Vector2i, bool] = {}
var _bites: Array[Vector4] = []
var _pending_bites: Array[Vector4] = []
var _pending_cells: Array[Vector2i] = []
var _ore_dug: Dictionary[int, int] = {}
var _stress: Dictionary[Vector3i, int] = {}
var _breaking: Dictionary[Vector2i, bool] = {}
var _gravel: Crumble.Gravel
var _aim: Decal
var _aim_frame := -100
var _bit_meshes: Array[Mesh] = []
var _bit_mats: Dictionary[int, Material] = {}
## Each ore's own hit and crack sounds (loaded with the level, not mid-swing).
var _ore_sounds: Dictionary[int, Array] = {}
var _warmed := false
## For the player's feel (Player._impact_feel) and the bench.
var last_impact := 1.0
var last_dig_usec := 0
var digs := 0
## Chips and dust in this level's rock colour.
var CHIP := Color(0.45, 0.43, 0.42)


func _ready() -> void:
	super()
	_gravel = Crumble.Gravel.new()
	add_child(_gravel)
	_make_bits()
	_make_aim()
	CHIP = _swatch(MineLayout.LEVELS[n]["rock"]).darkened(0.1)
	for k in OreWall.ORES.size():
		if k == 0:
			continue
		var pair := []
		for what in ["pickaxe_hit", "crack_tip"]:
			var path := "res://audio/mining/%s/%s.tres" % [String(OreWall.ORES[k]["item"]), what]
			pair.append(load(path) if ResourceLoader.exists(path) else null)
		_ore_sounds[k] = pair
	SaveGame.register(StringName("mine_voxel%d" % n), self)


func _process(_delta: float) -> void:
	if _aim and _aim.visible and Engine.get_process_frames() - _aim_frame > 1:
		_aim.visible = false
	if not _warmed and terrain and mine.get("here") == n:
		_warmed = true
		_warm_up()
	if terrain == null or (_pending_bites.is_empty() and _pending_cells.is_empty()):
		return
	if not _tool.is_area_editable(terrain.bounds):
		return
	for c in _pending_cells:
		_carve_cell_now(c)
	_pending_cells.clear()
	for b in _pending_bites:
		_remove(b)
	_pending_bites.clear()


# --- the rock -----------------------------------------------------------------------------------

## As MineLevel.refresh, but the rock stays: cells opened since it was made are dug out of it.
func refresh() -> void:
	if _dress:
		_dress.free()
	_dress = Node3D.new()
	_dress.name = "Dressing"
	add_child(_dress)
	var closed := false
	for c in _carved:
		closed = closed or not mine.is_open(n, c)
	if terrain == null or closed:  # first, or a world loaded over this one: start again
		_build()
	for c in MineLayout.cells(n):
		if mine.is_open(n, c) and not _carved.has(c):
			_carved[c] = true
			if not _breaking.has(c):
				_pending_cells.append(c)
	_dress_cells()


func _build() -> void:
	if terrain:
		terrain.free()
		_viewer.free()
	var gen: Object = GENERATOR.new()
	_shape = GENERATOR.new()
	for g: Object in [gen, _shape]:
		g.call("setup", 4100 + n * 17)
		g.set("voxel_size", VOXEL)
		g.set("level", n)
		g.set("ore_kinds", _ore_kinds())
	_carved.clear()
	var open: Dictionary[Vector2i, String] = {}
	for c in MineLayout.cells(n):
		if mine.is_open(n, c):
			open[c] = kind(c)
			_carved[c] = true
	gen.set("open", open)
	_shape.set("open", open.duplicate())
	terrain = VoxelTerrain.new()
	terrain.name = "VoxelRock"
	terrain.scale = Vector3.ONE * VOXEL
	var mesher := VoxelMesherTransvoxel.new()
	mesher.texturing_mode = VoxelMesherTransvoxel.TEXTURES_SINGLE_S4
	mesher.textures_ignore_air_voxels = true
	terrain.mesher = mesher
	var format := VoxelFormat.new()
	format.indices_depth = VoxelBuffer.DEPTH_8_BIT
	terrain.format = format
	terrain.generator = gen
	terrain.generate_collisions = true
	terrain.collision_layer = 1
	terrain.collision_mask = 0
	var size := MineLayout.size(n)
	var lo := Vector3(-CELL * 0.75, -2.0, -CELL * 0.75)
	var hi := Vector3(size.x * CELL + CELL * 0.75, HEIGHT + SHAFT_HEIGHT + 1.5, size.y * CELL + CELL * 0.75)
	terrain.bounds = AABB((lo / VOXEL).floor(), ((hi - lo) / VOXEL).ceil())
	terrain.max_view_distance = 256
	terrain.material_override = _material()
	terrain.set_meta("voxel_rock", self)
	add_child(terrain)
	_tool = terrain.get_voxel_tool()
	_viewer = VoxelViewer.new()
	_viewer.name = "Viewer"
	_viewer.view_distance = 160
	_viewer.position = Vector3(size.x * CELL / 2, HEIGHT / 2, size.y * CELL / 2)
	add_child(_viewer)
	_pending_bites = _bites.duplicate()
	_pending_cells.clear()


func _material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("palette", PALETTE)
	mat.set_shader_parameter("rock_uv", MineLayout.LEVELS[n]["rock"])
	mat.set_shader_parameter("floor_uv", FLOOR_UV)
	var uvs := PackedVector2Array()
	for o: Dictionary in OreWall.ORES:
		uvs.append(o.get("uv", Vector2.ZERO))
	mat.set_shader_parameter("ore_uv", uvs)
	mat.set_shader_parameter("floor_y", Mine.LEVEL_Y[n])
	return mat


## The ores this level's veins run to: its richness row and the next (as a seam's).
func _ore_kinds() -> Array[int]:
	var r := int(MineLayout.LEVELS[n]["richness"])
	var kinds: Array[int] = []
	for k: int in OreWall.RICHNESS[r] + OreWall.RICHNESS[mini(r + 1, OreWall.RICHNESS.size() - 1)]:
		kinds.append(k)
	return kinds


func _voxel(p: Vector3) -> Vector3i:
	return Vector3i((p / VOXEL).round())


## What the rock is at `p` (level space): -1 air, else its index (0 rock, an ore, FRESH).
func material_at(p: Vector3) -> int:
	var v := _voxel(p)
	_tool.channel = VoxelBuffer.CHANNEL_SDF
	if _tool.get_voxel_f(v) > 0.0:
		return -1
	_tool.channel = VoxelBuffer.CHANNEL_INDICES
	return _tool.get_voxel(v)


static func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))


func _diggable_cell(c: Vector2i) -> bool:
	return MineLayout.is_cell(n, c) and kind(c) != "#"


## Why you can't dig at `p` (level space), or "".
func _too_hard(p: Vector3) -> String:
	if p.y < FLOOR_DEPTH:
		return "Bedrock"
	var c := cell_of(p)
	if _diggable_cell(c):
		return ""
	var near := 1e9
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var nb := c + Vector2i(dx, dz)
			if not _diggable_cell(nb):
				continue
			var lo := Vector2(nb.x, nb.y) * CELL
			var q := Vector2(p.x, p.z).clamp(lo, lo + Vector2.ONE * CELL)
			near = minf(near, q.distance_to(Vector2(p.x, p.z)))
	return "" if near <= SEAM_DEPTH else "Solid rock"


# --- digging ------------------------------------------------------------------------------------

## A pickaxe swing landed (Player._swing). False: it rang off (solid rock, or ore your pick or
## skill isn't up to), and nothing came away.
func dig(info: HitInfo) -> bool:
	var t0 := Time.get_ticks_usec()
	var at := to_local(info.position)
	var nrm := info.normal.normalized()
	var inside := at - nrm * 0.2
	var why := _too_hard(inside)
	var struck := material_at(inside)
	if why == "" and struck > 0 and struck < FRESH:
		why = _ore_gate(struck)
	if why != "":
		_deflect(info, why)
		last_dig_usec = Time.get_ticks_usec() - t0
		return false
	var above := Tools.tiers_above(&"pickaxe", int(MineLayout.LEVELS[n]["stone_tier"]))
	var r := BITE + TIER_BITE * above
	var spheres := _bite_spheres(at, nrm, r, hash(_voxel(at)) ^ digs)
	# working one spot cracks it: a slab comes away
	var spot := Vector3i(inside.floor())
	_stress[spot] = _stress.get(spot, 0) + 1
	var slab := _stress[spot] >= SLAB_AFTER.x + absi(hash(spot)) % (SLAB_AFTER.y - SLAB_AFTER.x + 1)
	if slab:
		_stress.erase(spot)
		spheres.append(Vector4(inside.x - nrm.x * 0.3, inside.y - nrm.y * 0.3, inside.z - nrm.z * 0.3, SLAB_RADIUS + TIER_BITE * above))
	var got := _sample(spheres)  # what comes out: {index: voxels}, and the ore that stays
	for s in spheres:
		_remove(s)
		_bites.append(s)
	for v: Vector3i in got["stays"]:
		_tool.mode = VoxelTool.MODE_ADD
		_tool.channel = VoxelBuffer.CHANNEL_SDF
		_tool.do_sphere(Vector3(v), 0.75)  # (it stands proud of the rock dug round it)
	_paint_fresh(spheres)
	digs += 1
	last_dig_usec = Time.get_ticks_usec() - t0
	SaveGame.mark_dirty()
	_dig_effects(info, at, nrm, r, struck, got["dug"], slab, spheres)
	var c := cell_of(inside)
	if _diggable_cell(c) and not mine.is_open(n, c) and not _breaking.has(c):
		var lo := Vector2(c.x, c.y) * CELL
		var depth := minf(minf(inside.x - lo.x, lo.x + CELL - inside.x), minf(inside.z - lo.y, lo.y + CELL - inside.z))
		if depth >= BREAK_DEPTH:
			_break_through(c, info.position, nrm)
	return true


## Why ore of kind `k` rings off your pick, or "".
func _ore_gate(k: int) -> String:
	var ore: Dictionary = OreWall.ORES[k]
	if not Tools.can_work(&"pickaxe", ore["tier"]):
		return "Needs %s" % Tools.display_name(&"pickaxe", ore["tier"])
	if Skills.level(&"mining") < int(ore["level"]):
		return "%s %d" % [Skills.display_name(&"mining"), ore["level"]]
	return ""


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


func _remove(s: Vector4) -> void:
	_tool.mode = VoxelTool.MODE_REMOVE
	_tool.channel = VoxelBuffer.CHANNEL_SDF
	_tool.do_sphere(Vector3(s.x, s.y, s.z) / VOXEL, s.w / VOXEL)


## The solid voxels inside the spheres: how many of each index ({"dug": {index: count}}) and
## the ore ones your pick can't take ({"stays": [voxel]}, left standing).
func _sample(spheres: Array[Vector4]) -> Dictionary:
	var dug: Dictionary[int, int] = {}
	var stays: Array[Vector3i] = []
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
					var k := _tool.get_voxel(v)
					if k > 0 and k < FRESH and _ore_gate(k) != "":
						stays.append(v)
						continue
					dug[k] = dug.get(k, 0) + 1
	return {"dug": dug, "stays": stays}


## The rock round the bite turns fresh (paler, clean), so what you've dug shows.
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
				if Vector3(v).distance_to(c) <= rv and _tool.get_voxel(v) == 0:
					_tool.set_voxel(v, FRESH)


# --- how it feels -------------------------------------------------------------------------------

func _dig_effects(info: HitInfo, at: Vector3, nrm: Vector3, r: float, struck: int, dug: Dictionary, slab: bool,
		spheres: Array[Vector4]) -> void:
	var rock_voxels := 0
	var ore_voxels := 0
	var ore_kind := 0
	for k: int in dug:
		if k > 0 and k < FRESH:
			ore_voxels += dug[k]
			ore_kind = k
			_ore_dug[k] = _ore_dug.get(k, 0) + dug[k]
		else:
			rock_voxels += dug[k]
	var on_ore := struck > 0 and struck < FRESH
	var tint: Color = OreWall.ORES[ore_kind]["color"] if ore_kind > 0 else Color(0, 0, 0, 0)
	var world_at := info.position
	# chips and dust where it struck; sparks off ore
	HitFx.spawn(HIT_FX, self, world_at, info.normal, -info.away(), CHIP, tint, 1.0 + (0.6 if slab else 0.0),
		4 if on_ore else 0)
	# bits of what came out pop and fall; gravel at the foot
	var bits := clampi((rock_voxels + ore_voxels) / 2, 2, 6) + (3 if slab else 0)
	for i in bits:
		var k := ore_kind if i < ore_voxels and ore_kind > 0 else (FRESH if i % 2 == 0 else 0)
		var off := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * r * 0.5
		var m := MeshInstance3D.new()
		m.mesh = _bit_meshes.pick_random()
		m.material_override = _bit_material(k)
		var s := randf_range(0.7, 1.3) * (1.4 if slab and i < 3 else 1.0)
		var xf := Transform3D(Basis.from_euler(Vector3(randf(), randf(), randf()) * TAU).scaled(Vector3.ONE * s),
			world_at + info.normal * 0.12 + off)
		Crumble.bit(self, m, xf, info.normal * randf_range(0.6, 1.2) + off, HIT_FX, CHIP, tint, 0.4 if i < 2 else 0.0,
			[], k > 0 and k < FRESH)
	_gravel.add(world_at + info.normal * 0.3, 3 + (4 if slab else 0), CHIP.darkened(0.2))
	# the sound: ore rings; a slab comes away with a crack and a slump
	var pitch := randf_range(0.95, 1.05)
	var hit_layers: SoundLayers = HIT
	if on_ore and _ore_sounds.has(struck) and _ore_sounds[struck][0]:
		hit_layers = _ore_sounds[struck][0]
	Sfx.play_at(hit_layers, world_at, pitch)
	last_impact = 1.0
	if slab:
		Sfx.play_at(SLAB, world_at, randf_range(0.92, 1.02), 1.0)
		Juice.shake(0.12)
		PopupText.spawn(self, world_at + Vector3.UP * 0.5, "Crack!", Color(0.95, 0.9, 0.8), 9)
		last_impact = 1.5
		var big := MeshInstance3D.new()
		big.mesh = _bit_meshes[0]
		big.material_override = _bit_material(FRESH)
		var c := spheres[-1]
		Crumble.slump(self, big, Transform3D(Basis.from_scale(Vector3.ONE * 4.0), global_transform * Vector3(c.x, c.y, c.z) + info.normal * 0.35),
			info.normal, HIT_FX, CHIP, tint)
	# ore: a piece for every ORE_PER_DROP voxels of it dug out
	var xp := XP_STONE
	var dropped := 0
	for k: int in _ore_dug.keys():
		while _ore_dug[k] >= ORE_PER_DROP:
			_ore_dug[k] -= ORE_PER_DROP
			_drop_ore(k, world_at + info.normal * 0.25, info, dropped)
			xp += int(OreWall.ORES[k]["xp"])
			dropped += 1
	if dropped > 0:
		var crack: Resource = _ore_sounds.get(ore_kind, [null, null])[1]
		Sfx.play_at(crack if crack else CRACK, world_at, randf_range(0.97, 1.05), 2.0)
		HitFx.star(self, world_at + info.normal * 0.2, tint if tint.a > 0.0 else Color.WHITE, 0.5)
		last_impact = maxf(last_impact, 1.3)
	var gained := Skills.add_xp(&"mining", xp)
	if gained > 0:
		PopupText.spawn(self, world_at + info.normal * 0.3 + Vector3.UP * 0.35, "+%d" % gained, Skills.color(&"mining"),
			10 if dropped > 0 else 8)


func _drop_ore(k: int, at: Vector3, info: HitInfo, i: int) -> void:
	var p := PICKUP_SCENE.instantiate()
	p.item = OreWall.ORES[k]["item"]
	p.skill = &"mining"
	p.icon = Items.icon(p.item)
	add_child(p)
	var toward := -info.away()
	var vel := toward * randf_range(1.0, 2.0) + Vector3.UP * randf_range(2.5, 3.5) \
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
	HitFx.spawn(HIT_FX, self, info.position, info.normal, -info.away(), CHIP, Color(0, 0, 0, 0), 0.5, 6)
	var col := UNDER_COLOR if why.begins_with(Skills.display_name(&"mining")) else DEFLECT_COLOR
	PopupText.spawn(self, info.position + info.normal * 0.3 + Vector3.UP * 0.3, why, col)
	last_impact = 0.6


## The crosshair's on the rock (Player._update_target): a soft ring where the pick will land,
## the size of its bite; warm on ore, red where it won't bite.
func aim_at(point: Vector3, normal: Vector3) -> void:
	_aim_frame = Engine.get_process_frames()
	var inside := to_local(point) - normal * 0.2
	var why := _too_hard(inside)
	var k := material_at(inside)
	if why == "" and k > 0 and k < FRESH:
		why = _ore_gate(k)
	var r := BITE + TIER_BITE * Tools.tiers_above(&"pickaxe", int(MineLayout.LEVELS[n]["stone_tier"]))
	_aim.visible = true
	_aim.size = Vector3(r * 2.6, 0.6, r * 2.6)
	_aim.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, normal.normalized())), point)
	_aim.modulate = Color(1.0, 0.45, 0.4, 0.55) if why != "" else (Color(1.0, 0.8, 0.45, 0.6) if k > 0 and k < FRESH else Color(1, 1, 1, 0.32))


## What the hover label says for the rock under the crosshair ("" for nothing).
func aim_text(point: Vector3, normal: Vector3) -> String:
	var inside := to_local(point) - normal * 0.2
	var why := _too_hard(inside)
	var k := material_at(inside)
	if why == "" and k > 0 and k < FRESH:
		why = _ore_gate(k)
	return why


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
	_aim.texture_albedo = tex
	_aim.upper_fade = 0.3
	_aim.lower_fade = 0.3
	_aim.cull_mask = 1
	_aim.visible = false
	add_child(_aim)


func _make_bits() -> void:
	for v in 5:  # a few low lumps, each knocked about differently
		var sphere := SphereMesh.new()
		sphere.radius = 0.07
		sphere.height = 0.12
		sphere.radial_segments = 5
		sphere.rings = 3
		var st := SurfaceTool.new()
		st.create_from(sphere, 0)
		var arrays := st.commit_to_arrays()
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var rng := RandomNumberGenerator.new()
		rng.seed = 77 + v
		var moved: Dictionary[Vector3, Vector3] = {}  # (seam vertices move together)
		for i in verts.size():
			var key := verts[i].snapped(Vector3.ONE * 0.001)
			if not moved.has(key):
				moved[key] = verts[i] * rng.randf_range(0.7, 1.3)
			verts[i] = moved[key]
		var st2 := SurfaceTool.new()
		st2.begin(Mesh.PRIMITIVE_TRIANGLES)
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i in idx:
			st2.add_vertex(verts[i])
		st2.generate_normals()
		_bit_meshes.append(st2.commit())


func _bit_material(k: int) -> Material:
	if _bit_mats.has(k):
		return _bit_mats[k]
	var m := StandardMaterial3D.new()
	var rock := _swatch(MineLayout.LEVELS[n]["rock"])
	m.albedo_color = rock * (0.75 if k == FRESH else 0.6)  # (as dark as the lit rock reads)
	if k > 0 and k < FRESH:
		var uv: Vector2 = OreWall.ORES[k]["uv"]
		m.albedo_color = _swatch(uv)
		m.metallic = 0.4
		m.roughness = 0.45
	else:
		m.roughness = 1.0
	_bit_mats[k] = m
	return m


static var _palette: Image


## A palette swatch's colour (art/palette.png at `uv`).
static func _swatch(uv: Vector2) -> Color:
	if _palette == null:
		_palette = PALETTE.get_image()
		if _palette.is_compressed():
			_palette.decompress()
	return _palette.get_pixelv(Vector2i(uv * Vector2(_palette.get_size())))


## Down here for the first time: draw every effect a swing can make once, out of sight, so the
## renderer builds their shaders now and not on your first hit, slab or ore (each new one used to
## cost a 30–40 ms frame). A tiny viewport with the main one's settings looks at them in the
## empty space under the level for a few frames, then it all goes.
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
	var size := MineLayout.size(n)
	spot.position = Vector3(size.x * CELL / 2, -6.0, size.y * CELL / 2)
	var cam := Camera3D.new()
	vp.add_child(cam)
	add_child(vp)
	cam.global_transform = Transform3D(Basis(), spot.global_position + Vector3(0, 0.3, 2.0)).looking_at(spot.global_position)
	cam.current = true
	var at := spot.global_position
	HitFx.spawn(HIT_FX, spot, at, Vector3.BACK, Vector3.FORWARD, CHIP, Color(0, 0, 0, 0), 2.0, 4)
	HitFx.spawn(HIT_FX, spot, at, Vector3.BACK, Vector3.FORWARD, CHIP, OreWall.ORES[_ore_kinds()[0]]["color"], 1.0, 4)
	HitFx.star(spot, at, Color.WHITE, 0.5)
	var keys: Array[int] = [0, FRESH]
	keys.append_array(_ore_kinds())
	for k in keys:
		var m := MeshInstance3D.new()
		m.mesh = _bit_meshes[0]
		m.material_override = _bit_material(k)
		Crumble.bit(spot, m, Transform3D(Basis(), at + Vector3(randf_range(-0.4, 0.4), 0.3, 0)), Vector3.BACK, HIT_FX, CHIP)
	var big := MeshInstance3D.new()
	big.mesh = _bit_meshes[0]
	big.material_override = _bit_material(FRESH)
	Crumble.slump(spot, big, Transform3D(Basis.from_scale(Vector3.ONE * 4.0), at), Vector3.BACK, HIT_FX, CHIP)
	_gravel.add(at, 2, CHIP)
	PopupText.spawn(spot, at + Vector3.UP * 0.4, "+0123456789 Crack! Broke through!", Color.WHITE, 9)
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


# --- breaking through ---------------------------------------------------------------------------

## Dug far enough into hidden cell `c`: the rest of it gives way in a few heaves, toward you from
## where you broke in, with dust, falling rock and a rumble; then it's open (Mine).
func _break_through(c: Vector2i, from: Vector3, nrm: Vector3) -> void:
	_breaking[c] = true
	PopupText.spawn(self, from + nrm * 0.4 + Vector3.UP * 0.4, "Broke through!", Color(1.0, 0.85, 0.55), 13)
	var fall := AudioStreamPlayer3D.new()
	fall.stream = ROCKFALL.pick_random()
	fall.bus = &"Effects"
	fall.volume_db = -4.0
	add_child(fall)
	fall.global_position = from
	fall.play()
	fall.finished.connect(fall.queue_free)
	Juice.shake(0.35)
	last_impact = 2.0
	var voxels: Array = await _cell_voxels(c, true)
	if not is_inside_tree():
		return
	# toward you from where you broke in, in heaves: split by distance (a native sort of the
	# distances; sort_custom with a lambda over ~3500 voxels was a 25 ms frame)
	var start := to_local(from) / VOXEL
	var dist := PackedFloat32Array()
	dist.resize(voxels.size())
	for i in voxels.size():
		dist[i] = Vector3(voxels[i][0]).distance_squared_to(start)
	var sorted := dist.duplicate()
	sorted.sort()
	var waves := 4
	var parts: Array[Array] = []
	var cuts := PackedFloat32Array()
	for w in waves:
		parts.append([])
		cuts.append(sorted[mini(sorted.size() - 1, sorted.size() * (w + 1) / waves)] if not sorted.is_empty() else 0.0)
	for i in voxels.size():
		var w := 0
		while w < waves - 1 and dist[i] > cuts[w]:
			w += 1
		parts[w].append(voxels[i])
	for w in waves:
		var part := parts[w]
		_apply(part)
		var mid := global_transform * (Vector3(part[part.size() / 2][0]) * VOXEL) if not part.is_empty() else from
		for i in 3:
			var at := mid + Vector3(randf_range(-1.2, 1.2), randf_range(0.5, 2.5), randf_range(-1.2, 1.2))
			HitFx.spawn(HIT_FX, self, at, Vector3.UP, nrm, CHIP, Color(0, 0, 0, 0), 2.0)
			var m := MeshInstance3D.new()
			m.mesh = _bit_meshes.pick_random()
			m.material_override = _bit_material(0)
			Crumble.bit(self, m, Transform3D(Basis.from_scale(Vector3.ONE * randf_range(1.2, 2.2)), at), -nrm, HIT_FX, CHIP)
		_gravel.add(mid, 5, CHIP.darkened(0.25))
		Sfx.play_debris(DEBRIS, mid, 1.0)
		await get_tree().create_timer(0.11).timeout
		if not is_inside_tree():
			return
	_shape.get("open")[c] = kind(c)
	_carved[c] = true  # (already dug out: refresh() mustn't work its shape out again, a 30 ms frame)
	_breaking.erase(c)
	mine.on_broke_through(n, c, from)
	opened_cell.emit(c)


## The voxels of cell `c` that its tunnel shape opens: [voxel, the SDF it opens to].
## (`spread`: a few rows a frame, so a break-through never hitches.)
func _cell_voxels(c: Vector2i, spread := false) -> Array:
	var open: Dictionary = _shape.get("open")
	open[c] = kind(c)
	var lo := Vector3(c.x * CELL - 1.6, -1.0, c.y * CELL - 1.6)
	var hi := Vector3((c.x + 1) * CELL + 1.6, HEIGHT + 1.5, (c.y + 1) * CELL + 1.6)
	var out := []
	_tool.channel = VoxelBuffer.CHANNEL_SDF
	for z in range(floori(lo.z / VOXEL), ceili(hi.z / VOXEL) + 1):
		if spread:
			await get_tree().process_frame
			_tool.channel = VoxelBuffer.CHANNEL_SDF
		for y in range(floori(lo.y / VOXEL), ceili(hi.y / VOXEL) + 1):
			for x in range(floori(lo.x / VOXEL), ceili(hi.x / VOXEL) + 1):
				var v := Vector3i(x, y, z)
				var want: float = _shape.call("rock", Vector3(v) * VOXEL) / VOXEL
				if want > _tool.get_voxel_f(v):
					out.append([v, want])
	return out


func _apply(part: Array) -> void:
	_tool.channel = VoxelBuffer.CHANNEL_SDF
	for e: Array in part:
		_tool.set_voxel_f(e[0], e[1])


## A cell opened some other way (a save, a test): dug out at once, no show.
func _carve_cell_now(c: Vector2i) -> void:
	var voxels: Array = await _cell_voxels(c)  # (not spread: it doesn't wait)
	_apply(voxels)


# --- saving -------------------------------------------------------------------------------------

func to_dict() -> Dictionary:
	return {"bites": _bites.map(func(b: Vector4) -> Array: return [snappedf(b.x, 0.001), snappedf(b.y, 0.001), snappedf(b.z, 0.001), snappedf(b.w, 0.001)]),
		"ore": _ore_dug.keys().map(func(k: int) -> Array: return [k, _ore_dug[k]])}


func from_dict(d: Dictionary) -> void:
	_bites.clear()
	for a: Array in d.get("bites", []):
		_bites.append(Vector4(a[0], a[1], a[2], a[3]))
	_ore_dug.clear()
	for a: Array in d.get("ore", []):
		_ore_dug[int(a[0])] = int(a[1])
	_stress.clear()
	_breaking.clear()
	if mine and is_inside_tree():
		_build()
		mine.call("_refresh", n)  # (the mine adds its own spots: the shaft, the lift)
