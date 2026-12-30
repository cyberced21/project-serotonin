extends AnimatableBody3D
## The village elder who shows a new player round (Tutorial, plans/tutorial.md): Old Rowan the
## shepherd, a real body with a crook (PersonBody); the looks that weren't picked are toys, posed in
## code. No building: spawned by Tutorial while the tour runs. Walks up to you, wherever you are,
## and says hello; then leads the way, waiting when you fall behind, and comes to find you if you
## wander right off. He goes by the village's paths and round things (VillagePaths.way), to the
## current step's spot (found in the scene at runtime: the nearest birch, copper rock, lake shore,
## smithy, noticeboard, market stall, home), waits there facing you and says the step's line when
## you come near. After the last step: goodnight, then off down the road and gone.
## On a map without one of those things the elder waits where they are and still says the line.
## E on the elder says the current line again.

## The looks (plans/tutorial.md, picked on a page): a villager model, the parts it hides (hats,
## props), parts recoloured, and boxes added on the Head (the toy villagers are boxes; positions in
## the Head's space, where the face is +Z and the crown y 0.36). The name is Tutorial.ELDER_NAME.
const LOOKS := {
	&"shepherd": {"model": "woodcutter", "hide": ["Hat", "HatBand", "PropBlade", "PropHandle"],
		"recolor": {"Beard": "d9d4cc"},
		"boxes": [["Hair", Vector3(0.40, 0.08, 0.38), Vector3(0, 0.38, -0.01), "d9d4cc"],
			["HairBack", Vector3(0.40, 0.26, 0.07), Vector3(0, 0.22, -0.19), "d9d4cc"],
			["BeardLong", Vector3(0.28, 0.16, 0.07), Vector3(0, -0.06, 0.21), "d9d4cc"],
			["Brow", Vector3(0.26, 0.03, 0.03), Vector3(0, 0.29, 0.19), "d9d4cc"]]},
	&"woolly_cap": {"model": "mayor", "hide": ["HatBand", "HatBrim", "HatCrown", "PropScroll"],
		"recolor": {"Moustache": "d9d4cc"},
		"boxes": [["Cap", Vector3(0.42, 0.14, 0.40), Vector3(0, 0.42, 0), "c9902e"],
			["CapFold", Vector3(0.44, 0.05, 0.42), Vector3(0, 0.35, 0), "a8741f"],
			["Bobble", Vector3(0.10, 0.10, 0.10), Vector3(0, 0.53, 0), "e8dcc0"],
			["Beard", Vector3(0.30, 0.18, 0.07), Vector3(0, 0.02, 0.2), "d9d4cc"],
			["SideL", Vector3(0.04, 0.16, 0.20), Vector3(-0.2, 0.22, -0.04), "d9d4cc"],
			["SideR", Vector3(0.04, 0.16, 0.20), Vector3(0.2, 0.22, -0.04), "d9d4cc"]]},
	&"straw_hat": {"model": "fisher", "hide": ["PropReel", "PropRod"],
		"recolor": {"HatBrim": "d8b86a", "HatCrown": "d8b86a", "HatBand": "7a3b2e"},
		"boxes": [["Beard", Vector3(0.34, 0.22, 0.07), Vector3(0, 0.0, 0.2), "d9d4cc"],
			["Moustache", Vector3(0.24, 0.05, 0.05), Vector3(0, 0.1, 0.22), "e8e4dc"],
			["SideL", Vector3(0.04, 0.14, 0.22), Vector3(-0.2, 0.26, -0.04), "d9d4cc"],
			["SideR", Vector3(0.04, 0.14, 0.22), Vector3(0.2, 0.26, -0.04), "d9d4cc"]]},
	&"shawl": {"model": "stallkeeper", "hide": [],
		"recolor": {"Scarf": "6f7f5a", "Knot": "6f7f5a", "Apron": "8c6a4a"},
		"boxes": [["Hair", Vector3(0.36, 0.06, 0.34), Vector3(0, 0.39, -0.01), "e0dcd4"],
			["Bun", Vector3(0.14, 0.12, 0.12), Vector3(0, 0.34, -0.24), "e0dcd4"],
			["Shawl", Vector3(0.56, 0.12, 0.36), Vector3(0, -0.08, 0), "6f7f5a"],
			["Glasses", Vector3(0.24, 0.03, 0.02), Vector3(0, 0.23, 0.205), "3a3028"]]},
}
## The look in use (the pick page's shots set it before the elder is made).
static var look: StringName = &"shepherd"


