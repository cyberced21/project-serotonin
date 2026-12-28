extends SceneTree
## Checks the night of the Lantern Festival (plans/ending.md, phase 5; festival_night.gd, festival_scene.gd,
## river_lanterns.gd), with none of the three jobs done:
##   - it waits for you: nothing by day or while you're away, and a night slept through moves it on, before
##     it's begun and in the middle of it
##   - you come to the square at dusk: time stands still, every lantern's lit, the fire burns, the fiddles play,
##     everyone's out, each in a place of their own off the walkways, with thanks for you
##   - the speech, seen from the front; then the rope, the bell, and a lantern each on the river, yours too
##   - a world saved and loaded at each step comes back to it
##   - the morning after, the square's itself again, and it isn't announced a second time
##   godot --headless --fixed-fps 60 --path . -s res://tools/test_festival_night.gd -- --map=valley --save-root=user://tmp
## (No game class names: an -s script compiles before the autoloads exist.)

const HERE := Vector3(89, 3.2, 17)
const AWAY := Vector3(60, 3.2, 90)
enum { NONE, PARTY, ROPE, RUNG }

var _fails := 0
var _festival: Node
var _day: Node
var _player: Node3D
var _night: Node
var _square: Node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.get_node("Worlds").call("play_fresh")
	_festival = root.get_node("Festival")
	_day = root.get_node("DayNight")
	await _in_world()
	for id: StringName in _festival.get("TOWN"):
		root.get_node("Village").call("set_tier", id, 3 if id == &"town_hall" else 2)  # (Edda moves in with the third)
	for p: StringName in [&"bell_cast", &"bell_hang"]:
		root.get_node("Projects").call("set_done", p, true)
	await _waiting()
	await _opening()
	_places()
	await _tunes()
	_thanks()
	await _loaded(PARTY)
	await _slept()
	await _speech()
	await _loaded(ROPE)
	await _ringing()
	await _loaded(RUNG)
	await _after()
	print("test_festival_night: ", "PASS" if _fails == 0 else "FAIL (%d)" % _fails)
	quit(0 if _fails == 0 else 1)


func _in_world() -> void:
	while get_first_node_in_group("player") == null or get_first_node_in_group("festival_night") == null:
		await process_frame
	_player = get_first_node_in_group("player")
	_night = get_first_node_in_group("festival_night")
	_square = get_first_node_in_group("festival_square")
	_player.set_physics_process(false)
	_player.global_position = AWAY
	await _ticks(60)


func _check(ok: bool, what: String) -> void:
	print("  ok: " if ok else "  FAIL: ", what)
	if not ok:
		_fails += 1


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _now() -> int:
	return _festival.get("night")


func _scene() -> Node:
	return get_first_node_in_group("bell_scene")


func _crowd() -> Node:
	return get_first_node_in_group("town_crowd")


func _people() -> Array:
	return _crowd().call("out")


## The night goes by in bed.
func _sleep() -> void:
	(get_first_node_in_group("home") as Node).call("skip_to_morning")
	await _ticks(40)


func _waiting() -> void:
	print("before")
	_festival.call("set_day", 3)
	await _ticks(90)
	_player.global_position = HERE
	_day.set("time", 0.6)
	await _ticks(60)
	_check(_scene() == null and _now() == NONE, "nothing in the afternoon")
	_player.global_position = AWAY
	_day.set("time", 0.875)
	await _ticks(120)
	_check(_scene() == null and _now() == NONE, "nor at dusk, with you away")
	_check(_night.get("_sent"), "but they send for you")
	await _sleep()
	_check(_festival.get("day") == 3 and _now() == NONE and _festival.call("is_on"), "a night slept through: it's this evening, then")


func _opening() -> void:
	print("the lanterns")
	_day.set("time", 0.862)
	_player.global_position = HERE
	await _ticks(90)
	_check(_scene() != null, "you come to the square at dusk and it begins")
	await _scene_over("the opening", 20.0)
	_check(_now() == PARTY and _day.get("hold"), "the evening's on, and time stands still")
	var t: float = _day.get("time")
	await _ticks(120)
	_check(is_equal_approx(t, _day.get("time")), "it does (%.3f)" % t)
	_all_lit()


func _all_lit() -> void:
	var strings: Array = _square.get("strings")
	_check(strings.size() >= 9 and strings.all(func(s: Node) -> bool: return s.get("lit") == 1.0), "every lantern's lit (%d strings)" % strings.size())
	_check(_night.get("fire_lit") and _night.get("playing"), "the fire burns and the fiddles play")
	_check(_people().size() + (_night.call("villagers") as Array).size() >= 38, "everyone's out (%d and %d)" % [_people().size(), (_night.call("villagers") as Array).size()])
	_check(not _sun().shadow_enabled, "the sun's shadows rest")
	_check(_night.get("rope") != null and (_night.get("_dice_seats") as Array).size() == 2, "the rope's down and the dice are out")
	var props: Dictionary = _square.call("props")
	for id: String in ["Grill", "Bread", "Bonfire"]:
		var pieces: Array = props[id].get("_pieces")
		_check(pieces.all(func(m: Node3D) -> bool: return m.visible), "%s: full, though you brought nothing" % id)


