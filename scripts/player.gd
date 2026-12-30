extends CharacterBody3D
## First-person player: WASD to stroll, mouse to look, Shift to jog, Space to jump,
## Ctrl / C to crouch, jump at a ledge while moving forward to mantle,
## hold E / left-click to gather whatever the crosshair is on. E on a villager talks to them
## instead (left-click never swings at villagers). Water in front of you brings out the spear
## (SpearFishing) or the rod (RodFishing), whichever you've chosen; the rod has the buttons while it's out.
## Esc frees the mouse; clicking the game captures it again.
## Mouse-look runs in _unhandled_input (raw events).
## Physics interpolation is on for the body; the eye (Head) is placed every rendered frame from the
## body's interpolated position plus the current look angles, so the view is smooth at any frame
## rate and mouse look never lags a tick. Head bob, landing dip and strafe lean are added there, and
## the held tool sways with mouse movement and bobs with your steps (see _process).
## Movement is calm (plans/calm-feel.md): you ease into a stroll or a jog and settle to a stop,
## no rush, no momentum tricks. See _move.
## The node is hit on the *impact frame* of the swing, not when the button is pressed —
## lining the sound and the tool biting in up with the animation is what makes it feel solid.

@export_group("Look")
@export var mouse_sensitivity := 0.0025
@export_range(1.0, 89.0) var max_pitch_deg := 88.0

@export_group("Ground")
## An unhurried stroll, and the relaxed jog Shift gives (named sprint for the input action).
@export var walk_speed := 3.8
@export var sprint_speed := 5.5
## Easing into a stroll (about 0.3 s to full speed) and settling to a stop (about 0.25 s).
@export var ground_accel := 13.0
@export var ground_friction := 18.0

@export_group("Air")
@export var air_accel := 6.0
@export var jump_velocity := 5.6
## Gravity is multiplied by this while falling (a little: a soft, unhurried arc).
@export var fall_gravity_mult := 1.3
## Releasing jump early multiplies upward speed by this (short hop vs. full jump).
@export_range(0.0, 1.0) var jump_cut := 0.5
## Jump still works this long after walking off a ledge.
@export var coyote_time := 0.1
## A jump pressed this long before landing still fires on landing.
@export var jump_buffer := 0.12

@export_group("View feel")
## Gentle up-and-down of the eye with your steps (m at a full jog; 0 = off).
@export var head_bob := 0.03
## How much the view dips when you land (per m/s of fall speed).
@export var landing_dip := 0.012
## Roll toward the side you strafe (degrees).
@export var strafe_lean_deg := 1.2
## How far the held tool lags behind mouse movement.
@export var tool_sway := 1.0

@export_group("Water")
## Speed multiplier when wading at full depth (scales in with depth).
@export var wade_slow := 0.5
## Depth (m) at which wading is at its slowest.
@export var wade_full_depth := 0.9

@export_group("Swim")
## Water deeper than this (m, surface to bed) is swum, not waded (plans/water.md). The lake's and
## the ponds' shelves (0.9 m) stay wading water.
@export var swim_depth := 1.35
## A calm paddle, and the steadier crawl Shift gives.
@export var swim_speed := 2.2
@export var swim_sprint_speed := 3.2
## Easing into a stroke and gliding to a stop: water is slower to both than the ground.
@export var swim_accel := 3.5
## How far the eye rides above the water while floating (m).
@export var swim_eye_above := 0.14
## How hard the water lifts you back to floating (a spring, critically damped, so you dip in from a
## jump and come back up without bobbing on).
@export var swim_buoyancy := 14.0
## Under the water: how hard it slows you (m/s²), and with nothing pressed, how fast you drift
## back up (m/s).
@export var swim_drag := 12.0
@export var swim_drift := 0.8
## Seconds of breath under water, and to get it all back at the surface.
@export var breath_time := 25.0
@export var breath_refill := 4.0

@export_group("Crouch")
@export var crouch_speed := 2.5
## Seconds to go fully down / up.
@export var crouch_transition := 0.12
@export_group("Mantle")
## How far ahead a wall is detected.
@export var mantle_reach := 0.8
## Ledges lower than this (above the feet) are just stepped/jumped onto.
@export var mantle_min_height := 0.45
@export var mantle_max_height := 2.2
## Walking into a ledge up to this high (m) climbs it without a jump (plans/fundamentals.md).
@export var mantle_walk_height := 1.3
## Pull-up time per metre of height.
@export var mantle_time_per_m := 0.18
## Ledges up to this high (a porch step, a dock's edge, a kerb) you just walk up onto.
@export var step_height := 0.4

@export_group("Gathering")
## How far the crosshair reaches (m).
@export var reach := 2.4
## How far away you can talk to a villager (m).
@export var interact_reach := 3.2
@export var swing_sfx: AudioStream
## Per-tool layered sounds (audio/mining/), by tool id: the strike whoosh (instead of swing_sfx)
## and the wind-up (a handle creak).
@export var tool_swing_layers: Dictionary[StringName, SoundLayers] = {}
@export var tool_windup_layers: Dictionary[StringName, SoundLayers] = {}
## Tool models (.glb, handle from the origin up +Y). Replace the greybox tools when set.
@export var pickaxe_model: PackedScene
@export var axe_model: PackedScene
@export var spear_model: PackedScene
@export var sickle_model: PackedScene

@export_group("Swing timing")
@export var windup_time := 0.13
@export var strike_time := 0.05
@export var recover_time := 0.16
@export var swing_cooldown := 0.12
@export var move_slow_while_swinging := 0.3
## Power swing (a woodcutting talent): hold this long on a tree for a full charge; you move this
## much slower while charging. A tap still swings as usual.
@export var power_charge_time := 1.0
@export var move_slow_while_charging := 0.4
## Momentum (a woodcutting talent): each tree felled within this many seconds of the last makes
## the axe this much faster, up to this many times.
@export var momentum_window := 10.0
@export var momentum_step := 0.15
@export var momentum_max := 3

@export_group("Bite")
## How far the tool sinks into the node on impact (m, viewmodel space).
@export var bite_depth := 0.07
## How long the tool stays stuck in the node.
@export var bite_hold := 0.1
## How long the yank back out takes. The chunk tears out at the end of it.
@export var yank_time := 0.09
## How far the tool's edge is buried in the node while it's stuck (m, world space).
@export var stick_depth := 0.1
## On impact the view nudges up (degrees) and away from the hit, and the tool quivers (radians),
## both scaled by how big the hit was (ResourceNode.last_impact). A soft thunk, no FOV punch.
@export var impact_kick := 0.3
@export var tool_buzz := 0.03

## How each tool is swung. "rest" / "windup" / "strike": the tool pivot's rotation around X
## (radians; positive tilts the head back toward the camera). "lift": how far the hands rise
## winding up, "reach": where they are at impact (both from the rest position, in grip space) —
## the reach puts the tool's head right on the crosshair, where its world copy sticks into the node.
## "pace" speeds the whole swing up or down. "swing_grip" / "swing_turn": where the hands bring it
## while swinging (position, and rotation in radians), turning to it during the wind-up and back
## after; tools without one swing from the Grip node's own placement in player.tscn, which is
## also everyone's rest pose (turned well to the side: a diagonal chop). "yank": where the hands
## go as the tool is pulled back out (grip space; default YANK_OFFSET).
## Optional: "ready" / "ready_blend": a stance taken while the crosshair is on something the tool
## can work (pivot tilt, and how far toward the swing grip), so a swing starts from where the tool
## already is and holding to mine doesn't bounce back to rest between swings. "smooth": ease the
## wind-up and recovery in and out (no overshoot); "windup_scale" / "recover_scale" lengthen them.
const DEFAULT_SWING := {"rest": -0.3, "windup": 0.7, "strike": -0.7,
	"lift": Vector3(0, 0.06, 0.04), "reach": Vector3(0, 0.33, 0), "pace": 1.0}
const SWINGS := {
	# overhead: squared up straight ahead, so it swings in the plane you're looking along — raised
	# with the head going up out of view, then down through the middle of it, pick first, onto the
	# crosshair (reach solved against the viewmodel camera: the tip lands within a few pixels of
	# the centre, the hands low on the right)
	&"pickaxe": {"rest": -0.3, "windup": 1.0, "strike": -0.8,
		"lift": Vector3(-0.04, 0.62, -0.12), "reach": Vector3(-0.1, 0.425, 0.075), "pace": 0.85,
		"swing_grip": Vector3(0.2, -0.5, -0.62), "swing_turn": Vector3(0, 0.2, 0.05),
		"ready": 0.15, "ready_blend": 0.6, "smooth": true, "windup_scale": 1.7, "recover_scale": 1.6},
	# flat side chop: the grip is rolled so the pivot's X axis stands up, so the swing sweeps across
	# the view instead of down it, tilted a little so the head rides higher than the hands. Pulled
	# back out to the right with the bit level, then across right-to-left, biting into the trunk at
	# the crosshair (reach solved against the viewmodel camera, the hands low on the right).
	&"axe": {"rest": -0.3, "windup": 1.1, "strike": -0.12,
		"lift": Vector3(-0.031, -0.024, 0.022), "reach": Vector3(-0.175, 0.0, -0.046), "pace": 0.95,
		"swing_grip": Vector3(0.22, -0.38, -0.42), "swing_turn": Vector3(0.286, 1.662, -1.258),
		"ready": 0.6, "ready_blend": 0.75, "smooth": true, "windup_scale": 1.5, "recover_scale": 1.4,
		"yank": Vector3(-0.038, -0.054, 0.03)},
	# the hoe chops down like the pick, a little lighter (Goldmeadow's farm: PlayerFarming)
	&"hoe": {"rest": -0.3, "windup": 0.9, "strike": -0.9,
		"lift": Vector3(-0.04, 0.5, -0.1), "reach": Vector3(-0.1, 0.38, 0.05), "pace": 0.95,
		"swing_grip": Vector3(0.2, -0.5, -0.62), "swing_turn": Vector3(0, 0.2, 0.05),
		"smooth": true, "windup_scale": 1.4, "recover_scale": 1.3},
	# the can tips forward and pours
	&"can": {"rest": -0.2, "windup": 0.15, "strike": -0.75,
		"lift": Vector3(0, 0.02, -0.02), "reach": Vector3(0, 0.08, -0.06), "pace": 0.45,
		"smooth": true, "windup_scale": 1.0, "recover_scale": 1.5},
}
## The sickle swings sideways instead: it's swung out to the right (rotation around the view
## axis), then cuts across to the left, a bit quicker than the axe.
const SICKLE_WINDUP := 1.0
const SICKLE_STRIKE := -0.8
const SICKLE_SPEED := 1.3
## How long the stuck tool takes to drive in, and to come back out (real seconds).
const STICK_TIME := 0.035
## The yank out of the node: back toward the eye, head tipping up. Kept small so it reads as a jerk
## over a few frames rather than a jump.
const YANK_OFFSET := Vector3(0, 0.02, 0.07)
const YANK_TIP := 0.22
## A layered swing swoosh (tool_swing_layers) starts this long before the tool lands: its clips
## are this long and swell into the hit (audio/mining/sfx/swing_whoosh_*).
const SWOOSH_LEAD := 0.3
## The impact quiver: how fast it wobbles (Hz) and how quickly it dies away (s).
const BUZZ_HZ := 38.0
const BUZZ_DECAY := 0.07
const WORLD_MASK := 1
## Villagers (see Villager.NPC_LAYER): the crosshair ray stops on them, mantling ignores them.
const NPC_MASK := 1 << 6
## The dog (scripts/dog.gd): the crosshair finds him, you never bump into him.
const PET_MASK := 1 << 8
## Farming's wide blade (Perks): how far off the crosshair's line the sickle still catches a sheaf,
## in m per unit of the perk's bonus (so about 0.36 m at level 50).
const WIDE_BLADE_PER_BONUS := 1.0
## The world's layout a saved position belongs to: 2 since the world pass (the bowl), 3 since the
## village street (plans/village-street.md: every building moved), 4 since the old town
## (plans/old-town.md: a square and rows of houses where there was open ground).
const WORLD_VERSION := 4
const STAND_HEIGHT := 1.8
const CROUCH_HEIGHT := 1.0
const STAND_EYE := 1.6
## Sitting (plans/tavern.md): the eye above the seat's marker (the floor), how far off a free seat
## can be to sit on, and how close to the crosshair it must be (radians).
const SIT_EYE := 1.12
const SEAT_REACH := 2.6
const SEAT_AIM := 0.2
const CROUCH_EYE := 0.9
## With your eye this far (m) under the surface you're swimming under it (where you look), not
## floating at it.
const DIVE_UNDER := 0.35