static func set_look(id: StringName) -> void:
	look = id
## Old Rowan as a real person (tools/blender/people_kit.py), for the look that was picked.
const ROWAN := "res://models/people/rowan.glb"
const PALETTE := preload("res://materials/node_palette.tres")
const STICK_COLOR := Color("6b4a2e")

const NPC_LAYER := 1 << 6
const WALK_SPEED := 3.0
const HURRY_SPEED := 6.5
## Coming to you: this near is there; hurrying from this far.
const MEET := 2.8
const HURRY_FROM := 7.0
## A moment together after hello (for reading it), and after finding you again.
const HELLO_TIME := 4.5
const FOUND_TIME := 1.5
const FOUND_LINE := "There you are! This way, when you're ready."
## Leading: right behind him he steps out, further back he slows, past LEAD_WAIT he stops for you.
const LEAD_NEAR := 4.0
const LEAD_FAR := 9.0
const LEAD_WAIT := 13.0
const LEAD_FAST := 5.2
## Further off than this for this long, he comes to find you; not again for a while after.
const STRAYED := 30.0
const STRAYED_TIME := 8.0
const FIND_AGAIN := 60.0
## His way is planned again when where he's going has moved this far, at most this often.
const REPLAN := 2.0
const REPLAN_EVERY := 0.7
const ARRIVE := 0.4
## Come this close and the elder says the step's line (again, after you've been away a while).
const TALK_RADIUS := 8.0
const LOOK_RADIUS := 14.0
const AWAY_RADIUS := 18.0
const SAY_HOLD := 7.0
## The market step before the stall's built: the elder explains, and after this long it's done.
const EXPLAIN_TIME := 6.0
## Leaving: how far off down the road before they're gone.
const LEAVE_DISTANCE := 30.0

## The step the elder is showing, and where they're going / waiting for it.
var step: StringName = &""
var target := Vector3.INF
var leaving := false
## The current step's line has been said since arriving (and you haven't wandered off since).
var said := false
## On his way to you: at first, and whenever you've wandered off.
var finding := true
## Has said hello.
var met := false

var _route := PackedVector3Array()
var _planned := Vector3.INF
var _replan_in := 0.0
var _stay := 0.0
var _lost := 0.0
var _found_ago := INF
var _paths: VillagePaths
var _parts: Dictionary[StringName, Node3D] = {}
var _rest: Dictionary[StringName, Transform3D] = {}
var _surfaces: Array[GeometryInstance3D] = []
var _model: Node3D
var _body: PersonBody
var _look_at := Vector2.ZERO
var _label: Label3D
var _terrain: Terrain3D
var _yaw := 0.0
var _phase := 0.0
var _walk_cycle := 0.0
var _speed := 0.0
var _explain_left := -1.0
var _line := ""


func _ready() -> void:
	add_to_group("elder")
	collision_layer = NPC_LAYER
	collision_mask = 0
	sync_to_physics = false
	_build_model()
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.5
	shape.shape = capsule
	shape.position.y = 0.75
	add_child(shape)
	_terrain = get_tree().get_first_node_in_group("terrain") as Terrain3D
	_yaw = rotation.y
	global_position.y = _ground_height(global_position)
	Tutorial.step_changed.connect(_on_step_changed)
	Tutorial.finished.connect(leave)
	_on_step_changed(Tutorial.current_step())


func display_name() -> String:
	return Tutorial.ELDER_NAME


func prompt() -> String:
	return "E  Talk to %s" % Tutorial.ELDER_NAME


func interact() -> void:
	if not leaving and not _line.is_empty():
		say(_line)


func set_highlighted(on: bool) -> void:
	if _body:
		_body.set_highlighted(on)
		return
	for s in _surfaces:
		s.set_instance_shader_parameter("highlight", 1.0 if on else 0.0)


## A few words over their head, for a while (as Villager.say).
func say(text: String) -> void:
	if is_instance_valid(_label):
		_label.queue_free()
	var l := Label3D.new()
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.pixel_size = 0.004
	l.font_size = 40
	l.outline_size = 12
	l.width = 900.0
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.modulate = LookObject.LINE_COLOR
	l.outline_modulate = Color(0, 0, 0, 0.55)
	add_child(l)
	l.position = Vector3.UP * 2.3
	_label = l
	var t := l.create_tween()
	t.tween_property(l, "modulate:a", 1.0, 0.25).from(0.0)
	t.tween_interval(SAY_HOLD)
	t.tween_property(l, "modulate:a", 0.0, 0.6)
	t.tween_callback(l.queue_free)


