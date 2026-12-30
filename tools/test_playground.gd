extends SceneTree
## Checks the playground (plans/fundamentals.md): it loads quickly and lets you go on the ground at
## the start; every tool is at its best tier; the trees, rocks, steps, platforms and posts are there;
## the block digs; falling off the map puts you back; and starting over (F5) brings the block back
## whole, since nothing is kept. Then Esc pauses, and Quit to Menu goes back to the main menu with
## none of the playground's tools or grapple left on you.
##   godot --headless --path . -s res://tools/test_playground.gd -- --save-root=user://tmp
## (No game class names: an -s script compiles before the autoloads exist.)

const SCENE := "res://scenes/playground/playground.tscn"

var _fails := 0
var player: CharacterBody3D
var pg: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	await _load_scene()
	var ms := Time.get_ticks_msec() - t0
	_check(player.process_mode != Node.PROCESS_MODE_DISABLED, "the player is let go onto the ground")
	_check(ms < 15000, "it loads in %.1f s (under 15)" % (ms / 1000.0))
	await _settle(60)
	_check(absf(player.global_position.y) < 0.8 and player.global_position.distance_to(Vector3(-30, 0, -9)) < 2.0,
		"standing at the start (%s)" % player.global_position)

	var tools := root.get_node("Tools")
	var best := true
	for t: StringName in tools.get("LADDER"):
		best = best and int(tools.call("tier", t)) == int(tools.call("max_tier", t))
	_check(best, "every tool is at its best tier")

	var course: Node3D = pg.get("course")
	var nodes := 0
	var boxes := 0
	for c in course.get_children():
		if c.has_method("hit"):
			nodes += 1
		elif c is StaticBody3D and c.get_child_count() == 2:
			boxes += 1
	_check(nodes == 9 + 16 + 12, "4 trees and 5 rocks, 16 in the gathering skill yard and 12 in the V cut's grove (%d)" % nodes)
	_check(boxes == 6 + 6 + 5 + 1, "6 steps, 6 platforms, 5 posts and a beam (%d boxes)" % boxes)

	# dig the block's west face (x 12 m), from in front of it
	await _hold_till_ground(Vector3(9.0, 0.2, -16.0))
	await _settle(30)
	var from := Vector3(9.0, 1.6, -16.0)
	var hit := _ray(from, Vector3(1, 0, 0), 5.0)
	var tw := Time.get_ticks_msec()
	while hit.is_empty() and Time.get_ticks_msec() - tw < 10000:  # (its collision is meshed last)
		await physics_frame
		hit = _ray(from, Vector3(1, 0, 0), 5.0)
	_check(not hit.is_empty() and hit["collider"].has_meta("voxel_rock"), "the block's face is in front")
	var spot := Vector3.INF
	if not hit.is_empty():
		spot = hit["position"] - (hit["normal"] as Vector3) * 0.25
		_check(pg.call("dig", _info(hit, from)), "the pick digs the block")
		await _settle(3)
		_check(pg.call("material_at", spot) == -1, "and leaves a hole")

	# fall off the map: put back at the start
	player.global_position = Vector3(0, -30, 0)
	await _settle(5)
	_check(player.global_position.distance_to(Vector3(-30, 1.2, -9)) < 3.0, "falling off the map puts you back")

	# start over: the block is whole again
	reload_current_scene()
	await process_frame
	await process_frame
	await _wait_ready()
	await _settle(30)
	if spot != Vector3.INF:
		await _hold_till_ground(Vector3(9.0, 0.2, -16.0))
		await _settle(30)
		_check(pg.call("material_at", spot) >= 0, "starting over brings the block back whole")
	await _leave()
	_finish()


## Esc: the pause menu, Esc again: back to play; Esc and Quit to Menu: the main menu.
func _leave() -> void:
	var pause := root.get_node("PauseMenu")
	var worlds := root.get_node("Worlds")
	var tools := root.get_node("Tools")
	await _esc()
	_check(pause.call("is_open") and paused, "Esc pauses the playground")
	await _esc()
	_check(not pause.call("is_open") and not paused, "Esc again resumes")
	await _esc()
	var quit_button: Button = pause.get("_quit_button")
	_check(quit_button.text == "Quit to Menu", "the button doesn't promise a save (%s)" % quit_button.text)
	quit_button.pressed.emit()
	for i in 10:
		await process_frame
	_check(current_scene != null and current_scene.scene_file_path == "res://scenes/menu/main_menu.tscn", "Quit to Menu goes to the main menu")
	_check(not paused and not pause.call("is_open"), "unpaused, the pause menu closed")
	_check(not worlds.call("playing"), "nothing is being played")
	_check(root.get_node("SaveGame").get("path") == "", "the playground's save file is let go")
	var plain := true
	for t: StringName in tools.get("LADDER"):
		plain = plain and int(tools.call("tier", t)) < int(tools.call("max_tier", t))
	_check(plain, "the best tools stay behind")
	_check(not load("res://scripts/grapple.gd").get("enabled"), "so does the grappling hook")
	await _esc()
	_check(not pause.call("is_open"), "Esc does nothing on the main menu")


func _esc() -> void:
	for down in [true, false]:
		var e := InputEventAction.new()
		e.action = &"ui_cancel"
		e.pressed = down
		Input.parse_input_event(e)
		await process_frame
		await process_frame


func _load_scene() -> void:
	change_scene_to_file(SCENE)
	await process_frame
	await process_frame
	await _wait_ready()


func _wait_ready() -> void:
	pg = current_scene.get_node("Playground")
	player = current_scene.get_node("Player")
	var t0 := Time.get_ticks_msec()
	while player.process_mode == Node.PROCESS_MODE_DISABLED and Time.get_ticks_msec() - t0 < 30000:
		await physics_frame
	print("ground ready after %d ms" % (Time.get_ticks_msec() - t0))


## Keeps the player at `at` till the voxel ground round it has loaded (the runner's fixed-fps
## pacing runs frames faster than the voxel threads mesh).
func _hold_till_ground(at: Vector3) -> void:
	var t0 := Time.get_ticks_msec()
	while not pg.call("ground_ready", at) and Time.get_ticks_msec() - t0 < 15000:
		player.global_position = at
		player.velocity = Vector3.ZERO
		await physics_frame


func _info(hit: Dictionary, from: Vector3) -> RefCounted:
	return load("res://scripts/hit_info.gd").new(hit["position"], hit["normal"], hit["collider"], from)


func _ray(from: Vector3, dir: Vector3, length: float) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * length, 1)
	q.exclude = [player.get_rid()]
	return player.get_world_3d().direct_space_state.intersect_ray(q)


func _settle(frames: int) -> void:
	for i in frames:
		await physics_frame


func _check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		_fails += 1


func _finish() -> void:
	print("%d failed" % _fails if _fails else "all passed")
	quit(1 if _fails else 0)