enum State { NORMAL, MANTLE }

const DEFLECT_COLOR := Color("ff8a7a")
## The crosshair label on something you can gather, but are under-levelled for.
const UNDER_COLOR := Color("ffc27a")
const TOOL_MATERIAL := preload("res://materials/node_palette.tres")
## Where each tool's cutting edge is, in its model's space (tools/blender/make_models.py): the
## point that gets buried in the node during the bite.
const TOOL_HEADS := {&"axe": Vector3(0, 0.5, -0.18), &"pickaxe": Vector3(0, 0.385, -0.26)}

@onready var head: Node3D = $Head
@onready var body_collision: CollisionShape3D = $CollisionShape3D
@onready var body_shape: CapsuleShape3D = body_collision.shape
@onready var camera: ShakeCamera = $Head/Camera3D
@onready var grip: Node3D = $Viewmodel/SubViewport/Camera3D/Grip
@onready var tool_pivot: Node3D = %ToolPivot
@onready var tools: Dictionary[StringName, Node3D] = {&"axe": %Axe, &"pickaxe": %Pickaxe, &"spear": %Spear, &"sickle": %Sickle}
@onready var spearfishing: SpearFishing = $SpearFishing
@onready var rodfishing: RodFishing = $RodFishing
@onready var dot: Control = $Reticle/Dot
@onready var hover_label: Label = $Reticle/Hover
@onready var audio: AudioStreamPlayer = $Audio
@onready var footsteps: Node = $Footsteps
@onready var mantle_audio: AudioStreamPlayer3D = $MantleAudio
## The lantern on your belt (made in _ready).
var lantern: Lantern

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _base_fov := 75.0
var _coyote := 0.0
var _jump_buffer := 0.0
var _state := State.NORMAL
var grapple: Grapple
var _crouch := 0.0  # 0 = standing, 1 = fully crouched
var _stand_probe := CapsuleShape3D.new()
var _crouch_probe := CapsuleShape3D.new()
## Ducking by yourself, at a low way on in a dug tunnel (_duck_in): this much longer (s).
var _duck_left := 0.0
const DUCK_TIME := 0.5
## Where you've stood lately, clear of any rock, the newest last: back to there if you end up in the
## rock or under the world (_keep_safe), or ask to be (unstick).
var _stood: Array[Vector3] = []
const STOOD_APART := 0.5
const STOOD_KEPT := 60
## In the rock this many ticks running: put back (one can be the ground still changing under a dig).
var _in_rock := 0
const IN_ROCK_TICKS := 3
var _wedged := 0
var _was_at := Vector3.INF
const WEDGED_TICKS := 30
## This far under the land (m), with no cave there: fallen through it.
const FALLEN := 4.0
var _unstuck_at := -100000  # (ms) when you last asked to be unstuck
const UNSTICK_AGAIN_MS := 30000

var _target: ResourceNode
var _dig_rock: Node  # the voxel spike's VoxelRock under the crosshair (when no _target is)
var _dig_text := ""  # and why it won't bite there ("" when it will)
var _dig_hint := ""  # and what lies behind it (the prospector's lamp room), when it will
## What E talks to: a villager, or anything else with prompt() / interact() / set_highlighted()
## (the noticeboard).
var _talk_target: Node
## The seat you're sitting on (sit / stand), or null; where you stood before sitting down.
var seat: Marker3D
var _stand_at := Vector3.ZERO
var _seat_prompt: SeatPrompt
## "Q: rod" when you aim at water only the other fishing tool takes; the swap's name, briefly.
var _swap_hint := ""
var _swap_shown := 0.0
var _swinging := false
var _cooldown := 0.0
var _charge := -1.0  # Power swing: seconds held on a tree, -1 when not charging
var _clock := 0.0  # game seconds (GatherSkill's rhythm is timed in these)
var _ready_at := -100.0  # ... when the tool is back in the ready stance after the last swing
var _beat := 0  # on-beat swings in a row on _beat_target (GatherSkill)
var _beat_queued := false  # tapped just before the ready moment: swing on it
var _beat_spoiled := false  # tapped too early (mashing): this swing can't be on the beat
var _beat_target: Object
var _gather_down := false  # gather held last physics frame
var _tap_age := INF  # seconds since gather was last pressed (the spear's: a press just before it's ready counts)
const TAP_KEPT := 0.25
var _gather_tap := false  # ... and pressed this one (each press counted once, on one frame)
var _momentum := 0  # Momentum: trees felled in a quick run (each makes the axe faster)
var _sat_for := 0.0  # seconds since you sat down
var _road_bonus := 1.0  # the better road's speed-up, eased toward what's underfoot (Roads)
## How fast the road's speed-up eases in and out (per second: cobbles' +30% in half a second).
const ROAD_EASE := 0.6
var _since_felled := INF  # seconds since the last tree came down
var _tool_rest := Vector3.ZERO
var _buzz := 0.0  # current quiver size (rad), see _impact_feel
var _buzz_us := 0
var _stuck_pivot: Node3D  # the world copy of the tool stuck in a node, while it is
var _equipped: StringName = &""

# the eye (see _process)
var _pitch := 0.0
## A cutscene (ForgeCutscene) has the camera: no looking, moving, swinging or talking, and the
## held tool is put away (set_cutscene).
var cutscene := false
## How much closer a cutscene looks (degrees off the view's angle).
var cutscene_zoom := 0.0:
	set(v):  # (you stand still in one: nothing else sets it)
		cutscene_zoom = v
		camera.base_fov = _base_fov - v
var _lean := 0.0  # strafe lean
var _eye := STAND_EYE
var _move_input := Vector2.ZERO
var _bob_phase := 0.0
var _bob_amp := 0.0
var _dip := 0.0  # landing dip spring (m, + = down)
var _dip_vel := 0.0
var _step_lift := 0.0  # how far the eye still trails a step up (m, eased away)
## True while swimming (deep water, _swim): tools put away, no gathering.
var swimming := false
## Your head's under the water (breath runs down), how much breath is left (0..1), and whether you
## ran out (you float up and can't dive till it's full again).
var head_under := false
var breath := 1.0
var winded := false
var _float_rest := NAN  # where the feet floated last tick (NAN when not floating)
# the held tool
var _grip_rest := Transform3D.IDENTITY  # the grip this frame: rest, or turning to the swing grip
var _grip_default := Transform3D.IDENTITY  # the Grip node's own placement: everyone's rest pose
var _grip_swing := Transform3D.IDENTITY  # the equipped tool's grip while swinging (see SWINGS)
var _grip_blend := 0.0  # 0 at rest .. 1 squared up for the swing
var _look_delta := Vector2.ZERO  # mouse motion since the last frame
var _sway := Vector2.ZERO
var _equip_dip := 0.0
## Goldmeadow's farm: the hands for it, and whether the crosshair's on farm ground this tick.
var farming: PlayerFarming
var _farm_on := false
## Scything rhythm (talent): farm swings in a row on the beat, and when the last one ended.
var _farm_beat := 0
var _beat_end := -INF


func _ready() -> void:
	add_to_group("player")
	_seat_prompt = SeatPrompt.new()
	_seat_prompt.name = "SeatPrompt"
	add_child(_seat_prompt)
	var grain := GrainOverlay.new()
	grain.name = "Grain"
	add_child(grain)  # (after the Viewmodel, on its layer: drawn over the tool in hand)
	var ring := BreathRing.new()
	ring.name = "Breath"
	ring.player = self
	$Reticle.add_child(ring)
	var under := UnderwaterView.new()
	under.name = "Underwater"
	under.player = self
	camera.add_child(under)
	var wake := Wake.new()
	wake.name = "Wake"
	add_child(wake)
	var swim_sounds := SwimSounds.new()
	swim_sounds.name = "SwimSounds"
	swim_sounds.player = self
	add_child(swim_sounds)
	for a: Node in [mantle_audio, footsteps]:
		a.set("bus", &"Movement")
	_base_fov = Settings.fov()
	Settings.changed.connect(func() -> void: _base_fov = Settings.fov())
	_onto_ground.call_deferred()
	_tool_rest = tool_pivot.position
	_stand_probe.radius = body_shape.radius - 0.01
	_stand_probe.height = STAND_HEIGHT
	_crouch_probe.radius = body_shape.radius - 0.01
	_crouch_probe.height = CROUCH_HEIGHT
	tool_pivot.rotation.x = DEFAULT_SWING["rest"]
	_grip_default = grip.transform
	_grip_rest = grip.transform
	# the eye is placed by hand each frame (see _process); the viewmodel is animated per frame too
	head.top_level = true
	head.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	$Viewmodel.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for t in [&"pickaxe", &"axe", &"sickle"]:
		_use_tool_model(tools[t], tool_model(t))
	_use_tool_model(tools[&"spear"], tool_model(&"spear"))
	Tools.changed.connect(func(t: StringName, _tier: int) -> void:  # a newly forged one
		if tools.has(t) and t != &"rod":  # (RodFishing rebuilds its own rod: it bends)
			_use_tool_model(tools[t], tool_model(t)))
	tools[&"rod"] = rodfishing.rod  # (built by RodFishing, on its own grip like the spear)
	grapple = Grapple.new()
	grapple.name = "Grapple"
	grapple.player = self
	add_child(grapple)
	farming = PlayerFarming.new()
	farming.name = "Farming"
	farming.player = self
	add_child(farming)
	for t: StringName in [&"hoe", &"can"]:
		var slot := Node3D.new()
		slot.name = String(t).capitalize()
		slot.visible = false
		tool_pivot.add_child(slot)
		tools[t] = slot
		_farm_tool_model(t)
	Tools.changed.connect(func(t: StringName, _tier: int) -> void:
		if t == &"hoe" or t == &"can":
			_farm_tool_model(t))
	lantern = Lantern.new()
	lantern.player = self
	$Viewmodel/SubViewport/Camera3D.add_child(lantern)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	SaveGame.register(&"player", self)


