extends SceneTree
## Hunts for glare while moving: sprints the camera through the valley and along its water, looking
## around, on the High preset, and keeps a small copy of every second frame. The path is the same
## every run, so a run with one effect off (--gs=, --look=, --env=) can be subtracted from it frame
## by frame, which leaves just what that effect adds (tools/glare_compare.py).
##   godot --path . --audio-driver Dummy --screen 1 --resolution 1280x720 --fixed-fps 60 -s res://tools/glare_probe.gd -- --map=valley --save-root=user://glare --out=C:/dir/high
##   ... --out=C:/dir/no_gi --gs=gi:false
## --out: a folder (absolute); gets <leg>.rgb (320x180 RGB8 frames, one after another) and a full
## picture every --every frames. --only=river_golden,lake_noon: just those legs.
## --look=prop:value: on the SkyLook. --env=prop:value: on the Environment, set every frame.
## (No game class names: an -s script compiles before the autoloads exist.)

const OFF := Vector3(-86.0, 0.0, -210.0)  # (tools/valley/make_layout.py: world = local + OFF)
const SPEED := 8.0  # m/s
const EYE := 0.1
const SAMPLE := Vector2i(320, 180)
const SECONDS := 3.5

# [name, time of day, from (local x, z), towards, looking (yaw offset swing, radians)]
const LEGS := [
	["river_golden", 0.8, Vector2(217, 236), Vector2(217, 190), 1.8],
	["river_noon", 0.5, Vector2(217, 236), Vector2(217, 190), 1.2],
	["lake_golden", 0.8, Vector2(148, 121), Vector2(176, 131), 1.8],
	["lake_noon", 0.45, Vector2(148, 121), Vector2(176, 131), 1.8],
	["lake_morning", 0.2, Vector2(148, 121), Vector2(176, 131), 1.8],
	["meadow_morning", 0.22, Vector2(140, 330), Vector2(140, 290), 1.6],
	["pinewood_noon", 0.5, Vector2(262, 270), Vector2(286, 246), 1.6],
	["farm_golden", 0.8, Vector2(150, 322), Vector2(116, 372), 1.6],
	["road_morning", 0.2, Vector2(150, 200), Vector2(156, 140), 1.6],
	["village_noon", 0.5, Vector2(150, 240), Vector2(140, 200), 1.6],
]

var out := ""
var only: PackedStringArray = []
var every := 30
var gs_set := ""
var look_set := ""
var env_set := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--only="):
			only = a.trim_prefix("--only=").split(",")
		elif a.begins_with("--every="):
			every = int(a.trim_prefix("--every="))
		elif a.begins_with("--gs="):
			gs_set = a.trim_prefix("--gs=")
		elif a.begins_with("--look="):
			look_set = a.trim_prefix("--look=")
		elif a.begins_with("--env="):
			env_set = a.trim_prefix("--env=")
	_run.call_deferred()


func _run() -> void:
	for autoload in ["GraphicsSettings", "Settings"]:
		root.get_node(autoload).set("persist", false)  # never write the player's settings.cfg
	root.get_node("GraphicsSettings").call("apply_preset", &"high")
	for kv in _pairs(gs_set):
		root.get_node("GraphicsSettings").call("set_value", StringName(kv[0]), kv[1])
	var look: Resource = load("res://scripts/sky_look.gd").call("active")
	for kv in _pairs(look_set):
		look.set(kv[0], kv[1])
	root.get_node("Worlds").call("play_fresh")
	await process_frame
	while get_first_node_in_group("player") == null:
		await process_frame
	var player := get_first_node_in_group("player") as CharacterBody3D
	var t0 := Time.get_ticks_msec()
	while player.process_mode == Node.PROCESS_MODE_DISABLED and Time.get_ticks_msec() - t0 < 90000:
		await process_frame
	for i in 120:
		await process_frame
	player.set_physics_process(false)
	for layer in root.find_children("*", "CanvasLayer", true, false):
		layer.visible = false
	var terrain := get_first_node_in_group("terrain")
	var day_night := root.get_node("DayNight")
	day_night.set("frozen", true)
	DirAccess.make_dir_recursive_absolute(out)
	for leg: Array in LEGS:
		if not only.is_empty() and not only.has(leg[0]):
			continue
		day_night.set("time", leg[1])
		var from: Vector2 = leg[2]
		var to: Vector2 = from + (leg[3] - from).normalized() * SPEED * SECONDS
		var frames := int(SECONDS * 60.0)
		var ahead := atan2(-(to - from).x, -(to - from).y)
		var file := FileAccess.open("%s/%s.rgb" % [out, leg[0]], FileAccess.WRITE)
		for f in range(-45, frames):  # (45 frames standing at the start, for it to settle)
			var k := maxf(float(f) / frames, 0.0)
			var at := from.lerp(to, k)
			var p := Vector3(at.x, 0.0, at.y) + OFF
			var h: float = terrain.get("data").call("get_height", p)
			p.y = (0.0 if is_nan(h) else maxf(h, -1.0)) + EYE
			player.global_position = p
			player.rotation.y = ahead + sin(k * TAU * 1.5) * leg[4]
			var pitch := sin(k * TAU * 2.5) * 0.15
			player.set("_pitch", pitch)
			(player.get("head") as Node3D).rotation.x = pitch
			player.call("reset_physics_interpolation")
			if f == -45:
				root.get_node("Biome").call("settle", player.global_position)
			var env: Environment = root.find_world_3d().environment
			for kv in _pairs(env_set):
				env.set(kv[0], kv[1])
			await RenderingServer.frame_post_draw
			if f < 0 or f % 2 == 1:
				continue
			var full := root.get_texture().get_image()
			if f % every == 0:
				full.save_jpg("%s/%s_%04d.jpg" % [out, leg[0], f], 0.9)
			full.resize(SAMPLE.x, SAMPLE.y, Image.INTERPOLATE_BILINEAR)
			full.convert(Image.FORMAT_RGB8)
			file.store_buffer(full.get_data())
		file.close()
		print("LEG ", leg[0])
	print("glare probe done")
	quit()


## "a:1,b:Color(1,0,0,1)" -> [["a", 1], ["b", Color(1, 0, 0)]] (commas inside brackets kept).
func _pairs(s: String) -> Array:
	var pairs := []
	var depth := 0
	var cur := ""
	for ch in s + ",":
		if ch == "," and depth == 0:
			if cur != "":
				pairs.append([cur.get_slice(":", 0), str_to_var(cur.substr(cur.find(":") + 1))])
			cur = ""
			continue
		depth += 1 if ch == "(" else -1 if ch == ")" else 0
		cur += ch
	return pairs