func _sun() -> DirectionalLight3D:
	return root.find_children("*", "DirectionalLight3D", true, false)[0]


func _places() -> void:
	print("places")
	var paths: Dictionary = get_first_node_in_group("village_paths").call("dump")
	var spots: Array = _crowd().get("spots")
	for kind: Array in [[&"dance", 8], [&"fire", 4]]:
		var n := spots.filter(func(s: Dictionary) -> bool: return s["kind"] == kind[0]).size()
		_check(n >= int(kind[1]), "%d places to %s" % [n, kind[0]])
	_check(spots.filter(func(s: Dictionary) -> bool: return s.has("exact") and s["by"] != null).size() == 2, "both fiddlers on the stage")
	for v: Node3D in _night.call("villagers"):
		var id: StringName = v.get("building").get("def").get("id")
		var post: Node3D = _night.call("post_of", id)
		_check(v.global_position.distance_to(post.global_position) < 0.3 and v.call("at_festival"), "%s is at their place" % id)
		_check(_crowd().call("has_room", post.global_position), "...with room to stand")
		var p := Vector2(post.global_position.x, post.global_position.z)
		var near := INF
		for l: Array in paths["links"]:
			var a: Array = paths["points"][l[0]]
			var b: Array = paths["points"][l[1]]
			near = minf(near, p.distance_to(Geometry2D.get_closest_point_to_segment(p, Vector2(a[0], a[1]), Vector2(b[0], b[1]))))
		_check(near > 0.55, "...off the walkways (%.1f m)" % near)


func _tunes() -> void:
	var band: AudioStreamPlayer3D = _night.get("_band")
	var heard: Array[String] = []
	for i in 4:
		await _ticks(3)
		heard.append(band.stream.resource_path.get_file())
		band.stop()
	_check(heard[0] != heard[1] and heard[1] != heard[2] and heard[0] != heard[2] and heard[3] == heard[0], "three tunes in turn: %s" % [heard])


func _thanks() -> void:
	print("thanks")
	for v: Node in _night.call("villagers"):
		var id: StringName = v.get("building").get("def").get("id")
		if id == &"town_hall":
			_check(not String(v.call("prompt")).contains("speech"), "the mayor has something to say first")
		var first: String = _festival.call("night_line", id)
		var then: String = _festival.call("night_line", id)
		_check(first != "" and then != "" and first != then and not first.contains("%"), "%s: %s" % [id, first])
		_check(not first.contains("one of yours") and not first.contains("your wheat") and not first.contains("all of them yours"), "...for something you did")
		if id == &"town_hall":
			_check(String(v.call("prompt")).contains("speech"), "then he's ready when you are")
	_check((_festival.get("NIGHT_FOLK") as Array).has(_crowd().call("line_for", _people()[0])), "the townsfolk are full of it")


## Saved, and the whole world loaded again.
func _loaded(night: int) -> void:
	print("loaded again")
	var save: Node = root.get_node("SaveGame")
	save.call("save")
	var path: String = save.get("path")
	save.call("use_file", "")
	_check(_now() == NONE and not _day.get("hold"), "no world, no festival")
	save.call("use_file", path)
	reload_current_scene()
	await process_frame
	await process_frame
	await _in_world()
	_player.global_position = HERE
	await _ticks(150)
	_check(_now() == night and _festival.get("day") == 3, "the evening's where it was (%d)" % _now())
	_check(_day.get("hold") == (night != RUNG), "time %s" % ["goes on" if night == RUNG else "stands still"])
	_check(_scene() == null, "nothing's played twice")
	_all_lit()


func _slept() -> void:
	print("slept through")
	await _sleep()
	_check(_festival.get("day") == 3 and _now() == NONE and not _day.get("hold"), "gone home to bed in the middle of it: tomorrow, then")
	_check((_square.get("strings") as Array).all(func(s: Node) -> bool: return s.get("lit") == 0.0) and not _night.get("fire_lit"), "the lanterns are dark by day")
	_check(_sun().shadow_enabled, "and the sun casts its shadows again")
	_check((_night.get("_dice_seats") as Array).is_empty() and get_nodes_in_group("dice_seat").size() >= 2, "the dice are back at the tavern")
	_day.set("time", 0.862)
	await _ticks(90)
	_check(_scene() != null, "and that evening it begins again")
	_scene().call("_skip") if _scene().get("_t") > 1.2 else null
	await _scene_over("the opening", 20.0)
	_check(_now() == PARTY, "as before")