func to_dict() -> Dictionary:
	return {
		"x": global_position.x, "y": global_position.y, "z": global_position.z, "world": WORLD_VERSION,
		"yaw": rotation.y, "pitch": _pitch,
	}


func from_dict(d: Dictionary) -> void:
	if not d.has("z"):
		return  # save from the 2D version — spawn at the default position instead
	if int(d.get("world", 1)) < WORLD_VERSION:
		return  # saved before the world was laid out again (plans/world-pass.md): start by your home
	global_position = Vector3(float(d["x"]), float(d["y"]), float(d["z"]))
	# saved before the land was reshaped (plans/world.md)? never load under the ground (above it, you
	# just land: you may be on a roof or a scaffold)
	_not_under_ground.call_deferred()  # (once the world's all in: a cave may be under it on purpose)
	rotation.y = float(d.get("yaw", 0.0))
	_pitch = float(d.get("pitch", 0.0))
	reset_physics_interpolation()  # a teleport, not a move


## A loaded save never leaves you under the ground (the land reshaped since), unless you're in a
## cave there (VeiledHollow: plans/frostveil.md).
func _not_under_ground() -> void:
	if not is_inside_tree():
		return
	if Ground.voxels_at(global_position):
		return  # (voxel ground holds you until it's loaded under you, and you may be in a tunnel)
	var terrain := get_tree().get_first_node_in_group("terrain") as Terrain3D
	var ground: float = terrain.data.get_height(global_position) if terrain and terrain.data else NAN
	if not is_nan(ground) and global_position.y < ground - 0.2 and not VeiledHollow.contains(global_position):
		global_position.y = ground + 0.1
		reset_physics_interpolation()


## Never start under the ground (a fresh world on a map whose land is higher where you start:
## plans/map-maker.md). Above it, you just land.
func _onto_ground() -> void:
	if Ground.voxels_at(global_position):
		return  # (voxel ground holds you until it's loaded under you)
	var terrain := get_tree().get_first_node_in_group("terrain") as Terrain3D
	var ground: float = terrain.data.get_height(global_position) if terrain and terrain.data else NAN
	if not is_nan(ground) and global_position.y < ground - 0.2:
		global_position.y = ground + 0.1
		reset_physics_interpolation()


## Debug: jump to `to` (feet), facing `look_at_point` if given.
func teleport(to: Vector3, look_at_point := Vector3.INF) -> void:
	global_position = to
	velocity = Vector3.ZERO
	if look_at_point != Vector3.INF:
		var d := look_at_point - to
		rotation.y = atan2(-d.x, -d.z)
		_pitch = 0.0
	reset_physics_interpolation()


func _unhandled_input(event: InputEvent) -> void:
	if cutscene:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		var sens := mouse_sensitivity * Settings.sensitivity()
		rotate_y(-motion.relative.x * sens)
		var limit := deg_to_rad(max_pitch_deg)
		var dy := -motion.relative.y if Settings.invert_y() else motion.relative.y
		_pitch = clampf(_pitch - dy * sens, -limit, limit)
		_look_delta += motion.relative
	elif MenuUI.is_click(event) and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()


## The eye and the held tool, every rendered frame.
func _process(delta: float) -> void:
	var speed := Vector2(velocity.x, velocity.z).length()
	var grounded := is_on_floor() and _state == State.NORMAL
	# head bob: one soft dip per footstep, scaled by speed, gone when standing still or airborne
	var bob_target := 0.0
	if grounded and speed > 0.5:
		bob_target = head_bob * clampf(speed / sprint_speed, 0.0, 1.0) * (0.5 if _crouch > 0.5 else 1.0)
	_bob_amp = lerpf(_bob_amp, bob_target, 1.0 - exp(-8.0 * delta))
	var run := clampf(inverse_lerp(walk_speed, sprint_speed, speed), 0.0, 1.0)
	_bob_phase = fmod(_bob_phase + speed / lerpf(footsteps.walk_stride, footsteps.sprint_stride, run) * PI * delta, TAU)
	var bob := (0.5 - absf(sin(_bob_phase))) * _bob_amp
	# landing dip: a critically damped spring back up, stepped with its exact solution so a long
	# frame (a load, a shader compile) can't make it overshoot and run away with the camera
	var w := sqrt(90.0)  # stiffness 90
	var decay := exp(-w * delta)
	var k := _dip_vel + w * _dip
	_dip_vel = (_dip_vel - w * k * delta) * decay
	_dip = (_dip + k * delta) * decay
	_step_lift *= exp(-14.0 * delta)  # a step up: the eye catches up instead of popping
	# lean into strafes
	var lean_target := -_move_input.x * deg_to_rad(strafe_lean_deg) if grounded else 0.0
	_lean = lerp_angle(_lean, lean_target, 1.0 - exp(-6.0 * delta))

	var feet := get_global_transform_interpolated().origin
	head.global_transform = Transform3D(
		Basis.from_euler(Vector3(_pitch - _dip * 0.6, rotation.y, _lean)),
		feet + Vector3.UP * (_eye + bob - _dip - _step_lift))
	_update_tool_feel(delta, bob, run)
	if is_instance_valid(_stuck_pivot):  # the stuck tool quivers round its buried edge
		var a := _buzz_angle()
		_stuck_pivot.global_basis = Basis(camera.global_basis.x, a) * Basis(camera.global_basis.z, a * 0.5)


## The held tool lags a little behind mouse movement, bobs with your steps, dips when you land,
## and drops out of view and back up when you switch tools.
func _update_tool_feel(delta: float, bob: float, run: float) -> void:
	var look_speed := _look_delta / maxf(delta, 0.001)
	_look_delta = Vector2.ZERO
	var target := (-look_speed * 0.00006 * tool_sway).limit_length(0.12)
	_sway = _sway.lerp(target, 1.0 - exp(-12.0 * delta))
	var stride := cos(_bob_phase) * _bob_amp * 0.5
	var offset := Vector3(_sway.x * 0.35 + stride, -_sway.y * 0.35 + bob * 0.6 - _dip * 0.5 - _equip_dip, 0.0)
	var pose := _swing_pose(_equipped)
	if not _swinging and pose.has("ready"):  # ease into the ready stance, or back to rest
		var ready := _ready_stance()
		var k := 1.0 - exp(-(6.0 if ready else 3.5) * delta)
		_grip_blend = lerpf(_grip_blend, pose["ready_blend"] if ready else 0.0, k)
		tool_pivot.rotation.x = lerpf(tool_pivot.rotation.x, pose["ready"] if ready else pose["rest"], k)
	_grip_rest = _grip_default.interpolate_with(_grip_swing, _grip_blend)
	var buzz := _buzz_angle()  # still ringing after the yank
	var tilt := Basis.from_euler(Vector3(_sway.y + buzz, _sway.x, _sway.x * 0.5 + run * 0.03 + buzz * 0.6))
	grip.transform = Transform3D(tilt * _grip_rest.basis, _grip_rest.origin + offset)


## A soft knock to the view on touching down, harder the faster you fell.
func _land_dip(fall_speed: float) -> void:
	_dip_vel += clampf(fall_speed, 0.0, 16.0) * landing_dip * 12.0


## Debug (debug menu): fly through everything where you look. Space up, crouch down, sprint fast.
var debug_fly := false:
	set(on):
		debug_fly = on
		velocity = Vector3.ZERO


func _fly(delta: float) -> void:
	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var dir := camera.global_basis * Vector3(input.x, 0.0, input.y)
	dir.y += Input.get_axis("crouch", "jump")
	var speed := 30.0 if Input.is_action_pressed("sprint") else 10.0
	velocity = velocity.lerp(dir.limit_length(1.0) * speed, minf(delta * 10.0, 1.0))
	global_position += velocity * delta


func _physics_process(delta: float) -> void:
	if cutscene:  # rooted: just bleed off any speed
		velocity = velocity.move_toward(Vector3(0.0, velocity.y, 0.0), 30.0 * delta)
		move_and_slide()
		return
	if debug_fly:
		_fly(delta)
		return
	if seat:
		_sit_tick(delta)
		return
	if _state != State.MANTLE:
		if not swimming:
			grapple.tick(delta, camera.global_position, -camera.global_basis.z)
		_move(delta)
	_update_crouch(delta)
	_keep_safe()

	_cooldown -= delta
	var was := _clock
	_clock += delta
	# the beat's cue (plans/v-cut.md): the moment the tool settles back, a tree you're notching
	# glints its V's lip with a faint tock
	if GatherSkill.on and was < _ready_at and _clock >= _ready_at and is_instance_valid(_target) \
			and _target.has_method("beat_cue"):
		_target.beat_cue()
	var down := Input.is_action_pressed("gather")
	_gather_tap = down and not _gather_down
	_tap_age = 0.0 if _gather_tap else _tap_age + delta
	_gather_down = down
	_swap_shown -= delta
	_since_felled += delta
	if _since_felled > momentum_window:
		_momentum = 0
	_update_charge(delta)
	if Input.is_action_just_pressed("swap_fishing") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED 			and not rodfishing.is_busy() and not _swinging:
		Tools.swap_fishing_style()
		_swap_shown = 1.0
		Sfx.play(load("res://audio/fishing/jerk.tres"), 1.2, -10.0)
	if Input.is_action_just_pressed("cycle_seed") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		farming.cycle_seed()
	_update_target()
	if rodfishing.is_busy():
		pass  # the rod has the buttons (RodFishing reads them itself)
	elif spearfishing.is_busy():
		_beat_queued = false  # so has the spear (a pull on the cord isn't a pickaxe swing for after)
	elif _talk_target:
		if Input.is_action_just_pressed("interact") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED \
				and not _swinging and not _panel_just_closed():
			_talk_target.interact()
	elif GatherSkill.on and _gather_tap and _gather_mouse_ok() \
			and (_swinging or _cooldown > 0.0) and not _beat_early():
		pass  # (tapped before the ready moment: queued, or too early and the run's broken)
	elif (Input.is_action_pressed("gather") or (_beat_queued and (_target or _dig_rock))
			or (_tap_age < TAP_KEPT and spearfishing.can_thrust())) and _gather_mouse_ok() \
			and (is_on_floor() or head_under) and (not swimming or head_under) and _state == State.NORMAL \
			and not _swinging and _cooldown <= 0.0:
		if spearfishing.can_thrust() and _target == null:
			if _tap_age < TAP_KEPT:  # (a fresh press: still holding from the last haul isn't a throw)
				_tap_age = INF
				spearfishing.press()
		elif _target and _target.skill == &"woodcutting" and Skills.talents.has(&"power_swing"):
			_charge = 0.0 if _charge < 0.0 else _charge + delta  # Power swing: hold, then let go
		elif _target:
			_swing(_target.tool_type, false, _beat_for(_target))
		elif _farm_on and farming.has_job():
			if farming.tool == &"":  # planting: by hand, no swing
				farming.act()
				_cooldown = 0.3
			else:
				_swing(farming.tool, false, 0, farming.act)
		elif _dig_rock and Skills.talents.has(&"heavy_blow"):
			_charge = 0.0 if _charge < 0.0 else _charge + delta  # Heavy blow: hold, then let go
		elif _dig_rock:
			_swing(&"pickaxe", false, _beat_for(_dig_rock))
		elif rodfishing.can_cast() and Input.is_action_just_pressed("gather"):
			rodfishing.start_cast()


