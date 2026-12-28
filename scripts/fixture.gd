class_name Fixture
extends Node3D
## One of the village's fixtures (plans/world-pass.md, phase 5): a barn, a store, the chapel, an
## empty cottage... built from the kit like the houses (tools/blender/kit_fixtures.py) but with no
## villager and no tiers of its own. Its model's T1_* pieces are how you find it; T2_* (if any)
## how it is once its noticeboard `project` is done, swapped in with a little pop when you pay.
## Pieces collide as Building's do (kit pieces exactly, the rest as hulls); kit door leaves stand
## open in a walk-in one (doors_open) and shut, solid, in one you can't go into. Seat* markers are
## seats anyone may take ("seat" group, kind &"pew"); *Smoke* empties smoke while shown.
## Pieces named *Wheel* (the watermill's) turn about their X while shown, once it's put right (or
## always, with no project). `variant` > 0 shows that state whatever the project (the orchard's
## trees: T1 an apple, T2 a pear). It sits on the ground where it stands.
##
## In the old town (plans/old-town.md, phase 7) it wears the town's model (OldTownLook.town_model,
## tools/blender/oldtown_fixtures.py): one with no project goes by the upgradable building nearest it,
## faded at that one's first tier, mended at its second, loved from its third. Each state is made when
## it's first shown, and its closed room has a light of its own, as Building's have.

const WORLD_LAYER := 1
const POP_TIME := 0.5
const LAST := 3
## A town room's light: seen from this near, this bright by day and after dark.
const ROOM_SHOWN := 30.0
const ROOM_DAY := 0.8
const ROOM_NIGHT := 0.22

@export var model: PackedScene
## The project that restores it (Projects.SPOTS), or none.
@export var project: StringName = &""
## Walk-in: its kit doors stand open.
@export var doors_open := true
## Always show this state (0: by the project).
@export var variant := 0
## How fast its wheels turn (radians a second).
@export var wheel_speed := 0.9

var _states: Dictionary[int, Node3D] = {}
var _bodies: Dictionary[int, StaticBody3D] = {}
var _shown := 0
var _wheels: Dictionary[int, Array] = {}  # state -> its Wheel pieces
## The clock tower's bell, up once it's hung again (Bell); where it hangs in the tower's frame.
var great_bell: GreatBell
const BELL_AT := Vector3(0.0, 17.1, 0.0)
var _has: Array[int] = []  # the states its model has
var _in_town := false
var _lights: Dictionary[int, Array] = {}  # state -> its room's lights
static var _daylight: StandardMaterial3D  # (the town's windows seen from inside)

## The building it goes by in the old town (its id).
var follows: StringName = &""



func _ready() -> void:
	add_to_group("fixture")
	model = OldTownLook.town_model(model)
	_in_town = model.resource_path.contains("/town_fx_")
	_has = _states_of(model)
	if not _in_town:
		for t in _has:
			_make_state(t)
	_settle.call_deferred()
	if _in_town and project == &"" and variant == 0 and not model.resource_path.contains("rowans_hut"):
		_follow.call_deferred()  # (once the buildings are in place)
	else:
		_show(_wanted(), false)
	Projects.changed.connect(func() -> void: _show(_wanted(), false))
	if model.resource_path.contains("clock_tower"):
		Bell.changed.connect(func() -> void:
			great_bell.visible = Bell.in_tower())
		great_bell = GreatBell.make(true)
		great_bell.position = BELL_AT
		great_bell.visible = Bell.in_tower()
		add_child(great_bell)
	if model.resource_path.contains("rowans_hut"):  # (a ruin till he's back for good: RowanWalk)
		RowanWalk.changed.connect(func() -> void: _show(_wanted(), false))
	Projects.completed.connect(func(id: StringName) -> void:
		if id == project:
			_show(2, true))


## The states a model's pieces are named for ("T1_...": 1), without making any of them.
static func _states_of(m: PackedScene) -> Array[int]:
	var out: Array[int] = []
	var s := m.get_state()
	for i in s.get_node_count():
		var t := Building._tier_of(s.get_node_name(i))
		if t > 0 and not out.has(t):
			out.append(t)
	out.sort()
	return out


## Starts it going by its building: the clock tower by the town hall, any other by the nearest.
func _follow() -> void:
	follows = &"town_hall" if model.resource_path.contains("clock_tower") else _nearest_building()
	_show(_wanted(), false)
	Village.tier_changed.connect(func(id: StringName, _t: int) -> void:
		if id == follows:
			_show(_wanted(), true))


