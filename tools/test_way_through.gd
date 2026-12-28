extends SceneTree
## Checks that every upgrade, tool and project can be reached by gathering alone, with no trading and no gifts: each
## thing opens with what you can already have. Follows the chain from a new world to the great bell in its tower and
## a fully bettered town (plans/ending.md, phase 7: gold used to wait for itself).
##   godot --headless --path . -s res://tools/test_way_through.gd -- --map=valley --save-root=user://tmp

## What takes a better tool to gather: item -> [tool, tier]. (The rest a new world's tools can.)
const TAKES := {&"iron": [&"pickaxe", 1], &"coal": [&"pickaxe", 1], &"gold": [&"pickaxe", 2], &"crystal": [&"pickaxe", 2],
	&"oak": [&"axe", 1], &"pine": [&"axe", 2], &"barley": [&"sickle", 1], &"trout": [&"spear", 1], &"grayling": [&"spear", 1],
	&"pike": [&"spear", 2], &"char": [&"spear", 2], &"salmon": [&"spear", 3]}

var _tools: Node
var _village: Node
var _projects: Node


func _initialize() -> void:
	_run.call_deferred()


func _can_have(cost: Dictionary) -> bool:
	return cost.keys().all(func(i: StringName) -> bool: return not TAKES.has(i) or int(_tools.call("tier", TAKES[i][0])) >= int(TAKES[i][1]))


func _run() -> void:
	_tools = root.get_node("Tools")
	_village = root.get_node("Village")
	_projects = root.get_node("Projects")
	root.get_node("Worlds").call("play_fresh")
	while get_first_node_in_group("player") == null:
		await process_frame
	for i in 30:
		await physics_frame
	var fails := 0
	for scene: String in ["iron", "coal", "gold", "crystal"]:  # (TAKES is what the rocks themselves say)
		var rock: Node = load("res://scenes/%s_rock.tscn" % scene).instantiate()
		if int(rock.get("tool_tier")) != int(TAKES[StringName(scene)][1]):
			print("  FAIL: a %s rock takes tier %d" % [scene, rock.get("tool_tier")])
			fails += 1
		rock.free()
	var step := 0
	var moved := true
	while moved:
		moved = false
		step += 1
		var got := []
		for t: StringName in [&"pickaxe", &"axe", &"spear", &"rod", &"sickle", &"hoe", &"can"]:
			var r: Dictionary = _tools.call("next_recipe", t)
			if not r.is_empty() and _tools.call("forge_unlocked", t) and _can_have(r["cost"]):
				_tools.call("set_tier", t, int(_tools.call("tier", t)) + 1)
				got.append("%s %d" % [t, _tools.call("tier", t)])
		for id: StringName in _village.call("building_ids"):
			var next: Object = _village.call("next_tier", id)
			if next != null and not _village.call("is_capped", id) and _can_have(next.get("cost")):
				_village.call("set_tier", id, int(_village.call("tier", id)) + 1)
				got.append("%s %d" % [id, _village.call("tier", id)])
		if not got.is_empty():
			moved = true
			print("  step %d: %s" % [step, ", ".join(got)])
	for t: StringName in [&"pickaxe", &"axe", &"spear", &"rod", &"sickle", &"hoe", &"can"]:
		if not (_tools.call("next_recipe", t) as Dictionary).is_empty():
			print("  FAIL: the %s stops at tier %d" % [t, _tools.call("tier", t)])
			fails += 1
	for id: StringName in _village.call("building_ids"):
		if _village.call("next_tier", id) != null:
			print("  FAIL: %s stops at tier %d" % [id, _village.call("tier", id)])
			fails += 1
	for p: Dictionary in _projects.call("all"):
		if not _can_have(p["cost"]) or _projects.call("is_locked", p["id"]):
			print("  FAIL: project %s can't be paid for" % p["id"])
			fails += 1
	print("test_way_through: ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	quit(0 if fails == 0 else 1)
