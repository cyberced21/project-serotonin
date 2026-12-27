class_name VeiledHollow
extends Node3D
## The Veiled Hollow (plans/frostveil.md): a natural ore cave behind Frostveil Falls, three
## chambers in a row inside Frostpeak's flank, built from its layout entry (`spec`, the layout's
## terrain shape of type "cave"; the bake sets it). You walk along the wet ledge at the foot of the
## cliff, behind the falling water, and in through the mouth (the generator cuts the terrain's wall
## away there: the mouth's `hole`).
##   - its rock: HollowShell's mesh, baked (SHELL), and the frame round the mouth
##   - the Curtain (any pick), the Melt Hall (a copper pick) and the Frost Vault (an iron pick),
##     each with ore rocks on the floor (every other one Frost-touched) and ore seams in the walls
##     that grow back, gated by frozen rock plugs: the mine's dig faces (OreWall), harder each
##     time, opening for good once they give way (saved)
##   - pockets off the chambers, each with a trophy lying in it (taken: saved)
##   - icy blue light, icicles, still pools; the "hollow" biome's mood inside (Biome.biome_at)
## It's off the world map until you've been in (Biome.discovered: map_labels()).
## The spec, all in world metres:
##   mouth:   {x (where the rock stops: the cliff), z, hole: [[x, z]...] (terrain vertices cut away),
##             ledge: {min: [x, z], max: [x, z], top}}
##   rooms:   [{id, name, at, radii, height, floor, richness, rocks: [copper|coal|iron|gold|crystal...],
##             seams: [degrees round it], pool?: [x, z, radius]}]
##   tunnels: [{from, to, width, height, floor: [at from, at to], plug?: {stone_tier, richness},
##             pocket?: trophy kind}]

## How far down the ledge at the mouth goes under its top (m).
const LEDGE_DEEP := 1.24
## The baked shell, per cave: <id>_shell.res (its mesh) and <id>_shell_shape.res (its collision).
const SHELL := "res://models/frostveil/%s_shell%s.res"


## Cave `id`'s baked shell file (`part` "" its mesh, "_shape" its collision): beside the rock kit in
## Hearthvale (SHELL), in the map's own folder on another map (its cave stands somewhere else).
static func shell_file(id: String, part: String) -> String:
	if Maps.current() == Maps.DEFAULT:
		return SHELL % [id, part]
	return Maps.path("baked").get_base_dir().path_join("%s_shell%s.res" % [id, part])
const PANEL_SCENE := preload("res://scenes/ore_wall.tscn")
const ROCKS := {&"copper": "res://scenes/rock.tscn", &"coal": "res://scenes/coal_rock.tscn",
	&"iron": "res://scenes/iron_rock.tscn", &"gold": "res://scenes/gold_rock.tscn", &"crystal": "res://scenes/crystal_rock.tscn"}
const THEME := preload("res://data/themes/frostpeak.tres")
const RARE := preload("res://data/themes/rare/frosted.tres")
const GRANITE := preload("res://models/frostveil/cliff_a_namaqualand_cliff_01_diff_2k.jpg")
const GRANITE_NORMAL := preload("res://models/frostveil/cliff_a_namaqualand_cliff_01_nor_gl_2k.jpg")
const ROCKFALL: Array[AudioStream] = [preload("res://audio/mine/rockfall_1.wav"), preload("res://audio/mine/rockfall_2.wav")]
## Layers a plug gives way after (as the old mine's dig faces did), how far into a seam
## you can dig, and how long a spent seam takes to grow back (s).
const GIVE_WAY := 2
const SEAM_LAYERS := 4
const SEAM_REGROW := 900.0
const ICE := Color(0.6, 0.8, 1.0)
const DAYLIGHT := Color(0.78, 0.9, 1.0)

@export var spec := {}

## Per plug, in the spec's tunnel order: dug through.
var open: Array[bool] = []
## Per pocket: its trophy taken.
var taken: Array[bool] = []
var _rooms: Array[Dictionary] = []
var _tunnels: Array[Dictionary] = []
var _plugs: Dictionary[int, OreWall] = {}  # tunnel index -> its plug, while it holds
var _finds: Dictionary[int, TrophyFind] = {}

static var _live: VeiledHollow
static var _material: StandardMaterial3D
static var _ice: StandardMaterial3D


