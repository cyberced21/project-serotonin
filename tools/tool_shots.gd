extends SceneTree
## Screenshots of every forged tool at every tier, held in first person (plans/tool-models.md), in
## a fresh Hearthvale on a throwaway save root:
##   godot --path . --audio-driver Dummy --screen 1 --resolution 1280x720 -s res://tools/tool_shots.gd -- --save-root=user://tool_shots
## Saves docs/images/tools/<tool>_<tier>.jpg. (No game class names: an -s script compiles before
## the autoloads exist.)

const OUT := "res://docs/images/tools"

var player: CharacterBody3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for autoload in ["GraphicsSettings", "Settings"]:
		root.get_node(autoload).set("persist", false)  # never write the player's settings.cfg
	root.get_node("Worlds").call("play_fresh")
	await process_frame
	while get_first_node_in_group("player") == null:
		await process_frame
	await _wait(2.5)
	player = get_first_node_in_group("player") as CharacterBody3D
	player.set_physics_process(false)
	var day_night := root.get_node("DayNight")
	day_night.set("frozen", true)
	day_night.set("time", 0.42)
	player.set("_pitch", -0.12)
	(player.get("head") as Node3D).rotation.x = -0.12
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var tools := root.get_node("Tools")
	var ladder: Dictionary = tools.get("LADDER")
	var rodfishing := player.get("rodfishing") as Node
	for tool: StringName in ladder:
		for tier in ladder[tool].size():
			tools.call("set_tier", tool, tier)
			if tool == &"rod":
				rodfishing.call("_load_rod_model")
			await process_frame
			player.call("equip_now", tool)
			await _wait(0.9)
			await _shot("%s_%d" % [tool, tier])
	quit()


## The view with only the tool in hand drawn over it (no HUD, no crosshair).
func _shot(name: String) -> void:
	var hidden: Array[CanvasItem] = []
	var layers: Array[CanvasLayer] = []
	for layer in root.find_children("*", "CanvasLayer", true, false):
		if layer.visible and layer.name != "Viewmodel":
			layer.visible = false
			layers.append(layer)
	var reticle := player.get_node_or_null("Reticle") as CanvasItem
	if reticle and reticle.visible:
		reticle.visible = false
		hidden.append(reticle)
	await process_frame
	await process_frame
	root.get_texture().get_image().save_jpg("%s/%s.jpg" % [OUT, name], 0.88)
	print("SHOT ", name)
	for layer in layers:
		layer.visible = true
	for item in hidden:
		item.visible = true


func _wait(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await process_frame
