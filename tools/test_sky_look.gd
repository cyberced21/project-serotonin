extends SceneTree
## Checks the sky's look loads and the scripts that use it compile (headless):
##   godot --headless --path . -s res://tools/test_sky_look.gd -- --save-root=user://tool_worlds


func _initialize() -> void:
	_run.call_deferred()  # (after the autoloads are in: day_night_sky.gd needs DayNight to compile)


func _run() -> void:
	var fails := 0
	for path in ["res://scripts/sky_look.gd", "res://scripts/day_night_sky.gd", "res://scripts/autoload/debug_menu.gd", "res://scripts/autoload/day_night.gd", "res://scripts/water_body.gd"]:
		var script := load(path) as Script
		if script == null or not script.can_instantiate():
			print("FAIL compile ", path)
			fails += 1
	var look := SkyLook.active()
	var numbers := 0
	var colours := 0
	for prop in look.get_property_list():
		if prop.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and prop.usage & PROPERTY_USAGE_EDITOR:
			if prop.type == TYPE_FLOAT:
				numbers += 1
				if (prop.hint_string as String).split(",").size() < 3:
					print("FAIL no range on ", prop.name)
					fails += 1
			elif prop.type == TYPE_COLOR:
				colours += 1
	print("sky look: %d numbers, %d colours" % [numbers, colours])
	for path in ["res://scripts/path_lamps.gd", "res://scripts/tavern.gd", "res://scripts/autoload/graphics_settings.gd"]:
		var script := load(path) as Script
		if script == null or not script.can_instantiate():
			print("FAIL compile ", path)
			fails += 1
	# global illumination leaves foliage out (plans/lighting-2.md), but not rocks
	var gs: Script = load("res://scripts/autoload/graphics_settings.gd")
	for case in [["res://materials/node_foliage.tres", true], ["res://shaders/grass.gdshader", true],
			["res://shaders/sway_instanced.gdshader", true], ["res://shaders/node_rock.gdshader", false]]:
		var mi := MeshInstance3D.new()
		mi.mesh = BoxMesh.new()
		var res: Resource = load(case[0])
		var mat := res as ShaderMaterial
		if mat == null:
			mat = ShaderMaterial.new()
			mat.shader = res as Shader
		mi.material_override = mat
		var skipped: bool = gs.skip_gi(mi)
		if skipped != case[1] or (mi.gi_mode == GeometryInstance3D.GI_MODE_DISABLED) != case[1]:
			print("FAIL gi skip ", case[0], " -> ", skipped)
			fails += 1
		mi.free()
	# multimesh foliage (the forest stand, grass): the material on the mesh's surface
	var mm := MultiMeshInstance3D.new()
	mm.multimesh = MultiMesh.new()
	var box := BoxMesh.new()
	box.material = load("res://materials/node_foliage.tres")
	mm.multimesh.mesh = box
	if not gs.skip_gi(mm):
		print("FAIL gi skip multimesh")
		fails += 1
	mm.free()
	# GI is on in High only (the user's pick, plans/lighting-2.md)
	var presets: Dictionary = gs.PRESETS
	if not presets[&"high"][&"gi"] or presets[&"medium"][&"gi"] or presets[&"low"][&"gi"]:
		print("FAIL gi presets")
		fails += 1
	var lamp := OmniLight3D.new()
	lamp.set_meta("night_energy", 2.0)
	var sky: Script = load("res://scripts/day_night_sky.gd")
	if not is_equal_approx(sky.lamp_energy(lamp, 0.5), look.lamp_energy):
		print("FAIL lamp energy ", sky.lamp_energy(lamp, 0.5))
		fails += 1
	lamp.free()
	print("PASS" if fails == 0 else "FAILED %d" % fails)
	quit(fails)