func _ready() -> void:
	_live = self
	add_to_group("veiled_hollow")
	for r in spec.get("rooms", []):
		_rooms.append(room_of(r))
	for t in spec.get("tunnels", []):
		_tunnels.append(tunnel_of(t))
	for t in _tunnels:
		if t["pocket"] != &"":
			_rooms.append(pocket_room(t))
	open.resize(_tunnels.size())
	taken.resize(_tunnels.size())
	_build_rock()
	_build_mouth()
	_dress()
	_place_rocks()
	_place_seams()
	SaveGame.register(&"veiled_hollow", self)
	_refresh()


func _exit_tree() -> void:
	if _live == self:
		_live = null


# --- the shape, shared with HollowShell and the questions below -----------------------------------

static func room_of(r: Dictionary) -> Dictionary:
	var pool := Vector3.ZERO
	if r.has("pool"):
		pool = Vector3(float(r["pool"][0]), float(r["pool"][1]), float(r["pool"][2]))
	return {"id": String(r.get("id", "")), "name": String(r.get("name", "")), "c": _v2(r["at"]),
		"radii": _v2(r["radii"]), "height": float(r.get("height", 5.0)), "floor": float(r.get("floor", 0.0)),
		"pool": pool, "spec": r}


static func tunnel_of(t: Dictionary) -> Dictionary:
	var f: Array = t.get("floor", [0.0, 0.0])
	return {"a": _v2(t["from"]), "b": _v2(t["to"]), "half": float(t.get("width", 3.0)) / 2.0,
		"height": float(t.get("height", 3.5)), "floor": Vector2(float(f[0]), float(f[1])),
		"square": t.has("plug"), "plug": t.get("plug", {}), "pocket": StringName(t.get("pocket", ""))}


## A pocket's little room, just past its tunnel's far end.
static func pocket_room(t: Dictionary) -> Dictionary:
	var d: Vector2 = (t["b"] - t["a"]).normalized()
	return {"id": "pocket", "name": "", "c": t["b"] + d * 1.1, "radii": Vector2(1.8, 1.8), "height": 2.8,
		"floor": t["floor"].y, "pool": Vector3.ZERO, "spec": {}}


## How far `w` is from tunnel t's middle line, and how far along it (0 at its start, 1 at its end).
static func along(t: Dictionary, w: Vector2) -> Vector2:
	var a: Vector2 = t["a"]
	var ab: Vector2 = t["b"] - a
	var s := clampf((w - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return Vector2(w.distance_to(a + ab * s), s)


## A room's floor at `w`: level, but dipping under its pool.
static func room_floor(r: Dictionary, w: Vector2) -> float:
	var pool: Vector3 = r["pool"]
	if pool.z <= 0.0:
		return r["floor"]
	return r["floor"] - 0.55 * smoothstep(pool.z, pool.z - 0.9, w.distance_to(Vector2(pool.x, pool.y)))


## A plug's frame: its face's foot, facing back out of the tunnel (+Z), dug away along -Z.
static func plug_frame(t: Dictionary) -> Transform3D:
	var d: Vector2 = (t["b"] - t["a"]).normalized()
	var at: Vector2 = t["a"] + d * 0.6
	return _frame(at, d, lerpf(t["floor"].x, t["floor"].y, 0.6 / (t["b"] - t["a"]).length()))


## Every seam's frame (in the spec's order: room by room, then its angles) and the room it's in.
static func seams_of(spec_: Dictionary) -> Array[Array]:
	var out: Array[Array] = []
	for r in spec_.get("rooms", []):
		var room := room_of(r)
		var rr: Vector2 = room["radii"]
		for deg in r.get("seams", []):
			var d := Vector2.from_angle(deg_to_rad(float(deg)))
			var reach := 1.0 / sqrt((d.x / rr.x) ** 2 + (d.y / rr.y) ** 2)
			out.append([_frame(room["c"] + d * (reach - 0.35), d, room["floor"]), room])
	return out


static func seam_frames(spec_: Dictionary) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for s in seams_of(spec_):
		out.append(s[0])
	return out


## A panel standing at `at` (its face's foot at height y), dug away along `into`: OreWall's space
## (x across, y up, z out of the face).
static func _frame(at: Vector2, into: Vector2, y: float) -> Transform3D:
	var z := -Vector3(into.x, 0.0, into.y)
	return Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), Vector3(at.x, y, at.y))


