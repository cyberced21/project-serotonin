class_name PlayerFarming
extends Node
## The player's hands on Goldmeadow's farm (plans/goldmeadow-farm.md). Each tick the player asks it
## what the crosshair is on (update_target): in the wood, once Rosa's basket is taken, the ground
## there means a job — dig out a stump, till a square, plant, water, harvest — or, looking at water
## with the can not full, fill it. It says which tool comes out and what the hover label reads;
## gather (E / click) swings that tool and the job is done on the swing's impact (act). R picks the
## seed. The rules themselves are FarmPlots'.

## How far you can work the ground (m): a touch past the swing's reach, the ground being low.
const REACH := 3.0
## How near a stump the crosshair must land (m).
const STUMP_AIM := 0.9
## The farm's sounds, picked by ear on the pick page (audio/farm/SOURCES.md).
const TILL_SFX := preload("res://audio/farm/till.tres")
const STUMP_SFX := preload("res://audio/farm/stump.tres")
const PLANT_SFX := preload("res://audio/farm/plant.tres")
const WATER_SFX := preload("res://audio/farm/water.tres")
const FILL_SFX := preload("res://audio/farm/fill.tres")
const REAP_SFX := preload("res://audio/farm/reap.tres")
const PULL_SFX := preload("res://audio/farm/pull.tres")
const NEED_COLOR := Color("ff8a7a")
const TEXT_COLOR := Color(1, 1, 1, 0.95)

enum Job { NONE, DIG, TILL, PLANT, WATER, FILL, HARVEST }

var player: Node3D
## What the crosshair's on now: the job, its square and its tool.
var job := Job.NONE
var cell := Vector2i.ZERO
var stump := -1
var tool: StringName = &""
## The hover label ("" for none), and its colour.
var hint := ""
var hint_color := TEXT_COLOR
## The seed you'll plant.
var seed_crop: StringName = &"wheat"
## The job blocked, but worth saying why (needs a better tool, the can's empty...): no swing.
var blocked := false
var _wood: FarmWood


func plots() -> FarmPlots:
	if not is_instance_valid(_wood):
		_wood = get_tree().get_first_node_in_group("farm_wood") as FarmWood
	return _wood.plots if _wood else null


func clear() -> void:
	job = Job.NONE
	tool = &""
	hint = ""
	blocked = false
	stump = -1


## Whether there's a job under the crosshair to swing at.
func has_job() -> bool:
	return job != Job.NONE and not blocked


## Works out the job under the crosshair from the world ray `hit` (the player's _aim). Whether the
## farm has something to say about it (a job or a reason).
func update_target(hit: Dictionary, eye: Vector3) -> bool:
	clear()
	var farm := plots()
	if farm == null or not farm.kit_taken or hit.is_empty():
		return false
	var at: Vector3 = hit["position"]
	if eye.distance_to(at) > REACH:
		return false
	# water: fill the can
	if WaterBody.surface_at(get_tree(), at + Vector3.UP * 0.05) != null:
		if farm.can_water < farm.can_size():
			_set_job(Job.FILL, &"can", "Fill the can")
			return true
		return false
	if not _wood.in_zone(Vector2(at.x, at.z)):
		return false
	stump = _wood.stump_near(at, STUMP_AIM)
	if stump >= 0:
		_set_job(Job.DIG, &"hoe", "Dig out the stump")
		return true
	cell = FarmPlots.cell_of(at)
	if farm.is_tilled(cell):
		return _on_square(farm)
	var problem := farm.till_problem(cell)
	if problem == "":
		_set_job(Job.TILL, &"hoe", "Till")
		return true
	return false


