extends SceneTree
## Stills of Goldmeadow's wood and farm (plans/goldmeadow-farm.md) on a fresh world: the wood from
## the road with Rosa's basket, then a clearing opened in it, a bed tilled and sown with every crop
## at every stage (some watered), seen wide, close, and with the hoe in hand.
##   godot --path . --audio-driver Dummy --screen 1 --resolution 1280x720 -s res://tools/farm_shots.gd -- --save-root=user://farm_shots [--out=C:/some/folder]
## Saves <view>.jpg to docs/images/farm/ (or --out). With --looks, only the bed and the tools again in
## every look for the pick page: grain_<look>, soil_<look>, <tool>_<look>.

var player: CharacterBody3D
var terrain: Terrain3D
var wood: Node3D
var plots: Node
var out := "res://docs/images/farm"
var looks := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		looks = looks or arg == "--looks"
	for autoload in ["GraphicsSettings", "Settings"]:
		root.get_node(autoload).set("persist", false)  # never write the player's settings.cfg
	root.get_node("Worlds").call("play_fresh")
	await process_frame
	while get_first_node_in_group("player") == null or get_first_node_in_group("farm_wood") == null \
			or not get_first_node_in_group("farm_wood").get("done"):
		await process_frame
	await _wait(2.0)
	player = get_first_node_in_group("player") as CharacterBody3D
	terrain = get_first_node_in_group("terrain") as Terrain3D
	wood = get_first_node_in_group("farm_wood") as Node3D
	plots = wood.get("plots")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	player.set_physics_process(false)
	var dn := root.get_node("DayNight")
	dn.set("time", 0.42)
	dn.set("frozen", true)

	var kit := get_first_node_in_group("farm_kit") as Node3D
	var mid := Vector2.ZERO
	var zone: PackedVector2Array = wood.get("zone")
	for q in zone:
		mid += q / zone.size()
	var k2 := Vector2(kit.global_position.x, kit.global_position.z)
	var away := (k2 - mid).normalized()
	# 1. the wood from the road, the basket in front
	if not looks:
		await _road_shots(kit, k2, away, mid)
	await _bed(kit, mid)


func _road_shots(kit: Node3D, k2: Vector2, away: Vector2, mid: Vector2) -> void:
	_view(Vector3(k2.x + away.x * 9.0, 1.7, k2.y + away.y * 9.0), Vector3(mid.x, 3.0, mid.y))
	await _wait(3.0)
	await _shot("wood_from_road", false)
	_view(Vector3(k2.x + away.x * 2.2, 1.5, k2.y + away.y * 2.2), Vector3(kit.global_position.x, 0.25, kit.global_position.z))
	await _wait(1.5)
	await _shot("rosas_basket", false)


func _bed(kit: Node3D, mid: Vector2) -> void:
	# 2. a clearing near the wood's middle, a bed in it
	var c3 := Vector3(mid.x, 0, mid.y)
	wood.call("clear_around", c3, 13.0)
	kit.call("interact")
	var inv := root.get_node("Inventory")
	for crop in [&"wheat_seed", &"carrot_seed", &"barley_seed", &"seed_potato"]:
		inv.call("add", crop, 40)
	var crops: Array[StringName] = [&"wheat", &"carrot", &"barley", &"potato"]
	var cells: Array = []
	for z in range(-3, 3):
		for x in range(-4, 4):
			var c := Vector2i(floori(mid.x) + x, floori(mid.y) + z)
			if plots.call("till", c):
				cells.append(c)
	var data: Dictionary = plots.get("_plots")
	for c: Vector2i in cells:
		var row := c.y - floori(mid.y) + 3  # 0..5
		var col := c.x - floori(mid.x) + 4  # 0..7
		if col == 7:
			continue  # (a column just tilled, nothing in it)
		var crop := crops[col / 2]
		plots.call("plant", c, crop)
		var days: float = load("res://scripts/farm_plots.gd").CROPS[crop]["days"]
		data[c]["grown"] = days * [0.05, 0.4, 0.75, 1.0, 1.0, 0.4][row]
		data[c]["wet"] = row % 2 == 0
	plots.set("_dirty", true)
	await _wait(2.0)
	var bed := Vector3(mid.x, 0, mid.y)
	if looks:
		await _look_shots(bed, mid)
		quit()
		return
	_view(bed + Vector3(-5, 3.0, 4.5), bed)
	await _wait(2.0)
	await _shot("farm_wide", false)
	_view(bed + Vector3(-2.4, 1.0, 2.6), bed + Vector3(0, 0.2, 0))
	await _wait(1.5)
	await _shot("farm_close", false)
	# 3. the hoe in hand over the open column
	player.call("equip_now", &"hoe")
	var open := Vector3(floori(mid.x) + 3.5, 0, floori(mid.y) + 0.5)
	_view(open + Vector3(-1.8, 1.6, 0.4), open)
	player.set_physics_process(true)
	await _wait(1.5)
	player.set_physics_process(false)
	await _shot("hoe_in_hand", true)
	quit()