## True if `p` is inside the Hollow (a little way in past its mouth: the ledge outside isn't).
static func contains(p: Vector3) -> bool:
	return _live != null and is_instance_valid(_live) and not is_nan(_live._floor_under(p))


## The cave's floor under `p`, if `p` is in the cave; NAN outside (then it's the terrain's).
static func floor_at(p: Vector3) -> float:
	return _live._floor_under(p) if _live != null and is_instance_valid(_live) else NAN


func _floor_under(p: Vector3) -> float:
	var w := Vector2(p.x, p.z)
	if p.x > float(spec.get("mouth", {}).get("x", INF)) - 2.5:
		return NAN
	for r in _rooms:
		if ((w - r["c"]) / r["radii"]).length() < 1.05 and p.y > r["floor"] - 1.5 and p.y < r["floor"] + r["height"] + 0.5:
			return room_floor(r, w)
	for t in _tunnels:
		var at := along(t, w)
		var floor_y: float = lerpf(t["floor"].x, t["floor"].y, at.y)
		if at.x < t["half"] + 0.3 and p.y > floor_y - 1.5 and p.y < floor_y + t["height"] + 0.5:
			return floor_y
	return NAN


## The Hollow's name on the world map, once you've been in.
static func map_labels() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _live != null and is_instance_valid(_live) and Biome.discovered.has(&"hollow") and not _live._rooms.is_empty():
		out.append({"text": String(_live.spec.get("name", "The Veiled Hollow")), "id": &"hollow", "pos": _live._rooms[0]["c"]})
	return out


static func _v2(a: Array) -> Vector2:
	return Vector2(float(a[0]), float(a[1]))


# --- the rock -------------------------------------------------------------------------------------

static func rock_material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.albedo_texture = GRANITE
		_material.albedo_color = Color(0.8, 0.86, 0.94)
		_material.normal_enabled = true
		_material.normal_texture = GRANITE_NORMAL
		_material.uv1_triplanar = true
		_material.uv1_world_triplanar = true
		_material.uv1_scale = Vector3.ONE * 0.16
		_material.vertex_color_use_as_albedo = true
		_material.roughness = 0.92
	return _material


func _build_rock() -> void:
	var id := String(spec.get("id", "cave"))
	var mesh: Mesh = null
	var shape: Shape3D = null
	if ResourceLoader.exists(shell_file(id, "")) and ResourceLoader.exists(shell_file(id, "_shape")):
		mesh = load(shell_file(id, ""))
		shape = load(shell_file(id, "_shape"))
	else:  # (not baked yet: built here, a second or two)
		var built := HollowShell.new(spec).build()
		mesh = built[0]
		var concave := ConcavePolygonShape3D.new()
		concave.set_faces(built[1])
		shape = concave
	var rock := MeshInstance3D.new()
	rock.name = "Rock"
	rock.mesh = mesh
	rock.material_override = rock_material()
	add_child(rock)
	var body := StaticBody3D.new()
	body.name = "RockBody"
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	add_child(body)