func _on_square(farm: FarmPlots) -> bool:
	var crop := farm.crop_at(cell)
	if crop != &"" and farm.is_ripe(cell):
		var how: Array = farm.harvest_tool(cell)
		var name := Items.display_name(crop).to_lower()
		_set_job(Job.HARVEST, how[0], ("Harvest the %s" if how[0] == &"sickle" else "Dig up the %s") % name)
		if Tools.tier(how[0]) < int(how[1]):
			blocked = true
			hint = "Needs a %s" % Tools.display_name(how[0], how[1])
			hint_color = NEED_COLOR
		return true
	if crop == &"":
		var pick := _seed_to_plant()
		if pick != &"":
			seed_crop = pick
			var seeds := Inventory.count(FarmPlots.CROPS[pick]["seed"])
			_set_job(Job.PLANT, &"", "Plant %s  ×%d   (R: seed)" % [Items.display_name(pick).to_lower(), seeds])
			return true
	if farm.needs_water(cell):
		if farm.can_water <= 0:
			_set_job(Job.WATER, &"can", "The can's empty: fill it at water")
			blocked = true
			hint_color = NEED_COLOR
		else:
			_set_job(Job.WATER, &"can", "Water  (%d/%d)" % [farm.can_water, farm.can_size()])
		return true
	if crop != &"":  # growing and watered: just how it's doing
		hint = "%s  %d%%" % [Items.display_name(crop), roundi(farm.growth(cell) * 100.0)]
		hint_color = Color(1, 1, 1, 0.7)
		return true
	hint = "No seed: Rosa's basket, or the market"
	hint_color = Color(1, 1, 1, 0.7)
	return true


func _set_job(j: Job, t: StringName, text: String) -> void:
	job = j
	tool = t
	hint = text
	hint_color = TEXT_COLOR


## The chosen seed if you have it, else the next one you do have; &"" for none.
func _seed_to_plant() -> StringName:
	var start := FarmPlots.SEED_ORDER.find(seed_crop)
	for k in FarmPlots.SEED_ORDER.size():
		var crop: StringName = FarmPlots.SEED_ORDER[(start + k) % FarmPlots.SEED_ORDER.size()]
		if Inventory.count(FarmPlots.CROPS[crop]["seed"]) > 0:
			return crop
	return &""


## R: the next seed you have.
func cycle_seed() -> void:
	var start := FarmPlots.SEED_ORDER.find(seed_crop)
	for k in range(1, FarmPlots.SEED_ORDER.size() + 1):
		var crop: StringName = FarmPlots.SEED_ORDER[(start + k) % FarmPlots.SEED_ORDER.size()]
		if Inventory.count(FarmPlots.CROPS[crop]["seed"]) > 0:
			seed_crop = crop
			return


## The job under the crosshair, done now (the swing's impact, or planting's quick dip). What was
## done to which squares goes on the popups; harvests drop their goods.
func act() -> void:
	var farm := plots()
	if farm == null or not has_job():
		return
	match job:
		Job.DIG:
			var left := farm.hit_stump(stump)
			Sfx.play(STUMP_SFX, 1.0, -6.0)
			if left == 0:
				_popup(_wood.spots[stump], "+%d" % FarmPlots.XP[&"stump"])
		Job.TILL:
			var done := 0
			for c in _wide_blade(_row(farm), farm, false):
				if farm.till(c):
					done += 1
			if done > 0:
				Sfx.play(TILL_SFX, 1.0, -6.0)
		Job.PLANT:
			var done := 0
			for c in (_row(farm) if Skills.talents.has(&"sow") else [cell]):
				if farm.plant(c, seed_crop):
					done += 1
			if done > 0:
				Sfx.play(PLANT_SFX, 1.0, -8.0)
		Job.WATER:
			if farm.water_from_can(cell):
				Sfx.play(WATER_SFX, 1.0, -6.0)
		Job.FILL:
			if farm.fill_can():
				Sfx.play(FILL_SFX, 1.0, -6.0)
				_popup(player.global_position + Vector3.UP, "Can full (%d)" % farm.can_water)
		Job.HARVEST:
			var grain: bool = farm.harvest_tool(cell)[0] == &"sickle"  # (reaped, or pulled up)
			for c in _wide_blade(_harvest_squares(farm), farm, true):
				var got := farm.harvest(c)
				if not got.is_empty():
					_drop(farm.centre(c), got)
					Trophies.harvest(farm.centre(c))
			Sfx.play(REAP_SFX if grain else PULL_SFX, 1.0, -6.0)


