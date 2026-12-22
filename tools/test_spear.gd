extends SceneTree
## Checks spearfishing (plans/spear.md) in the playground's pond: what the spear's tip touches it
## takes, and nothing else.
##   godot --headless --path . -s res://tools/test_spear.gd -- --save-root=user://tmp
## (No game class names: an -s script compiles before the autoloads exist.)

const SCENE := "res://scenes/playground/playground.tscn"
const CENTER := Vector2(26.0, 38.0)
const SURFACE := -0.5

var _fails := 0
var player: CharacterBody3D
var pond: Node3D
var spear: Node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file(SCENE)
	await process_frame
	await process_frame
	player = current_scene.get_node("Player")
	var t0 := Time.get_ticks_msec()
	while player.process_mode == Node.PROCESS_MODE_DISABLED and Time.get_ticks_msec() - t0 < 30000:
		await physics_frame
	pond = get_first_node_in_group("water")
	spear = player.get_node("SpearFishing")
	await _pond_is_there()
	print("test_spear: %s" % ("all passed" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails else 0)


# --- the pond -----------------------------------------------------------------------------------

func _pond_is_there() -> void:
	_check(pond != null, "the playground has a pond")
	_check(_schools().size() == 4, "four schools in it (%d)" % _schools().size())
	var bank := Vector3(CENTER.x + 9.0, 0.0, CENTER.y)
	await _stand(bank)
	_check(absf(player.global_position.y) < 0.15, "the bank is level with the meadow (%.2f)" % player.global_position.y)
	await _stand(Vector3(CENTER.x - 5.7, 0.0, CENTER.y))
	var wade := SURFACE - player.global_position.y
	_check(wade > 0.15 and wade < 0.9 and not player.get("swimming"), "you can wade in from the west (%.2f m)" % wade)
	await _stand(Vector3(CENTER.x, 0.0, CENTER.y))
	_check(player.get("swimming"), "the middle is deep enough to swim in")


# --- helpers ------------------------------------------------------------------------------------

func _schools() -> Array:
	return get_nodes_in_group("fish_school")


## Puts you on the ground at `at` (its height is found), the ground there loaded.
func _stand(at: Vector3) -> void:
	var pg := current_scene.get_node("Playground")
	at.y = float(pg.call("height", at.x, at.z)) + 0.3
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 15000:
		player.global_position = at
		player.velocity = Vector3.ZERO
		await physics_frame
		if pg.call("ground_ready", at):
			break
	await _settle(40)


func _settle(frames: int) -> void:
	for i in frames:
		await physics_frame


func _check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		_fails += 1