## The cliff round the mouth (the terrain's wall is cut away there) with the tunnel's outline left
## open, and the wet ledge along the foot of the cliff behind the falling water.
func _build_mouth() -> void:
	var m: Dictionary = spec.get("mouth", {})
	if m.is_empty():
		return
	var x := float(m["x"]) - 0.2
	var z0 := float(m["z"]) - 2.6
	var z1 := float(m["z"]) + 2.6
	var ledge: Dictionary = m.get("ledge", {})
	# (both go down from the ledge: the cave stands at another height on another map)
	var under := float(ledge.get("top", 11.64)) - LEDGE_DEEP
	var y0 := under + 0.2
	var y1 := float(m.get("top", 22.4))
	var tunnel: Dictionary = {}
	for t in _tunnels:
		if t["a"].x > x - 1.0:
			tunnel = t
	var noise := FastNoiseLite.new()
	noise.frequency = 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const S := 0.4
	var nz := ceili((z1 - z0) / S)
	var ny := ceili((y1 - y0) / S)
	for j in ny:
		for i in nz:
			var c := Vector2(z0 + (i + 0.5) * S, y0 + (j + 0.5) * S)
			if tunnel and _in_opening(tunnel, Vector3(x, c.y, c.x), 0.12):
				continue
			var corners: Array[Vector3] = []
			for o: Vector2 in [Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0)]:
				var q := Vector3(x, y0 + (j + o.y) * S, z0 + (i + o.x) * S)
				q.x -= absf(noise.get_noise_2d(q.z, q.y)) * 0.25  # (rough, into the rock)
				corners.append(q)
			for k: int in [0, 2, 1, 0, 3, 2]:  # (clockwise seen from the gorge: +X)
				st.set_normal(Vector3.RIGHT)
				st.set_color(Color(0.86, 0.86, 0.86))
				st.add_vertex(corners[k])
	var frame := MeshInstance3D.new()
	frame.name = "MouthFrame"
	frame.mesh = st.commit()
	frame.material_override = rock_material()
	add_child(frame)
	if not ledge.is_empty():
		var lo := _v2(ledge["min"])
		var hi := _v2(ledge["max"])
		var top := float(ledge["top"])
		var box := BoxMesh.new()
		box.size = Vector3(hi.x - lo.x, top - under, hi.y - lo.y)
		var slab := MeshInstance3D.new()
		slab.name = "Ledge"
		slab.mesh = box
		slab.material_override = rock_material()
		slab.position = Vector3((lo.x + hi.x) / 2.0, (top + under) / 2.0, (lo.y + hi.y) / 2.0)
		add_child(slab)
		var body := StaticBody3D.new()
		body.name = "LedgeBody"
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = box.size
		col.shape = shape
		body.add_child(col)
		body.position = slab.position
		add_child(body)


## Whether `p` (on the cliff's plane) is inside tunnel t's outline, shrunk by `inset`.
func _in_opening(t: Dictionary, p: Vector3, inset: float) -> bool:
	var at := along(t, Vector2(p.x, p.z))
	var half: float = t["half"] - inset
	var floor_y: float = lerpf(t["floor"].x, t["floor"].y, at.y)
	var ceiling: float = floor_y + t["height"] * (1.0 - 0.45 * minf(at.x / t["half"], 1.0) ** 2) - inset
	return at.x < half and p.y > floor_y - 0.3 and p.y < ceiling


# --- light, ice and water ---------------------------------------------------------------------------

func _dress() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(spec.get("seed", 7))
	var m: Dictionary = spec.get("mouth", {})
	if not m.is_empty():  # daylight through the falling water
		_light(Vector3(float(m["x"]) - 3.0, 14.0, float(m["z"])), DAYLIGHT, 1.4, 9.0)
	for r in _rooms:
		var c: Vector2 = r["c"]
		var rr: Vector2 = r["radii"]
		if r["id"] == "pocket":
			_light(Vector3(c.x, r["floor"] + 1.8, c.y), ICE, 0.7, 4.0)
			continue
		var deep: float = 1.0 + 0.25 * _rooms.find(r)  # (bluer and brighter further in)
		_light(Vector3(c.x + rr.x * 0.3, r["floor"] + r["height"] * 0.7, c.y), ICE.lerp(Color(0.45, 0.65, 1.0), deep - 1.0), 1.1 * deep, maxf(rr.x, rr.y) * 1.7)
		_light(Vector3(c.x - rr.x * 0.35, r["floor"] + 1.2, c.y - rr.y * 0.3), ICE, 0.6 * deep, maxf(rr.x, rr.y) * 1.2)
		for k in int(rr.x * rr.y * 0.45):  # icicles from the roof
			var a := rng.randf() * TAU
			var q := Vector2.from_angle(a) * sqrt(rng.randf()) * 0.85
			var w: Vector2 = c + q * rr
			var ceiling: float = r["floor"] + r["height"] * (1.0 - 0.38 * q.length_squared())
			_icicle(Vector3(w.x, ceiling + 0.35, w.y), rng.randf_range(0.4, 1.4), rng)
		var pool: Vector3 = r["pool"]
		if pool.z > 0.0:
			var water := MeshInstance3D.new()
			water.name = "Pool"
			var disc := CylinderMesh.new()
			disc.top_radius = pool.z - 0.15
			disc.bottom_radius = pool.z - 0.15
			disc.height = 0.02
			disc.radial_segments = 24
			water.mesh = disc
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color(0.22, 0.42, 0.55, 0.78)
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.roughness = 0.05
			mat.metallic_specular = 0.9
			water.material_override = mat
			water.position = Vector3(pool.x, r["floor"] - 0.12, pool.y)
			add_child(water)