func _nearest_building() -> StringName:
	var best: StringName = &""
	var best_d := INF
	for b: Node3D in get_tree().get_nodes_in_group("building"):
		var def: BuildingDef = b.get("def")
		if def == null:
			continue
		var d := b.global_position.distance_squared_to(global_position)
		if d < best_d:
			best_d = d
			best = def.id
	return best


## Its door, for the walkways (a building the town designer added has one: Spots/Door), or null.
func door_point() -> Marker3D:
	return get_node_or_null("Spots/Door") as Marker3D


## The state on show: 2 restored, 1 as found.
func state() -> int:
	return _shown


## Half the diagonal of its biggest state's footprint, for keeping scenery clear of it.
func footprint_radius() -> float:
	var r := 1.0
	if _states.is_empty() and not _has.is_empty():
		_make_state(_has[0])
	for t in _states:
		for m in _states[t].get_children():
			if m is MeshInstance3D and m.mesh:
				var box := (m as MeshInstance3D).transform * (m as MeshInstance3D).get_aabb()
				for corner in [box.position, box.end]:
					r = maxf(r, Vector2(corner.x, corner.z).length())
	return r


func _wanted() -> int:
	if variant > 0:
		return variant
	if model.resource_path.contains("rowans_hut"):
		return 2 if RowanWalk.home else 1
	if _in_town and project == &"":
		if follows == &"":  # (not yet: _follow)
			return _has[0]
		return clampi(Village.tier(follows), _has[0], mini(LAST, _has[-1]))
	return 2 if project != &"" and _has.has(2) and Projects.is_done(project) else 1


func _process(delta: float) -> void:
	if _lights.has(_shown):
		_light_room(_lights[_shown])
	if not _wheels.has(_shown) or (project != &"" and not Projects.is_done(project)):
		return
	for w: MeshInstance3D in _wheels[_shown]:
		w.rotate_object_local(Vector3.RIGHT, wheel_speed * delta)


## Onto the ground below its middle (the village's flat is level; out in the yards it may not be).
func _settle() -> void:
	var terrain := get_tree().get_first_node_in_group("terrain") as Terrain3D
	if terrain and terrain.data:
		var h: float = terrain.data.get_height(global_position)
		if not is_nan(h):
			global_position.y = h


func _make_state(t: int) -> void:
	var group := Node3D.new()
	group.name = "State%d" % t
	group.visible = false
	add_child(group)
	_states[t] = group
	var body := StaticBody3D.new()
	body.name = "State%dBody" % t
	body.collision_layer = WORLD_LAYER
	body.collision_mask = 0
	add_child(body)
	_bodies[t] = body
	var room := AABB()  # (a town house's, over its floor)
	var inst := model.instantiate()
	var swung: Array = []  # [state, the leaf's box shut, the turn that opened it] for its glass
	for n in inst.find_children("*", "Node3D", true, false):
		if Building._tier_of(n.name) != t:
			continue
		var xform := Building._model_transform(n, inst)
		if n is MeshInstance3D:
			var m := n as MeshInstance3D
			m.get_parent().remove_child(m)
			m.owner = null
			for c in m.get_children():
				m.remove_child(c)
			_states[t].add_child(m)
			var kit := Building._is_kit_piece(m)
			var town := _in_town and OldTownLook.is_piece(m)
			if not kit:
				PaletteMaterial.apply(m)
			elif town:
				OldTownLook.apply(m)
				if String(m.name).contains("KitFloor"):
					var floor_box := xform * m.get_aabb()
					floor_box.size.y = 4.6
					room = floor_box if not room.has_volume() else room.merge(floor_box)
			var piece := String(m.name).substr(3)
			var door := kit and piece.begins_with("KitDoor") and not piece.begins_with("KitDoorFrame")
			if door and doors_open:  # swung open about its hinge (its origin), no collision
				var shut := xform
				xform = xform * Transform3D(Basis(Vector3.UP, Building.DOOR_OPEN_ANGLE), Vector3.ZERO)
				swung.append([t, (shut * m.get_aabb()).grow(0.02), xform * shut.affine_inverse()])
			m.transform = xform
			if t > 1 or not OldTownLook.is_glass(m):  # (nobody's lit a lamp in a faded one)
				Building._mark_night_glow(m)
			if piece.begins_with("KitBell") and model.resource_path.contains("clock_tower"):
				m.queue_free()  # (GreatBell hangs there)
				_states[t].remove_child(m)
				continue
			if piece.begins_with("Wheel"):
				if not _wheels.has(t):
					_wheels[t] = []
				_wheels[t].append(m)
				continue  # (no collision: it turns)
			if (door and doors_open) or (town and not OldTownLook.is_solid(m)):
				continue
			var aabb := m.get_aabb()
			if aabb.size.x * aabb.size.y * aabb.size.z >= Building.MIN_COLLIDER_VOLUME:
				var shape := CollisionShape3D.new()
				shape.shape = MeshReads.trimesh(m.mesh) if (kit or town) and not piece.begins_with("KitStair") \
						else MeshReads.hull(m.mesh)
				shape.transform = xform
				shape.disabled = true
				_bodies[t].add_child(shape)
		elif String(n.name).to_lower().contains("smoke"):
			var smoke := Building._make_smoke()
			_states[t].add_child(smoke)
			smoke.transform = Transform3D(Basis.IDENTITY, xform.origin)
		else:
			var mark := Marker3D.new()
			mark.name = String(n.name).substr(3)
			_states[t].add_child(mark)
			mark.transform = xform
			if String(mark.name).begins_with("Seat"):
				mark.set_meta(&"kind", &"pew")  # (a seat while its state is shown: _show)
	inst.free()
	for s in swung:  # a kit door's little window (split off with the glass) goes with its leaf
		for g in _states[s[0]].get_children():
			if g is MeshInstance3D and String(g.name).to_lower().contains("windowglass") \
					and (s[1] as AABB).has_point((g.transform * (g as MeshInstance3D).get_aabb()).get_center()):
				g.transform = (s[2] as Transform3D) * g.transform
	if room.has_volume():
		_add_room(t, room)
	# the pieces that never change drawn as one mesh, what's in a town room apart (its light's layer)
	var turning: Array = _wheels.get(t, [])
	var key := "%s:%d:%s" % [model.resource_path, t, doors_open]
	var still := func(m: MeshInstance3D) -> bool: return m.is_in_group("night_glow") or turning.has(m) or m.material_override != null
	var inside := StaticMerge.merge(group, key + ":in", func(m: MeshInstance3D) -> bool: return still.call(m) or m.layers & Building.ROOM_LAYER == 0) \
			if room.has_volume() else null
	StaticMerge.merge(group, key, func(m: MeshInstance3D) -> bool: return still.call(m) or m == inside or m.layers & Building.ROOM_LAYER != 0)


