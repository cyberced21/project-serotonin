class_name VoxelRock
extends Node3D
## The voxel spike (plans/voxel-spike.md): one outcrop of smooth voxel rock (Zylann's Voxel Tools,
## Transvoxel meshing) in the quarry, dug with the pickaxe. Throwaway: it shows how smooth voxels
## sit next to Terrain3D, how they feel to dig, and what they cost.
##
## The VoxelTerrain is scaled to VOXEL_SIZE (the module's voxels are 1 unit), limited to the
## outcrop's box, and kept loaded by its own VoxelViewer. The player's swing finds it through the
## terrain's collider (meta "voxel_rock") and calls dig(). Each dig is a sphere taken out of the
## SDF; copper drops from the cells the shader draws ore in (ore_at, the same hash). Digs are
## saved as a list of spheres and replayed on load.

const VOXEL_SIZE := 0.5
const SHADER := preload("res://shaders/voxel_rock.gdshader")
const GENERATOR := preload("res://scripts/voxel_spike/voxel_rock_generator.gd")
const PICKUP_SCENE := preload("res://scenes/pickup.tscn")
const HIT_FX := preload("res://scenes/fx/hit_fx.tscn")
const HIT_LAYERS := preload("res://audio/mining/pickaxe_hit.tres")
const CHIP_COLOR := Color(0.627, 0.651, 0.698)
const ORE_COLOR := Color(0.88, 0.54, 0.29)
## How big a bite one swing takes (m), and a stone pick's share of it per tier above.
const DIG_RADIUS := 0.55
const TIER_RADIUS := 0.08
## Matches voxel_rock.gdshader.
const ORE_CELL := 1.5
const ORE_CHANCE := 0.12
const ORE_RADIUS := 0.45
const XP_STONE := 2
const XP_ORE := 6

## The outcrop's half sizes along the wall, up, and into it (m); its middle, from this node.
@export var radii := Vector3(6.0, 5.0, 4.5)
@export var centre := Vector3(0.0, 0.8, 2.2)
@export var save_id := &"voxel_rock"

var terrain: VoxelTerrain
var viewer: VoxelViewer
var _tool: VoxelTool
var _digs: Array[Vector4] = []  # x, y, z (this node's space, m), radius (m)
var _pending: Array[Vector4] = []  # loaded before the blocks were there: dug once they are
var _taken_ore: Dictionary[Vector3i, bool] = {}
## The last dig's time on the main thread (do_sphere), in microseconds.
var last_dig_usec := 0


func _ready() -> void:
	var gen := GENERATOR.new()
	gen.voxel_size = VOXEL_SIZE
	gen.centre = centre
	gen.radii = radii
	gen.tangent = Vector3.RIGHT
	gen.out = Vector3.BACK
	terrain = VoxelTerrain.new()
	terrain.name = "VoxelTerrain"
	terrain.scale = Vector3.ONE * VOXEL_SIZE
	terrain.mesher = VoxelMesherTransvoxel.new()
	terrain.generator = gen
	terrain.generate_collisions = true
	terrain.collision_layer = 1
	terrain.collision_mask = 0
	var reach := radii + Vector3.ONE * 3.0
	var lo := Vector3i(((centre - reach) / VOXEL_SIZE).floor())
	var hi := Vector3i(((centre + reach) / VOXEL_SIZE).ceil())
	terrain.bounds = AABB(Vector3(lo), Vector3(hi - lo))
	terrain.max_view_distance = 128
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	var grain := NoiseTexture2D.new()
	grain.seamless = true
	grain.width = 256
	grain.height = 256
	grain.noise = FastNoiseLite.new()
	(grain.noise as FastNoiseLite).frequency = 0.04
	mat.set_shader_parameter("grain", grain)
	mat.set_shader_parameter("ore_cell", ORE_CELL)
	mat.set_shader_parameter("ore_chance", ORE_CHANCE)
	mat.set_shader_parameter("ore_radius", ORE_RADIUS)
	terrain.material_override = mat
	terrain.set_meta("voxel_rock", self)
	add_child(terrain)
	# its own viewer, so the whole outcrop is meshed and collides wherever the player is
	viewer = VoxelViewer.new()
	viewer.name = "Viewer"
	viewer.view_distance = 64
	viewer.position = centre
	add_child(viewer)
	_tool = terrain.get_voxel_tool()
	_tool.channel = VoxelBuffer.CHANNEL_SDF
	SaveGame.register(StringName("node:" + save_id), self)


