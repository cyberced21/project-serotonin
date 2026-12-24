class_name LoadingScreen
extends CanvasLayer
## The screen up while a world loads (Worlds.enter()): a picture of the valley, a tip, a line saying
## what's going on and a bar. Three parts:
##   1. the scenes load on a background thread: the bar moves
##   2. the world is set up on the main thread, in one go that takes some seconds. No frames run, so
##      the screen draws itself now and then from inside it (_on_added), only the bar moving
##   3. the world runs behind the picture until the ground under you is solid, the plants are all in
##      (SceneryScatter spreads them over frames) and the frames have calmed down (the last building work and the shaders being made happen out of sight)
## Then it fades. It takes every key and click until then.

const PICTURES := ["windmill", "canyon", "lake", "birches", "clock_tower"]
const TIPS := [
	"Press M for the map. The wheel zooms, and Space finds you again.",
	"Press L to light your lantern. Hold F to raise it.",
	"Every ten levels in a skill, you choose a talent. Press K to see them.",
	"A tidy V cut pays better when you fell a tree.",
	"Hold and let go to throw the spear, then hold to haul the fish in.",
	"Q swaps your spear for the rod.",
	"In the canyon, press T to put down a lamp, and again to take it up.",
	"In the canyon, hold R while you dig to cut a tidy square block.",
	"Press I for your satchel: everything you've found, and what's still out there.",
	"There's no hurry. The valley will wait for you.",
]
const FADE := 0.6
## Calm: this long (s) without a frame slower than SLOW_FRAME, or CALM_MAX in all (a slow computer).
const CALM := 0.8
const SLOW_FRAME := 0.1
const CALM_MAX := 8.0
## Give up waiting for the player to stand in the world after this long (s): show what there is.
const GROUND_MAX := 45.0
## Where on the bar each part ends.
const LOADED := 0.6
const SET_UP := 0.8
const PLANTED := 0.9
## While the world's set up: a drawing this often (ms), and about how many nodes there are to come
## (only the bar's pace: it nears the end of its part however many there are).
const REDRAW := 120
const NODES := 30000.0

## Which picture and tip (indexes); random unless set before it's added (tests, shots).
var picture := -1
var tip := -1

var _root: Control
var _bar: ProgressBar
var _line: Label
var _world_name := ""
var _letting_go := false
var _creep: ColorRect  # over the bar while the world's set up
var _added := 0
var _drawn := 0


func _init(world_name := "") -> void:
	_world_name = world_name
	name = "LoadingScreen"
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var back := ColorRect.new()  # (if the picture's missing: dark, never the half-built world)
	back.color = Color(MenuUI.BG, 1.0)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(back)
	var pic := TextureRect.new()
	var which: String = PICTURES[picture if picture >= 0 else randi() % PICTURES.size()]
	pic.texture = load("res://art/loading/%s.jpg" % which)
	pic.set_anchors_preset(Control.PRESET_FULL_RECT)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_root.add_child(pic)
	# dark at the bottom, for the words
	var shade := TextureRect.new()
	var grad := GradientTexture2D.new()
	grad.gradient = Gradient.new()
	grad.gradient.set_color(0, Color(0.05, 0.035, 0.025, 0.0))
	grad.gradient.set_color(1, Color(0.05, 0.035, 0.025, 0.9))
	grad.fill_to = Vector2(0, 1)
	shade.texture = grad
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	MenuUI.place(shade, Rect2(0, 0.5, 1, 0.5))
	_root.add_child(shade)

	var column := VBoxContainer.new()
	column.anchor_right = 1.0
	column.anchor_top = 1.0
	column.anchor_bottom = 1.0
	column.offset_left = 64
	column.offset_right = -64
	column.offset_top = -48
	column.offset_bottom = -48
	column.grow_vertical = Control.GROW_DIRECTION_BEGIN
	column.add_theme_constant_override("separation", 8)
	_root.add_child(column)
	column.add_child(MenuUI.title(_world_name, 48))
	var tip_label := MenuUI.label(TIPS[tip if tip >= 0 else randi() % TIPS.size()], 20)
	tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(tip_label)
	column.add_child(MenuUI.spacer(10))
	_bar = ProgressBar.new()
	_bar.max_value = 1.0
	_bar.step = 0.0
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(0, 8)
	_bar.add_theme_stylebox_override("background", MenuUI.box(Color(1, 1, 1, 0.18), 0.0, Color.TRANSPARENT, 4))
	_bar.add_theme_stylebox_override("fill", MenuUI.box(MenuUI.ACCENT, 0.0, Color.TRANSPARENT, 4))
	column.add_child(_bar)
	_creep = ColorRect.new()
	_creep.color = MenuUI.ACCENT
	_creep.set_anchors_preset(Control.PRESET_FULL_RECT)
	_creep.visible = false
	_bar.add_child(_creep)
	_line = MenuUI.label("Opening the gate…", 16, MenuUI.DIM)
	column.add_child(_line)


