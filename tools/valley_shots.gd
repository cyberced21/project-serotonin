extends SceneTree
## Pictures of the long valley (plans/valley.md) and its frame rate, in a fresh world on it, at
## midday, on a throwaway save root:
##   godot --path . --audio-driver Dummy --screen 1 --resolution 1920x1080 -s res://tools/valley_shots.gd -- --map=valley --save-root=user://valley_shots --out=<folder>
## Add `--hour=19.5` for another time of day (the villagers' day runs up to it). Add `--only=green,pass` for just those views, `--no-fps` to skip the timing. Views are given in
## the design's frame (tools/valley/make_layout.py: world = local + OFF). The timing stands at a few
## spots with vsync off for 5 s each and prints the average frame rate, the slowest 1% of frames
## and the draw calls. (No game class names: an -s script compiles before the autoloads exist.)

const OFF := Vector3(-86.0, 0.0, -210.0)

var player: CharacterBody3D
var terrain: Node
var out := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for autoload in ["GraphicsSettings", "Settings"]:
		root.get_node(autoload).set("persist", false)  # never write the player's settings.cfg
	var only := ""
	var fps := true
	var frames := 0  # (`--frames=16`: after each motion view's still, a clip of that many frames)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.trim_prefix("--only=")
		elif a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a == "--no-fps":
			fps = false
		elif a.begins_with("--frames="):
			frames = int(a.trim_prefix("--frames="))
	if out == "":
		out = ProjectSettings.globalize_path("user://valley_shots")
	DirAccess.make_dir_recursive_absolute(out)
	var t0 := Time.get_ticks_msec()
	root.get_node("Worlds").call("play_fresh")
	await process_frame
	while get_first_node_in_group("player") == null:
		await process_frame
	player = get_first_node_in_group("player") as CharacterBody3D
	while player.process_mode == Node.PROCESS_MODE_DISABLED and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	print("LOAD valley in, player let go after %d ms" % (Time.get_ticks_msec() - t0))
	await _wait(2.0)
	terrain = get_first_node_in_group("terrain")
	player.set_physics_process(false)
	for a in OS.get_cmdline_user_args():  # (`--tier=2`: the village bettered to that tier, every project done)
		if a.begins_with("--tier="):
			await _better(int(a.trim_prefix("--tier=")))
	var day_night := root.get_node("DayNight")
	var hour := 12.0  # (`--hour=19.5`: another time of day, e.g. dusk for the lit windows)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--hour="):
			hour = float(a.trim_prefix("--hour="))
	if hour != 12.0:  # (let the villagers' day run up to it, so they're where they'd be)
		day_night.set("time", load("res://scripts/villager_day.gd").call("time_at", hour - 1.5))
		day_night.set("frozen", false)
		await _wait(1.0)
		var scale := Engine.time_scale
		Engine.time_scale = 8.0
		while float(day_night.get("time")) < float(load("res://scripts/villager_day.gd").call("time_at", hour)):
			await process_frame
		Engine.time_scale = scale
	day_night.set("time", load("res://scripts/villager_day.gd").call("time_at", hour))
	if hour != 12.0:
		await _wait(1.0)
		print("TIME %.1f h: day time %.3f, window glow %.2f" % [hour, float(day_night.get("time")), float(load("res://scripts/day_night_sky.gd").get("glow_level"))])
	day_night.set("frozen", true)
	await _wait(1.0)

	# [name, eye (local x, height over the ground or a negative world y, local z), look at (local x, world y or 0 for the ground, local z)]
	var views := [
		["pass", Vector3(182, 0, 452), Vector3(150, 0, 214)],
		["air_south", Vector3(160, 110, 540), Vector3(150, 0, 230)],
		["air_west", Vector3(-30, 120, 230), Vector3(170, 0, 220)],
		["air_north", Vector3(150, 120, -10), Vector3(150, 0, 300)],
		# the old town (plans/old-town.md): the square, its lanes, the quay
		["village_air", Vector3(176, 62, 300), Vector3(168, 0, 212)],
		["town_down", Vector3(166, 95, 226), Vector3(166, 0, 214)],
		["green", Vector3(158, 0, 229), Vector3(182, 4, 204)],
		["green_from_hall", Vector3(191, 0, 200), Vector3(160, 4, 222)],
		["arrive", Vector3(176, 0, 229.6), Vector3(172, 5, 200)],
		["square_tower", Vector3(186, 0, 226), Vector3(154, 7, 200)],
		["in_the_hall", Vector3(169, 0.1, 216), Vector3(190, 2, 206)],
		["village_south", Vector3(150, 3, 292), Vector3(172, 5, 236)],
		["lane_west", Vector3(150, 0, 213), Vector3(118, 2.5, 216)],
		["lane_west_in", Vector3(116, 0, 216), Vector3(148, 3.5, 212)],
		["lane_north", Vector3(172.9, 0, 186), Vector3(160, 2.5, 164)],
		["lane_south", Vector3(174, 0, 246), Vector3(160, 2.5, 266)],
		["quay", Vector3(204.4, 0, 219), Vector3(198, 2.5, 248)],
		["far_bank", Vector3(230, 0, 212), Vector3(196, 5, 212)],
		["canyon_gap", Vector3(92, 0, 210), Vector3(50, -4, 250)],
		["canyon_rim", Vector3(80, 0, 300), Vector3(40, -6, 220)],
		["canyon_floor", Vector3(48, 0.2, 262), Vector3(38, -4, 190)],
		["lane_east_bridge", Vector3(196, 0, 220), Vector3(214, 3, 212)],
		["mill", Vector3(184, 0, 266), Vector3(198, 3, 278)],
		["river_down", Vector3(206, 0, 250), Vector3(170, 0, 400)],
		["lake_falls", Vector3(156, 0, 150), Vector3(140, 10, 70)],
		["frostpeak", Vector3(120, 0, 160), Vector3(64, 40, 46)],
		["goldmeadow", Vector3(150, 0, 322), Vector3(116, 0, 372)],
		["pinewood_edge", Vector3(222, 0, 230), Vector3(262, 14, 210)],
		["haven", Vector3(232, 0, 208), Vector3(244, 6, 196)],
		["east_ridge_view", Vector3(266, 0, 250), Vector3(120, 0, 214)],
		# close looks: the canyon's village-side rim, the river's low end, the north edge
		["rim_along", Vector3(86, 4, 330), Vector3(70, 0, 260)],
		["rim_from_canyon", Vector3(48, 6, 300), Vector3(76, 6, 300)],
		["rim_top_down", Vector3(72, 45, 301), Vector3(72, 0, 300)],
		["rim_gap", Vector3(100, 3, 230), Vector3(62, 0, 200)],
		["river_end", Vector3(170, 4, 360), Vector3(190, 0, 395)],
		["pass_road_south", Vector3(150, 3, 360), Vector3(182, 6, 446)],
		["north_end", Vector3(150, 2, 120), Vector3(150, 20, 0)],
		["green_benches", Vector3(130, 0, 222), Vector3(146, 3, 210)],
		["baker_garden", Vector3(110, 1, 200), Vector3(118, 3, 190)],
		["barn_ricks", Vector3(120, 2, 290), Vector3(115, 3, 268)],
		["haven_ruin", Vector3(236, 2, 210), Vector3(246, 6, 194)],
		# the open questions (plans/valley.md, 2026-12-19): each bench's view, two marked seams from
		# the canyon floor (they wait for their crystals), the groves from above
		["bench_lookout", Vector3(261, 0, 196), Vector3(140, 0, 214)],
		["bench_rim", Vector3(64, 0.4, 352), Vector3(36, -5, 330)],
		["bench_tarn", Vector3(113, 0, 56), Vector3(182, 0, 446)],
		["seam_coal", Vector3(46, -3.2, 252), Vector3(68, 0, 252)],
		["seam_gold", Vector3(34, -3.2, 124), Vector3(34, 0, 100)],
		["groves_air", Vector3(150, 90, 470), Vector3(160, 0, 250)],
		# water and paths (plans/world-flow.md): the lake bed (from a metre over it), the shore path, the
		# river's bends, the gorge from the pass road, the lookout path, the snowmelt, a pine close to
		["wf_lake_bed", Vector3(160, 0.2, 84), Vector3(180, 0, 96)],
		["wf_lake_bed2", Vector3(178, 0.6, 104), Vector3(166, 0, 88)],
		["wf_lake_shore", Vector3(211, 0, 101), Vector3(171, 6, 94)],
		["wf_river", Vector3(214, 6, 250), Vector3(192, 0, 330)],
		["wf_gorge", Vector3(200, 14, 420), Vector3(206, 0, 455)],
		["wf_lookout_path", Vector3(238, 0, 167), Vector3(246, 0, 134)],
		["wf_snowmelt", Vector3(118, 0, 62), Vector3(80, 0, 46)],
		["wf_brook_mouth", Vector3(206, 2, 220), Vector3(226, 0, 228)],
		["wf_pines", Vector3(226, 0, 196), Vector3(246, 6, 190)],
		["wf_hut", Vector3(60, -5.5, 118), Vector3(52, -4.6, 126)],
		# motion and atmosphere (plans/motion.md): each waits for its things to fill the air; m_gust
		# starts a gust coming over you first
		["m_leaves", Vector3(217, 0, 121), Vector3(211, 3.5, 112)],
		["m_pollen", Vector3(104, 0.4, 262), Vector3(140, 1.5, 236)],
		["m_snow", Vector3(116, 0, 60), Vector3(88, 22, 40)],
		["m_falls", Vector3(156, 0, 140), Vector3(138, 8, 70)],
		["m_flecks", Vector3(198, 2.5, 248), Vector3(206, 0, 258)],
		["m_gust", Vector3(104, 1.2, 262), Vector3(132, 1, 292)],
	]
	if "--survey" in OS.get_cmdline_user_args():  # (the whole valley, a look down from 22 m every 40 m: s_<x>_<z>)
		views = []
		for z in range(20, 460, 40):
			for x in range(20, 300, 40):
				views.append(["s_%03d_%03d" % [x, z], Vector3(x, 22, z + 30), Vector3(x, 0, z)])
		fps = false
	for a in OS.get_cmdline_user_args():  # (`--at=x,y,z,lx,ly,lz;...`: views of your own, saved as at_0, at_1...)
		if a.begins_with("--at="):
			views = []
			fps = false
			for spot in a.trim_prefix("--at=").split(";"):
				var n := spot.split_floats(",")
				views.append(["at_%d" % views.size(), Vector3(n[0], n[1], n[2]), Vector3(n[3], n[4], n[5])])
	if only != "":
		views = views.filter(func(v: Array) -> bool: return v[0] in only.split(","))
	if views.any(func(v: Array) -> bool: return v[0] == "wf_hut"):  # (it's a project: built for its picture)
		root.get_node("Projects").call("set_done", &"canyon_hut", true)
	for v in views:
		_view(v[1], v[2])
		if v[0] == "m_gust":
			root.get_node("Wind").call("gust_now", 26.0)
		player.set("swimming", String(v[0]).begins_with("wf_lake_bed"))  # (the haze of the water, as when diving)
		# (a seam's crystals grow once its ground loads; the motion views fill the air first)
		await _wait(6.0 if String(v[0]).begins_with("seam") else 1.9 if v[0] == "m_gust" else 8.0 if String(v[0]).begins_with("m_") else 6.0 if v[0] in ["wf_hut", "canyon_floor"] else 1.5)
		await _shot(v[0])
		if frames > 1 and String(v[0]).begins_with("m_"):  # (a clip: frames a twelfth of a second apart)
			for k in frames:
				await create_timer(1.0 / 12.0).timeout
				await _shot("%s_%03d" % [v[0], k], true)
	for a in OS.get_cmdline_user_args():  # (`--then=3`: the same views again, bettered to that tier: <view>_3)
		if a.begins_with("--then="):
			await _better(int(a.trim_prefix("--then=")))
			for v in views:
				_view(v[1], v[2])
				await _wait(1.5)
				await _shot("%s_%s" % [v[0], a.trim_prefix("--then=")])
	if fps:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
		var spots := [["green", Vector3(158, 0, 229), Vector3(182, 4, 204)],
				["village_air", Vector3(176, 62, 300), Vector3(168, 0, 212)],
				["pass", Vector3(182, 0, 452), Vector3(150, 0, 214)],
				["canyon_rim", Vector3(80, 0, 300), Vector3(40, -6, 220)],
				["pinewood_edge", Vector3(222, 0, 230), Vector3(262, 14, 210)],
				["lake_falls", Vector3(156, 0, 150), Vector3(140, 10, 70)],
				["east_ridge_view", Vector3(266, 0, 250), Vector3(120, 0, 214)],
				["lake_bed", Vector3(160, 0.2, 84), Vector3(180, 0, 96)]]  # (under water, among the weeds)
		if String(load("res://scripts/maps.gd").call("current")) == "hearthvale":  # (to compare: tools/world_shots.gd's spots)
			spots = [["hv_green", Vector3(214, 0, 360), Vector3(214, 1.5, 330)],
					["hv_quarry_rim", Vector3(24, 0, 274), Vector3(214, 0, 338)],
					["hv_pinewood", Vector3(142, 0, 102), Vector3(162, 0, 78.5)],
					["hv_rim_east", Vector3(416, 0, 338), Vector3(214, 0, 338)]]
		for v in spots:
			_view(v[1], v[2])
			player.set("swimming", v[0] == "lake_bed")
			await _wait(2.0)
			await _time(v[0])
	quit()


