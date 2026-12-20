extends Node
## The satchel's memory (plans/satchel.md), per world: which items you've ever held (found: a
## found item keeps its tile even at zero), which you've pinned to the HUD, and the noticeboard
## project you're tracking (its needs pin themselves). Saved under "satchel".

signal pins_changed
signal found_new(item: StringName)

## The most pins the HUD shows, the tracked project's needs included.
const MAX_PINS := 5

var found: Dictionary[StringName, bool] = {}
## Pinned by hand from the satchel, in the order pinned.
var pinned: Array[StringName] = []
## The noticeboard project whose needs are pinned (&"" for none).
var tracked: StringName = &""


func _ready() -> void:
	SaveGame.register(&"satchel", self)
	Inventory.changed.connect(_on_inventory)
	Projects.completed.connect(_on_project_done)
	Projects.changed.connect(func() -> void:  # (done some other way, e.g. the debug menu)
		if tracked != &"" and Projects.is_done(tracked):
			tracked = &""
			pins_changed.emit())
	_mark_held()


func is_found(item: StringName) -> bool:
	return found.has(item) or Inventory.count(item) > 0


func _on_inventory(item: StringName, count: int) -> void:
	if count > 0 and not found.has(item):
		found[item] = true
		SaveGame.mark_dirty()
		found_new.emit(item)


## Anything held already counts as found (an old save from before the satchel).
func _mark_held() -> void:
	for item in Inventory.items:
		if Inventory.count(item) > 0:
			found[item] = true


# --- pins --------------------------------------------------------------------------------

## What the HUD pins, in order: the tracked project's needs first, then the hand pins, MAX_PINS
## at most. Each: {item, need} (need 0 for a hand pin: just the count).
func pins() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var cost := tracked_cost()
	for item in cost:
		if out.size() < MAX_PINS:
			out.append({"item": StringName(item), "need": int(cost[item])})
	for item in pinned:
		if out.size() >= MAX_PINS:
			break
		if not cost.has(item):
			out.append({"item": item, "need": 0})
	return out


func is_pinned(item: StringName) -> bool:
	return pinned.has(item)


## Whether another hand pin would still show (room left under MAX_PINS).
func can_pin() -> bool:
	return tracked_cost().size() + pinned.size() < MAX_PINS


func set_pinned(item: StringName, on: bool) -> void:
	if on == pinned.has(item):
		return
	if on:
		if not can_pin():
			return
		pinned.append(item)
	else:
		pinned.erase(item)
	SaveGame.mark_dirty()
	pins_changed.emit()


# --- the tracked project -----------------------------------------------------------------

func track(project: StringName) -> void:
	tracked = &"" if project == tracked else project
	SaveGame.mark_dirty()
	pins_changed.emit()


## The tracked project's cost (item -> amount), or {} if none (or it's gone or done).
func tracked_cost() -> Dictionary:
	if tracked == &"":
		return {}
	var p := Projects.get_project(tracked)
	if p.is_empty() or Projects.is_done(tracked):
		return {}
	return p.get("cost", {})


func _on_project_done(id: StringName) -> void:
	if id == tracked:
		tracked = &""
		SaveGame.mark_dirty()
		pins_changed.emit()


# --- saving ------------------------------------------------------------------------------

func to_dict() -> Dictionary:
	return {"found": found.keys().map(func(k: StringName) -> String: return String(k)),
		"pinned": pinned.map(func(k: StringName) -> String: return String(k)),
		"tracked": String(tracked)}


func from_dict(d: Dictionary) -> void:
	found.clear()
	for k in d.get("found", []):
		found[StringName(k)] = true
	pinned.clear()
	for k in d.get("pinned", []):
		pinned.append(StringName(k))
	tracked = StringName(d.get("tracked", ""))
	_mark_held.call_deferred()  # (Inventory may load after us)
	pins_changed.emit()
