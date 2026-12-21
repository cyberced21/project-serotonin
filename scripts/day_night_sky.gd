class_name DayNightSky
extends Node
## Lights the world for the time of day (see the DayNight autoload): swings the sun across the
## sky (and a pale blue moon at night), blends the sky (shaders/sky.gdshader: gradient, sun or
## moon disc, stars), fog and ambient light between day, dusk and night palettes, and makes
## lamps, lanterns and windows glow after dark.
## Glowing things: meshes in the "night_glow" group get the palette shader's `glow` instance
## uniform; lights in the "night_light" group fade in (their energy at full night is stored as
## the "night_energy" meta).
## The biome you're in tints all this (see the Biome autoload): its fog, ambient and sun factors
## multiply the time of day's values, so the forest is dim and green at noon and dark at night.
## Every colour and number here comes from the SkyLook (data/sky_look.tres), tunable live in the
## debug menu's Sky tab.
## Also: distance haze that leaves the valley clear, a thin volumetric mist (with mist lying low
## over the water in the morning: WaterBody's Mist volumes) with light shafts strongest when the
## sun is low, the colour grade (ColorGrade: the biome's tints times the time of
## day's, cool blue nights, a golden sunrise and a pink sunset), and lamplight that flickers.

@export var sun: DirectionalLight3D
@export var environment: WorldEnvironment
## Compass direction (yaw, radians) the sun rises from; it sets opposite.
@export var sunrise_yaw := 1.2
## Highest the sun gets at noon (radians above the horizon).
@export var max_elevation := 1.15

var _sky: ShaderMaterial
var _glow := -1.0
## How strongly things glow after dark now (0 by day, 1 at night): for glows driven elsewhere,
## like windows that follow whether anyone's home (Building).
static var glow_level := 0.0
var _grade: Array[Color] = [Color.WHITE, Color.WHITE]
var _grade_shape := Vector3(-1, -1, -1)  # (green calm, green warm, contrast) the table was built with


func _ready() -> void:
	if environment and environment.environment.sky:
		_sky = environment.environment.sky.sky_material as ShaderMaterial
	_update()


func _process(_delta: float) -> void:
	_update()


