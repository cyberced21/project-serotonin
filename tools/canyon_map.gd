extends SceneTree
## A picture of the canyon from straight above: in a fresh world on the map, the canyon generator's
## own heights over the canyon's box, shaded as if lit from the north-west, floor dark and rim light.
## For seeing its walls' line (plans/valley.md, the polish) without a window:
##   godot --headless --path . -s res://tools/canyon_map.gd -- --map=valley --save-root=user://tmp --out=<file.png> [--step=0.5]
## (No game class names: an -s script compiles before the autoloads exist.)

const BASIN := "res://scripts/quarry_basin/quarry_basin.gd"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := ProjectSettings.globalize_path("user://canyon_map.png")
	var step := 0.5
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--step="):
			step = float(a.trim_prefix("--step="))
	root.get_node("Worlds").call("play_fresh")
	await process_frame
	while get_first_node_in_group("player") == null:
		await process_frame
	var basin: Node = null
	for n in root.find_children("*", "Node3D", true, false):
		if n.get_script() and (n.get_script() as Script).resource_path == BASIN:
			basin = n
	var gen: Object = basin.get("_gen") if basin else null
	if gen == null:
		print("canyon_map: no canyon on this map")
		quit(1)
		return
	var shape: GDScript = load("res://scripts/quarry_basin/quarry_basin_shape.gd")
	var lo: Vector2 = shape.get("MIN") - Vector2(8, 8)
	var hi: Vector2 = shape.get("MAX") + Vector2(8, 8)
	var w := int((hi.x - lo.x) / step)
	var h := int((hi.y - lo.y) / step)
	var hs := PackedFloat32Array()
	hs.resize(w * h)
	var top := -INF
	var bottom := INF
	for j in h:
		for i in w:
			var y := float(gen.call("height", lo.x + i * step, lo.y + j * step))
			hs[j * w + i] = y
			if y > -100.0:
				top = maxf(top, y)
				bottom = minf(bottom, y)
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var light := Vector3(-1, 1.4, -1).normalized()
	for j in range(1, h - 1):
		for i in range(1, w - 1):
			var y := hs[j * w + i]
			if y <= -100.0:
				img.set_pixel(i, j, Color(0.2, 0.3, 0.5))
				continue
			var n := Vector3(hs[j * w + i - 1] - hs[j * w + i + 1], 2.0 * step, hs[(j - 1) * w + i] - hs[(j + 1) * w + i]).normalized()
			var shade := clampf(n.dot(light), 0.0, 1.0)
			var k := clampf((y - bottom) / maxf(top - bottom, 0.1), 0.0, 1.0)
			var base := Color(0.45, 0.36, 0.28).lerp(Color(0.86, 0.8, 0.66), k)
			img.set_pixel(i, j, base * (0.35 + 0.75 * shade))
	img.save_png(out)
	print("canyon_map: %d x %d px, %.1f .. %.1f m -> %s" % [w, h, bottom, top, out])
	quit(0)
