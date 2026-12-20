extends Node
## The new-game tour (plans/tutorial.md): a village elder walks you round the core loop, one step
## at a time. Nothing is locked: a step you do early ticks itself, and the elder moves on to the
## first step still open. The steps done are saved per world (SaveGame key &"tutorial").
##   - A brand-new world starts the tour only if "Show me around" was chosen (Worlds.play(id, true)).
##   - A world loaded from a save that has no tutorial data (from before the tour) counts as done.
## What ticks each step: walking a few metres, the first log / ore / fish (Inventory.added), opening
## the forge tab (UpgradePanel), the noticeboard and the market (their panels), the first sleep
## (Home.sleep). The elder (Elder) is spawned while the tour runs and walks to each step's spot.

## The current step changed (&"" once the tour is over or off).
signal step_changed(step: StringName)
signal step_done(step: StringName)
## Every step is done: the elder says goodnight and walks off.
signal finished

## The guide's name: one place, so it's easy to change (the user picks the real one).
const ELDER_NAME := "Elder Bramble"
## The core loop, in valley order.
const STEPS: Array[StringName] = [&"move", &"chop", &"mine", &"fish", &"tools", &"board", &"market", &"sleep"]
## What the elder says at each step's spot: short and warm, with the key.
const LINES := {
	&"move": "Welcome to the valley! WASD to walk, mouse to look, Space to hop.",
	&"chop": "Hold left mouse on a trunk to chop. Your axe will do for birch.",
	&"mine": "That green-streaked rock is copper. Same again with the pickaxe.",
	&"fish": "Fish come close in the shallows. E to strike with the spear; Q swaps to the rod.",
	&"tools": "Better tools reach better wood and stone. Greta forges them from what you bring.",
	&"board": "Folk pin what the village wants here. Pay for one and watch it appear.",
	&"market": "No coins here. Trade what you have plenty of.",
	&"sleep": "When the lamps come on, your bed's at home. Sleeping saves the day.",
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
## The elder (scripts/elder.gd: their look is there) turns up this far in front of you.
const ELDER_SCRIPT := "res://scripts/elder.gd"
const ELDER_AHEAD := 3.0

## The tour is running (the elder is about).
var active := false
## Steps done (step -> true).
var done: Dictionary[StringName, bool] = {}
## Set just before a world's save loads (Worlds.play): start the tour if that world is brand new.
var start_next := false
var _walked := 0.0
var _last_pos := Vector3.INF
var _elder: Node3D


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	SaveGame.register(&"tutorial", self)
	Inventory.added.connect(_on_item_added)
	Tools.changed.connect(func(_tool: StringName, t: int) -> void:
		if t > 0:
			complete(&"tools"))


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
func _process(_delta: float) -> void:
	if is_instance_valid(_elder):
		if not active and not _elder.get("leaving"):
			_elder.queue_free()
			_elder = null
		return
	if not active:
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
	_elder.position = scene.to_local(player.global_position + ahead * ELDER_AHEAD)
	_elder.rotation.y = atan2(-ahead.x, -ahead.z)  # (facing you)
	scene.add_child(_elder)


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


# --- saving -----------------------------------------------------------------------------------

func to_dict() -> Dictionary:
	var steps: Array[String] = []
	for s in done:
		steps.append(String(s))
	return {"active": active, "done": steps}


## {} means the save has no tutorial data: a brand-new world (no file yet) starts the tour if it
## was chosen; a world from an older save counts as done; no world at all (the menu): off.
func from_dict(d: Dictionary) -> void:
	done.clear()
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
		else:
			for s in STEPS:
				done[s] = true
	else:
		active = bool(d.get("active", false))
		for s in d.get("done", []):
			if StringName(s) in STEPS:
				done[StringName(s)] = true
		if active and done.size() >= STEPS.size():
			active = false
	_check_current()
	step_changed.emit(current_step())