func _better(tier: int) -> void:
	for b in get_nodes_in_group("building"):
		root.get_node("Village").call("set_tier", b.get("def").get("id"), tier)
	for p in root.get_node("Projects").call("all"):
		root.get_node("Projects").call("set_done", p["id"], true)
	if tier >= 3:  # (paved: the market place and the lanes)
		for id in [&"market", &"lanes", &"lane_west", &"lane_north", &"lane_south", &"lane_east", &"mill_path"]:
			root.get_node("Roads").call("set_level", id, 2)
	await _wait(4.0)


func _view(at: Vector3, look: Vector3) -> void:
	var eye := at + OFF
	eye.y = at.y if at.y < 0.0 else _h(eye) + at.y
	var to := look + OFF
	if look.y == 0.0:
		to.y = _h(to) + 1.0
	player.global_position = eye
	var d := to - eye
	player.rotation.y = atan2(-d.x, -d.z)
	var pitch := atan2(to.y - (eye.y + 1.6), Vector2(d.x, d.z).length())
	player.set("_pitch", pitch)
	(player.get("head") as Node3D).rotation.x = pitch
	player.call("reset_physics_interpolation")


func _h(p: Vector3) -> float:
	var h: float = terrain.get("data").call("get_height", p)
	return 0.0 if is_nan(h) else h


