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

## Each layer (HillGenerator's indices): its name, the pick tier it needs, XP a bite, the colour
## its chips and bits fly in, and how many of its voxels dug make a stone (0: none).
const LAYERS := [
	{"name": "Soil", "tier": 0, "xp": 1, "chip": Color(0.36, 0.27, 0.19), "stone": 0},
	{"name": "Sandstone", "tier": 0, "xp": 2, "chip": Color(0.74, 0.6, 0.42), "stone": 14},
	{"name": "Limestone", "tier": 1, "xp": 4, "chip": Color(0.72, 0.7, 0.64), "stone": 12},
	{"name": "Granite", "tier": 2, "xp": 6, "chip": Color(0.46, 0.46, 0.49), "stone": 10},
]
## Added to a layer's index round every bite: freshly dug ground (the shader draws it bare).
const FRESH := 4
## A bite's radius (m) with the tier a layer needs, and how much more each tier above it.
const BITE := 0.45
const TIER_BITE := 0.08
const DEFLECT_COLOR := Color("ff8a7a")

var terrain: VoxelTerrain
var _gen: Object  # main-thread copy of the generator, for heights and layers
var _tool: VoxelTool
var _viewer: VoxelViewer
var _player: Node3D
var _held := true  # the player waits in the air until the ground under the spawn has collision
var _stone_dug: Dictionary[int, int] = {}
var _gravel: Crumble.Gravel
var _aim: Decal
var _aim_frame := -100
var _bit_meshes: Array[Mesh] = []
var _bit_mats: Dictionary[int, Material] = {}
var _warmed := false
## For the player's feel (Player._impact_feel), tests and benches.
var last_impact := 1.0
var last_dig_usec := 0
var digs := 0
var stones_dropped := 0
var folder := ""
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
	SaveGame.register(&"voxel_hill", self)
	SaveGame.saving.connect(save_ground)


func _physics_process(_delta: float) -> void:
	if _held and _player and ground_ready(_player.global_position):
		_held = false
		_player.process_mode = Node.PROCESS_MODE_INHERIT


func _process(_delta: float) -> void:
	if _aim and _aim.visible and Engine.get_process_frames() - _aim_frame > 1:
		_aim.visible = false
	if not _warmed and not _held:
		_warmed = true
		_warm_up()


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
	var spheres := _bite_spheres(at, nrm, r, hash(_voxel(at)) ^ digs)
	var dug := _sample(spheres)
	for s in spheres:
		_tool.mode = VoxelTool.MODE_REMOVE
		_tool.channel = VoxelBuffer.CHANNEL_SDF
		_tool.do_sphere(Vector3(s.x, s.y, s.z) / VOXEL, s.w / VOXEL)
	_paint_fresh(spheres)
	digs += 1
	last_dig_usec = Time.get_ticks_usec() - t0
	SaveGame.mark_dirty()
	_dig_effects(info, r, layer, dug)
	return true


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
	HitFx.spawn(HIT_FX, self, at, info.normal, -info.away(), chip, Color(0, 0, 0, 0), 1.0, 0)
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
		Crumble.bit(self, m, xf, info.normal * randf_range(0.6, 1.2) + off, HIT_FX, chip, Color(0, 0, 0, 0), 0.4 if i < 2 else 0.0)
	_gravel.add(at + info.normal * 0.3, 3, chip.darkened(0.2))
	Sfx.play_at(HIT, at, randf_range(0.95, 1.05) * (1.12 if layer == 0 else 1.0 - layer * 0.04))
	last_impact = 0.8 if layer == 0 else 1.0 + layer * 0.1
	# stone: one for every so many voxels of rock dug out
	var dropped := 0
	for k: int in dug:
		var per: int = LAYERS[k]["stone"]
		if per <= 0:
			continue
		_stone_dug[k] = _stone_dug.get(k, 0) + dug[k]
		while _stone_dug[k] >= per:
			_stone_dug[k] -= per
			_drop(&"stone", at + info.normal * 0.25, info, dropped)
			dropped += 1
			stones_dropped += 1
	var gained := Skills.add_xp(&"mining", int(LAYERS[layer]["xp"]) + dropped)
	if gained > 0:
		PopupText.spawn(self, at + info.normal * 0.3 + Vector3.UP * 0.35, "+%d" % gained, Skills.color(&"mining"), 8)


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
	HitFx.spawn(HIT_FX, self, info.position, info.normal, -info.away(), LAYERS[layer_of(maxi(k, 0))]["chip"],
		Color(0, 0, 0, 0), 0.5, 6)
	PopupText.spawn(self, info.position + info.normal * 0.3 + Vector3.UP * 0.3, why, DEFLECT_COLOR)
	last_impact = 0.6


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
	HitFx.spawn(HIT_FX, spot, at, Vector3.BACK, Vector3.FORWARD, LAYERS[1]["chip"], Color(0, 0, 0, 0), 1.0, 6)
	for k in LAYERS.size():
		var m := MeshInstance3D.new()
		m.mesh = _bit_meshes[0]
		m.material_override = _bit_material(k)
		Crumble.bit(spot, m, Transform3D(Basis(), at + Vector3(randf_range(-0.4, 0.4), 0.3, 0)), Vector3.BACK, HIT_FX, LAYERS[k]["chip"])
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


# --- saving -------------------------------------------------------------------------------------

func to_dict() -> Dictionary:
	return {"digs": digs, "stone": _stone_dug.keys().map(func(k: int) -> Array: return [k, _stone_dug[k]])}


func from_dict(d: Dictionary) -> void:
	digs = int(d.get("digs", 0))
	_stone_dug.clear()
	for a: Array in d.get("stone", []):
		_stone_dug[int(a[0])] = int(a[1])
