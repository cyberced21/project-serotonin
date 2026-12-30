class_name PersonBody
extends Node
## A villager's body (plans/old-town.md, phase 4): a skinned person (tools/blender/people_kit.py)
## moved by the clips everyone shares (tools/blender/people_clips.py). Whoever owns one says what
## it's doing (`play`, `hold`), where it's looking (`look`) and whether it's talking; blinking,
## the mouth and the tools in hand follow from that. A child of the model it moves.

const CLIPS := "res://models/people/clips.glb"
## The hips' height on the skeleton the clips were made on: longer legs take longer steps.
const HIPS := 0.885
## How fast each walk covers ground at its own speed (m/s, printed by people_clips.py).
const PACE := {&"walk": 1.02, &"stroll": 1.0, &"carry": 0.64, &"brisk": 3.07, &"staff_walk": 1.02, &"staff_brisk": 3.07}
## The clips that end; the rest go round.
const ONCE: Array[StringName] = [&"throw", &"gather"]
## What's in hand during each clip.
const HELD := {&"hammer": [&"hammer", &"tongs"], &"chop": [&"axe"], &"stoke": [&"poker"], &"fish": [&"rod"], &"saw": [&"saw"],
	&"sweep": [&"broom"], &"wipe": [&"cloth"], &"fiddle": [&"fiddle", &"bow"],
	&"staff_idle": [&"staff"], &"staff_talk": [&"staff"], &"staff_walk": [&"staff"], &"staff_brisk": [&"staff"]}
## How much nearer than their mark they stand to reach the work (metres; the marks were set for
## the toys, and the tools have grown).
const NEARER := {&"hammer": 0.42, &"chop": -0.2, &"knead": 0.65, &"grind": 0.55, &"dunk": 0.65, &"stoke": 0.1, &"tend": 0.3, &"hang": 0.15, &"sort": 0.2, &"wipe": 0.45}
const SITTING: Array[StringName] = [&"sit", &"sit_talk", &"sit_drink", &"throw"]
## How high the seats are: short legs dangle, long ones fold.
const SEAT := 0.47
## Faces only move where you can see them.
const FACE_RANGE := 20.0

static var _library: AnimationLibrary
static var _tools: Dictionary[StringName, Array] = {}  # name: [bone, mesh, transform on the bone]
static var _glow: StandardMaterial3D

var skeleton: Skeleton3D
var clip: StringName = &""
## Moving their mouth.
var talking := false
## Beaming (0..1), over the small smile everyone wears.
var joy := 0.0

var _anim: AnimationPlayer
var _turn: HeadTurn
var _meshes: Array[MeshInstance3D] = []
var _held: Dictionary[StringName, MeshInstance3D] = {}
var _extra: Array[StringName] = []
var _hold_at := -1.0
var _held_at := 0.0
var _quick := 16.0
var _shift := Vector3.ZERO
var _blink_in := 2.0
var _clock := randf() * 100.0
var _smile := 0.0


## The body of `model` if it's a person (it has a skeleton), else null: today's box villagers.
static func of(model: Node3D) -> PersonBody:
	var found := model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return null
	var b := PersonBody.new()
	b.name = "PersonBody"
	b.skeleton = found[0]
	model.add_child(b)
	return b


func _ready() -> void:
	_load_shared()
	skeleton.motion_scale = skeleton.get_bone_global_rest(skeleton.find_bone("pelvis")).origin.y / HIPS
	for m: MeshInstance3D in skeleton.find_children("*", "MeshInstance3D", true, false):
		_meshes.append(m)
	_anim = AnimationPlayer.new()
	_anim.name = "Clips"
	add_child(_anim)
	_anim.root_node = _anim.get_path_to(get_parent())
	_anim.add_animation_library(&"", _library)
	_turn = HeadTurn.new()
	_turn.name = "HeadTurn"
	skeleton.add_child(_turn)
	play(&"idle")
	_anim.advance(randf() * 2.0)  # (nobody breathes in step)


