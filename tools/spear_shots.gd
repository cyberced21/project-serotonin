extends SceneTree
## Stills of spearfishing in the playground's pond (plans/spear.md), and what the fish shadows cost.
## Needs a window (ask first: the user may be gaming):
##   godot --path . --screen 1 --audio-driver Dummy --resolution 1280x720 -s res://tools/spear_shots.gd -- --save-root=user://tmp_spear_shots --out=<folder>
## (Untyped on purpose: an -s script can't name the game's classes that use autoloads.)

const SCENE := "res://scenes/playground/playground.tscn"
const CENTER := Vector2(26, 38)
const SURFACE := -0.5
const DRAW := 2
const FLY := 5
const STUCK := 6
const CAUGHT := 8
const LIFT := 10

var player
var spear
var out := "user://spear_shots"


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	_run.call_deferred()
	create_timer(80.0, true, false, true).timeout.connect(quit)  # (never left open)


func _run() -> void:
	AudioServer.set_bus_mute(0, true)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	change_scene_to_file(SCENE)
	while current_scene == null or not current_scene.has_node("Player"):
		await process_frame
	await process_frame
	player = current_scene.get_node("Player")
	spear = player.get_node("SpearFishing")
	while player.process_mode == Node.PROCESS_MODE_DISABLED:
		await process_frame
	root.get_node("DayNight").set("time", 0.4)
	root.get_node("Skills").call("set_level", &"fishing", 60)  # (none dodges)
	var bank := Vector3(CENTER.x + 8.9, 0, CENTER.y)
	await _stand(bank)
	for s in get_nodes_in_group("fish_school"):  # (they hold still for the pictures)
		s.set_physics_process(false)
	var fish = _nearest(bank)
	fish.global_position = Vector3(bank.x - 2.3, SURFACE - 0.4, bank.z)
	await _shot("0_glint", fish)
	fish.global_position = Vector3(bank.x - 4.5, SURFACE - 0.35, bank.z + 0.3)
	fish.rotation.y = 0.4
	await _shot("1_near", null)
	await _cost()
	Input.action_press("gather")
	for i in 240:
		_look(fish.global_position)
		await physics_frame
		if spear.get("state") == DRAW and spear.get("_drawn") >= 1.0 and spear.get("fish_target") != null:
			break
	await _shot("2_drawn_glint", fish)
	Input.action_release("gather")
	await _frames(7)
	await _shot("3_flight", null)
	for i in 120:
		if spear.get("state") != FLY:
			break
		await physics_frame
	await _shot("4_caught_or_stuck", null)
	Input.action_press("gather")
	await _frames(40)
	await _shot("5_hauling", null)
	for i in 300:
		if spear.get("state") == LIFT:
			break
		await physics_frame
	await _frames(12)
	await _shot("6_held_up", null)
	Input.action_release("gather")
	while player.get("_swinging"):
		await physics_frame
	await _stand(Vector3(CENTER.x - 5.7, 0, CENTER.y))
	fish = _nearest(player.global_position)
	fish.global_position = Vector3(CENTER.x - 4.0, SURFACE - 0.3, CENTER.y)
	await _shot("7_wading", fish)
	player.call("teleport", Vector3(CENTER.x, SURFACE - 2.2, CENTER.y), fish.global_position)
	await _frames(20)
	await _shot("8_diving", fish)
	quit()


## Milliseconds a frame with the fish shadows and without.
func _cost() -> void:
	var shadows
	for c in spear.get_children():
		if c.get_script() and c.get_script().resource_path.ends_with("fish_shadows.gd"):
			shadows = c
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var rid := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var ms := {true: 0.0, false: 0.0}
	for round in 6:
		for on: bool in [true, false]:
			shadows.visible = on
			await _frames(20)
			var sum := 0.0
			for i in 90:
				await process_frame
				sum += RenderingServer.viewport_get_measured_render_time_gpu(rid)
			ms[on] += sum / 90.0 / 6.0
	shadows.visible = true
	print("fish shadows: %.2f ms a frame with, %.2f without (graphics card)" % [ms[true], ms[false]])


func _shot(name_: String, fish) -> void:
	if fish != null:
		for i in 20:
			_look(fish.global_position)
			await physics_frame
	await RenderingServer.frame_post_draw
	var path := out.path_join(name_ + ".png")
	root.get_texture().get_image().save_png(path)
	print("shot ", path)


func _look(at: Vector3) -> void:
	var d: Vector3 = at - player.camera.global_position
	player.rotation.y = atan2(-d.x, -d.z)
	player.set("_pitch", atan2(d.y, Vector2(d.x, d.z).length()))


func _nearest(from: Vector3):
	var best = null
	for s in get_nodes_in_group("fish_school"):
		for f in s.fish:
			if f.call("tool_can_take", &"spear") and (best == null or f.global_position.distance_to(from) < best.global_position.distance_to(from)):
				best = f
	return best


func _stand(at: Vector3) -> void:
	var pg = current_scene.get_node("Playground")
	at.y = float(pg.call("height", at.x, at.z)) + 0.3
	for i in 900:
		player.global_position = at
		player.velocity = Vector3.ZERO
		await physics_frame
		if pg.call("ground_ready", at):
			break
	await _frames(40)


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
