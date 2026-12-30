extends "res://scripts/voxel_hill/voxel_hill.gd"
## The playground (plans/fundamentals.md): a small test map for trying one mechanic at a time
## without loading the valley. Loads in seconds and is always fresh: nothing you dig is kept.
##
##   west:   where you start, facing east
##   centre-north: the V cut's test grove (plans/v-cut.md): a row per feel to try, each with a
##           birch, an oak and a pine, a sign naming it; they grow back in seconds
##   north:  a row of every tree and rock as they are today; then the gathering skill yard
##           (plans/fundamentals.md): a column per weak-spot style (WeakSpot.STYLES), each with
##           two trees and two rocks. They grow back in seconds. F6 turns the rhythm off and on.
##   middle: a block of voxel rock 16 m tall to dig (the test hill's layers and veins), a tunnel in
##   south:  voxel steps rising 0.6 to 1.8 m at a time (mantling on rounded, dug-looking lips),
##           box steps 0.5 to 2.5 m (jumping, mantling), platforms with gaps 2 to 8 m (jumps, flings),
##           and posts 6 to 20 m tall with a beam between two of them (grapple targets)
##   south-east: a pond to fish in (PlaygroundPond, plans/spear.md)
##
## Digging (plans/fundamentals.md, step 4): DIG_STYLES to compare, F7 for the next (it starts
## over), shown on a sign by the start. Or --dig-style=N on the command line.
##
## Every tool at its best tier, and the grappling hook. F5 starts it over; fall off the map and you're put back.
## Esc pauses, as in a world: Quit to Menu is there.
##   godot --path . res://scenes/playground/playground.tscn
## (Or Playground on the main menu, in debug builds.)

const SCENE := "res://scenes/playground/playground.tscn"
const PLAYGROUND_GENERATOR := preload("res://scripts/playground/playground_generator.gd")
const START := Vector3(-30.0, 0.0, -9.0)
const FALL_Y := -20.0
const TREES := ["res://scenes/tree.tscn", "res://scenes/birch_tree.tscn", "res://scenes/oak_tree.tscn",
	"res://scenes/pine_tree.tscn"]
const ROCKS := ["res://scenes/rock.tscn", "res://scenes/coal_rock.tscn", "res://scenes/iron_rock.tscn",
	"res://scenes/gold_rock.tscn", "res://scenes/crystal_rock.tscn"]
## Steps: their heights (m), side by side going east from STEPS_AT.
const STEPS := [0.5, 0.9, 1.3, 1.7, 2.1, 2.5]
const STEPS_AT := Vector3(-30.0, 0.0, 16.0)
## Platforms 2 m tall, each GAPS[i] m past the last, going east from GAPS_AT.
const GAPS := [2.0, 3.0, 4.0, 6.0, 8.0]
const GAPS_AT := Vector3(-30.0, 0.0, 30.0)
## Posts: their heights (m), going east from POSTS_AT; a beam joins the last two.
const POSTS := [6.0, 10.0, 14.0, 20.0, 20.0]
const POSTS_AT := Vector3(14.0, 0.0, 24.0)
## The gathering skill yard: a column per weak-spot style going east from YARD_AT, YARD_STEP
## apart; in each, two trees and (further south) two rocks, 4 m apart. Plain ones, as tough as
## your best tool, so every hit bites the same one cut and the skill's the difference. Quick regrowth.
const YARD_AT := Vector3(-40.0, 0.0, -34.0)
const YARD_STEP := 11.0
const YARD_TREES := ["res://scenes/tree.tscn", "res://scenes/tree.tscn"]
const YARD_ROCKS := ["res://scenes/rock.tscn", "res://scenes/rock.tscn"]
const YARD_REGROW := 4.0
## The V cut's test grove (plans/v-cut.md): rows going south from GROVE_AT, GROVE_ROW apart; in
## each, a birch, an oak and a pine, GROVE_STEP apart going east, cut with that row's feel.
const GROVE_AT := Vector3(-16.0, 0.0, -22.0)
const GROVE_ROW := 6.0
const GROVE_STEP := 5.0
const GROVE_TREES := ["res://scenes/birch_tree.tscn", "res://scenes/oak_tree.tscn", "res://scenes/pine_tree.tscn"]
const GROVE_REGROW := 5.0
## The feels to try: a name for the sign, a line on what to notice, and the knobs (ResourceNode.set_v_feel).
const V_FEELS := [
	{"name": "A  The game's", "line": "neat pays: a clean V is quick, a sloppy one slow", "feel": {}},
	{"name": "B  Slow and chunky", "line": "few heavy strokes, each a big wedge", "feel": {"stroke_bite": 5.4, "clean_v_bite": 1.2}},
	{"name": "C  Rhythm", "line": "the beat matters more (tap as the axe settles)", "feel": {"v_beat_step": 0.45, "v_beat_max": 3}},
	{"name": "D  No beat", "line": "timing does nothing: just aim", "feel": {"v_beat_step": 0.0}},
]
## Ways to dig, to compare: the voxels' size (m), a bite's radius (m) with the pick a layer needs
## and how much more a tier above, and its shape (VoxelHill.bite_shape).
const DIG_STYLES := [
	{"name": "Today", "voxel": 0.5, "bite": 0.45, "tier_bite": 0.08, "shape": &"lumpy"},
	{"name": "Big bites", "voxel": 0.5, "bite": 0.75, "tier_bite": 0.06, "shape": &"round"},
	{"name": "Big bites, fine ground", "voxel": 0.25, "bite": 0.75, "tier_bite": 0.06, "shape": &"round"},
]
static var dig_style := 2
static var _args_read := false