static func _load_shared() -> void:
	if _library != null:
		return
	var made := (load(CLIPS) as PackedScene).instantiate()
	var player := made.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	_library = player.get_animation_library(player.get_animation_library_list()[0])
	for n in _library.get_animation_list():
		_library.get_animation(n).loop_mode = Animation.LOOP_NONE if n in ONCE else Animation.LOOP_LINEAR
	for m: MeshInstance3D in made.find_children("Tool_*", "MeshInstance3D", true, false):
		var hand := m.get_parent()
		while hand != null and not hand is BoneAttachment3D:
			hand = hand.get_parent()
		if hand != null:
			var at := m.transform
			var up := m.get_parent() as Node3D
			while up != hand:
				at = up.transform * at
				up = up.get_parent() as Node3D
			_tools[StringName(String(m.name).trim_prefix("Tool_"))] = [(hand as BoneAttachment3D).bone_name, m.mesh, at]
	made.free()
	_glow = StandardMaterial3D.new()
	_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_glow.albedo_color = Color(0.11, 0.09, 0.05)


## From now on it only moves when its owner calls `step`: the crowd, where far ones move less often.
func by_steps() -> void:
	set_process(false)
	_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL


## Moves on by `delta` seconds (by_steps); `heads`: whether the head turns too (not worth it far off).
func step(delta: float, heads := true) -> void:
	_turn.active = heads
	_anim.advance(delta)
	_process(delta)


## Goes over to `c` (nothing happens if it's already doing it), `speed` times as fast as it was made.
func play(c: StringName, speed := 1.0, blend := 0.3) -> void:
	_hold_at = -1.0
	_shift = _place(c)
	_anim.speed_scale = speed
	if c == clip and _anim.is_playing():
		return
	clip = c
	_anim.play(c, blend)
	_show_held()


## Walks (hurrying, when it has to) at `speed` m/s without the feet sliding.
func walk(speed: float, gait := &"walk") -> void:
	var g := gait
	var fast: StringName = &"staff_brisk" if gait == &"staff_walk" else &"brisk"
	if speed > 2.0 or (clip == fast and speed > 1.7):
		g = fast
	play(g, maxf(speed, 0.2) / (float(PACE[g]) * skeleton.motion_scale), 0.25)


## Stops part way through `c` (`at`, 0..1), easing there: a cutscene leading each stroke.
## `quick`: how fast it gets there (INF: at once, for a scene that moves it along itself).
func hold(c: StringName, at: float, quick := 16.0) -> void:
	if c != clip or not _anim.is_playing():
		play(c, 1.0, 0.25)
		_held_at = 0.0
	elif _hold_at < 0.0:
		_held_at = _anim.current_animation_position
	_anim.speed_scale = 1.0  # (it's put back every frame: at a standstill the last clip would never blend away)
	_quick = quick
	_shift = Vector3.ZERO  # (the scene has put them where they should be)
	_hold_at = at * _library.get_animation(c).length


## Where the body goes from its owner's mark during `c`: up to the work, onto the seat, down on the
## mattress.
func _place(c: StringName) -> Vector3:
	if c == &"sleep":
		return Vector3(0, 0.12, 0)
	if c in SITTING:
		var k := skeleton.motion_scale
		return Vector3(0, SEAT + 0.1 * k - 0.526 * k, 0.257 * k - 0.05)
	return Vector3(0, 0, NEARER.get(c, 0.0))


## How far through its clip it is, 0..1.
func progress() -> float:
	return _anim.current_animation_position / _anim.current_animation_length if _anim.is_playing() else 1.0


## Turns the head: `yaw` to their left, `pitch` down (radians), over whatever the clip does.
func look(yaw: float, pitch: float) -> void:
	_turn.yaw = yaw
	_turn.pitch = pitch


## Things in hand besides the clip's own (a mug at the tavern).
func also_hold(what: Array[StringName]) -> void:
	if what != _extra:
		_extra = what
		_show_held()


func set_highlighted(on: bool) -> void:
	for m in _meshes:
		m.material_overlay = _glow if on else null


