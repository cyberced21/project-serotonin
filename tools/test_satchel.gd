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


func _press(action: StringName) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)
	await process_frame
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	Input.parse_input_event(up)
	await process_frame


func _check_screen() -> void:
	var pause := root.get_node("PauseMenu")
	var inv := root.get_node("Inventory")
	inv.call("add", &"birch", 7)
	await _press(&"satchel")
	var screen: Control = pause.get("_satchel")
	_check(screen.visible and paused, "I opens the satchel, paused")
	var tiles: Dictionary = screen.get("_tiles")
	_check(tiles.has(&"birch") and tiles.has(&"gold") and tiles.has(&"crystal"), "held, found and unfound items all have tiles")
	_check(not tiles.has(&"heartwood"), "...but a rare find unfound shows nothing")
	var birch_count := _tile_text(tiles[&"birch"])
	_check(birch_count == "7", "the birch tile counts 7 (%s)" % birch_count)
	_check(_tile_text(tiles[&"gold"]) == "0", "found-but-empty gold shows 0")
	_check(_tile_text(tiles[&"crystal"]) == "???", "unfound crystal shows ???")
	screen.call("select", &"crystal")
	_check(screen.get("_name").text == "???" and not screen.get("_pin").visible, "selecting an unfound item shows the hint, no pin")
	screen.call("select", &"birch")
	_check(screen.get("_name").text == "Birch logs" and String(screen.get("_looks").text).contains("papery")
			and screen.get("_worth").visible, "selecting birch fills the detail: name, looks, worth")
	await _press(&"satchel")
	_check(not screen.visible and not paused, "I again closes it and play resumes")


func _tile_text(tile: Control) -> String:
	for c in tile.get_children():
		if c is Label and c.text != "●":
			return c.text
	return ""


func _strip() -> Node:
	return get_first_node_in_group("hud").get("strip")


func _check_hud() -> void:
	var inv := root.get_node("Inventory")
	var satchel := root.get_node("Satchel")
	var strip := _strip()
	_check(strip.call("pin_count") == 0, "nothing is pinned in a fresh world")
	inv.call("add", &"oak", 2)
	await process_frame
	inv.call("add", &"oak", 3)
	await process_frame
	var texts: Array = strip.call("toast_texts")
	_check(texts.has("+5  Oak logs"), "gathering oak twice shows one toast adding up (%s)" % [texts])
	for i in 60 * 6:
		await process_frame
	_check(not (strip.call("toast_texts") as Array).has("+5  Oak logs"), "...and it fades after a few seconds")
	inv.call("spend", {&"oak": 1})
	await process_frame
	_check((strip.call("toast_texts") as Array).is_empty(), "spending shows no toast")
	for item in [&"wood", &"birch", &"oak", &"ore", &"stone", &"coal"]:
		inv.call("add", item, 1)
		satchel.call("set_pinned", item, true)
	await process_frame
	_check(strip.call("pin_count") == 5 and not satchel.call("is_pinned", &"coal"), "pins stop at five")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(satchel.call("to_dict")))
	satchel.call("from_dict", {})
	await process_frame
	_check(strip.call("pin_count") == 0, "(cleared)")
	satchel.call("from_dict", saved)
	await process_frame
	_check(strip.call("pin_count") == 5, "pins survive a save and load")
	for item in [&"wood", &"birch", &"oak", &"ore", &"stone"]:
		satchel.call("set_pinned", item, false)
	await process_frame
	_check(strip.call("pin_count") == 0, "unpinning clears them")


func _check_tracked() -> void:
	var inv := root.get_node("Inventory")
	var satchel := root.get_node("Satchel")
	var projects := root.get_node("Projects")
	var strip := _strip()
	var target: Dictionary = {}
	for p in projects.call("all"):
		if not p["done"] and not projects.call("is_locked", p["id"]):
			target = p
			break
	_check(not target.is_empty(), "there's an open project to track")
	if target.is_empty():
		return
	satchel.call("set_pinned", &"stone", true)
	satchel.call("track", target["id"])
	await process_frame
	var cost: Dictionary = target["cost"]
	_check(strip.call("pin_count") == mini(cost.size() + 1, 5), "tracking pins its needs, and the hand pin stays")
	var words: String = strip.call("quest_text")
	_check(words.contains(String(target["title"])) and words.contains(String(target["blurb"])) and words.contains("noticeboard"),
			"the card says what it's for and where to pay")
	var first := _pin_text(strip, 0)
	_check(first.contains("/ %d" % int(cost.values()[0])), "a need reads have / need (%s)" % first)
	for item in cost:
		inv.call("add", item, int(cost[item]))
	_check(projects.call("pay", target["id"]), "paying for it")
	await process_frame
	_check(satchel.get("tracked") == &"" and strip.call("pin_count") == 1, "paying clears the tracked pins")
	_check(strip.call("quest_text") == "", "...and its card")
	satchel.call("set_pinned", &"stone", false)


func _pin_text(strip: Node, i: int) -> String:
	var rows: Array = strip.get("_needs").get_children() + strip.get("_pins").get_children()
	return (rows[i].get_child(1) as Label).text


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		_fails += 1


func _finish() -> void:
	print("test_satchel: %s" % ("PASS" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails else 0)