var course: Node3D
var _step_mat: StandardMaterial3D
var _target_mat: StandardMaterial3D


func _enter_tree() -> void:
	if not _args_read:
		_args_read = true
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--dig-style="):
				dig_style = clampi(int(a.get_slice("=", 1)), 0, DIG_STYLES.size() - 1)
	var style: Dictionary = DIG_STYLES[dig_style]
	voxel = style["voxel"]
	bite = style["bite"]
	tier_bite = style["tier_bite"]
	bite_shape = style["shape"]
	area = AABB(Vector3(-48, -8, -48), Vector3(96, 40, 96))
	bedrock_y = -6.0
	save_key = &"playground"
	folder = Worlds.root.path_join("playground")
	DirAccess.make_dir_recursive_absolute(folder)
	for f in ["voxels.sqlite", "voxels.sqlite-wal", "voxels.sqlite-shm", "save.json"]:
		var p := ProjectSettings.globalize_path(folder.path_join(f))
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	SaveGame.use_file(folder.path_join("save.json"))
	Worlds.visiting = "Playground"


func _ready() -> void:
	super._ready()
	for tool: StringName in Tools.LADDER:
		Tools.set_tier(tool, Tools.max_tier(tool))
	DayNight.time = 0.4
	Grapple.enabled = true
	GatherSkill.on = true
	_build_course()


func _exit_tree() -> void:
	GatherSkill.on = false  # (prototypes: the valley plays as before)
	Grapple.enabled = false
	Worlds.visiting = ""


func _make_generator() -> Object:
	var gen: Object = PLAYGROUND_GENERATOR.new()
	gen.set("voxel_size", voxel)
	gen.call("setup", SEED)
	return gen


## Nothing is kept: every visit starts fresh.
func save_ground(_wait := false) -> void:
	pass


func _place_player() -> void:
	_meadow_beyond()
	_player = get_parent().get_node_or_null("Player") as Node3D
	if _player:
		_player.position = START + Vector3.UP * 1.2
		_player.rotation = Vector3(0, -PI / 2, 0)  # facing east, at the block
		_player.process_mode = Node.PROCESS_MODE_DISABLED
		_viewer.reparent(_player, false)
		_viewer.position = Vector3.ZERO
	Ground.voxels = self


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if _player and not _held and _player.global_position.y < FALL_Y:
		_put_back()


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key and key.pressed and not key.echo and key.keycode == KEY_F5:
		get_tree().reload_current_scene()
	elif key and key.pressed and not key.echo and key.keycode == KEY_F7:
		dig_style = (dig_style + 1) % DIG_STYLES.size()
		get_tree().reload_current_scene()
	elif key and key.pressed and not key.echo and key.keycode == KEY_F6 and _player:
		GatherSkill.on = not GatherSkill.on
		PopupText.spawn(self, _player.global_position + Vector3.UP * 2.0,
			"Rhythm %s" % ("on" if GatherSkill.on else "off"), GatherSkill.BEAT_COLOR, 10)


func _put_back() -> void:
	_player.global_position = START + Vector3.UP * 1.2
	if _player is CharacterBody3D:
		(_player as CharacterBody3D).velocity = Vector3.ZERO


# --- the course ---------------------------------------------------------------------------------