func _move(delta: float) -> void:
	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	_move_input = input
	var wish_dir := transform.basis * Vector3(input.x, 0.0, input.y)
	var wish := Vector2(wish_dir.x, wish_dir.z)
	var on_bridge := Footbridge.on_bridge(get_tree(), global_position)  # (over a ford, but dry)
	# (over a ford, but dry; or in a cave, under the stream on its roof)
	var dry := on_bridge or WaterBody.under_land(get_tree(), global_position)
	var water: WaterBody = null if dry else WaterBody.surface_at(get_tree(), global_position)
	var water_depth := water.depth_here(global_position) if water else 0.0
	# deep water is swum (a little less deep to stop, so the edge of the drop doesn't flicker). By how
	# far your feet are under the surface, not the bed's height: that's coarse on a steep drop, and
	# off a jump you fall in first
	var under := water.surface_height - global_position.y if water else 0.0
	swimming = water_depth > 0.0 and under > swim_depth - (0.15 if swimming else 0.0)
	_breathe(delta, water)
	if swimming:
		_swim(delta, water, input, wish)
		return
	_float_rest = NAN
	var wading := lerpf(1.0, wade_slow, clampf(water_depth / wade_full_depth, 0.0, 1.0))

	# gravity + coyote time
	var on_floor := is_on_floor()
	if on_floor:
		_coyote = coyote_time
	else:
		_coyote -= delta
		var on_rope := grapple.hooked() or grapple.flung
		velocity.y -= _gravity * (fall_gravity_mult if velocity.y < 0.0 and not on_rope else 1.0) * delta

	# mantle: push forward at a ledge. Walking into one up to mantle_walk_height climbs it; higher,
	# jump at it (or reach it in the air: off a jump, a fall or the grapple)
	_jump_buffer -= delta
	if Input.is_action_just_pressed("jump"):
		_jump_buffer = jump_buffer
	if input.y < -0.3 and not _swinging:
		var reach_up := -1.0
		if _jump_buffer > 0.0 or not on_floor:
			reach_up = mantle_max_height
		elif is_on_wall():
			reach_up = mantle_walk_height
		if reach_up > 0.0 and _try_mantle(reach_up):
			return

	var horizontal := Vector2(velocity.x, velocity.z)
	var jumped := false
	if _jump_buffer > 0.0 and _coyote > 0.0 and not _swinging:  # (under a low roof too: a hop as far as it goes)
		velocity.y = jump_velocity
		_jump_buffer = 0.0
		_coyote = 0.0
		jumped = true
	if Input.is_action_just_released("jump") and velocity.y > 0.0:
		velocity.y *= jump_cut

	# the stroll / jog / crouch-walk speed you're easing toward (yaw only; the head pitches)
	_duck_left = maxf(_duck_left - delta, 0.0)
	if on_floor and input.y < -0.3 and _duck_left <= 0.0 and is_on_wall():
		_duck_in(wish_dir)
	var crouched := Input.is_action_pressed("crouch") or _duck_left > 0.0 or not _can_stand()
	var jogging := Input.is_action_pressed("sprint") and input.y < 0.0 and not _swinging and not crouched
	var speed := crouch_speed if crouched else (sprint_speed if jogging else walk_speed)
	speed *= spearfishing.pace() if spearfishing.is_busy() else move_slow_while_swinging if _swinging else 1.0
	speed *= move_slow_while_charging if _charge >= 0.0 else 1.0
	speed *= wading
	speed *= 1.0 + Village.stat(&"run_speed")  # Rosa's bread
	# a better road underfoot (plans/road-travel.md), eased in and out so it never jolts
	var road_target := Roads.bonus_at(global_position) if on_floor and not crouched else 1.0
	_road_bonus = move_toward(_road_bonus, road_target, ROAD_EASE * delta)
	speed *= _road_bonus

	var target := wish * speed
	if on_floor and not jumped and not grapple.hooked():
		var rate := ground_friction if target.length() < horizontal.length() else ground_accel
		horizontal = horizontal.move_toward(target, rate * delta)
	elif grapple.hooked() or grapple.flung:
		# on the rope or flung off it: steering adds speed where you push but never brakes you
		# (only a little air drag), so a fling carries
		if wish != Vector2.ZERO:
			var w := wish.normalized()
			horizontal += w * clampf(speed - horizontal.dot(w), 0.0, air_accel * delta)
		horizontal *= 1.0 - minf(0.15 * delta, 1.0)
	elif wish != Vector2.ZERO:
		horizontal = horizontal.move_toward(target, air_accel * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.y
	var was_on_floor := on_floor
	var fall_speed := -velocity.y
	if on_floor and not jumped:
		_step_up(Vector3(velocity.x, 0.0, velocity.z) * delta)
	move_and_slide()

	if is_on_floor() and not was_on_floor:
		_on_land(fall_speed)
	footsteps.tick(delta, horizontal.length(), is_on_floor(), _crouch > 0.5, walk_speed, sprint_speed)
	camera.base_fov = _base_fov - spearfishing.zoom() - cutscene_zoom  # (+ impact kicks)


## Swimming in deep water. At the surface: paddle where you face (yaw only), the water easing you
## to a float with your eye just above it; jump at a bank while swimming at it to climb out (the
## mantle). Hold crouch to dive: under, you swim where you look, Space rises, crouch sinks, and
## left alone you drift gently back up. Out of breath (breath), you float up whatever you press
## and can't dive again till you've got it back.
func _swim(delta: float, water: WaterBody, input: Vector2, wish: Vector2) -> void:
	_coyote = 0.0
	_jump_buffer -= delta
	if Input.is_action_just_pressed("jump"):
		_jump_buffer = jump_buffer
	if input.y < -0.3 and _jump_buffer > 0.0 and not head_under and _try_mantle():
		return
	var fast := Input.is_action_pressed("sprint") and input.y < 0.0
	var speed := (swim_sprint_speed if fast else swim_speed) * (1.0 + Village.stat(&"run_speed"))
	var eye := global_position.y + STAND_EYE
	var dive := Input.is_action_pressed("crouch") and not winded
	if dive or eye < water.surface_y(global_position) - DIVE_UNDER:
		_float_rest = NAN
		var target := camera.global_basis * Vector3(input.x, 0.0, input.y) * speed
		if winded:
			target.y = swim_speed
		elif dive or Input.is_action_pressed("jump"):
			target.y = swim_speed * (0.8 if Input.is_action_pressed("jump") else -0.8)
		elif input == Vector2.ZERO:
			target.y = swim_drift
		# (the water brakes you harder than you can stroke: a jump in doesn't carry you to the bed)
		var rate := swim_accel if target.length() > velocity.length() else swim_drag
		velocity = velocity.move_toward(target, rate * delta)
	else:
		var horizontal := Vector2(velocity.x, velocity.z).move_toward(wish * speed, swim_accel * delta)
		var rest := water.surface_y(global_position) - (STAND_EYE - swim_eye_above)  # where the feet float (on the waves)
		# (springing to the wave's own rise and fall as well as its height, so you ride it, not trail it)
		var rest_speed := 0.0 if is_nan(_float_rest) else (rest - _float_rest) / delta
		_float_rest = rest
		rest = maxf(rest, _bed_ahead(wish))  # (paddling at a slope up out of the deep: you find your feet on it)
		var k := swim_buoyancy
		velocity.y += ((rest - global_position.y) * k + (rest_speed - velocity.y) * 2.0 * sqrt(k)) * delta
		velocity.x = horizontal.x
		velocity.z = horizontal.y
	move_and_slide()
	camera.base_fov = _base_fov - spearfishing.zoom() - cutscene_zoom


## Where the feet would stand on the bed just ahead, paddling `wish`, if it rises there out of the
## deep within reach and isn't a wall (a wall is a mantle: jump at it); -INF if not. Without it a
## drop's slope too steep to walk held you off the shallows you swam up to.
func _bed_ahead(wish: Vector2) -> float:
	if wish.length() < 0.3:
		return -INF
	var feet := global_position
	var ahead := feet + Vector3(wish.x, 0.0, wish.y).normalized() * 0.7
	var q := PhysicsRayQueryParameters3D.create(ahead + Vector3.UP * 1.0, ahead + Vector3.DOWN * 0.3, WORLD_MASK, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or hit["normal"].y < 0.35:
		return -INF
	var y: float = hit["position"].y
	return y + 0.05 if y > feet.y and y - feet.y < 0.9 else -INF


## Breath (plans/water.md): it runs down while your head's under, BREATH_TIME to empty, and comes
## back quickly once it's out. Run out and you're winded till it's full again (_swim floats you up).
func _breathe(delta: float, water: WaterBody) -> void:
	head_under = water != null and global_position.y + STAND_EYE < water.surface_y(global_position)
	if head_under:
		breath = maxf(breath - delta / breath_time, 0.0)
		if breath == 0.0:
			winded = true
	else:
		breath = minf(breath + delta / breath_refill, 1.0)
		if breath == 1.0:
			winded = false


func _on_land(fall_speed: float) -> void:
	footsteps.land(fall_speed)
	if fall_speed > 2.0:
		_land_dip(fall_speed)


## Smoothly lowers the eye and shrinks the capsule while crouching.
func _update_crouch(delta: float) -> void:
	var want := 1.0 if (Input.is_action_pressed("crouch") or _duck_left > 0.0 or not _can_stand()) and (_state != State.MANTLE or _duck_left > 0.0) and not swimming else 0.0
	_crouch = move_toward(_crouch, want, delta / crouch_transition)
	var height := lerpf(STAND_HEIGHT, CROUCH_HEIGHT, _crouch)
	body_shape.height = height
	body_collision.position.y = height / 2.0
	_eye = lerpf(STAND_EYE, CROUCH_EYE, _crouch)


## True if there's nothing overhead stopping the player standing up.
func _can_stand() -> bool:
	return _fits(global_position)


## Pushing at rock with a way on under it, in dug ground: down you go (you stay down while the roof's
## low, and stand again by yourself past it).
func _duck_in(way: Vector3) -> void:
	if Ground.voxels_at(global_position) == null or way.length() < 0.1:
		return
	var dir := Vector3(way.x, 0.0, way.z).normalized()
	for on: float in [0.3, 0.5, 0.75]:
		for up: float in [0.05, 0.2, step_height]:
			for aside: float in [0.0, 0.2, -0.2]:  # (you needn't line it up to the hand)
				var at := global_position + dir * on + dir.cross(Vector3.UP) * aside + Vector3.UP * up
				if _fits(at, true):
					if not _fits(at):
						_duck_left = DUCK_TIME
						return
					break


# --- never stuck ------------------------------------------------------------------------------

## Remembers where you've stood, and puts you back there if you're inside the rock (a dug floor's
## collision a moment behind the hole, a lump you were pushed into) or have dropped through the land.
func _keep_safe() -> void:
	if _state == State.MANTLE or swimming or seat:
		return
	var v := Ground.voxels_at(global_position)
	var inside := v != null and Ground.blocked(global_position + Vector3.UP * CROUCH_HEIGHT * 0.5)
	_in_rock = _in_rock + 1 if inside else 0
	if _in_rock >= IN_ROCK_TICKS or _fell_out():
		put_back()
		return
	# (wedged in a crack: falling, and going nowhere)
	_wedged = _wedged + 1 if v and not is_on_floor() and velocity.y < -2.0 and global_position.distance_to(_was_at) < 0.004 else 0
	_was_at = global_position
	if _wedged > WEDGED_TICKS:
		_wedged = 0
		put_back(0.5)
		return
	if inside or not is_on_floor():
		return
	if _stood.is_empty() or _stood[-1].distance_to(global_position) > STOOD_APART:
		_stood.append(global_position)
		if _stood.size() > STOOD_KEPT:
			_stood.remove_at(0)


func _fell_out() -> bool:
	if is_on_floor():
		return false
	var p := global_position
	if Ground.voxels_at(p):
		return false  # (in the rock or in the air: seen to above, and by the ground itself)
	if VeiledHollow.contains(p):
		return false
	var land := Ground.untouched_height(p)
	return not is_nan(land) and p.y < land - FALLEN or p.y < -90.0


## Back to the last place you stood with room and a floor, at least `apart` m off; false with none.
func put_back(apart := 0.0) -> bool:
	_in_rock = 0
	for i in range(_stood.size() - 1, -1, -1):
		var at := _stood[i]
		if at.distance_to(global_position) < apart or not _fits(at + Vector3.UP * 0.05, true) \
				or Ground.blocked(at + Vector3.UP * CROUCH_HEIGHT * 0.5):
			continue
		if _down(get_world_3d().direct_space_state, at, at.y + 0.5, at.y - 1.0).is_empty():
			continue  # (its floor's been dug away, or isn't loaded)
		_stood.resize(i + 1)
		_duck_left = 0.0 if _fits(at + Vector3.UP * 0.05) else DUCK_TIME
		if _duck_left > 0.0:
			_crouch = 1.0
		grapple.cancel()
		teleport(at + Vector3.UP * 0.05)
		return true
	_stood.clear()
	return _to_the_top()


## Up onto the untouched land over where you are.
func _to_the_top() -> bool:
	var land := Ground.untouched_height(global_position)
	if is_nan(land):
		return false
	grapple.cancel()
	teleport(Vector3(global_position.x, land + 1.0, global_position.z))
	return true


## Asked for (the pause menu's Get unstuck): a few steps back the way you came; asked again soon
## after, up onto the land above.
func unstick() -> void:
	if cutscene or _state == State.MANTLE:
		return
	if seat:
		stand()
	var now := Time.get_ticks_msec()
	if now - _unstuck_at < UNSTICK_AGAIN_MS or not put_back(2.5):
		_stood.clear()
		_to_the_top()
	_unstuck_at = now


## True if a standing (or `low`: crouching) capsule fits with its feet at `at`.
func _fits(at: Vector3, low := false) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _crouch_probe if low else _stand_probe
	query.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * ((CROUCH_HEIGHT if low else STAND_HEIGHT) / 2.0 + 0.02))
	query.collision_mask = WORLD_MASK
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


## Walking into a ledge no higher than step_height (a porch step, a dock's edge): up onto it. The
## probe reaches a little past this frame's move, so the capsule's round foot lands on the step's
## top rather than its edge. A step's edge meets the round foot like a steep slope; only what's
## walkable on top of it counts.
func _step_up(motion: Vector3) -> void:
	var flat := motion.length()
	if flat < 0.0005:
		return
	var ahead := motion / flat * maxf(flat, 0.2)
	var from := global_transform
	var bump := KinematicCollision3D.new()
	if not test_move(from, ahead, bump) or bump.get_normal().y > 0.7:
		return  # nothing in the way, or ground you just walk up
	var up := Vector3.UP * step_height
	var lift := KinematicCollision3D.new()
	if test_move(from, up, lift):
		up = lift.get_travel()  # (a low ceiling)
	var raised := from.translated(up)
	if test_move(raised, ahead):
		return  # a wall, not a step
	var drop := KinematicCollision3D.new()
	if not test_move(raised.translated(ahead), -up - Vector3.UP * 0.05, drop) or drop.get_normal().y < 0.7:
		return  # nothing to stand on up there (or a slope too steep to walk)
	var rise := up.y + drop.get_travel().y
	if rise < 0.02:
		return
	global_position.y += rise
	velocity.y = maxf(velocity.y, 0.0)
	_step_lift += rise


# --- mantle ---------------------------------------------------------------------------------

## Looks for a ledge in front: a steep face within reach, a walkable top no higher than
## mantle_max_height above the feet, and room to stand up there. Starts the climb if found.
func _try_mantle(max_height := mantle_max_height) -> bool:
	var space := get_world_3d().direct_space_state
	var fwd := -global_basis.z
	var feet := global_position
	# 1. something in front you can't walk up, probing knee → chest → head height. (Anything too
	# steep to walk counts: dug voxel ledges have rounded lips, neither wall nor floor.)
	var wall := {}
	for h in [0.4, 1.0, 1.6]:
		var from: Vector3 = feet + Vector3.UP * h
		var q := PhysicsRayQueryParameters3D.create(from, from + fwd * mantle_reach, WORLD_MASK, [get_rid()])
		wall = space.intersect_ray(q)
		if not wall.is_empty():
			break
	if wall.is_empty() or wall["normal"].y > 0.7:
		return false
	var into := Vector3(fwd.x, 0.0, fwd.z).normalized()
	# 2. a flat top past it, low enough: cast down a little way past the face, then further in
	# (past a rounded lip), and want flat ground a hand further still (a shelf, not a rail)
	var base: Vector3 = wall["position"]
	# (dug ground: nothing over a tunnel's roof is a ledge)
	var in_dug := Ground.voxels_at(feet) != null
	var from_y := feet.y + max_height + 0.1
	if in_dug:
		var roof := space.intersect_ray(PhysicsRayQueryParameters3D.create(feet + Vector3.UP * 0.5, Vector3(feet.x, from_y, feet.z), WORLD_MASK, [get_rid()]))
		if not roof.is_empty():
			from_y = roof["position"].y - 0.05
	for past in [0.3, 0.6, 0.9]:
		var probe: Vector3 = base + into * past
		var top := _down(space, probe, from_y, feet.y + mantle_min_height)
		if top.is_empty() or top["normal"].y < 0.7:
			continue
		var shelf := _down(space, probe + into * 0.4, top["position"].y + 0.4, top["position"].y - 0.4)
		if shelf.is_empty():
			return false
		var land: Vector3 = top["position"] + into * 0.15
		if not _fits(land + Vector3.UP * 0.02):
			# (no room to stand up there: in on hands and knees, if the way up's clear too)
			var crest := Vector3(feet.x, land.y + 0.06, feet.z)
			if not _fits(land + Vector3.UP * 0.06, true) or not _fits(crest, true) or Ground.voxels_at(land) == null:
				return false
			if not _clear_climb(feet, land):
				return false
			_duck_left = DUCK_TIME * 2.0
			_crouch = 1.0
		elif in_dug and not _clear_climb(feet, land):
			return false
		_mantle(land)
		return true
	return false


func _down(space: PhysicsDirectSpaceState3D, at: Vector3, from_y: float, to_y: float) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(at.x, from_y, at.z), Vector3(at.x, to_y, at.z), WORLD_MASK, [get_rid()]))