func _update() -> void:
	var look := SkyLook.active()
	var h := DayNight.sun_height()          # -1..1
	var dusk := DayNight.sky_twilight(look.twilight_day_side, look.twilight_night_side)
	var day := smoothstep(-0.12, 0.15, h)   # 0 at night, 1 by day
	var night := 1.0 - day
	# sunrise and sunset each have their own palette (golden morning, pink evening)
	var morning := DayNight.is_morning()
	var tw_top := look.sunrise_top if morning else look.sunset_top
	var tw_horizon := look.sunrise_horizon if morning else look.sunset_horizon
	var tw_light := look.sunrise_light if morning else look.sunset_light
	var afterglow := dusk * night * look.afterglow  # twilight with the sun below the horizon

	# the sun by day, the moon by night: same light, swung across the sky east -> west
	if sun:
		var d := DayNight.day_progress()
		var across := d if d >= 0.0 else DayNight.night_progress()
		var elev := pow(sin(PI * across), look.golden_linger) * max_elevation + 0.04
		var yaw := sunrise_yaw + PI * across
		sun.rotation = Vector3(-elev, yaw, 0.0)
		var sun_color := tw_light.lerp(look.noon_light, smoothstep(0.0, look.golden_height, h))
		sun.light_color = sun_color.lerp(look.moon_light, night).lerp(tw_light, afterglow) * Biome.sun_tint
		var energy := lerpf(look.low_energy, look.noon_energy, clampf(h * 1.5, 0.0, 1.0))
		sun.light_energy = lerpf(lerpf(look.moon_energy, look.low_energy, afterglow), energy, day)
		sun.shadow_opacity = lerpf(0.55, look.shadow_strength, day)
		# light shafts through the mist: strongest with the sun low
		var shafts := lerpf(0.4, lerpf(2.4, 0.9, clampf(h * 2.0, 0.0, 1.0)), day)
		sun.light_volumetric_fog_energy = shafts * look.shafts

	var top := look.night_top.lerp(look.day_top, day)
	var horizon := look.night_horizon.lerp(look.day_horizon, day)
	top = top.lerp(tw_top, dusk * look.twilight_top)
	horizon = horizon.lerp(tw_horizon, dusk * look.twilight_horizon)
	if _sky:
		_sky.set_shader_parameter("top_color", top)
		_sky.set_shader_parameter("horizon_color", horizon)
		_sky.set_shader_parameter("ground_color", horizon.darkened(0.5).lerp(look.ground_light, look.ground_bounce * day))
		_sky.set_shader_parameter("night", night)
		_sky.set_shader_parameter("cloud_tint", look.sunrise_clouds if morning else look.sunset_clouds)
		_sky.set_shader_parameter("cloud_tint_amount", dusk * look.clouds_tint)
		_sky.set_shader_parameter("sun_size", look.sun_size)
		_sky.set_shader_parameter("sun_brightness", look.sun_brightness)
		_sky.set_shader_parameter("sun_halo", look.sun_halo)
		_sky.set_shader_parameter("sun_halo_falloff", look.sun_halo_falloff)
		_sky.set_shader_parameter("sun_glow", look.sun_glow)
		_sky.set_shader_parameter("sun_glow_low", look.sun_glow_low)
		_sky.set_shader_parameter("star_amount", look.stars)
		_sky.set_shader_parameter("faint_stars", look.faint_stars)
		_sky.set_shader_parameter("milky_way", look.milky_way)
		_sky.set_shader_parameter("moon_glow", look.moon_glow)
	if environment:
		var env := environment.environment
		env.tonemap_mode = look.tonemapper as Environment.ToneMapper
		env.tonemap_white = look.white
		env.tonemap_exposure = look.exposure
		env.glow_hdr_threshold = look.glow_threshold
		env.glow_intensity = look.glow_intensity
		env.fog_light_color = horizon * Biome.fog_tint
		env.fog_mode = Environment.FOG_MODE_DEPTH
		env.fog_depth_begin = look.fog_begin
		env.fog_depth_end = look.fog_end
		env.fog_depth_curve = look.fog_curve
		env.fog_density = look.fog_haze * minf(Biome.fog_density, look.biome_cap)
		env.fog_aerial_perspective = look.fog_aerial
		var lit := maxf(day, afterglow)
		env.ambient_light_energy = lerpf(look.night_ambient, look.day_ambient, lit) * Biome.ambient
		env.background_energy_multiplier = lerpf(look.night_sky, 1.0, lit)
		env.ambient_light_color = look.twilight_ambient
		env.ambient_light_sky_contribution = lerpf(1.0, look.twilight_sky_ambient, dusk)
		var dawn := 1.0 - smoothstep(0.0, look.mist_width, absf(DayNight.time - look.mist_peak))
		var thicker := 1.0 + look.morning_mist * dawn + look.night_mist * night
		env.volumetric_fog_density = look.mist_density * minf(Biome.mist, look.mist_cap) * thicker
		env.volumetric_fog_ambient_inject = look.mist_ambient
		var mist := WaterBody.mist_material()
		mist.density = look.water_mist * dawn
		mist.emission = horizon.lerp(Color.WHITE, 0.5) * look.water_mist_glow * 0.1
		env.volumetric_fog_albedo = (horizon * Biome.fog_tint).lerp(Color.WHITE, 0.45)
		_update_grade(env, look, morning, dusk, day)

	# lamps, lanterns and windows
	var early := 0.12 * minf(Village.stat(&"lamps_longer"), 1.0)  # (the lamplighter's post)
	var glow := smoothstep(0.15 - early, 0.85 - early * 3.0, night)
	glow_level = glow
	if absf(glow - _glow) > 0.01:
		_glow = glow
		for g in get_tree().get_nodes_in_group("night_glow"):
			(g as GeometryInstance3D).set_instance_shader_parameter("glow", _glow_for(g, glow))
		for l in get_tree().get_nodes_in_group("night_light"):
			(l as Light3D).visible = glow > 0.01
	if _glow > 0.01:  # firelight flickers, each lamp out of step
		var t := Time.get_ticks_msec() / 1000.0
		for l in get_tree().get_nodes_in_group("night_light"):
			var light := l as Light3D
			var ph := float(light.get_instance_id() % 997)
			var flicker := 1.0 + 0.1 * sin(t * 8.3 + ph) + 0.06 * sin(t * 21.7 + ph * 1.7)
			light.light_energy = lamp_energy(light, _glow * flicker)