## Last under the root, it hears every key first, and keeps it.
func _input(_event: InputEvent) -> void:
	if not _letting_go:
		get_viewport().set_input_as_handled()


## Loads `paths` on a background thread, moving the bar. Gives the resources back: hold on to them
## until the world's in, so changing to its scene finds them loaded.
## (One thread each, not use_sub_threads: that crashed on these scenes, in Godot 4.7.2.)
func load_scenes(paths: Array[String]) -> Array[Resource]:
	var out: Array[Resource] = []
	for i in paths.size():
		if ResourceLoader.load_threaded_request(paths[i]) != OK:
			continue  # (changing the scene loads it, or says what's wrong)
		var part := []
		while ResourceLoader.load_threaded_get_status(paths[i], part) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_reach((i + float(part[0])) / paths.size() * LOADED)
			await get_tree().process_frame
		if ResourceLoader.load_threaded_get_status(paths[i]) == ResourceLoader.THREAD_LOAD_LOADED:
			out.append(ResourceLoader.load_threaded_get(paths[i]))
	_reach(LOADED)
	return out


## Says what's next and lets it be drawn: the main thread is about to be busy for some seconds.
func before_set_up() -> void:
	_line.text = "Setting out the valley…"
	_reach(LOADED)
	_creep.visible = true
	_creep_to(LOADED)
	await get_tree().process_frame
	await get_tree().process_frame
	# Nothing of the half-built world is drawn or hears a key: the window's answered while it's built.
	var window := get_tree().root
	window.disable_3d = true
	window.gui_release_focus()
	window.set_disable_input(true)
	_drawn = Time.get_ticks_msec()
	get_tree().node_added.connect(_on_added)


## Called for every node that comes in, in the thick of the set-up: every so often, moves the bar and
## draws. (Straight to the RenderingServer: a control only redraws itself between frames.)
func _on_added(_node: Node) -> void:
	_added += 1
	var now := Time.get_ticks_msec()
	if now - _drawn < REDRAW:
		return
	_creep_to(lerpf(LOADED, SET_UP, 1.0 - exp(-2.5 * _added / NODES)))
	DisplayServer.process_events()  # (or Windows takes the game for hung)
	RenderingServer.force_draw()
	redraws += 1
	_drawn = Time.get_ticks_msec()

## How many times it drew from inside the set-up (the test's).
var redraws := 0


func _creep_to(share: float) -> void:
	RenderingServer.canvas_item_set_transform(_creep.get_canvas_item(), Transform2D(0.0, Vector2(share, 1.0), 0.0, Vector2.ZERO))


## The world's there: frames run again.
func _set_up_done() -> void:
	if get_tree().node_added.is_connected(_on_added):
		get_tree().node_added.disconnect(_on_added)
	_reach(lerpf(LOADED, SET_UP, 1.0 - exp(-2.5 * _added / NODES)))
	_creep.visible = false


## Until the player's in the new scene, the ground under them holds and the frames are calm.
func world_ready() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	_set_up_done()
	var began := Time.get_ticks_msec()
	while not _standing() and Time.get_ticks_msec() - began < GROUND_MAX * 1000.0:
		await get_tree().process_frame
	if not _standing():
		push_warning("LoadingScreen: the player still isn't standing after %d s" % GROUND_MAX)
		get_tree().root.disable_3d = false
		return
	_line.text = "Planting the meadows…"
	var most := maxi(get_tree().get_node_count_in_group(&"still_building"), 1)
	while Time.get_ticks_msec() - began < GROUND_MAX * 1000.0:
		var left := get_tree().get_node_count_in_group(&"still_building")
		if left == 0:
			break
		_reach(lerpf(SET_UP, PLANTED, 1.0 - float(left) / most))
		await get_tree().process_frame
	_line.text = "Almost there…"
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().root.disable_3d = false  # (its first drawing, behind the picture, is a slow one)
	began = Time.get_ticks_msec()
	var last := began
	var calm_from := began
	while true:
		await get_tree().process_frame
		var now := Time.get_ticks_msec()
		if now - last > SLOW_FRAME * 1000.0:
			calm_from = now
		last = now
		var calm := (now - calm_from) / 1000.0 / CALM
		_reach(lerpf(PLANTED, 1.0, clampf(calm, 0.0, 1.0)))
		if calm >= 1.0 or now - began > CALM_MAX * 1000.0:
			break


## (Both the voxel hill and the canyon hold the player still until the ground there is solid.)
func _standing() -> bool:
	var player := get_tree().get_first_node_in_group("player")
	return player != null and player.is_node_ready() and player.process_mode != Node.PROCESS_MODE_DISABLED


## Fades out and is gone; keys and clicks go to the game again from the start of the fade.
func let_go() -> void:
	_letting_go = true
	get_tree().root.set_disable_input(false)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t := create_tween()
	t.tween_property(_root, "modulate:a", 0.0, FADE)
	t.tween_callback(queue_free)


## The bar only ever goes forward.
func _reach(to: float) -> void:
	_bar.value = maxf(_bar.value, to)