## Whether the climb (straight up, then in: _mantle, which moves you through whatever's there) keeps
## out of the rock in dug ground.
func _clear_climb(feet: Vector3, land: Vector3) -> bool:
	var crest := Vector3(feet.x, land.y + 0.05, feet.z)
	for leg: Array in [[feet, crest], [crest, land + Vector3.UP * 0.05]]:
		var n := maxi(ceili((leg[0] as Vector3).distance_to(leg[1]) / 0.15), 1)
		for i in n + 1:
			var p: Vector3 = (leg[0] as Vector3).lerp(leg[1], float(i) / n)
			for h: float in [0.35, 0.65]:
				var v := Ground.voxels_at(p)
				if v and float(v.call("sdf_at", p + Vector3.UP * h)) < 0.1:  # (nor through a crack)
					return false
	return true


## Pull up (fast, then slower as you crest), then step forward onto the ledge.
func _mantle(land: Vector3) -> void:
	_state = State.MANTLE
	_jump_buffer = 0.0
	grapple.cancel()
	mantle_audio.play()  # hands slap onto the ledge, clothes rustle on the way up
	velocity = Vector3.ZERO
	var start := global_position
	var rise := land.y - start.y
	var up_time := clampf(rise * mantle_time_per_m, 0.12, 0.4)
	var crest := Vector3(start.x, land.y + 0.05, start.z)
	var t := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)  # body moves on physics ticks (interpolated)
	t.tween_property(self, "global_position", crest, up_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(self, "global_position", land + Vector3.UP * 0.05, 0.12).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	# hands busy: tool dips out of view and comes back; head nods with the effort
	var tool_t := create_tween()
	tool_t.tween_property(tool_pivot, "position", _tool_rest + Vector3(0, -0.25, 0.05), up_time * 0.5)
	tool_t.tween_property(tool_pivot, "position", _tool_rest, 0.2).set_delay(up_time * 0.5)
	var nod := create_tween()
	nod.tween_property(camera, "position:y", -0.06, up_time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	nod.tween_property(camera, "position:y", 0.0, 0.15).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await t.finished
	velocity = -global_basis.z * walk_speed * 0.5  # carry on moving instead of stopping dead
	footsteps.land(footsteps.land_min_speed + 1.0)  # feet planting on the ledge
	_land_dip(3.0)
	_state = State.NORMAL


# --- gathering ------------------------------------------------------------------------------

## Swaps a tool's greybox meshes for a model. Viewmodel meshes must be on render layer 2 (only
## the viewmodel camera sees it) and cast no shadows into the world.
## The model of the `tool` you own: its tier's (models/tools/<tool>_<tier>.glb, from
## make_models.py tool_tiers), else the plain one.
func tool_model(tool: StringName) -> PackedScene:
	var path := "res://models/tools/%s_%d.glb" % [tool, Tools.tier(tool)]
	if ResourceLoader.exists(path):
		return load(path) as PackedScene
	return get("%s_model" % tool) as PackedScene


## The hoe or can in hand, at the tier you have (PlayerFarming.make_tool).
func _farm_tool_model(t: StringName) -> void:
	for old in tools[t].get_children():
		old.queue_free()
	tools[t].add_child(PlayerFarming.make_tool(t, Tools.tier(t)))


func _use_tool_model(slot: Node3D, model: PackedScene) -> void:
	var in_world := slot == tools[&"spear"]  # (the spear is in the world, not the viewmodel: plans/spear.md)
	if model == null:
		return
	for old in slot.get_children():
		old.queue_free()
	var inst := model.instantiate()
	slot.add_child(inst)
	for m in inst.find_children("*", "MeshInstance3D", true, false):
		m.layers = 1 if in_world else 2
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.material_override = TOOL_MATERIAL


## Ray from the centre of the screen. Only the world, villagers and the dog, so debris and drops
## don't block it (nor the dog, while you're swinging or have only just stopped).
func _aim(length := reach) -> Dictionary:
	var pets := PET_MASK if _cooldown < -4.0 and not _swinging and not Input.is_action_pressed("gather") else 0
	var from := camera.global_position
	var to := from - camera.global_basis.z * length
	var query := PhysicsRayQueryParameters3D.create(from, to, WORLD_MASK | NPC_MASK | pets, [get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(query)


## Mid-action: a swing or thrust under way, a charge held, or the rod out (TalentCards waits for
## this to end).
func is_busy() -> bool:
	return _swinging or _charge >= 0.0 or rodfishing.is_busy() or spearfishing.is_busy()


## A tree came down (ResourceNode): Momentum counts a quick run of them.
func note_felled() -> void:
	if Skills.talents.has(&"momentum"):
		if _since_felled <= momentum_window:
			_momentum = mini(_momentum + 1, momentum_max)
			PopupText.spawn(get_parent(), global_position + Vector3.UP * 2.2, "Momentum ×%d" % _momentum,
				ResourceNode.TALENT_COLOR, 9)
	_since_felled = 0.0


## Gather's mouse check: captured, or a headless test (which can't capture it).
func _gather_mouse_ok() -> bool:
	return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or DisplayServer.get_name() == "headless"


## GatherSkill's rhythm: a tap while the tool's still coming back. Just before the ready moment
## (within the beat window) it's queued, to swing on the beat; earlier than that, the run breaks.
## Returns false either way (the gather branch doesn't swing now).
func _beat_early() -> bool:
	if _ready_at - _clock <= GatherSkill.BEAT_WINDOW and not _beat_spoiled:
		_beat_queued = true
	else:
		_beat = 0
		_beat_queued = false
		_beat_spoiled = true
	return false


## Starting a swing on `target`: on the beat if it was queued, or tapped no later than the beat
## window after the ready moment; a held button or a slow tap swings plain. Returns the run so far
## (0 = plain), counted per target.
func _beat_for(target: Object) -> int:
	if not GatherSkill.on:
		return 0
	var on_beat := not _beat_spoiled and (_beat_queued or (_gather_tap
		and _clock - _ready_at <= GatherSkill.BEAT_WINDOW))
	_beat_queued = false
	_beat_spoiled = false
	_ready_at = INF  # (till this swing's on its way back: a tap before then is too early)
	_beat = _beat + 1 if on_beat and target == _beat_target else 0
	_beat_target = target
	return _beat


## Power swing: while gather is held on a tree the axe draws back; let go to swing, full power
## once it's been held power_charge_time. Looking away or losing the tree drops the charge. Heavy
## blow (mining) does the same with the pick on dug ground (a voxel rock).
func _update_charge(delta: float) -> void:
	if _charge < 0.0:
		return
	var held := Input.is_action_pressed("gather") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var tool := &"axe" if _target and _target.skill == &"woodcutting" else &"pickaxe" if _target == null and _dig_rock else &""
	if tool == &"" or _swinging:
		_charge = -1.0
		return
	var pose := _swing_pose(tool)
	var t := clampf(_charge / power_charge_time, 0.0, 1.0)
	var drawn: float = lerpf(pose.get("ready", pose.get("rest", 0.0)), pose.get("windup", 0.0) * 1.25, t)
	tool_pivot.rotation.x = lerpf(tool_pivot.rotation.x, drawn, 1.0 - exp(-10.0 * delta))
	if held:
		return  # (_physics_process counts it up)
	var full := _charge >= power_charge_time
	_charge = -1.0
	_swing(tool, full)


func _node_under_crosshair(hit: Dictionary) -> ResourceNode:
	var node := hit.get("collider") as ResourceNode
	return node if node and node.is_available() else null


## Farming's wide-blade perk (Perks): the sickle also catches a sheaf within WIDE_BLADE_PER_BONUS
## * the bonus of the crosshair's line. Returns a hit on the sheaf nearest the line, or `hit` as it was.
func _blade_aim(hit: Dictionary) -> Dictionary:
	var radius := WIDE_BLADE_PER_BONUS * Perks.bonus(&"farming", &"blade")
	if radius <= 0.0:
		return hit
	var from := camera.global_position
	var forward := -camera.global_basis.z
	var length: float = reach if hit.is_empty() else minf(reach, from.distance_to(hit["position"]) + radius)
	var capsule := CapsuleShape3D.new()
	capsule.radius = radius
	capsule.height = length + radius * 2.0
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = capsule
	q.collision_mask = WORLD_MASK
	q.exclude = [get_rid()]
	# the capsule's axis is its local Y: lay it along the view ray
	q.transform = Transform3D(Basis(Quaternion(Vector3.UP, forward)), from + forward * length * 0.5)
	var best: ResourceNode = null
	var best_d := INF
	for r in get_world_3d().direct_space_state.intersect_shape(q, 16):
		var node := r.get("collider") as ResourceNode
		if node == null or node.skill != &"farming" or not node.is_available():
			continue
		var to := node.global_position - from
		var d := (to - forward * to.dot(forward)).length()  # off the line
		if d < best_d:
			best_d = d
			best = node
	if best == null:
		return hit
	var at := best.global_position + Vector3.UP * 0.4
	return {"collider": best, "position": at, "normal": -forward}


func _update_target() -> void:
	_swap_hint = ""
	if rodfishing.is_busy():  # the rod stays in hand until the float's back (or the fish is)
		_clear_targets()
		_equip(&"rod")
		dot.scale = Vector2.ONE
		hover_label.text = ""
		return
	if spearfishing.is_busy():  # mid-stab: it aims for itself
		_equip(&"spear")
		dot.scale = Vector2.ONE
		hover_label.text = ""
		return
	if swimming:  # tools put away: nothing to gather, talk to or fish from out here...
		_clear_targets()
		rodfishing.clear_target()
		var water := WaterBody.surface_at(get_tree(), global_position) if head_under else null
		if water == null:
			spearfishing.clear_target()
			if not _swinging:
				_equip(&"")
			dot.scale = Vector2.ONE
			hover_label.text = ""
			return
		# ...but under the water the spear comes out, for the fish you swim up to
		spearfishing.update_under(water)
		_equip(&"spear")
		var fish := spearfishing.fish_target
		dot.scale = Vector2.ONE * (1.75 if fish else 1.0)
		hover_label.modulate = DEFLECT_COLOR
		if fish and not fish.tool_can_take(&"spear"):
			hover_label.text = fish.needs_text(&"spear")
		elif fish and fish.is_under_levelled():
			hover_label.text = "%s %d" % [Skills.display_name(&"fishing"), fish.species.required_level]
			hover_label.modulate = UNDER_COLOR
		else:
			hover_label.text = ""
		return
	# one ray out to the further reach: villagers can be talked to a bit further than you can swing
	var hit := _aim(maxf(reach, interact_reach))
	var collider: Object = hit.get("collider")
	var talk: Node = collider as Node if collider and collider.has_method("interact") else null
	var node: ResourceNode = null
	if talk == null and not hit.is_empty() and camera.global_position.distance_to(hit["position"]) <= reach:
		node = _node_under_crosshair(hit)
		if node is OreWall:  # (it lights, and gates, the one piece the crosshair is on)
			(node as OreWall).aim_at(hit["position"], hit["normal"])
	if talk == null and node == null:
		node = _node_under_crosshair(_blade_aim(hit))
	if talk == null and node == null:
		talk = _villager_behind_clutter()
	# the voxel spike's rock (VoxelRock): dug with the pickaxe, no ResourceNode of its own
	_dig_rock = null
	_dig_text = ""
	_dig_hint = ""
	if talk == null and node == null and collider and collider.has_meta("voxel_rock") \
			and camera.global_position.distance_to(hit["position"]) <= reach:
		_dig_rock = collider.get_meta("voxel_rock")
		if _dig_rock.has_method("aim_at"):  # (the voxel mine: a ring where the pick will land)
			_dig_rock.aim_at(hit["position"], hit["normal"])
		_dig_text = _dig_rock.aim_text(hit["position"], hit["normal"]) if _dig_rock.has_method("aim_text") else ""
		if _dig_text == "" and _dig_rock.has_method("hint_text"):
			_dig_hint = _dig_rock.hint_text(hit["position"], hit["normal"])
	_farm_on = false
	if talk == null and node == null and _dig_rock == null:
		_farm_on = farming.update_target(hit, camera.global_position)
	else:
		farming.clear()
	if talk == null and node == null and seat == null and not _farm_on:
		_seat_prompt.seat = _seat_under_crosshair()
		if _seat_prompt.seat:
			talk = _seat_prompt
	if talk != _talk_target:
		if is_instance_valid(_talk_target):
			_talk_target.set_highlighted(false)
		_talk_target = talk
		if _talk_target:
			_talk_target.set_highlighted(true)
	if node != _target:
		if is_instance_valid(_target):
			_target.set_highlighted(false)
		_target = node
		if _target:
			_target.set_highlighted(true)
	if _target and _target.has_method("aim_hint") and hit.has("position"):  # (the V's aim help: plans/v-cut.md)
		_target.aim_hint(hit["position"], camera.global_position)
	if _target or _talk_target or _farm_on:
		spearfishing.clear_target()
		rodfishing.clear_target()
	elif not _swinging:
		# the fishing tool you've chosen; the other one only to hint at the swap
		spearfishing.update_target()
		rodfishing.update_target()
		if Tools.fishing_style == &"rod":
			if not rodfishing.can_cast() and spearfishing.can_thrust():
				_swap_hint = "Q: spear"
			spearfishing.clear_target()
		else:
			if not spearfishing.can_thrust() and rodfishing.can_cast():
				_swap_hint = "Q: rod"
			rodfishing.clear_target()

	# bring out the right tool for whatever you're looking at
	if not _swinging:
		if _target:
			_equip(_target.tool_type)
		elif _dig_rock:
			_equip(&"pickaxe")
		elif _farm_on and farming.tool != &"":
			_equip(farming.tool)
		elif spearfishing.can_thrust():
			_equip(&"spear")
		elif rodfishing.can_cast():
			_equip(&"rod")

	var fish := spearfishing.fish_target
	var water := spearfishing.can_thrust() or rodfishing.can_cast()
	dot.scale = Vector2.ONE * (1.75 if _target or _dig_rock or fish or _talk_target or farming.has_job() else (1.3 if water else 1.0))
	if _talk_target:
		hover_label.text = _talk_target.prompt() if not _panel_open() else ""
		hover_label.modulate = Color.WHITE
	elif _target and not _target.can_gather():
		hover_label.text = _target.needs_text()
		hover_label.modulate = DEFLECT_COLOR
	elif _target and _target.is_under_levelled():
		hover_label.text = _target.under_text()
		hover_label.modulate = UNDER_COLOR
	elif _dig_rock and _dig_text != "":
		hover_label.text = _dig_text
		hover_label.modulate = DEFLECT_COLOR
	elif _dig_rock and _dig_hint != "":
		hover_label.text = _dig_hint
		hover_label.modulate = Color.WHITE
	elif _farm_on:
		hover_label.text = farming.hint
		hover_label.modulate = farming.hint_color
	elif fish and not fish.tool_can_take(&"spear"):
		hover_label.text = fish.needs_text(&"spear")
		hover_label.modulate = DEFLECT_COLOR
	elif fish and fish.is_under_levelled():
		hover_label.text = "%s %d" % [Skills.display_name(&"fishing"), fish.species.required_level]
		hover_label.modulate = UNDER_COLOR
	elif _swap_shown > 0.0:
		hover_label.text = "Rod" if Tools.fishing_style == &"rod" else "Spear"
		hover_label.modulate = Color.WHITE
	elif _swap_hint != "":
		hover_label.text = _swap_hint
		hover_label.modulate = Color(1, 1, 1, 0.7)
	else:
		hover_label.text = ""


func _clear_targets() -> void:
	if is_instance_valid(_target):
		_target.set_highlighted(false)
	if is_instance_valid(_talk_target):
		_talk_target.set_highlighted(false)
	_target = null
	_dig_rock = null
	_talk_target = null
	spearfishing.clear_target()


## The crosshair ray stops at the first thing it touches, so a post or pole in front of a
## villager would hide them. This looks for a villager on the crosshair line ignoring the world,
## then accepts them if any of head, chest or hips is in plain sight (a wall still hides them).
func _villager_behind_clutter() -> Villager:
	var from := camera.global_position
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, from - camera.global_basis.z * interact_reach, NPC_MASK, [get_rid()])
	var v := space.intersect_ray(q).get("collider") as Villager
	if v == null:
		return null
	for h in [0.5, 1.0, 1.3]:
		var look := PhysicsRayQueryParameters3D.create(from, v.global_position + Vector3.UP * h, WORLD_MASK, [get_rid()])
		if space.intersect_ray(look).is_empty():
			return v
	return null


# --- sitting -------------------------------------------------------------------------------

## A free seat near the crosshair and in plain sight (markers in the "seat" and "dice_seat"
## groups that nobody's taken), or null.
func _seat_under_crosshair() -> Marker3D:
	var from := camera.global_position
	var forward := -camera.global_basis.z
	var best: Marker3D = null
	var best_angle := SEAT_AIM
	for group in ["seat", "dice_seat"]:
		for s in get_tree().get_nodes_in_group(group):
			var m := s as Marker3D
			if m == null or not m.is_visible_in_tree() or m.has_meta(&"taken_by") and is_instance_valid(m.get_meta(&"taken_by")):
				continue
			var at := m.global_position + Vector3.UP * 0.55
			if at.distance_to(from) > SEAT_REACH:
				continue
			var angle := forward.angle_to(at - from)
			if angle >= best_angle:
				continue
			var q := PhysicsRayQueryParameters3D.create(from, at, WORLD_MASK, [get_rid()])
			var hit := get_world_3d().direct_space_state.intersect_ray(q)
			if hit.is_empty() or (hit["position"] as Vector3).distance_to(at) < 0.3:
				best_angle = angle
				best = m
	return best


## Sits you down on `on` (a seat marker), facing the way it faces; the hands put away.
func sit(on: Marker3D) -> void:
	if seat or cutscene:
		return
	_clear_targets()
	seat = on
	_sat_for = 0.0
	on.set_meta(&"taken_by", self)
	_stand_at = global_position
	velocity = Vector3.ZERO
	body_collision.set_deferred("disabled", true)
	$Viewmodel.visible = false
	var f := on.global_basis.z
	var t := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(self, "global_position", on.global_position, 0.4)
	t.tween_property(self, "rotation:y", rotation.y + wrapf(atan2(f.x, f.z) + PI - rotation.y, -PI, PI), 0.4)
	t.tween_property(self, "_pitch", -0.15, 0.4)
	Sfx.play_ui(&"open")


## Up off the seat, back where you stood before sitting (off a moving one, the carter's cart's
## (plans/road-travel.md): down beside it, on the ground).
func stand() -> void:
	if seat == null:
		return
	if seat.has_meta(&"taken_by") and seat.get_meta(&"taken_by") == self:
		seat.remove_meta(&"taken_by")
	if seat.has_meta(&"cart"):
		_stand_at = seat.global_transform * Vector3(0, 0, -2.4)
		var ground := Ground.floor_or_nan(_stand_at + Vector3.UP * 1.5)
		_stand_at.y = (ground if not is_nan(ground) else _stand_at.y) + 0.1
	seat = null
	global_position = _stand_at
	reset_physics_interpolation()
	body_collision.set_deferred("disabled", false)
	$Viewmodel.visible = true
	_crouch = clampf((STAND_EYE - SIT_EYE) / (STAND_EYE - CROUCH_EYE), 0.0, 1.0)  # (rises from the seat)


## Sitting: still, the eye low; looking about and talking still work. Any movement stands you up.
func _sit_tick(delta: float) -> void:
	_sat_for += delta
	velocity = Vector3.ZERO
	_move_input = Vector2.ZERO
	_eye = lerpf(_eye, SIT_EYE, 1.0 - exp(-6.0 * delta))
	if not is_instance_valid(seat) or not seat.is_visible_in_tree():
		stand()
		return
	if seat.has_meta(&"cart") and not _sitting_down():  # (riding: carried along with it)
		global_position = seat.global_position
	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if input.length() > 0.3 or Input.is_action_just_pressed("jump"):
		stand()
		return
	_update_target()
	if _talk_target and Input.is_action_just_pressed("interact") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED 			and not _panel_just_closed():
		_talk_target.interact()


## Still easing down onto the seat (sit's tween).
func _sitting_down() -> bool:
	return global_position.distance_to(seat.global_position) > 0.05 and _sat_for < 0.45


## Turns the view to look at `point` over `duration` seconds (a cutscene's camera move).
func face_point(point: Vector3, duration: float) -> Tween:
	var d := point - camera.global_position
	var yaw := atan2(-d.x, -d.z)
	var pitch := clampf(atan2(d.y, Vector2(d.x, d.z).length()), -deg_to_rad(max_pitch_deg), deg_to_rad(max_pitch_deg))
	var from_yaw := rotation.y
	var to_yaw := from_yaw + wrapf(yaw - from_yaw, -PI, PI)
	var t := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(self, "rotation:y", to_yaw, duration)
	t.tween_property(self, "_pitch", pitch, duration)
	return t


## A cutscene takes (or gives back) the camera and the hands.
func set_cutscene(on: bool) -> void:
	cutscene = on
	cutscene_zoom = 0.0
	$Viewmodel.visible = not on  # (every held thing: tools, the rod)
	$Head/Camera3D/SpearHold.visible = not on  # (and the spear, held in the world)
	$Reticle.visible = not on


## Brings `tool` into the hands now (a cutscene handing over a new one).
func equip_now(tool: StringName) -> void:
	$Viewmodel.visible = true
	$Head/Camera3D/SpearHold.visible = true
	_equipped = &""  # (so the new one rises in from below even if it's the same type)
	_equip(tool)


func _panel_open() -> bool:
	for panel in get_tree().get_nodes_in_group("modal_panel"):  # a villager's, the noticeboard
		if panel.is_open():
			return true
	return false


## The E that closed the upgrade panel mustn't open it again straight away.
func _panel_just_closed() -> bool:
	for panel in get_tree().get_nodes_in_group("modal_panel"):
		if panel.just_closed():
			return true
	return false


func _equip(tool: StringName) -> void:
	if tool == _equipped:
		return
	var first := _equipped == &""
	_equipped = tool
	for id in tools:
		tools[id].visible = id == tool
	# each tool swings its own way (the new one comes up from below, so the change is hidden)
	var pose := _swing_pose(tool)
	_grip_swing = Transform3D(Basis.from_euler(pose["swing_turn"]), pose["swing_grip"]) if pose.has("swing_grip") else _grip_default
	_grip_blend = 0.0
	tool_pivot.rotation = Vector3(pose["rest"], 0.0, 0.0)
	if not first:  # the new tool comes up from below the view
		_equip_dip = 0.35
		create_tween().tween_property(self, "_equip_dip", 0.0, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## `beat`: the gather rhythm's beat (GatherSkill). `on_impact`: instead of hitting a node, call
## this on the impact frame (the farm's jobs).
func _swing(tool: StringName, power := false, beat := 0, on_impact := Callable()) -> void:
	_swinging = true
	_equip(tool)
	var pose := _swing_pose(tool)

	# 1. wind-up (anticipation): tip back, lift (the pickaxe: right up overhead; the sickle: swing
	# out to the side)
	var sideways := tool == &"sickle"
	var axis := "rotation:z" if sideways else "rotation:x"
	var pace: float = SICKLE_SPEED if sideways else pose["pace"]
	if tool == &"axe":
		pace *= 1.0 + momentum_step * _momentum  # Momentum
	if on_impact.is_valid() and Skills.talents.has(&"scything_rhythm"):  # on the beat: quicker, up to 3x
		var now := Time.get_ticks_msec() / 1000.0
		_farm_beat = mini(_farm_beat + 1, 3) if now - _beat_end < 0.45 else 0
		pace *= 1.0 + 0.2 * _farm_beat
	var smooth: bool = pose.get("smooth", false)
	var ease := Tween.EASE_IN_OUT if smooth else Tween.EASE_OUT
	var windup: float = windup_time / pace * pose.get("windup_scale", 1.0)
	# a heavier tool swings lower: stone a touch light and quick, crystal deep
	var heft := 1.06 - 0.05 * Tools.tier(tool) if Tools.LADDER.has(tool) else 1.0
	Sfx.play_layers(tool_windup_layers.get(tool), heft)
	if tool_swing_layers.has(tool):  # the swoosh swells into the hit: start it so it ends there
		var strike_len := strike_time / pace
		get_tree().create_timer(maxf(windup + strike_len - SWOOSH_LEAD, 0.0)).timeout.connect(
			Sfx.play_layers.bind(tool_swing_layers[tool], heft))
	var t := create_tween().set_parallel()
	t.tween_property(tool_pivot, axis, SICKLE_WINDUP if sideways else pose["windup"], windup).set_trans(Tween.TRANS_SINE).set_ease(ease)
	t.tween_property(tool_pivot, "position", _tool_rest + pose["lift"], windup).set_trans(Tween.TRANS_SINE).set_ease(ease)
	t.tween_property(self, "_grip_blend", 1.0, windup).set_trans(Tween.TRANS_SINE).set_ease(ease)
	await t.finished

	# 2. strike — whoosh starts with the fast part of the motion (the layered swoosh already began
	# in the wind-up); the arm reaches up and forward so the head lands right on the crosshair
	if not tool_swing_layers.has(tool) and swing_sfx:
		audio.stream = swing_sfx
		audio.pitch_scale = 1.0  # (the dash plays it lower)
		audio.play()
	t = create_tween().set_parallel()
	t.tween_property(tool_pivot, axis, SICKLE_STRIKE if sideways else pose["strike"], strike_time / pace).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(tool_pivot, "position", _tool_rest + pose["reach"], strike_time / pace).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await t.finished

	# 3. impact frame — hits whatever the crosshair is on *now*; looked away = whiff
	if on_impact.is_valid():
		on_impact.call()
		camera.kick(impact_kick * 0.35, 0.0, 0.0)
	var hit := _aim() if not on_impact.is_valid() else {}
	if tool == &"sickle" and not on_impact.is_valid() and _node_under_crosshair(hit) == null:
		hit = _blade_aim(hit)
	var node := _node_under_crosshair(hit)
	if node:
		var info := HitInfo.new(hit["position"], hit["normal"], node, camera.global_position)
		info.power = power
		info.beat = beat
		if node.hit(info):
			_impact_feel(info, node.last_impact if "last_impact" in node else 1.0)
			await _bite(tool, info)
			if is_instance_valid(node):
				node.pull(info)  # the chunk tears out as the tool comes free
		else:
			_impact_feel(info, 0.6, 2.5)  # bounced off: little kick, a nasty sting in the hands
			await _bounce(tool)
	elif tool == &"pickaxe" and hit.get("collider") and (hit["collider"] as Object).has_meta("voxel_rock"):
		var rock: Node = (hit["collider"] as Object).get_meta("voxel_rock")  # VoxelRock (the voxel spike)
		var info := HitInfo.new(hit["position"], hit["normal"], hit["collider"], camera.global_position)
		info.power = power
		info.beat = beat
		if rock.dig(info):
			_impact_feel(info, rock.get("last_impact") if "last_impact" in rock else 1.0)
			await _bite(tool, info)
		else:
			_impact_feel(info, 0.6, 2.5)  # rang off: solid rock, or ore your pick isn't up to
			await _bounce(tool)

	# 4. recover — back to the ready stance if there's more to mine, else to rest (quicker with
	# the level's recovery perk)
	var quick := 1.0 + Perks.bonus(Perks.TOOL_SKILL.get(tool, &""), &"recovery")
	var recover: float = recover_time / pace * pose.get("recover_scale", 1.0) / quick
	_ready_at = _clock + recover + swing_cooldown / quick  # (the rhythm's beat: GatherSkill)
	var ready := _ready_stance()
	var trans := Tween.TRANS_SINE if smooth else Tween.TRANS_BACK
	t = create_tween().set_parallel()
	t.tween_property(tool_pivot, "rotation:x", pose["ready"] if ready else pose["rest"], recover).set_trans(trans).set_ease(ease)
	t.tween_property(tool_pivot, "rotation:z", 0.0, recover).set_trans(trans).set_ease(ease)
	t.tween_property(tool_pivot, "position", _tool_rest, recover).set_trans(Tween.TRANS_QUAD if not smooth else Tween.TRANS_SINE).set_ease(ease)
	t.tween_property(self, "_grip_blend", pose.get("ready_blend", 0.0) if ready else 0.0, recover * (1.0 if ready else 1.6)) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await t.finished
	_cooldown = swing_cooldown / quick
	_swinging = false
	if on_impact.is_valid():
		_beat_end = Time.get_ticks_msec() / 1000.0


## The view kicks up and away from the hit and the FOV narrows for a moment (ShakeCamera.kick),
## and the tool starts to quiver. `strength`: 1 for a hit, more for a crack tip or a split.
func _impact_feel(info: HitInfo, strength: float, buzz_scale := 1.0) -> void:
	var side := camera.global_basis.x.dot((info.position - camera.global_position).normalized())
	var yaw := clampf(side * 4.0, -1.0, 1.0) * impact_kick * 0.6 * strength + randf_range(-0.15, 0.15)
	camera.kick(impact_kick * strength, yaw, 0.0)
	_buzz = tool_buzz * strength * buzz_scale
	_buzz_us = Time.get_ticks_usec()


## The quiver right now (radians): a fast decaying wobble, in real time.
func _buzz_angle() -> float:
	if _buzz <= 0.0:
		return 0.0
	var t := (Time.get_ticks_usec() - _buzz_us) / 1_000_000.0
	if t > BUZZ_DECAY * 5.0:
		_buzz = 0.0
		return 0.0
	return _buzz * exp(-t / BUZZ_DECAY) * sin(TAU * BUZZ_HZ * t)


## The tool bites in and sticks for a moment, then gets yanked back out with a
## jerk — the moment the chunk comes free. Sticking: see _stick_in_world.
func _bite(tool: StringName, info: HitInfo) -> void:
	var pose := _swing_pose(tool)
	var strike: Vector3 = _tool_rest + pose["reach"]
	var stuck := _stick_in_world(tool, info)
	if stuck == null:  # no world copy for this tool: just shove the held one forward
		tool_pivot.position = strike + Vector3(0, -bite_depth * 0.4, -bite_depth)
	var t := create_tween()
	t.tween_interval(bite_hold)
	await t.finished
	if stuck:
		await _unstick(stuck, tool)
	# yank: back toward the camera, head tipping up as it comes free
	t = create_tween().set_parallel()
	t.tween_property(tool_pivot, "position", strike + pose.get("yank", YANK_OFFSET), yank_time) 		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.tween_property(tool_pivot, "rotation:x", pose["strike"] + YANK_TIP, yank_time) 		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await t.finished


## For the bite, the held tool is swapped for a copy in the world, so its edge can really bury
## itself in the node (the node's surface hides the part that's inside). The copy starts exactly
## where the held tool is on screen — its pose in viewmodel-camera space, widened for the main
## camera's wider FOV and scaled out from the eye until the edge is at the hit's depth — so the
## swap can't be seen; then it drives the last few centimetres in. _unstick reverses it.
func _stick_in_world(tool: StringName, info: HitInfo) -> Node3D:
	var slot := tools[tool]
	if not TOOL_HEADS.has(tool):
		return null
	var buried := info.position - info.normal * stick_depth
	var start: Variant = _screen_matched(slot, tool, buried)
	if start == null:
		return null
	var from: Transform3D = start
	var edge: Vector3 = TOOL_HEADS[tool]
	var copy := slot.duplicate() as Node3D
	for m in copy.find_children("*", "MeshInstance3D", true, false):
		var mesh := m as MeshInstance3D
		mesh.layers = 1
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # it's huge in the world; no shadow
	# on a pivot at the buried edge, so it can quiver round the point that's stuck in the rock
	var pivot := Node3D.new()
	pivot.name = "StuckTool"
	get_parent().add_child(pivot)
	pivot.global_position = buried
	pivot.add_child(copy)
	_stuck_pivot = pivot
	copy.global_transform = from
	copy.set_meta("buried", buried)
	slot.visible = false
	var t := copy.create_tween().set_ignore_time_scale(true)
	t.tween_property(copy, "global_position", from.origin + (buried - from * edge), STICK_TIME) 		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	return copy


## Pulls the world copy back to where the held tool is on screen, then swaps back to it.
func _unstick(stuck: Node3D, tool: StringName) -> void:
	var slot := tools[tool]
	var back: Variant = _screen_matched(slot, tool, stuck.get_meta("buried"))
	if back != null:
		var t := stuck.create_tween().set_ignore_time_scale(true)
		t.tween_property(stuck, "global_position", (back as Transform3D).origin, STICK_TIME) 			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		await t.finished
	stuck.get_parent().queue_free()  # (the pivot)
	_stuck_pivot = null
	slot.visible = true


## Where a held tool would have to be in the world to look exactly as it does on screen, pushed
## out from the eye so its edge is as deep as `depth_point`. Null if that can't be worked out.
func _screen_matched(slot: Node3D, tool: StringName, depth_point: Vector3) -> Variant:
	var vm_cam := slot.get_viewport().get_camera_3d()
	if vm_cam == null:
		return null
	var in_cam := vm_cam.global_transform.affine_inverse() * slot.global_transform
	var edge_cam := in_cam * (TOOL_HEADS[tool] as Vector3)
	var target_cam := camera.global_transform.affine_inverse() * depth_point
	if edge_cam.z >= -0.01 or target_cam.z >= -0.01:
		return null
	var widen := tan(deg_to_rad(camera.fov) * 0.5) / tan(deg_to_rad(vm_cam.fov) * 0.5)
	var k := target_cam.z / edge_cam.z
	return camera.global_transform * Transform3D(Basis.from_scale(Vector3(k * widen, k * widen, k)), Vector3.ZERO) * in_cam


## Deflected (level too low): the tool rebounds off the surface instead of biting in.
func _bounce(tool: StringName) -> void:
	var pose := _swing_pose(tool)
	var t := create_tween().set_parallel().set_ignore_time_scale(true)
	t.tween_property(tool_pivot, "position", _tool_rest + pose["reach"] + Vector3(0, 0.03, 0.1), 0.06) 		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(tool_pivot, "rotation:x", pose["strike"] + 0.7, 0.06).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await t.finished


## Squared up, ready to swing: the equipped tool has a ready stance and the crosshair is on
## something it can work.
func _ready_stance() -> bool:
	if is_instance_valid(_dig_rock) and _equipped == &"pickaxe" and _dig_text == "":  # (voxel rock: keep at it)
		return _swing_pose(_equipped).has("ready")
	return _swing_pose(_equipped).has("ready") and is_instance_valid(_target) \
		and _target.tool_type == _equipped and _target.can_gather()


## How `tool` is swung and held (SWINGS, else DEFAULT_SWING).
func _swing_pose(tool: StringName) -> Dictionary:
	return SWINGS.get(tool, DEFAULT_SWING)