func _build_course() -> void:
	course = Node3D.new()
	course.name = "Course"
	add_child(course)
	_step_mat = _mat(Color(0.86, 0.8, 0.7))
	_target_mat = _mat(Color(0.3, 0.62, 0.66))
	var kinds: Array = TREES + ROCKS
	for i in kinds.size():
		_put(kinds[i], Vector3(-40.0 + i * 5.0, 0.0, -44.0))
	_sign("Every kind, as today", Vector3(-44.0, 2.4, -44.0))
	_build_yard()
	_build_grove()
	_sign("Dig anywhere", Vector3(10.0, 3.0, -16.0))
	_sign("Digging: %s  (F7: next)" % DIG_STYLES[dig_style]["name"], START + Vector3(4.0, 2.4, -2.0))
	var below := 0.0
	for step: Vector2 in PLAYGROUND_GENERATOR.terrace_steps():
		_sign("+%.1f m" % (step.y - below), Vector3(step.x + 2.0, step.y + 0.8, PLAYGROUND_GENERATOR.TERRACE.end.y + 0.5))
		below = step.y
	_sign("Voxel steps", Vector3(10.0, 1.6, 11.0))
	var x := STEPS_AT.x
	for h: float in STEPS:
		_block(Vector3(x + 1.0, h / 2.0, STEPS_AT.z), Vector3(2.0, h, 3.0), _step_mat)
		_sign("%.1f m" % h, Vector3(x + 1.0, h + 0.5, STEPS_AT.z - 1.8))
		x += 3.0
	x = GAPS_AT.x
	_block(Vector3(x + 1.5, 1.0, GAPS_AT.z), Vector3(3.0, 2.0, 3.0), _step_mat)
	x += 3.0
	for g: float in GAPS:
		x += g
		_block(Vector3(x + 1.5, 1.0, GAPS_AT.z), Vector3(3.0, 2.0, 3.0), _step_mat)
		_sign("%.0f m gap" % g, Vector3(x - g / 2.0, 2.6, GAPS_AT.z - 1.8))
		x += 3.0
	x = POSTS_AT.x
	var tops: Array[Vector3] = []
	for h: float in POSTS:
		_block(Vector3(x, h / 2.0, POSTS_AT.z), Vector3(1.2, h, 1.2), _target_mat)
		_sign("%.0f m" % h, Vector3(x, h + 0.6, POSTS_AT.z))
		tops.append(Vector3(x, h, POSTS_AT.z))
		x += 6.0
	var a := tops[tops.size() - 2]
	var b := tops[tops.size() - 1]
	_block((a + b) / 2.0 - Vector3.UP * 0.4, Vector3(b.x - a.x, 0.5, 0.5), _target_mat)
	course.add_child(PlaygroundPond.make())
	_sign("Fish: wade in from the west, or from the bank (east)", Vector3(PlaygroundPond.CENTER.x, 2.2, PlaygroundPond.CENTER.y - PlaygroundPond.RADIUS - 0.8))
	_fence()


## A low wall round the edge of the voxels, so you can't walk off where the ground ends.
func _fence() -> void:
	var half := area.size.x / 2.0 - 1.0
	for s in 4:
		var along := Vector3(1, 0, 0) if s % 2 == 0 else Vector3(0, 0, 1)
		var out := Vector3(0, 0, 1) if s % 2 == 0 else Vector3(1, 0, 0)
		var sign_ := 1.0 if s < 2 else -1.0
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = along * half * 2.0 + out * 0.5 + Vector3.UP * 30.0
		cs.shape = box
		body.add_child(cs)
		body.position = out * half * sign_ + Vector3.UP * 14.0
		course.add_child(body)


## The gathering skill yard: each weak-spot style on two trees and two rocks, side by side.
func _build_yard() -> void:
	for c in WeakSpot.STYLES.size():
		var style: StringName = WeakSpot.STYLES[c]
		var at := YARD_AT + Vector3(c * YARD_STEP, 0.0, 0.0)
		_sign(WeakSpot.NAMES[style], at + Vector3(2.0, 3.6, -3.0))
		for i in YARD_TREES.size():
			_put(YARD_TREES[i], at + Vector3(i * 4.0, 0.0, 0.0), style)
		for i in YARD_ROCKS.size():
			_put(YARD_ROCKS[i], at + Vector3(i * 4.0, 0.0, 7.0), style)


## The V cut's test grove (plans/v-cut.md): a row per feel, a sign at its head.
func _build_grove() -> void:
	_sign("The V cut: aim at the top or bottom lip of the V, in turn", GROVE_AT + Vector3(4.0, 4.4, -4.0))
	for r in V_FEELS.size():
		var row: Vector3 = GROVE_AT + Vector3(0.0, 0.0, r * GROVE_ROW)
		_sign("%s\n%s" % [V_FEELS[r]["name"], V_FEELS[r]["line"]], row + Vector3(-4.0, 2.6, 0.0))
		for i in GROVE_TREES.size():
			var t := _put(GROVE_TREES[i], row + Vector3(i * GROVE_STEP, 0.0, 0.0))
			t.set("respawn_time", GROVE_REGROW)
			t.call("set_v_feel", V_FEELS[r]["feel"])
			t.set_meta("v_feel", V_FEELS[r]["name"])


func _put(path: String, at: Vector3, style := &"") -> Node3D:
	var n := (load(path) as PackedScene).instantiate() as Node3D
	n.position = at
	n.rotation.y = randf() * TAU
	if style != &"":
		n.set("spot_style", style)
		n.set("respawn_time", YARD_REGROW)
		n.set("tool_tier", Tools.max_tier(n.get("tool_type")))
	course.add_child(n)
	return n


func _block(at: Vector3, size: Vector3, m: Material) -> void:
	var body := StaticBody3D.new()
	body.position = at
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = m
	body.add_child(mi)
	course.add_child(body)


func _sign(text: String, at: Vector3) -> void:
	var l := Label3D.new()
	l.text = text
	l.position = at
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.font_size = 48
	l.pixel_size = 0.006
	l.outline_size = 12
	course.add_child(l)


static func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	return m
