extends SceneTree
## Where the time goes when a world comes up, script by script (plans/faster-load.md):
##   godot --headless --path . -s res://tools/load_profile.gd -- --map=valley --save-root=user://load_profile
## "ready" is each script's own _ready (the time between one node's `ready` and the next's); "later" is
## what it put off with call_deferred (a marker queued behind each node's own calls); "tail" is what
## those put off in turn.

var _ready_ms := {}
var _later_ms := {}
var _count := {}
var _last := 0
var _late := 0
var _flushing := false


func _initialize() -> void:
	_run.call_deferred()


func _who(n: Node) -> String:
	# (a plain node counts for the nearest script above it: what built it, usually)
	var own := n
	while n != null and n != root:
		var s := n.get_script() as Script
		if s and s.resource_path != "":
			return s.resource_path.get_file()
		n = n.get_parent()
	return "(%s)" % own.get_class()


func _on_added(n: Node) -> void:
	if not n.is_node_ready():
		n.ready.connect(_on_ready.bind(_who(n)), CONNECT_ONE_SHOT)


func _on_ready(who: String) -> void:
	var now := Time.get_ticks_usec()
	_ready_ms[who] = _ready_ms.get(who, 0) + now - _last
	_count[who] = _count.get(who, 0) + 1
	if not _flushing:
		_mark.call_deferred(who)
	_last = Time.get_ticks_usec()


func _mark(who: String) -> void:
	var now := Time.get_ticks_usec()
	_later_ms[who] = _later_ms.get(who, 0) + now - _late
	_late = Time.get_ticks_usec()


func _table(title: String, of: Dictionary) -> void:
	var total := 0
	for k in of: total += of[k]
	print("PROFILE %s: %d ms" % [title, total / 1000])
	var keys := of.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return of[a] > of[b])
	for k: String in keys.slice(0, 22):
		if of[k] > 20000:
			print("PROFILE   %6d ms  %5d x  %s" % [of[k] / 1000, _count.get(k, 0), k])


func _run() -> void:
	await process_frame
	var worlds := root.get_node("Worlds")
	worlds.call("reset", "classic")
	worlds.set("current", "classic")
	worlds.set("entering", OS.get_cmdline_user_args().has("--spread"))
	root.get_node("SaveGame").call("use_file", worlds.call("save_path", "classic"))
	var t := Time.get_ticks_usec()
	var packed := load("res://scenes/main.tscn") as PackedScene
	var held := load((load("res://scripts/maps.gd") as GDScript).call("path", "scene"))
	print("PROFILE load %d ms" % ((Time.get_ticks_usec() - t) / 1000))
	var main := packed.instantiate()
	node_added.connect(_on_added)
	t = Time.get_ticks_usec()
	_last = t
	root.add_child(main)
	current_scene = main
	print("PROFILE added in %d ms" % ((Time.get_ticks_usec() - t) / 1000))
	_late = Time.get_ticks_usec()
	_flushing = true
	_table("ready", _ready_ms)
	_ready_ms.clear()
	_last = Time.get_ticks_usec()
	var f := Time.get_ticks_usec()
	var drawn := [0]
	RenderingServer.frame_pre_draw.connect(func() -> void: drawn[0] = Time.get_ticks_usec())
	RenderingServer.frame_post_draw.connect(func() -> void:
		var ms: int = (Time.get_ticks_usec() - drawn[0]) / 1000
		if ms > 100: print("PROFILE drawing took %d ms (pipelines made so far: %s)" % [ms, [
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW)]]))
	(func() -> void: _late = Time.get_ticks_usec(); print("PROFILE tail begins")).call_deferred()
	await process_frame
	print("PROFILE first frame %d ms, of which tail %d ms" % [(Time.get_ticks_usec() - f) / 1000, (Time.get_ticks_usec() - _late) / 1000])
	_table("later", _later_ms)
	for i in 200:
		f = Time.get_ticks_usec()
		await process_frame
		if not _ready_ms.is_empty() and Time.get_ticks_usec() - f > 200000: _table("built in frame %d" % i, _ready_ms)
		_ready_ms.clear()
		_last = Time.get_ticks_usec()
		if Time.get_ticks_usec() - f > 60000: print("PROFILE frame %d: %d ms" % [i, (Time.get_ticks_usec() - f) / 1000])
	held = null
	quit()