## A town room's lights, which only what's in it and people take (Building._light_rooms), and its
## windows' daylight.
func _add_room(t: int, room: AABB) -> void:
	if _daylight == null:
		_daylight = StandardMaterial3D.new()
		_daylight.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for m in _states[t].get_children():
		if not m is MeshInstance3D:
			continue
		if String(m.name).contains("KitDaylight"):
			m.material_override = _daylight
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif not OldTownLook.is_wall(m) and room.grow(0.1).has_point((m.transform * m.get_aabb()).get_center()):
			m.layers |= Building.ROOM_LAYER
	_lights[t] = []
	for e: float in [-0.25, 0.25]:
		var l := OmniLight3D.new()
		l.name = "RoomLight"
		l.omni_range = 9.0
		l.omni_attenuation = 0.7
		l.light_specular = 0.15
		l.light_cull_mask = Building.ROOM_LAYER
		l.visible = false
		_states[t].add_child(l)
		l.position = Vector3(room.get_center().x, 1.9, room.get_center().z + room.size.z * e)
		_lights[t].append(l)


func _light_room(lights: Array) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var near := player != null and player.global_position.distance_to(global_position) < ROOM_SHOWN
	var dark := DayNightSky.glow_level
	_daylight.albedo_color = Building.SKY_DAY.lerp(Building.SKY_NIGHT, dark)
	for l: OmniLight3D in lights:
		l.visible = near
		l.light_color = Building.ROOM_DAY.lerp(Building.ROOM_NIGHT, dark)
		l.light_energy = lerpf(ROOM_DAY, ROOM_NIGHT, dark)


func _show(t: int, pop: bool) -> void:
	if t == _shown or not (_states.has(t) or _has.has(t)):
		return
	if not _states.has(t):
		_make_state(t)
	_shown = t
	for k in _states:
		_states[k].visible = k == t
		for m in _states[k].get_children():
			if m is Marker3D and String(m.name).begins_with("Seat"):
				if k == t:
					m.add_to_group("seat")
				else:
					m.remove_from_group("seat")
		for s: Node in _bodies[k].get_children():
			(s as CollisionShape3D).disabled = k != t
	if pop:
		var g := _states[t]
		g.scale = Vector3(1.0, 0.01, 1.0)
		create_tween().tween_property(g, "scale", Vector3.ONE, POP_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