## The tour's over: goodnight, then off down the road and gone.
func leave() -> void:
	if leaving:
		return
	leaving = true
	step = &""
	say(Tutorial.GOODBYE_LINE)
	var player := _player()
	var away := global_position - player.global_position if player else -global_basis.z
	away.y = 0.0
	away = away.normalized() if away.length() > 0.01 else Vector3.FORWARD
	target = global_position + away * LEAVE_DISTANCE
	finding = false
	_stay = 0.0
	_speed = 0.0
	# (a moment for the goodbye before setting off)
	set_physics_process(false)
	get_tree().create_timer(3.0, false).timeout.connect(func() -> void:
		if is_inside_tree():
			set_physics_process(true))


# --- steps ------------------------------------------------------------------------------------

func _on_step_changed(s: StringName) -> void:
	if leaving or s == &"":
		return
	step = s
	said = false
	_explain_left = -1.0
	_line = Tutorial.line(s)
	target = spot_for(s)
	if s == &"market" and not _stall_built():
		_line = Tutorial.MARKET_UNBUILT_LINE


## Where the elder waits for step `s` (INF: stay where they are).
func spot_for(s: StringName) -> Vector3:
	var from := global_position
	match s:
		&"move":
			return from
		&"chop":
			var plain := _nearest_gatherable(&"wood")  # (every first upgrade wants plain logs)
			return _beside(plain if plain else _nearest_gatherable(&"birch"), 1.8)
		&"mine":
			return _beside(_nearest_gatherable(&"ore"), 2.2)
		&"fish":
			return _shore()
		&"tools":
			var smithy := _building(Tools.SMITHY)
			if smithy:
				var door: Node3D = smithy.call("door_point")
				return _beside(door if door else smithy, 1.6)
		&"board":
			return _beside(_first_visible("noticeboard"), 2.2)
		&"market":
			var stall := _first_visible("market_stall")
			if stall:
				return _beside(stall, 2.6)
			return _beside(_first_visible("noticeboard"), 3.0)  # (the green: where it'll stand)
		&"sleep":
			var home := get_tree().get_first_node_in_group("home")
			if home:
				var door: Node3D = home.call("door_point")
				return _beside(door if door else home, 1.4)
	return Vector3.INF


func _stall_built() -> bool:
	return _first_visible("market_stall") != null


func _first_visible(group: StringName) -> Node3D:
	for n in get_tree().get_nodes_in_group(group):
		if n is Node3D and (n as Node3D).is_visible_in_tree():
			return n
	return null


func _building(id: StringName) -> Node3D:
	for b in get_tree().get_nodes_in_group("building"):
		var def: Variant = b.get("def")
		if def != null and def.get("id") == id:
			return b
	return null


## The nearest node of `item` that's standing (gatherable now), from you or the elder.
func _nearest_gatherable(item: StringName) -> Node3D:
	var player := _player()
	var from := player.global_position if player else global_position
	var best: Node3D = null
	var best_d := INF
	for n in get_tree().get_nodes_in_group("gatherable"):
		if n.get("item") != item or not (n as Node3D).is_visible_in_tree():
			continue
		if n.has_method("is_available") and not n.call("is_available"):
			continue
		if n.has_method("can_gather") and not n.call("can_gather"):
			continue
		var d := from.distance_squared_to((n as Node3D).global_position)
		if d < best_d:
			best_d = d
			best = n
	return best


## A spot `gap` metres off `n`, on the side the elder's coming from, or as near that side as there's
## room to stand with nothing between (not in the house behind a door).
func _beside(n: Node3D, gap: float) -> Vector3:
	if n == null:
		return Vector3.INF
	var at := n.global_position
	var side := global_position - at
	side.y = 0.0
	side = side.normalized() if side.length() > 0.01 else Vector3.BACK
	for turn in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.2, -2.2, PI]:
		var p := at + side.rotated(Vector3.UP, turn) * gap
		if _room_at(p, n):
			return p
	return at + side * gap