func _shot(name: String, quiet := false) -> void:
	var hidden: Array[CanvasLayer] = []
	for layer in root.find_children("*", "CanvasLayer", true, false):
		if layer.visible:
			layer.visible = false
			hidden.append(layer)
	await process_frame
	await process_frame
	root.get_texture().get_image().save_jpg("%s/%s.jpg" % [out, name], 0.85)
	if not quiet:
		print("SHOT ", name)
	for layer in hidden:
		layer.visible = true


func _time(name: String) -> void:
	var times := PackedFloat32Array()
	var last := Time.get_ticks_usec()
	var end := last + 5_000_000
	var draws := 0.0
	var prims := 0.0
	var cpu := 0.0
	var gpu := 0.0
	var proc := 0.0
	var phys := 0.0
	var vp := root.get_viewport_rid()
	while Time.get_ticks_usec() < end:
		await process_frame
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
		draws = maxf(draws, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		prims = maxf(prims, Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var total := 0.0
	for t in times:
		total += t
	var sorted := times.duplicate()
	sorted.sort()
	var worst := sorted.slice(int(sorted.size() * 0.99))
	var low := 0.0
	for t in worst:
		low += t / worst.size()
	var n := float(times.size())
	print("FPS %-16s avg %5.1f fps (%.2f ms), slowest 1%% %.1f ms (%.0f fps), worst %.1f ms, %d draw calls, %.1fM triangles" % [
		name, 1000.0 * n / total, total / n, low, 1000.0 / low, sorted[sorted.size() - 1], draws, prims / 1e6])
	print("    render cpu %.1f ms, gpu %.1f ms, process %.1f ms, physics %.1f ms" % [cpu / n, gpu / n, proc / n, phys / n])


func _wait(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await process_frame
