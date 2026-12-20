extends Node
## The living wind (plans/motion.md, phase 2): one wind for everything that moves in it. Its
## strength follows the day (calm at dawn, breeziest in the afternoon, still at night) with a slow
## drift on top, and now and then a gust: a front sweeping across the valley along the wind, which
## the grass and the trees lean into harder as it passes (the `wind_gust` shader global) and which
## you hear swell as it reaches you. Its direction stays the project's `wind_direction`: the water's
## waves are worked out from it on both sides (Waves, water.gdshader) and must agree.
##
## Read it with Wind.at(p): the wind at a point (direction times strength, a gust included), for
## anything drifting (leaves, pollen, flecks, smoke).

## Strength through the day, as [hour, multiplier of the project's wind_strength]: still nights,
## a calm dawn, the breeze rising through the morning, breeziest mid-afternoon, dying at dusk.
const DAY := [[0.0, 0.35], [5.0, 0.3], [7.0, 0.45], [11.0, 0.8], [15.0, 1.05], [18.0, 0.85], [21.0, 0.5], [24.0, 0.35]]
## A slow wander of the strength on top (how much, and how slowly: seconds a swing).
const DRIFT := 0.12
const DRIFT_PERIOD := 37.0
## Gusts: seconds between them [min, max], how fast the front travels (m/s), how wide it is (m),
## how much it adds at its middle (1 = twice the wind), and how far up and downwind of you it
## starts and ends (m).
const GUST_EVERY := Vector2(18.0, 40.0)
const GUST_SPEED := 14.0
const GUST_WIDTH := 22.0
const GUST_AMOUNT := 0.9
const GUST_REACH := 120.0
## The wind's sound (audio/country/wind_grass): quiet in a steady breeze, swelling as a gust
## reaches you (dB at no wind, at full wind, and added at a gust's middle).
const SOUND := preload("res://audio/country/wind_grass.mp3")
const SOUND_QUIET := -34.0
const SOUND_FULL := -22.0
const SOUND_GUST := 9.0

var direction := Vector2(0.8, 0.6)
var base_strength := 1.0
## The wind now, before any gust (the shader's `wind_strength`).
var strength := 1.0
## The gust under way: where its front is along the wind (m), and how much it adds (0: none).
var gust_front := 0.0
var gust_amount := 0.0
var _next_gust := 10.0
var _rng := RandomNumberGenerator.new()
var _t := 0.0
var _sound: AudioStreamPlayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	var d: Variant = ProjectSettings.get_setting("shader_globals/wind_direction", {})
	if d is Dictionary and (d as Dictionary).has("value"):
		direction = ((d as Dictionary)["value"] as Vector2).normalized()
	var s: Variant = ProjectSettings.get_setting("shader_globals/wind_strength", {})
	if s is Dictionary and (s as Dictionary).has("value"):
		base_strength = float((s as Dictionary)["value"])
	_rng.seed = 4111
	_sound = AudioStreamPlayer.new()
	var loop := SOUND.duplicate() as AudioStreamMP3
	loop.loop = true
	_sound.stream = loop
	_sound.bus = &"Ambience"
	_sound.volume_db = SOUND_QUIET
	add_child(_sound)


func _process(delta: float) -> void:
	_t += delta
	strength = base_strength * day_strength(VillagerDay.hours(DayNight.time)) * (1.0 + DRIFT * sin(_t * TAU / DRIFT_PERIOD))
	_gusts(delta)
	RenderingServer.global_shader_parameter_set(&"wind_strength", strength)
	RenderingServer.global_shader_parameter_set(&"wind_gust", Vector4(gust_front, GUST_WIDTH, gust_amount, 0.0))
	_hear()


## The day's multiplier at `hour` (0..24).
static func day_strength(hour: float) -> float:
	for i in DAY.size() - 1:
		var a: Array = DAY[i]
		var b: Array = DAY[i + 1]
		if hour <= float(b[0]):
			return lerpf(float(a[1]), float(b[1]), smoothstep(float(a[0]), float(b[0]), hour))
	return float(DAY[-1][1])


## How far along the wind `p` is (m): where a gust's front is measured.
func along(p: Vector3) -> float:
	return p.x * direction.x + p.z * direction.y


## How much the gust under way adds at `p` (0 when there's none or it's far): as the shaders work it.
func gust_at(p: Vector3) -> float:
	if gust_amount <= 0.0:
		return 0.0
	var k := (along(p) - gust_front) / GUST_WIDTH
	return gust_amount * exp(-k * k)


## The wind at `p`: its direction times its strength, a gust there included (m/s-ish, for drifting).
func at(p: Vector3) -> Vector3:
	var s := strength * (1.0 + gust_at(p))
	return Vector3(direction.x, 0.0, direction.y) * s


## Starts a gust now (the tests, the shots), its front `upwind` m before you.
func gust_now(upwind := GUST_REACH) -> void:
	var p := _listener()
	gust_front = along(p) - upwind
	gust_amount = GUST_AMOUNT
	_next_gust = _rng.randf_range(GUST_EVERY.x, GUST_EVERY.y)


func _gusts(delta: float) -> void:
	if gust_amount > 0.0:
		gust_front += GUST_SPEED * delta
		if gust_front > along(_listener()) + GUST_REACH:
			gust_amount = 0.0
		return
	_next_gust -= delta
	if _next_gust <= 0.0:
		# stiller hours, fewer gusts: none at all on the stillest nights
		if _rng.randf() < clampf(strength / base_strength, 0.2, 1.0):
			gust_now()
		else:
			_next_gust = _rng.randf_range(GUST_EVERY.x, GUST_EVERY.y)


func _hear() -> void:
	if get_tree().get_first_node_in_group("player") == null:  # (the menus: no wind)
		if _sound.playing:
			_sound.stop()
		return
	if not _sound.playing:
		_sound.play()
	var steady := lerpf(SOUND_QUIET, SOUND_FULL, clampf(strength / (base_strength * 1.05), 0.0, 1.0))
	var want := steady + SOUND_GUST * gust_at(_listener()) / GUST_AMOUNT
	_sound.volume_db = lerpf(_sound.volume_db, want, 0.05)


func _listener() -> Vector3:
	var cam := get_viewport().get_camera_3d() if get_viewport() else null
	return cam.global_position if cam else Vector3.ZERO