func _room_at(p: Vector3, by: Node3D) -> bool:
	var space := get_world_3d().direct_space_state
	var feet := Vector3(p.x, _ground_height(p), p.z)
	var q := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 0.35
	q.shape = ball
	q.transform.origin = feet + Vector3.UP * 0.8
	q.collision_mask = 1
	if not space.intersect_shape(q, 1).is_empty():
		return false
	var to := Vector3(by.global_position.x, feet.y + 0.8, by.global_position.z)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(feet + Vector3.UP * 0.8, to, 1))
	return hit.is_empty() or by == hit["collider"] or by.is_ancestor_of(hit["collider"]) and not by.is_in_group("building") \
			or (hit["position"] as Vector3).distance_to(to) < 0.6


## Whether anything swimming there can be taken with the spear or the rod you have now.
func _can_fish(pond: Node) -> bool:
	return pond.get("schools").any(func(s: FishSpecies) -> bool:
		return Tools.can_work(&"spear", s.tool_tier) or Tools.can_work(&"rod", s.tool_tier))


## The shore of the nearest fishing water with something in it you can catch:
## walk in from the water toward here until it's dry land.
func _shore() -> Vector3:
	var best: Node3D = null
	var best_d := INF
	for p in get_tree().get_nodes_in_group("fish_pond"):
		if not (p as Node3D).is_visible_in_tree() or not _can_fish(p):
			continue
		var d := global_position.distance_squared_to((p as Node3D).global_position)
		if d < best_d:
			best_d = d
			best = p
	if best == null:
		return Vector3.INF
	var water: Node = best.get_parent()
	var at := best.global_position
	var toward := global_position - at
	toward.y = 0.0
	var span := toward.length()
	if span < 0.01:
		return at
	toward /= span
	for i in int(span):
		var p := at + toward * float(i)
		var ground := _ground_height(p)
		var surface: float = water.call("surface_y", p) if water and water.has_method("surface_y") else at.y
		var wet: bool = water.call("contains", p) if water and water.has_method("contains") else false
		if not wet or ground > surface + 0.15:
			return p + toward * 1.0  # (a step back from the edge)
	return global_position


# --- moving -----------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_phase += delta
	_found_ago += delta
	var player := _player()
	var away := player.global_position.distance_to(global_position) if player else 0.0
	if player and not leaving:
		_mind_you(delta, away)
	var goal := target
	if finding and player:
		goal = player.global_position
	_stay = maxf(_stay - delta, 0.0)
	_plan(goal, delta)
	var want := 0.0
	if not _route.is_empty() and _stay <= 0.0:
		want = _pace(away)
	_speed = move_toward(_speed, want, delta * 6.0)
	if want > 0.0:
		_step(delta)
		_animate_walk()
	else:
		if leaving and _route.is_empty():
			queue_free()
			return
		_animate_idle()
		if player and (away < LOOK_RADIUS or want == 0.0 and not _route.is_empty()):
			var to_p := player.global_position - global_position
			_turn_to(atan2(to_p.x, to_p.z), delta, 4.0)
		if player and met and _stay <= 0.0 and _route.is_empty():
			if away < TALK_RADIUS and not said and not _line.is_empty():
				said = true
				say(_line)
				if step == &"market" and not _stall_built():
					_explain_left = EXPLAIN_TIME
			elif away > AWAY_RADIUS:
				said = false  # (said again when you come back)
	if _explain_left > 0.0:
		_explain_left -= delta
		if _explain_left <= 0.0:
			Tutorial.complete(&"market")
	_apply_poses(delta)


## Whether he's looking for you: till he's said hello, and when you've been far off a while.
func _mind_you(delta: float, away: float) -> void:
	if finding:
		if away < MEET:
			_found()
		return
	_lost = _lost + delta if away > STRAYED and _found_ago > FIND_AGAIN else 0.0
	if _lost > STRAYED_TIME:
		_lost = 0.0
		finding = true


func _found() -> void:
	finding = false
	_found_ago = 0.0
	_planned = Vector3.INF
	_route.clear()
	if met or _line.is_empty():
		_stay = FOUND_TIME
		say(FOUND_LINE)
	else:
		_stay = HELLO_TIME
		say(Tutorial.line(&"move"))
		said = step == &"move"  # (that was its line)
	met = true
	if step == &"move":  # (he stays by you till you've had a walk about)
		target = global_position


