extends Node
## The new-game tour (plans/tutorial.md): a village elder walks you round the core loop, one step
## at a time. Nothing is locked: a step you do early ticks itself, and the elder moves on to the
## first step still open. The steps done are saved per world (SaveGame key &"tutorial").
##   - A brand-new world starts the tour only if "Show me around" was chosen (Worlds.play(id, true)).
##   - A world loaded from a save that has no tutorial data (from before the tour) counts as done.
## What ticks each step: walking a few metres, the first log / ore / fish (Inventory.added), opening
## the forge tab (UpgradePanel), the noticeboard and the market (their panels), the first sleep
## (Home.sleep). The elder (Elder) is spawned while the tour runs and walks to each step's spot.
## Hints: a small card at the bottom of the screen the first time you meet something the steps
## don't cover (HINTS), once each per world (saved too), tour or no tour; the "First-time hints"
## setting (Settings.hints()) silences them.

## The current step changed (&"" once the tour is over or off).
signal step_changed(step: StringName)
signal step_done(step: StringName)
## Every step is done: the elder says goodnight and walks off.
signal finished
signal hint_shown(id: StringName)

## The guide's name: one place, so it's easy to change (the user picks the real one).
const ELDER_NAME := "Old Rowan"
## The core loop, in valley order.
const STEPS: Array[StringName] = [&"move", &"chop", &"mine", &"fish", &"tools", &"board", &"market", &"sleep"]
## What the elder says at each step's spot: short and warm, with the key.
const LINES := {
	&"move": "Welcome to the valley! I'm Old Rowan. WASD to walk, mouse to look, Space to hop.",
	&"chop": "Hold left mouse on a trunk to chop. These old trees give plain logs: you'll want plenty.",
	&"mine": "That green-streaked rock is copper. Same again with the pickaxe.",
	&"fish": "See it glint? Click to stab. Hold and let go to throw, then hold to haul it in. Q swaps to the rod.",
	&"tools": "Greta's forge has gone cold. Bring logs and copper to mend it, and she'll make you better tools.",
	&"board": "Folk pin what the village wants here. Pay for one and watch it appear.",
	&"market": "No coins here. Trade what you have plenty of.",
	&"sleep": "Once it's properly dark, your bed's at home. Sleeping saves the day.",
}
## The market step before the stall is built: the elder tells you what will be there instead.
const MARKET_UNBUILT_LINE := "Once the village builds a market, it stands here. No coins: you trade what you have plenty of."
const GOODBYE_LINE := "Goodnight, and welcome home. The valley's yours now."
## Which items tick which step (the first of any of them).
const FAMILIES := {
	&"chop": [&"wood", &"birch", &"oak", &"pine", &"heartwood", &"trophy_log"],
	&"mine": [&"ore", &"iron", &"coal", &"gold", &"crystal"],
	&"fish": [&"perch", &"trout", &"pike", &"char", &"grayling", &"salmon"],
}
## Metres walked that tick the first step.
const WALK_TO_TICK := 5.0
## The one-time hints: id -> the card's words.
const HINTS := {
	&"evening": "The sun's going down. Folk head home at dusk, and your bed's ready once it's dark.",
	&"night": "Night's here. L lights your lantern.",
	&"weak_tool": "Too tough for this tool. Greta at the smithy forges better ones.",
	&"project": "Paid in full! Folk get building, and the noticeboard has more.",
	&"canyon": "The canyon: dig into its walls anywhere with the pickaxe. R digs carefully.",
	&"level": "A level up! K shows your skills. At level 5 you pick your first talent.",
	&"map": "Lost? M opens the map of the valley.",
	&"satchel": "Your satchel's on I: all you've gathered, where to find more, and what to pin.",
}
## How long a hint card stays, and how far up from the bottom of the screen (above the XP bar).
const HINT_TIME := 7.0
const HINT_BOTTOM := 150.0
## The map hint comes after this much play in a world.
const MAP_HINT_AFTER := 240.0
## The evening hint: this close before sunset (fraction of a day).
const EVENING_BEFORE := 0.04
## The elder (scripts/elder.gd: their look is there) turns up in sight and walks over to you: this far
## off, on the village's paths; with none there, this near in front of you.
const ELDER_SCRIPT := "res://scripts/elder.gd"
const ELDER_AHEAD := 3.0
const ELDER_FROM := Vector2(8.0, 18.0)

