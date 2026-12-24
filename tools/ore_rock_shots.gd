extends SceneTree
## Close shots of every ore rock, an ore wall (whole, and dug a little) and the ore pickups, in the
## Playground at noon (plans/canyon-look.md):
##   godot --path . --audio-driver Dummy --screen 1 --resolution 1280x720 -s res://tools/ore_rock_shots.gd -- --save-root=user://ore_rocks --out=<folder>
## (No game class names: an -s script compiles before the autoloads exist.)

const ROCKS := ["stone", "coal", "iron", "gold", "crystal"]
const ITEMS: Array[StringName] = [&"stone", &"coal", &"ore", &"iron", &"gold", &"crystal"]

var out := "user://ore_rock_shots"
var cam: Camera3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.get_slice("=", 1)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	for autoload in ["GraphicsSettings", "Settings"]:
		root.get_node(autoload).set("persist", false)
	change_scene_to_file("res://scenes/playground/playground.tscn")
	await _wait(4.0)
	var day_night := root.get_node("DayNight")
	day_night.set("frozen", true)
	day_night.set("time", 0.42)
	for layer in root.find_children("*", "CanvasLayer", true, false):
		layer.visible = false
	cam = Camera3D.new()
	cam.fov = 48.0
	root.add_child(cam)
	cam.make_current()
	for i in ROCKS.size():  # (the playground's row of every kind)
		var at := Vector3(-20.0 + i * 5.0, 0.6, -44.0)
		await _shot("rock_" + ROCKS[i], at + Vector3(1.2, 1.1, 3.4), at)
	var wall := (load("res://scenes/ore_wall.tscn") as PackedScene).instantiate() as Node3D
	wall.position = Vector3(-34.0, 0.0, 8.0)
	wall.rotation.y = PI
	current_scene.add_child(wall)
	await _wait(1.0)
	var face := wall.position + Vector3(0.0, 1.8, 0.0)
	await _shot("wall", face + Vector3(1.0, 0.3, -4.5), face)
	await _shot("wall_near", face + Vector3(0.9, -0.6, -1.7), face)
	var scene := load("res://scenes/pickup.tscn") as PackedScene
	for i in ITEMS.size():
		var p := scene.instantiate()
		p.set("item", ITEMS[i])
		p.set("freeze", true)
		p.set("position", Vector3(-31.5 + i * 0.5, 1.2, 6.0))
		current_scene.add_child(p)
		p.set_physics_process(false)
	var middle := Vector3(-30.25, 1.2, 6.0)
	await _shot("items", middle + Vector3(0.0, 0.5, 2.3), middle)
	print("ORE ROCK SHOTS done")
	quit()


func _shot(name: String, from: Vector3, at: Vector3) -> void:
	cam.global_position = from
	cam.look_at(at)
	await _wait(0.8)
	root.get_texture().get_image().save_jpg(out.path_join(name + ".jpg"), 0.9)
	print("SHOT ", name)


func _wait(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await process_frame
