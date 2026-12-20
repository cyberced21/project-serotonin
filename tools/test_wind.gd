extends SceneTree
## Checks the living wind (plans/motion.md, phase 2): its strength follows the day (still nights,
## a calm dawn, breeziest in the afternoon), the shader globals carry it, and a gust is a front that
## sweeps across the world along the wind, strongest at its middle, and then is gone.
##   godot --headless --path . -s res://tools/test_wind.gd -- --save-root=user://test_run/test_wind
## (No game class names: an -s script compiles before the autoloads exist.)

var _fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.get_node("Worlds").call("play_fresh")
	await process_frame
	while get_first_node_in_group("player") == null:
		await process_frame
	for i in 10:
		await process_frame
	var wind := root.get_node_or_null("Wind")
	_check(wind != null, "there's a Wind")
	if wind == null:
		return _finish()
	var ws: GDScript = wind.get_script()
	var night: float = ws.call("day_strength", 2.0)
	var dawn: float = ws.call("day_strength", 6.5)
	var afternoon: float = ws.call("day_strength", 15.0)
	_check(night < dawn and dawn < afternoon, "still at night, calm at dawn, breeziest in the afternoon (%.2f, %.2f, %.2f)" % [night, dawn, afternoon])

	var day_night := root.get_node("DayNight")
	var vd: GDScript = load("res://scripts/villager_day.gd")
	day_night.set("frozen", true)
	day_night.set("time", vd.call("time_at", 15.0))
	await _frames(5)
	var s_day: float = wind.get("strength")
	day_night.set("time", vd.call("time_at", 2.0))
	await _frames(5)
	var s_night: float = wind.get("strength")
	_check(s_day > s_night * 2.0, "the afternoon blows harder than the night (%.2f vs %.2f)" % [s_day, s_night])
	var shown: Variant = RenderingServer.global_shader_parameter_get(&"wind_strength")
	if shown != null:  # (headless, the dummy renderer keeps no shader globals to read back)
		_check(is_equal_approx(float(shown), s_night), "the shaders get it (%.2f)" % float(shown))

	# a gust: a front from upwind, sweeping past you
	day_night.set("time", vd.call("time_at", 15.0))
	var player := get_first_node_in_group("player") as Node3D
	var here := player.global_position
	wind.call("gust_now", 40.0)
	await _frames(2)
	var front0: float = wind.get("gust_front")
	var at_you0: float = wind.call("gust_at", here)
	var front_pos := here + Vector3(wind.get("direction").x, 0, wind.get("direction").y) * (front0 - float(wind.call("along", here)))
	var at_front: float = wind.call("gust_at", front_pos)
	_check(at_front > 0.8 and at_you0 < at_front * 0.2, "a gust starts upwind: strong at its front (%.2f), hardly at you yet (%.2f)" % [at_front, at_you0])
	var g: Variant = RenderingServer.global_shader_parameter_get(&"wind_gust")
	if g != null:
		_check((g as Vector4).z > 0.0, "the shaders see the gust (%s)" % g)
	var most := 0.0
	for i in 60 * 6:  # 40 m at 14 m/s: about 3 s to reach you
		await process_frame
		most = maxf(most, float(wind.call("gust_at", here)))
	_check(most > 0.8, "it sweeps over you (up to %.2f)" % most)
	var stronger: Vector3 = wind.call("at", here)
	_check(float(wind.get("gust_front")) > front0 + 30.0, "the front moves on downwind (%.0f m)" % (float(wind.get("gust_front")) - front0))
	for i in 60 * 20:
		await process_frame
		if float(wind.get("gust_amount")) <= 0.0:
			break
	_check(float(wind.get("gust_amount")) <= 0.0, "and then it's gone")
	var calm: Vector3 = wind.call("at", here)
	_check(calm.length() > 0.0 and calm.normalized().dot(Vector3(0.8, 0, 0.6).normalized()) > 0.99, "the wind blows the project's way (%s, %s)" % [calm, stronger])
	_finish()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		_fails += 1


func _finish() -> void:
	print("test_wind: " + ("all passed" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails else 0)