## Where a hand is.
func hand(left := false) -> Vector3:
	var bone := skeleton.find_bone("hand_l" if left else "hand_r")
	return skeleton.global_transform * skeleton.get_bone_global_pose(bone).origin


func eyes() -> Vector3:
	return skeleton.global_transform * (skeleton.get_bone_global_pose(skeleton.find_bone("head")).origin + Vector3.UP * 0.1)


## The far end of a thing in hand (the tongs' jaws, the hammer's head), or INF.
func tool_tip(what: StringName) -> Vector3:
	if not holding(what):
		return Vector3.INF
	var m := _held[what]
	var box := m.get_aabb()
	var long := box.get_longest_axis_index()
	var tip := box.get_center()
	tip[long] = box.end[long] if absf(box.end[long]) > absf(box.position[long]) else box.position[long]
	return m.global_transform * tip


func holding(what: StringName) -> bool:
	return _held.has(what) and _held[what].visible


func _show_held() -> void:
	var now: Array = HELD.get(clip, []) + _extra
	for h in _held:
		_held[h].visible = h in now
	for t: StringName in now:
		if _held.has(t) or not _tools.has(t):
			continue
		var on := BoneAttachment3D.new()
		on.name = "Hold%s" % String(t).to_pascal_case()
		skeleton.add_child(on)
		on.bone_name = _tools[t][0]
		var m := MeshInstance3D.new()
		m.mesh = _tools[t][1]
		m.transform = _tools[t][2]
		on.add_child(m)
		_held[t] = m


func _process(delta: float) -> void:
	_clock += delta
	var model := get_parent() as Node3D
	model.position = _shift if clip == &"sleep" else model.position.lerp(_shift, 1.0 - exp(-7.0 * delta))
	if _hold_at >= 0.0:
		_held_at = _hold_at if is_inf(_quick) else lerpf(_held_at, _hold_at, 1.0 - exp(-_quick * delta))
		_anim.seek(_held_at, true)
	var cam := get_viewport().get_camera_3d()
	if cam == null or not skeleton.is_visible_in_tree() or cam.global_position.distance_to(skeleton.global_position) > FACE_RANGE:
		return
	_blink_in -= delta
	if _blink_in < -0.16:
		_blink_in = randf_range(1.5, 5.5) if randf() > 0.15 else 0.12  # (now and then twice)
	var lids := 1.0 if clip == &"sleep" else clampf(1.3 - absf(_blink_in + 0.08) / 0.055, 0.0, 1.0) if _blink_in < 0.0 else 0.0
	# words come in runs, with a breath between
	var word := maxf(sin(_clock * 17.0) * 0.6 + sin(_clock * 11.3) * 0.4, 0.0) * (1.0 if sin(_clock * 1.7) > -0.5 else 0.0)
	_smile = move_toward(_smile, clampf(0.2 + joy, 0.0, 1.0), delta * 3.0)
	_face(&"blink", lids)
	_face(&"talk", word * 0.38 if talking else 0.12 * joy)
	_face(&"smile", _smile)


func _face(shape: StringName, v: float) -> void:
	for m in _meshes:
		var i := m.find_blend_shape_by_name(shape)
		if i >= 0:
			m.set_blend_shape_value(i, v)


## The head turned after the clip has posed it, the neck taking a third.
class HeadTurn extends SkeletonModifier3D:
	var yaw := 0.0
	var pitch := 0.0

	func _process_modification_with_delta(_delta: float) -> void:
		if absf(yaw) + absf(pitch) < 0.001:
			return
		var s := get_skeleton()
		for part: Array in [["neck_01", 0.35], ["head", 0.65]]:
			var b := s.find_bone(part[0])
			var pose := s.get_bone_global_pose(b)
			var side := Vector3.RIGHT.rotated(Vector3.UP, yaw)
			var turn := Basis(side, pitch * float(part[1])) * Basis(Vector3.UP, yaw * float(part[1]))
			s.set_bone_global_pose(b, Transform3D(turn * pose.basis, pose.origin))