## Rebuilds the colour-grading table when the grade (biome tints times the time of day's) moves.
func _update_grade(env: Environment, look: SkyLook, morning: bool, dusk: float, day: float) -> void:
	var dark := look.sunrise_grade_dark if morning else look.sunset_grade_dark
	var bright := look.sunrise_grade_bright if morning else look.sunset_grade_bright
	# night's grade, or noon's by day, then the twilight's over either
	var shadows := look.night_grade_dark.lerp(look.noon_grade_dark, day).lerp(dark, dusk)
	var highlights := look.night_grade_bright.lerp(look.noon_grade_bright, day).lerp(bright, dusk)
	shadows *= Biome.shadow_tint
	highlights *= Biome.highlight_tint
	var shape := Vector3(look.green_calm, look.green_warm, look.contrast)
	if env.adjustment_color_correction and _close(shadows, _grade[0]) and _close(highlights, _grade[1]) \
			and shape.is_equal_approx(_grade_shape):
		return
	_grade = [shadows, highlights]
	_grade_shape = shape
	env.adjustment_enabled = true
	env.adjustment_color_correction = ColorGrade.make_lut(shadows, highlights, shape.x, shape.y, shape.z)


## A lamp's light at glow `level` (0..1, flicker included): its own night energy times the look's
## lamp_energy. For every lamp that flickers (here, PathLamps, the tavern).
static func lamp_energy(light: Light3D, level: float) -> float:
	return level * float(light.get_meta("night_energy", 1.0)) * SkyLook.active().lamp_energy


static func _close(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.006 and absf(a.g - b.g) < 0.006 and absf(a.b - b.b) < 0.006


## Marks `mesh` as something that glows after dark; with `light`, also hangs a small warm lamp
## light on it. Used by buildings and props for lamps, lanterns and windows.
## How lit glowing thing `g` is at glow level `glow`: window glass brighter (Building.WINDOW_BRIGHT).
static func _glow_for(g: Node, glow: float) -> float:
	return glow * (Building.WINDOW_BRIGHT if String(g.name).to_lower().contains("windowglass") else 1.0)


static func make_glow(mesh: MeshInstance3D, light := false) -> void:
	mesh.add_to_group("night_glow")
	# lit as everything else is now: made at night (a building's next tier, the clock tower, a
	# save loaded after dark), it stayed dark till the glow next changed, at dawn
	mesh.set_instance_shader_parameter("glow", _glow_for(mesh, glow_level))
	if light:
		var omni := OmniLight3D.new()
		omni.light_color = SkyLook.active().lamp_color
		omni.omni_range = 9.0 * SkyLook.active().lamp_reach
		omni.omni_attenuation = 1.3
		omni.shadow_enabled = GraphicsSettings.get_value(&"light_shadows")
		omni.set_meta("night_energy", 2.4)
		omni.light_energy = 0.0
		omni.visible = false
		omni.add_to_group("night_light")
		mesh.add_child(omni)
		omni.position = mesh.get_aabb().get_center()