## The tour is running (the elder is about).
var active := false
## Steps done (step -> true).
var done: Dictionary[StringName, bool] = {}
## Set just before a world's save loads (Worlds.play): start the tour if that world is brand new.
var start_next := false
var _walked := 0.0
var _last_pos := Vector3.INF
var _elder: Node3D
## Hints shown in this world (id -> true).
var hints_seen: Dictionary[StringName, bool] = {}
var _played := 0.0
var _card_queue: Array[String] = []
var _card: CanvasLayer
## No cards for now (a scene is on: BellScene); the one on show and any new ones wait till it's over.
var hold_cards := false:
	set(on):
		if on == hold_cards:
			return
		hold_cards = on
		if on and is_instance_valid(_card):
			_card_queue.push_front((_card.find_child("Text", true, false) as Label).text)
			_card.queue_free()
			_card = null
		elif not on and not is_instance_valid(_card):
			_next_card()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	SaveGame.register(&"tutorial", self)
	Inventory.added.connect(_on_item_added)
	Tools.changed.connect(func(_tool: StringName, t: int) -> void:
		if t > 0:
			complete(&"tools"))
	DayNight.night_fell.connect(hint.bind(&"night"))
	Projects.completed.connect(func(_id: StringName) -> void: hint(&"project"))
	Skills.leveled_up.connect(func(_skill: StringName, _level: int) -> void: hint(&"level"))
	# the satchel (plans/satchel.md), once a few kinds of thing are in it
	Satchel.found_new.connect(func(_item: StringName) -> void:
		if Satchel.found.size() >= 3:
			hint(&"satchel"))
	Biome.changed.connect(func(id: StringName) -> void:
		if id == &"quarry":
			hint(&"canyon"))


# --- queries ----------------------------------------------------------------------------------

## The first step not done yet, or &"" when the tour isn't running.
func current_step() -> StringName:
	if not active:
		return &""
	for s in STEPS:
		if not done.has(s):
			return s
	return &""


func is_done(step: StringName) -> bool:
	return done.has(step)


func line(step: StringName) -> String:
	return LINES.get(step, "")


## The elder, while they're about (null otherwise).
func elder() -> Node3D:
	return _elder if is_instance_valid(_elder) else null


# --- changes ----------------------------------------------------------------------------------

## Starts the tour from the top (a fresh world that chose "Show me around"; the debug menu).
func start() -> void:
	active = true
	done.clear()
	_walked = 0.0
	_last_pos = Vector3.INF
	SaveGame.mark_dirty()
	_check_current()
	step_changed.emit(current_step())


## Stops the tour where it is (the elder leaves); its steps stay as they are.
func stop() -> void:
	if not active:
		return
	active = false
	SaveGame.mark_dirty()
	step_changed.emit(&"")


## Ticks `step` (in any order). The elder moves on to the first step still open.
func complete(step: StringName) -> void:
	if not active or done.has(step) or not step in STEPS:
		return
	var was := current_step()
	done[step] = true
	SaveGame.mark_dirty()
	step_done.emit(step)
	if done.size() >= STEPS.size():
		active = false
		finished.emit()
		step_changed.emit(&"")
		return
	_check_current()
	var now := current_step()
	if now != was:
		step_changed.emit(now)


## Some steps are already done the moment they come up (forged before reaching the smithy).
func _check_current() -> void:
	var guard := 0
	while active and guard < STEPS.size():
		guard += 1
		var s := current_step()
		if s == &"tools" and _forged_any():
			done[s] = true
			step_done.emit(s)
		else:
			break
	if active and done.size() >= STEPS.size():
		active = false
		finished.emit()


func _forged_any() -> bool:
	for tool in Tools.tiers:
		if int(Tools.tiers[tool]) > 0:
			return true
	return false


func _on_item_added(item: StringName, amount: int) -> void:
	if not active or amount <= 0:
		return
	for step in FAMILIES:
		if item in FAMILIES[step]:
			complete(step)


## The elder is about while the tour runs: turns up in front of you in a world, goes when it stops
## (after the last step they walk off by themselves: Elder.leave).
func _process(delta: float) -> void:
	_watch_for_hints(delta)
	if is_instance_valid(_elder):
		if not active and not _elder.get("leaving"):
			_elder.queue_free()
			_elder = null
		return
	if not active or Worlds.entering:  # (he's not to start before you can see him)
		return
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var scene := get_tree().current_scene as Node3D
	if player == null or scene == null or not player.is_inside_tree():
		return
	var ahead := -player.global_basis.z
	ahead.y = 0.0
	ahead = ahead.normalized() if ahead.length() > 0.01 else Vector3.FORWARD
	_elder = (load(ELDER_SCRIPT) as GDScript).new()
	_elder.name = "Elder"
	var at := _elder_from(player.global_position, ahead)
	var to_you := player.global_position - at
	_elder.position = scene.to_local(at)
	_elder.rotation.y = atan2(to_you.x, to_you.z)
	scene.add_child(_elder)