func _light(at: Vector3, color: Color, energy: float, reach: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = reach
	l.omni_attenuation = 1.4
	l.shadow_enabled = false
	l.position = at
	add_child(l)


static func ice_material() -> StandardMaterial3D:
	if _ice == null:
		_ice = StandardMaterial3D.new()
		_ice.albedo_color = Color(0.78, 0.9, 1.0, 0.72)
		_ice.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_ice.roughness = 0.15
		_ice.emission_enabled = true
		_ice.emission = Color(0.35, 0.6, 0.9)
		_ice.emission_energy_multiplier = 0.35
	return _ice


func _icicle(top: Vector3, length: float, rng: RandomNumberGenerator) -> void:
	var cone := CylinderMesh.new()
	cone.top_radius = rng.randf_range(0.05, 0.12)
	cone.bottom_radius = 0.0
	cone.height = length
	cone.radial_segments = 6
	cone.rings = 1
	var m := MeshInstance3D.new()
	m.mesh = cone
	m.material_override = ice_material()
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.position = top + Vector3.DOWN * (length * 0.5 + 0.35)
	add_child(m)


# --- ore ------------------------------------------------------------------------------------------------

func _place_rocks() -> void:
	var cave := String(spec.get("id", "cave"))
	for r in _rooms:
		var kinds: Array = r["spec"].get("rocks", [])
		var c: Vector2 = r["c"]
		var rr: Vector2 = r["radii"]
		for k in kinds.size():
			var path: String = ROCKS.get(StringName(kinds[k]), "")
			if path == "":
				continue
			var node := (load(path) as PackedScene).instantiate() as ResourceNode
			node.save_id = StringName("%s_%s_rock_%d" % [cave, r["id"], k])
			node.name = String(node.save_id)
			var a := TAU * (k + 0.5) / kinds.size() + 0.4
			var w: Vector2 = c + Vector2.from_angle(a) * rr * 0.55
			for step in 12:  # (round the pool and out of the way in, not in them)
				if not _in_the_way(r, w):
					break
				a += 0.3
				w = c + Vector2.from_angle(a) * rr * 0.55
			var cluster := hash([cave, r["id"]])
			if k % 2 == 0:  # (every other one Frost-touched: this is the place for them)
				node.look = RARE.look(cluster, hash(node.save_id))
				node.rare = RARE
			else:
				node.look = THEME.look(cluster, hash(node.save_id))
			node.position = Vector3(w.x, room_floor(r, w) - 0.05, w.y)
			node.rotation.y = a * 3.1
			add_child(node)


## A rock at `w` would sit in the room's pool or in front of a way in or out.
func _in_the_way(r: Dictionary, w: Vector2) -> bool:
	var pool: Vector3 = r["pool"]
	if pool.z > 0.0 and w.distance_to(Vector2(pool.x, pool.y)) < pool.z + 0.9:
		return true
	for t in _tunnels:
		for end: Vector2 in [t["a"], t["b"]]:
			if w.distance_to(end) < t["half"] + 2.6:
				return true
	return false


func _place_seams() -> void:
	var cave := String(spec.get("id", "cave"))
	var seams := seams_of(spec)
	for s in seams.size():
		var room: Dictionary = seams[s][1]
		var p := _panel("%s_seam_%d" % [cave, s], seams[s][0], int(room["spec"].get("richness", 2)) + 1,
			int(room["spec"].get("stone_tier", 0)))
		p.spent_at = SEAM_LAYERS
		p.regrow_time = SEAM_REGROW * (1.0 - Village.stat(&"mine_regrow"))
		add_child(p)


func _panel(id: String, frame: Transform3D, richness: int, stone_tier: int) -> OreWall:
	var p := PANEL_SCENE.instantiate() as OreWall
	p.name = id.to_pascal_case()
	var h := hash(id)
	p.template = h % OreWall.TEMPLATES
	p.vein_seed = h % 100000
	p.save_id = StringName(id)
	p.richness_base = richness
	p.stone_tier = stone_tier
	p.transform = frame
	return p


# --- plugs and pockets: what's saved --------------------------------------------------------------------

## Puts up the plugs still holding and the finds still lying there; takes away the rest.
func _refresh() -> void:
	var cave := String(spec.get("id", "cave"))
	for i in _tunnels.size():
		var t := _tunnels[i]
		if t["square"]:
			if open[i] and _plugs.has(i):
				_plugs[i].queue_free()
				_plugs.erase(i)
			elif not open[i] and not _plugs.has(i):
				var plug: Dictionary = t["plug"]
				var p := _panel("%s_plug_%d" % [cave, i], plug_frame(t), int(plug.get("richness", 2)), int(plug.get("stone_tier", 0)))
				p.give_way_at = GIVE_WAY
				p.gave_way.connect(_on_gave_way.bind(i))
				add_child(p)
				_frost(p)
				_plugs[i] = p
		if t["pocket"] != &"":
			if taken[i] and _finds.has(i):
				_finds[i].queue_free()
				_finds.erase(i)
			elif not taken[i] and not _finds.has(i):
				var room := pocket_room(t)
				var c: Vector2 = room["c"]
				var f := TrophyFind.make(Vector3(c.x, room["floor"] + 0.05, c.y), t["pocket"])
				f.picked.connect(_on_picked.bind(i))
				add_child(f)
				_finds[i] = f


## A frozen plug: ice round its edges, icicles over it, a cold light behind it.
func _frost(p: OreWall) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(p.save_id)
	for k in 7:
		var x := lerpf(-OreWall.WIDTH / 2.0 + 0.2, OreWall.WIDTH / 2.0 - 0.2, k / 6.0)
		_icicle(p.transform * Vector3(x, OreWall.HEIGHT + 0.1, 0.25), rng.randf_range(0.3, 0.9), rng)
	for s: float in [-1.0, 1.0]:  # crusts of ice up its sides
		var crust := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.22, OreWall.HEIGHT * rng.randf_range(0.6, 0.95), 0.3)
		crust.mesh = box
		crust.material_override = ice_material()
		crust.transform = Transform3D(Basis(Vector3.UP, rng.randf_range(-0.2, 0.2)),
			Vector3(s * (OreWall.WIDTH / 2.0 - 0.05), box.size.y / 2.0, 0.1))
		p.add_child(crust)
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.45, 0.7, 1.0)
	glow.light_energy = 0.8
	glow.omni_range = 3.5
	glow.position = Vector3(0, OreWall.HEIGHT * 0.5, 0.9)
	p.add_child(glow)