func _speech() -> void:
	print("the speech")
	var mayor: Node3D = (_night.call("villagers") as Array).filter(func(v: Node) -> bool: return v.get("building").get("def").get("id") == &"town_hall")[0]
	_night.call("ring")
	_check(_scene() == null, "no ringing before it")
	_night.call("talk_to", mayor)
	_check(_scene() == null, "his thanks first")
	_night.call("talk_to", mayor)
	_check(_scene() != null, "then the speech")
	await _ticks(60 * 4)
	var cam: Node3D = _player.get("camera")
	var up := mayor.global_position.y - float(_crowd().call("floor_at", mayor.global_position))
	_check(up > 0.3, "he's up on the stage (%.2f m)" % up)
	var hit := cam.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(cam.global_position, mayor.global_position + Vector3.UP * 1.6, 1 | 64, [_player.get_rid(), mayor.get_rid()]))
	_check(hit.is_empty(), "you can see him %s" % ["" if hit.is_empty() else hit["collider"].name])
	var heard := _people().filter(func(p: Node3D) -> bool: return p.get("spot").get("kind") == &"scene").size()
	_check(heard >= 14, "the town's before the stage (%d)" % heard)
	await _scene_over("the speech", 26.0)
	_check(_now() == ROPE and _day.get("hold"), "the rope's yours")
	_check(String(_night.get("rope").call("prompt")).begins_with("E  Ring"), "and says so")


func _ringing() -> void:
	print("the bell")
	var bell: Node = (_night.call("tower") as Node).get("great_bell")
	var tolls := [0]
	bell.connect("tolled", func() -> void: tolls[0] += 1)
	_night.get("rope").call("interact")
	_check(_scene() != null, "you pull the rope")
	var river: Node = _night.get("river")
	var scene := _scene()
	var waited := 0
	while not scene.get("_waiting") and waited < 60 * 25:
		waited += 1
		await process_frame
	_check(scene.get("_waiting"), "by the river, yours to set down (%.1f s)" % (waited / 60.0))
	_check(tolls[0] >= 3, "she rings over it all (%d so far)" % tolls[0])
	_check(_now() == ROPE, "(not done till it's done)")
	var wet := 0
	var level: float = river.get("_level")
	var there: Array = _people().filter(func(p: Node3D) -> bool: return p.get("spot").get("kind") == &"scene") + scene.get("_cast_of")
	for p: Node3D in there:
		if p.global_position.y < level + 0.05:
			wet += 1
	_check(there.size() >= 22 and wet == 0, "%d people along the water, nobody in it (%d)" % [there.size(), wet])
	_check((scene.get("_cast_of") as Array).size() == 7, "all seven of your neighbours with you")
	_check(_player.global_position.y > level + 0.05, "you on the bank (%.2f over it)" % (_player.global_position.y - level))
	await _ticks(60)
	var press := InputEventAction.new()
	press.action = &"interact"
	press.pressed = true
	scene.call("_input", press)
	var yours: Dictionary = scene.get("_yours")
	_check(not yours.is_empty(), "yours is on the water")
	var from: float = yours["along"]
	await _ticks(60 * 6)
	_check(float(yours["along"]) > from + 1.5 and float(yours["along"]) < float(river.get("bridge_at")), "off down to the bridge (%.1f m)" % (float(yours["along"]) - from))
	_check(int(river.call("count")) >= 30, "among %d" % river.call("count"))
	await _scene_over("the ringing", 25.0)
	_check(_now() == RUNG and not _day.get("hold"), "it's rung, and time goes on")
	await _ticks(60 * 12)
	_check(float(yours["along"]) > float(river.get("bridge_at")), "yours went under the bridge")


func _after() -> void:
	print("the morning after")
	_day.set("time", load("res://scripts/villager_day.gd").call("time_at", 1.2))
	await _ticks(120)
	_check(not _festival.call("is_night"), "in the small hours they go home")
	await _sleep()
	_check(_festival.get("day") == 0 and _now() == NONE and _festival.get("held") == 1, "it's been held")
	_check((_square.call("props") as Dictionary).is_empty() and (_square.get("strings") as Array).is_empty(), "the square's itself again")
	_check(String(root.get_node("Bell").call("next_text")).contains("the whole valley heard"), "the board remembers")
	await _sleep()
	_check(_festival.get("day") == 0, "and it isn't announced all over again")
	_day.set("time", 0.5)
	await _ticks(90)
	_check(_people().size() > 5 and _people().size() < 30, "the square's its everyday self (%d)" % _people().size())


func _scene_over(what: String, most: float) -> void:
	var took := 0
	while _scene() != null and took < most * 60:
		took += 1
		await process_frame
	_check(_scene() == null, "%s is over (%.1f s)" % [what, took / 60.0])
	_check(not _player.get("cutscene") and _player.get("cutscene_zoom") == 0.0, "you have your eyes and hands back")
	await _ticks(5)
	var held := (_night.call("villagers") as Array).filter(func(v: Node) -> bool: return v.get("scripted"))
	_check(held.is_empty(), "and everyone their evening")