## Where the elder turns up: a spot on the paths you can see, as near straight ahead as there is.
func _elder_from(you: Vector3, ahead: Vector3) -> Vector3:
	var paths := get_tree().get_first_node_in_group("village_paths") as VillagePaths
	var best := you + ahead * ELDER_AHEAD
	var best_dot := 0.5
	for p in (paths.points() if paths else PackedVector3Array()):
		var to := Vector3(p.x - you.x, 0.0, p.z - you.z)
		var d := to.length()
		if d < ELDER_FROM.x or d > ELDER_FROM.y or to.dot(ahead) / d <= best_dot or not paths.open(p, you):
			continue
		best_dot = to.dot(ahead) / d
		best = p
	return best


func _physics_process(_delta: float) -> void:
	if not active or done.has(&"move"):
		return
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null or not player.is_inside_tree():
		_last_pos = Vector3.INF
		return
	var p := player.global_position
	if _last_pos != Vector3.INF:
		var step := Vector2(p.x - _last_pos.x, p.z - _last_pos.z).length()
		if step < 2.0:  # (a bigger jump is a teleport, not a walk)
			_walked += step
	_last_pos = p
	if _walked >= WALK_TO_TICK:
		complete(&"move")


# --- hints ----------------------------------------------------------------------------------

## Shows hint `id`'s card if it's never been shown in this world and hints are on. True if shown.
func hint(id: StringName) -> bool:
	if not HINTS.has(id) or hints_seen.has(id) or SaveGame.path.is_empty() or not Settings.hints():
		return false
	hints_seen[id] = true
	SaveGame.mark_dirty()
	_card_queue.append(HINTS[id])
	if not is_instance_valid(_card):
		_next_card()
	hint_shown.emit(id)
	return true


## The card on show (null if none): a CanvasLayer in the world, its text in a Label.
func hint_card() -> CanvasLayer:
	return _card if is_instance_valid(_card) else null


func _watch_for_hints(delta: float) -> void:
	if SaveGame.path.is_empty() or get_tree().get_first_node_in_group("player") == null:
		return
	_played += delta
	if _played >= MAP_HINT_AFTER:
		hint(&"map")
	var t := DayNight.time
	if t >= DayNight.SUNSET - EVENING_BEFORE and t < DayNight.SUNSET:
		hint(&"evening")


## A small calm card at the bottom of the screen: fades in, stays a while, fades out; the next
## waiting one follows.
func _next_card() -> void:
	if hold_cards:
		return
	var scene := get_tree().current_scene
	if _card_queue.is_empty() or scene == null:
		_card_queue.clear()
		return
	var text: String = _card_queue.pop_front()
	_card = CanvasLayer.new()
	_card.name = "HintCard"
	_card.layer = 4
	_card.add_to_group("hint_card")
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", MenuUI.box(MenuUI.CARD, 14.0, MenuUI.BORDER))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_top = -HINT_BOTTOM
	panel.offset_bottom = -HINT_BOTTOM
	panel.custom_minimum_size = Vector2(420, 0)
	var label := MenuUI.label(text, 18, LookObject.LINE_COLOR)
	label.name = "Text"
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.custom_minimum_size = Vector2(420, 0)
	panel.add_child(label)
	_card.add_child(panel)
	scene.add_child(_card)
	var card := _card
	var t := panel.create_tween()
	t.tween_property(panel, "modulate:a", 1.0, 0.4).from(0.0)
	t.tween_interval(HINT_TIME)
	t.tween_property(panel, "modulate:a", 0.0, 0.8)
	t.tween_callback(func() -> void:
		card.queue_free()
		if _card == card:
			_card = null
		_next_card())


# --- saving -----------------------------------------------------------------------------------

func to_dict() -> Dictionary:
	var steps: Array[String] = []
	for s in done:
		steps.append(String(s))
	var hints: Array[String] = []
	for h in hints_seen:
		hints.append(String(h))
	return {"active": active, "done": steps, "hints": hints}


## {} means the save has no tutorial data: a brand-new world (no file yet) starts the tour if it
## was chosen; a world from an older save counts as done; no world at all (the menu): off.
func from_dict(d: Dictionary) -> void:
	done.clear()
	hints_seen.clear()
	_card_queue.clear()
	hold_cards = false
	_played = 0.0
	_walked = 0.0
	_last_pos = Vector3.INF
	var chosen := start_next
	start_next = false
	if d.is_empty():
		active = false
		if SaveGame.path.is_empty():
			pass
		elif not FileAccess.file_exists(SaveGame.path):
			active = chosen
		else:  # (an old player knows their way round: no hints either)
			for s in STEPS:
				done[s] = true
			for h in HINTS:
				hints_seen[h] = true
	else:
		active = bool(d.get("active", false))
		for s in d.get("done", []):
			if StringName(s) in STEPS:
				done[StringName(s)] = true
		if active and done.size() >= STEPS.size():
			active = false
		for h in d.get("hints", []):
			hints_seen[StringName(h)] = true
	_check_current()
	step_changed.emit(current_step())