func _on_gave_way(i: int) -> void:
	var p: OreWall = _plugs.get(i)
	var at := p.global_transform * Vector3(0, OreWall.HEIGHT * 0.45, -0.6) if p else global_position
	PopupText.spawn(self, at, "The ice gives way!", Color(0.7, 0.88, 1.0), 13)
	var fall := AudioStreamPlayer3D.new()
	fall.stream = ROCKFALL.pick_random()
	fall.bus = &"Effects"
	fall.volume_db = -4.0
	add_child(fall)
	fall.global_position = at
	fall.play()
	fall.finished.connect(fall.queue_free)
	Juice.shake(0.35)
	open[i] = true
	SaveGame.mark_dirty()
	_refresh.call_deferred()


func _on_picked(i: int) -> void:
	taken[i] = true
	_finds.erase(i)
	SaveGame.mark_dirty()


## Debug and tests: tunnel i's plug, while it holds.
func plug(i: int) -> OreWall:
	return _plugs.get(i)


func plug_tunnels() -> Array[int]:
	var out: Array[int] = []
	for i in _tunnels.size():
		if _tunnels[i]["square"]:
			out.append(i)
	return out


func to_dict() -> Dictionary:
	return {"open": open.duplicate(), "taken": taken.duplicate()}


func from_dict(d: Dictionary) -> void:
	var was_open: Array = d.get("open", [])
	var was_taken: Array = d.get("taken", [])
	for i in open.size():
		open[i] = i < was_open.size() and bool(was_open[i])
		taken[i] = i < was_taken.size() and bool(was_taken[i])
	if is_inside_tree():
		_refresh()
