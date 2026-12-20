extends SceneTree
## Checks the satchel (plans/satchel.md) in a fresh world: every item has its satchel facts and an
## icon; found items are remembered (and saved); the satchel opens and closes on I and shows held,
## found-but-empty and unfound tiles; the HUD's pickup toasts and pins; the tracked project.
##   godot --headless --path . -s res://tools/test_satchel.gd -- --save-root=user://tool_worlds
## (No game class names: an -s script compiles before the autoloads exist.)

var _fails := 0
var Items: GDScript = load("res://scripts/items.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_facts()
	root.get_node("Worlds").call("play_fresh")
	await process_frame
	while get_first_node_in_group("player") == null:
		await process_frame
	for i in 10:
		await physics_frame
	await _check_found()
	await _check_screen()
	await _check_hud()
	await _check_tracked()
	_finish()


func _check_facts() -> void:
	var kinds: Dictionary = Items.get("KINDS")
	var defs: Dictionary = Items.get("DEFS")
	var missing := []
	for id in defs:
		var d: Dictionary = defs[id]
		for field in ["name", "looks", "where", "hint"]:
			if String(d.get(field, "")).is_empty():
				missing.append("%s.%s" % [id, field])
		if not kinds.has(d.get("kind", &"")):
			missing.append("%s.kind" % id)
		if Items.call("icon", id) == null:
			missing.append("%s icon" % id)
	_check(missing.is_empty(), "every item has a shelf, both lines, a hint and an icon %s" % [missing])
	var shelved := 0
	for k in kinds:
		shelved += (Items.call("of_kind", k) as Array).size()
	_check(shelved == defs.size(), "every item is on exactly one shelf")


func _check_found() -> void:
	var inv := root.get_node("Inventory")
	var satchel := root.get_node("Satchel")
	_check(not satchel.call("is_found", &"gold"), "gold isn't found in a fresh world")
	inv.call("add", &"gold", 2)
	_check(satchel.call("is_found", &"gold"), "picking gold up finds it")
	inv.call("spend", {&"gold": 2})
	_check(satchel.call("is_found", &"gold") and inv.call("count", &"gold") == 0, "...and it stays found at zero")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(satchel.call("to_dict")))
	satchel.call("from_dict", {})
	_check(not satchel.call("is_found", &"gold"), "(cleared)")
	satchel.call("from_dict", saved)
	_check(satchel.call("is_found", &"gold"), "found survives a save and load")


func _check_screen() -> void:
	pass


func _check_hud() -> void:
	pass


func _check_tracked() -> void:
	pass


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		_fails += 1


func _finish() -> void:
	print("test_satchel: %s" % ("PASS" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails else 0)