## The squares a till (or Sow's planting) takes: this one, and with the copper hoe the ones either
## side of it across your view.
func _row(_farm: FarmPlots) -> Array[Vector2i]:
	var out: Array[Vector2i] = [cell]
	if Tools.tier(&"hoe") >= 1 or (job == Job.PLANT and Skills.talents.has(&"sow")):
		var side := player.global_basis.x  # (across your view, along the nearer grid axis)
		var step := Vector2i(signi(roundi(signf(side.x))), 0) if absf(side.x) >= absf(side.z) \
			else Vector2i(0, signi(roundi(signf(side.z))))
		out.append(cell + step)
		out.append(cell - step)
	return out


## Wide blade (the Farming perk): now and then the hoe or sickle works one more square, beside
## those in `squares`: a ripe one for a harvest, an open one for tilling.
func _wide_blade(squares: Array[Vector2i], farm: FarmPlots, harvesting: bool) -> Array[Vector2i]:
	var chance := minf(Perks.bonus(&"farming", &"blade") * 0.5, 0.6)
	if chance <= 0.0 or randf() >= chance:
		return squares
	for c in squares:
		for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + o
			if n in squares:
				continue
			if (harvesting and farm.is_ripe(n) and farm.harvest_tool(n) == farm.harvest_tool(cell)) \
					or (not harvesting and farm.can_till(n)):
				squares.append(n)
				return squares
	return squares


## The squares a harvest takes: this one; Wide sweep, its four neighbours that are ripe too; Reaper's
## spin, every ripe square within 2 m of you.
func _harvest_squares(farm: FarmPlots) -> Array[Vector2i]:
	var out: Array[Vector2i] = [cell]
	var how: Array = farm.harvest_tool(cell)
	var same := func(c: Vector2i) -> bool:
		return c != cell and farm.is_ripe(c) and farm.harvest_tool(c) == how
	if Skills.talents.has(&"reapers_spin"):
		var me := FarmPlots.cell_of(player.global_position)
		for z in range(me.y - 2, me.y + 3):
			for x in range(me.x - 2, me.x + 3):
				var c := Vector2i(x, z)
				if same.call(c) and FarmPlots.centre_2d(c).distance_to(Vector2(player.global_position.x, player.global_position.z)) <= 2.0:
					out.append(c)
	elif Skills.talents.has(&"wide_sweep"):
		for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if same.call(cell + o):
				out.append(cell + o)
	return out


## A harvest's goods: pickups that fly to you, or straight into your bag with Threshing.
func _drop(at: Vector3, got: Dictionary) -> void:
	if Skills.talents.has(&"threshing"):
		for item in got:
			Inventory.add(item, got[item])
			_popup(at + Vector3.UP * 0.6, "+%d %s" % [got[item], Items.display_name(item)])
		return
	var k := 0
	for item in got:
		for n in int(got[item]):
			var p := ResourceNode.PICKUP_SCENE.instantiate()
			p.item = item
			p.skill = &"farming"
			p.icon = Items.icon(item)
			player.get_parent().add_child(p)
			var a := randf() * TAU
			p.launch(at + Vector3.UP * 0.4, Vector3(cos(a) * 1.2, 3.2, sin(a) * 1.2), k * 0.04)
			k += 1


func _popup(at: Vector3, text: String) -> void:
	PopupText.spawn(player.get_parent(), at, text, Skills.color(&"farming"), 8)


# --- the hoe and the can in your hands (made here for now: picked art comes later) ---------------

## The held hoe or can for `tool` at its tier, a Node3D of meshes on the viewmodel's layer.
## The tools' look: "plain" or "rustic" (the pick page: plans/goldmeadow-farm.md).
static var tool_look := "rustic"