func _view(at: Vector3, look: Vector3) -> void:
	at.y = _h(at) + maxf(at.y, 0.0)
	player.global_position = at
	var d := look - at
	player.rotation.y = atan2(-d.x, -d.z)
	var target_y := _h(look) + look.y
	var pitch := atan2(target_y - (at.y + 1.6), Vector2(d.x, d.z).length())
	player.set("_pitch", pitch)
	(player.get("head") as Node3D).rotation.x = pitch
	player.call("reset_physics_interpolation")


func _h(p: Vector3) -> float:
	var h: float = terrain.data.get_height(p)
	return 0.0 if is_nan(h) else h


## Saves the frame; the HUD and the tool in hand hidden unless `hands`.
func _shot(name: String, hands: bool) -> void:
	var hidden: Array[CanvasLayer] = []
	for layer in root.find_children("*", "CanvasLayer", true, false):
		if layer.visible and not hands:
			layer.visible = false
			hidden.append(layer)
	await process_frame
	await process_frame
	await process_frame
	root.get_texture().get_image().save_jpg("%s/%s.jpg" % [out, name], 0.92)
	print("SHOT ", name)
	for layer in hidden:
		layer.visible = true


func _wait(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await process_frame


## The bed close in each grain look and each soil, then hoe and can in each tool look.
func _look_shots(bed: Vector3, mid: Vector2) -> void:
	var fp: GDScript = load("res://scripts/farm_plots.gd")
	var pf: GDScript = load("res://scripts/player_farming.gd")
	_view(bed + Vector3(-2.4, 1.0, 2.6), bed + Vector3(0, 0.2, 0))
	for g in ["blades", "chunky"]:
		fp.looks["grain"] = g
		plots.call("relook")
		await _wait(1.5)
		await _shot("grain_" + g, false)
	fp.looks["grain"] = "blades"
	plots.call("relook")
	_view(bed + Vector3(-4, 2.2, 3.5), bed)
	for soil in ["plain", "rich", "warm"]:
		fp.looks["soil"] = soil
		plots.call("relook")
		await _wait(1.5)
		await _shot("soil_" + soil, false)
	fp.looks["soil"] = "plain"
	plots.call("relook")
	var open := Vector3(floori(mid.x) + 3.5, 0, floori(mid.y) + 0.5)
	var tools := root.get_node("Tools")
	for look in ["plain", "rustic"]:
		pf.tool_look = look
		for which: StringName in [&"hoe", &"can"]:
			tools.emit_signal("changed", which, 0)  # the models made again
			player.call("equip_now", which)
			var at := open
			if which == &"can":  # a dry sprouting carrot square, so the can is what's in hand
				plots.set("can_water", 20)
				at = Vector3(floori(mid.x) - 1.5, 0, floori(mid.y) + 2.5)
			_view(at + Vector3(-1.8, 1.6, 0.4), at)
			player.set_physics_process(true)
			await _wait(1.2)
			player.set_physics_process(false)
			await _shot("%s_%s" % [which, look], true)