## The way to `goal`, worked out again when that has moved.
func _plan(goal: Vector3, delta: float) -> void:
	_replan_in -= delta
	if goal == Vector3.INF:
		_route.clear()
		return
	if _planned != Vector3.INF and (_planned.distance_to(goal) < (REPLAN if finding else 0.1) or _replan_in > 0.0):
		return
	_planned = goal
	_replan_in = REPLAN_EVERY
	var there := Vector2(goal.x - global_position.x, goal.z - global_position.z).length() < ARRIVE
	if _paths == null:
		_paths = get_tree().get_first_node_in_group("village_paths") as VillagePaths
	_route = PackedVector3Array() if there else _paths.way(global_position, goal) if _paths else PackedVector3Array([goal])


## How fast he goes with you `away` metres off (0: he waits for you).
func _pace(away: float) -> float:
	if leaving:
		return WALK_SPEED
	if finding:
		return HURRY_SPEED if away > HURRY_FROM else WALK_SPEED
	var player := _player()
	if player == null or player.global_position.distance_to(target) < global_position.distance_to(target):
		return HURRY_SPEED if away > LEAD_NEAR else LEAD_FAST  # (you're ahead of him)
	if away > LEAD_WAIT or (_speed <= 0.0 and away > LEAD_FAR):
		return 0.0
	return lerpf(LEAD_FAST, WALK_SPEED, clampf(inverse_lerp(LEAD_NEAR, LEAD_FAR, away), 0.0, 1.0))


## A step along the way.
func _step(delta: float) -> void:
	var left := _speed * delta
	while left > 0.0 and not _route.is_empty():
		var to := Vector2(_route[0].x - global_position.x, _route[0].z - global_position.z)
		var d := to.length()
		if d <= maxf(left, 0.02):
			global_position.x = _route[0].x
			global_position.z = _route[0].z
			_route.remove_at(0)
			left -= d
			continue
		to /= d
		global_position.x += to.x * left
		global_position.z += to.y * left
		_turn_to(atan2(to.x, to.y), delta, 6.0)
		left = 0.0
	global_position.y = _ground_height(global_position)
	_walk_cycle += delta * (4.0 + _speed * 1.6)


func _turn_to(yaw: float, delta: float, rate: float) -> void:
	_yaw = lerp_angle(_yaw, yaw, 1.0 - exp(-rate * delta))
	rotation.y = _yaw


func _player() -> Node3D:
	return get_tree().get_first_node_in_group("player") as Node3D


func _ground_height(p: Vector3) -> float:
	var deck := Footbridge.deck_over(get_tree(), p)
	if not is_nan(deck):
		return deck
	if _terrain and _terrain.data:
		var h: float = _terrain.data.get_height(p)
		if not is_nan(h):
			return h
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 3.0, p + Vector3.DOWN * 30.0, 1)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	return float(hit["position"].y) if not hit.is_empty() else p.y


# --- model ------------------------------------------------------------------------------------

func _build_model() -> void:
	var def: Dictionary = LOOKS.get(look, LOOKS[&"shepherd"])
	if def == LOOKS[&"shepherd"] and ResourceLoader.exists(ROWAN):
		_model = (load(ROWAN) as PackedScene).instantiate() as Node3D
		_model.name = "Model"
		add_child(_model)
		_body = PersonBody.of(_model)
		_body.play(&"staff_idle")
		return
	_model = (load("res://models/village/villager_%s.glb" % def["model"]) as PackedScene).instantiate() as Node3D
	_model.name = "Model"
	add_child(_model)
	for m in _model.find_children("*", "MeshInstance3D", true, false):
		(m as MeshInstance3D).material_override = PALETTE
		_surfaces.append(m)
	for part in [&"Body", &"Head", &"ArmL", &"ArmR", &"LegL", &"LegR"]:
		var n := _model.find_child(String(part), true, false) as Node3D
		if n:
			_parts[part] = n
			_rest[part] = n.transform
	_dress(def)
	_add_stick()


## The box round a part's meshes, in the elder's own space.
func _part_box(part: StringName) -> AABB:
	var n: Node3D = _parts.get(part)
	if n == null:
		return AABB()
	var box := AABB()
	var first := true
	var meshes: Array = [n] if n is MeshInstance3D else []
	meshes.append_array(n.find_children("*", "MeshInstance3D", true, false))
	for m: MeshInstance3D in meshes:
		var xf := global_transform.affine_inverse() * m.global_transform
		var b := xf * m.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