static func make_tool(which: StringName, tier: int) -> Node3D:
	var root := Node3D.new()
	var wood_col := Color(0.55, 0.38, 0.22)
	var metal := Color(0.55, 0.55, 0.52) if tier == 0 else Color(0.78, 0.45, 0.25)
	if tool_look == "rustic":
		_rustic(root, which, tier, wood_col, metal)
		return root
	if which == &"hoe":
		_part(root, _cylinder(0.017, 0.8), Vector3(0, 0.28, 0), Vector3.ZERO, wood_col)
		_part(root, _box(Vector3(0.17 if tier == 0 else 0.24, 0.018, 0.12)), Vector3(0, 0.68, -0.06), Vector3(0.25, 0, 0), metal)
		_part(root, _cylinder(0.022, 0.05), Vector3(0, 0.68, -0.005), Vector3(PI * 0.5, 0, 0), metal.darkened(0.2))
	else:
		var r := 0.085 if tier == 0 else 0.11
		var tin := Color(0.6, 0.66, 0.62) if tier == 0 else Color(0.74, 0.5, 0.3)
		_part(root, _cylinder(r, 0.17), Vector3(0, 0.3, -0.05), Vector3.ZERO, tin)
		_part(root, _cylinder(0.012, 0.3), Vector3(0, 0.36, -0.22), Vector3(-1.0, 0, 0), tin.darkened(0.1))
		_part(root, _cylinder(0.03, 0.03), Vector3(0, 0.46, -0.34), Vector3(-1.0, 0, 0), tin.darkened(0.25))
		_part(root, _box(Vector3(0.02, 0.02, r * 2.2)), Vector3(0, 0.42, -0.05), Vector3.ZERO, tin.darkened(0.15))
	return root


## A rough-hewn hoe (a curved blade on a collar, a knotted haft) or a squat can with an arched
## handle and a broad rose.
static func _rustic(root: Node3D, which: StringName, tier: int, wood_col: Color, metal: Color) -> void:
	if which == &"hoe":
		var haft := wood_col.darkened(0.1)
		_part(root, _cylinder(0.02, 0.82), Vector3(0, 0.27, 0), Vector3(0, 0, 0.04), haft)
		_part(root, _cylinder(0.026, 0.04), Vector3(0, 0.05, 0), Vector3.ZERO, haft.darkened(0.3))  # the grip's knot
		_part(root, _cylinder(0.03, 0.07), Vector3(0, 0.66, 0), Vector3.ZERO, metal.darkened(0.3))  # the collar
		var w := 0.2 if tier == 0 else 0.27
		for k in 3:  # a blade bent forward in three plates
			_part(root, _box(Vector3(w, 0.016, 0.06)), Vector3(0, 0.66 - k * 0.025, -0.05 - k * 0.055),
				Vector3(0.5 + k * 0.35, 0, 0), metal.darkened(k * 0.08))
	else:
		var r := 0.1 if tier == 0 else 0.13
		var tin := Color(0.5, 0.58, 0.55) if tier == 0 else Color(0.7, 0.44, 0.26)
		var body := CylinderMesh.new()
		body.top_radius = r * 0.8
		body.bottom_radius = r
		body.height = 0.15
		body.radial_segments = 12
		_part(root, body, Vector3(0, 0.29, -0.05), Vector3.ZERO, tin)
		_part(root, _cylinder(r * 1.02, 0.015), Vector3(0, 0.23, -0.05), Vector3.ZERO, tin.darkened(0.3))  # a band
		_part(root, _cylinder(0.014, 0.32), Vector3(0, 0.34, -0.24), Vector3(-1.1, 0, 0), tin.darkened(0.1))
		var rose := CylinderMesh.new()
		rose.top_radius = 0.06
		rose.bottom_radius = 0.02
		rose.height = 0.05
		rose.radial_segments = 12
		_part(root, rose, Vector3(0, 0.44, -0.37), Vector3(-1.1, 0, 0), tin.darkened(0.25))
		var arch := TorusMesh.new()
		arch.inner_radius = r * 0.75
		arch.outer_radius = r * 0.75 + 0.022
		_part(root, arch, Vector3(0, 0.37, -0.03), Vector3(0, 0, PI * 0.5), tin.darkened(0.15))


static func _part(root: Node3D, mesh: Mesh, at: Vector3, turn: Vector3, col: Color) -> void:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.7
	m.material_override = mat
	m.position = at
	m.rotation = turn
	m.layers = 2
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(m)


static func _cylinder(r: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = h
	c.radial_segments = 10
	return c


static func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b