func _process(_delta: float) -> void:
	if _pending.is_empty() or not _editable():
		return
	for d in _pending:
		_carve(d)
	_pending.clear()


func _editable() -> bool:
	return _tool.is_area_editable(AABB(terrain.bounds.position, terrain.bounds.size))


## Is the rock at `world` copper? (The cell hash voxel_rock.gdshader draws ore with.)
static func ore_cell_at(world: Vector3) -> Vector3i:
	var c := Vector3i((world / ORE_CELL).floor())
	if _hash01(c) >= ORE_CHANCE:
		return Vector3i.MAX
	var mid := (Vector3(c) + Vector3.ONE * 0.5) * ORE_CELL
	return c if world.distance_to(mid) / ORE_CELL < ORE_RADIUS else Vector3i.MAX


static func _hash01(c: Vector3i) -> float:
	const M := 0xFFFFFFFF
	var h := ((c.x & M) * 73856093 & M) ^ ((c.y & M) * 19349663 & M) ^ ((c.z & M) * 83492791 & M)
	h = ((h ^ (h >> 13)) * 1274126177) & M
	h = h ^ (h >> 16)
	return float(h & 65535) / 65535.0


## A pickaxe swing landed on the rock (Player._swing). Takes a sphere out where it struck; drops
## copper if that was ore. Always takes something: it's only stone.
func dig(info: HitInfo, tool_tier := 0) -> bool:
	var radius := DIG_RADIUS + TIER_RADIUS * tool_tier
	var at := to_local(info.position - info.normal * radius * 0.35)
	var d := Vector4(at.x, at.y, at.z, radius)
	var t := Time.get_ticks_usec()
	_carve(d)
	last_dig_usec = Time.get_ticks_usec() - t
	_digs.append(d)
	# what came out: any ore cell the bite reached into
	var xp := XP_STONE
	var ore_cell := ore_cell_at(info.position - info.normal * 0.1)
	if ore_cell != Vector3i.MAX and not _taken_ore.has(ore_cell):
		_taken_ore[ore_cell] = true
		xp += XP_ORE
		var p := PICKUP_SCENE.instantiate()
		p.item = &"ore"
		p.skill = &"mining"
		p.icon = Items.icon(p.item)
		get_parent().add_child(p)
		var vel := info.normal * randf_range(1.0, 2.0) + Vector3.UP * randf_range(2.5, 3.5)
		p.launch(info.position + info.normal * 0.3, vel, 0.05)
	HitFx.spawn(HIT_FX, get_parent(), info.position, info.normal, -info.away(), CHIP_COLOR,
		ORE_COLOR if xp > XP_STONE else Color(0, 0, 0, 0), 1.0)
	Sfx.play_at(HIT_LAYERS, info.position, randf_range(0.95, 1.05))
	var gained := Skills.add_xp(&"mining", xp)
	if gained > 0:
		PopupText.spawn(get_parent(), info.position + Vector3.UP * 0.4, "+%d" % gained, Skills.color(&"mining"), 8)
	return true


func _carve(d: Vector4) -> void:
	_tool.mode = VoxelTool.MODE_REMOVE
	var centre_v := terrain.to_local(to_global(Vector3(d.x, d.y, d.z)))  # (voxels)
	_tool.do_sphere(centre_v, d.w / VOXEL_SIZE)


func dig_count() -> int:
	return _digs.size()


# --- saving ---------------------------------------------------------------------------------------

func to_dict() -> Dictionary:
	return {"digs": _digs.map(func(d: Vector4) -> Array: return [d.x, d.y, d.z, d.w]),
		"ore": _taken_ore.keys().map(func(c: Vector3i) -> Array: return [c.x, c.y, c.z])}


func from_dict(dict: Dictionary) -> void:
	_digs.clear()
	_taken_ore.clear()
	for a: Array in dict.get("digs", []):
		_digs.append(Vector4(a[0], a[1], a[2], a[3]))
	for a: Array in dict.get("ore", []):
		_taken_ore[Vector3i(int(a[0]), int(a[1]), int(a[2]))] = true
	_pending = _digs.duplicate()