func _plain(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.95
	return mat


## The look's own bits: hats and props hidden, parts recoloured, boxes added on the head.
func _dress(def: Dictionary) -> void:
	for part_name in def["hide"]:
		var n := _model.find_child(part_name, true, false) as Node3D
		if n:
			n.visible = false
	for part_name in def["recolor"]:
		var m := _model.find_child(part_name, true, false) as MeshInstance3D
		if m:
			m.material_override = _plain(Color(def["recolor"][part_name]))
	var head: Node3D = _parts.get(&"Head")
	if head == null:
		return
	for b in def["boxes"]:
		var box := MeshInstance3D.new()
		box.name = "Elder" + String(b[0])
		var mesh := BoxMesh.new()
		mesh.size = b[1]
		box.mesh = mesh
		box.material_override = _plain(Color(b[3]))
		box.position = b[2]
		head.add_child(box)
		_surfaces.append(box)


## A walking stick by the right hand, from the ground to just above it.
func _add_stick() -> void:
	var arm := _part_box(&"ArmR")
	var x := arm.get_center().x if arm.size != Vector3.ZERO else -0.3
	var top := arm.position.y + 0.15 if arm.size != Vector3.ZERO else 0.95
	var stick := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.022
	c.bottom_radius = 0.018
	c.height = top
	stick.mesh = c
	stick.material_override = _plain(STICK_COLOR)
	stick.name = "Stick"
	add_child(stick)
	stick.position = Vector3(x * 1.12, top / 2.0, 0.16)


# --- poses (as Villager's) --------------------------------------------------------------------

var _targets: Dictionary[StringName, Transform3D] = {}


func _pose(part: StringName, x: float, z := 0.0, offset := Vector3.ZERO) -> void:
	if not _parts.has(part):
		return
	var rest := _rest[part]
	_targets[part] = Transform3D(rest.basis * Basis.from_euler(Vector3(x, 0.0, z)), rest.origin + offset)


func _apply_poses(delta: float) -> void:
	var k := 1.0 - exp(-10.0 * delta)
	for part in _targets:
		var n := _parts[part]
		n.transform = n.transform.interpolate_with(_targets[part], k)


func _animate_walk() -> void:
	if _body:
		_body.talking = is_instance_valid(_label)
		_body.look(0.0, 0.0)
		_look_at = Vector2.ZERO
		_body.walk(_speed, &"staff_walk")
		return
	var s := sin(_walk_cycle)
	var a := clampf(_speed / WALK_SPEED, 0.25, 1.2) * 0.8  # (an old man's shorter stride)
	_pose(&"LegL", s * 0.6 * a)
	_pose(&"LegR", -s * 0.6 * a)
	_pose(&"ArmL", -s * 0.4 * a, -0.08)
	_pose(&"ArmR", s * 0.15 * a, 0.08)
	_pose(&"Body", 0.1, s * 0.03 * a, Vector3(0, absf(cos(_walk_cycle)) * 0.04 * a, 0))
	var stick := get_node_or_null("Stick") as Node3D
	if stick:
		stick.rotation.x = -s * 0.15 * a


func _animate_idle() -> void:
	if _body:
		_body.talking = is_instance_valid(_label)
		_body.joy = 0.4 if _body.talking else 0.1
		_body.play(&"staff_talk" if _body.talking else &"staff_idle")
		var want := Vector2.ZERO
		var player := _player()
		if player and player.global_position.distance_to(global_position) < LOOK_RADIUS:
			var to := global_basis.inverse() * (player.global_position + Vector3.UP * 1.5 - _body.eyes())
			var yaw := atan2(to.x, to.z)
			if absf(yaw) < 2.0:
				want = Vector2(clampf(yaw, -1.0, 1.0), clampf(-atan2(to.y, Vector2(to.x, to.z).length()), -0.4, 0.4))
		_look_at = _look_at.lerp(want, 0.1)
		_body.look(_look_at.x, _look_at.y)
		return
	var breathe := sin(_phase * 2.0)
	_pose(&"Body", 0.08, 0.0, Vector3(0, breathe * 0.008, 0))  # (a slight stoop)
	_pose(&"ArmL", 0.04 * breathe, -0.08)
	_pose(&"ArmR", -0.1, 0.08)
	_pose(&"LegL", 0.0)
	_pose(&"LegR", 0.0)
	var stick := get_node_or_null("Stick") as Node3D
	if stick:
		stick.rotation.x = lerpf(stick.rotation.x, 0.0, 0.1)
