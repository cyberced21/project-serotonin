extends SceneTree
## The V cut (plans/v-cut.md) on real trees, in the Playground: a birch set down by you, cut with
## strokes at its lips in turn, falls in 6–9 swings and pops clean wedges; on the beat it falls
## sooner; middle swings fell on the plain chop's count; the beat's cue glints the V's lips.
##   godot --headless --path . -s res://tools/test_vcut_world.gd -- --save-root=user://tmp
## (No game class names: an -s script compiles before the autoloads exist.)

const SCENE := "res://scenes/playground/playground.tscn"
const BIRCH := "res://scenes/birch_tree.tscn"
const LIP := 0.09

var _fails := 0
var _hit_info: GDScript = load("res://scripts/hit_info.gd")
var player: Node3D
var _n := 0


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
	for i in 10:
		await physics_frame

	var plain := await _fell(BIRCH, [0.0], 0)
	# (within one: the playground's levels and perks can make a hit count twice now and then)
	_check(absi(plain["swings"] - plain["max"]) <= 1, "middle swings fell it on about the plain chop's count (%d of %d)" % [plain["swings"], plain["max"]])
	var v := await _fell(BIRCH, [LIP, -LIP], 0)
	_check(v["swings"] >= 6 and v["swings"] <= 9, "lip strokes in turn fell a birch in %d swings (6–9)" % v["swings"])
	_check(v["cleans"] >= 3, "...popping clean wedges as they go (%d)" % v["cleans"])
	var beat := await _fell(BIRCH, [LIP, -LIP], 1)
	_check(beat["swings"] < v["swings"] and beat["swings"] >= 4, "on the beat it falls sooner (%d swings, off it %d)" % [beat["swings"], v["swings"]])
	_check(v["bonus"] == 1, "a clean V at the fall gives a log more")
	var one := await _fell(BIRCH, [LIP], 0)
	_check(one["bonus"] == -1, "a one-sided V splinters a log away")
	_check(one["swings"] >= v["swings"] + 4 and one["swings"] < 3 * one["max"],
			"...and is slow but still fells it (%d swings, a neat V %d)" % [one["swings"], v["swings"]])
	var pine := await _fell("res://scenes/pine_tree.tscn", [LIP, -LIP], 0)
	var pine_beat := await _fell("res://scenes/pine_tree.tscn", [LIP, -LIP], 1)
	_check(pine_beat["swings"] < pine["swings"] and pine_beat["cleans"] >= pine_beat["swings"] / 2,
			"on the beat a pine's V stays neat and falls sooner (%d swings, %d clean; off it %d)" % [pine_beat["swings"], pine_beat["cleans"], pine["swings"]])
	# every tree different: a lean down the V's side lets it go sooner, against it later
	var down := await _fell(BIRCH, [0.0], 0, Vector3(-1, 0, 0))
	var up := await _fell(BIRCH, [0.0], 0, Vector3(1, 0, 0))
	_check(down["swings"] < plain["swings"] and up["swings"] > plain["swings"],
			"a V cut down the lean falls sooner (%d), against it later (%d; none %d)" % [down["swings"], up["swings"], plain["swings"]])
	await _check_cue()
	await _check_aim()
	await _check_grove()
	await _check_talents(v["swings"])
	print("test_vcut_world: %s" % ("all passed" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails > 0 else 0)


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		_fails += 1


func _plant(path: String) -> Node3D:
	var tree := (load(path) as PackedScene).instantiate() as Node3D
	tree.set("required_level", 0)
	tree.name = "VCutTest%d" % _n
	_n += 1
	current_scene.add_child(tree)
	tree.global_position = player.global_position + Vector3(4.0, 0.0, 6.0 * _n)
	(root.get_node("Tools").get("tiers") as Dictionary)[&"axe"] = tree.get("tool_tier")
	await physics_frame
	(tree.get("_knot") as Node3D).visible = false
	tree.call("set_lean", 0.0, 0.0, false)  # (no lean or twist: measured apart)
	return tree


func _ring_y(tree: Node3D) -> float:
	var carve: RefCounted = tree.get("_carve")
	return ((tree.get("_trunk") as Node3D).global_transform * Vector3(0.0, carve.ring, 0.0)).y - tree.global_position.y


## Swings on a fresh tree, the first at 1 m, then at `ys` off the ring in turn; with `beat`, each a
## run growing from 1. {swings, cleans, max}
func _fell(path: String, ys: Array, beat: int, lean := Vector3.ZERO, feel := {}) -> Dictionary:
	var tree := await _plant(path)
	if not feel.is_empty():
		tree.call("set_v_feel", feel)
	if lean != Vector3.ZERO:  # (world dir -> trunk space; a full lean)
		var local := (tree.get("_trunk") as Node3D).global_basis.inverse() * lean
		tree.call("set_lean", atan2(local.z, local.x), 1.0, false)
	var dir := Vector3(-1, 0, 0)
	var max_hits: int = tree.get("max_hits")
	var swings := 0
	var cleans := 0
	var chain := 0
	while int(tree.get("hits_left")) > 0 and swings < 3 * max_hits:
		var y: float = 1.0 if not tree.get("_carve").is_started() else _ring_y(tree) + float(ys[(swings - 1) % ys.size()])
		var at: Vector3 = tree.global_position + Vector3.UP * y + dir * 0.3
		var info: Object = _hit_info.new(at, dir, tree, at + dir * 1.4)
		info.set("beat", swings + 1 if beat > 0 else 0)
		tree.call("hit", info)
		swings += 1
		if tree.get("_clean"):
			cleans += 1
		chain = maxi(chain, int(tree.get("_chain")))
		if int(tree.get("hits_left")) > 0:
			tree.call("pull", info)
	var bonus: int = tree.get("_fell_bonus")
	tree.queue_free()
	return {"swings": swings, "cleans": cleans, "max": max_hits, "bonus": bonus, "chain": chain}


func _check_cue() -> void:
	var tree := await _plant(BIRCH)
	var dir := Vector3(-1, 0, 0)
	var before := tree.get_child_count()
	tree.call("beat_cue")
	_check(tree.get_child_count() == before, "no cue on a tree not yet cut")
	for y: float in [1.0, LIP, -LIP]:
		var h: float = y if y == 1.0 else _ring_y(tree) + y
		var at: Vector3 = tree.global_position + Vector3.UP * h + dir * 0.3
		var info: Object = _hit_info.new(at, dir, tree, at + dir * 1.4)
		tree.call("hit", info)
		tree.call("pull", info)
	before = tree.get_child_count()
	tree.call("beat_cue")
	_check(tree.get_child_count() == before + 2, "the beat's cue glints both lips of a started V")
	tree.queue_free()


## The woodcutting talents on the V (plans/v-cut.md, phase 6): Chain cut runs on clean wedges and
## fells sooner, a one-sided V never starts a run; Back cut cracks the hinge only behind a clean V.
func _check_talents(v_swings: int) -> void:
	var talents: Object = root.get_node("Skills").get("talents")
	var picks: Dictionary = talents.get("picks")
	var before: Dictionary = picks.get(&"woodcutting", {}).duplicate()
	picks[&"woodcutting"] = {10: &"chain_cut"}
	var chain := await _fell(BIRCH, [LIP, -LIP], 0)
	_check(chain["chain"] >= 2 and chain["swings"] < v_swings,
			"Chain cut: clean wedges run (to %d) and fell sooner (%d swings, without %d)" % [chain["chain"], chain["swings"], v_swings])
	var lop := await _fell(BIRCH, [LIP], 0)
	_check(lop["chain"] <= 1, "Chain cut: a one-sided V never builds a run (%d)" % lop["chain"])
	picks[&"woodcutting"] = {10: &"back_cut"}
	_check(await _back_cut_after([LIP, -LIP]), "Back cut: from behind a clean V it cracks the hinge")
	_check(not await _back_cut_after([LIP]), "Back cut: behind a one-sided V it doesn't")
	picks[&"woodcutting"] = before


## Whether a swing from the far side counts as a Back cut once `ys` strokes have cut the V a third
## of the way in.
func _back_cut_after(ys: Array) -> bool:
	var tree := await _plant(BIRCH)
	var dir := Vector3(-1, 0, 0)
	var carve: RefCounted = tree.get("_carve")
	var swings := 0
	while swings < 20 and int(tree.get("hits_left")) > 0:
		var trunk_dir: Vector3 = (tree.get("_trunk") as Node3D).global_basis.inverse() * -dir
		trunk_dir.y = 0.0
		if carve.is_started() and carve.depth_toward(trunk_dir) >= carve.radius_at(carve.ring, trunk_dir) * float(tree.get("notch_depth")) * 0.33:
			break
		var y: float = 1.0 if not carve.is_started() else _ring_y(tree) + float(ys[(swings - 1) % ys.size()])
		var at: Vector3 = tree.global_position + Vector3.UP * y + dir * 0.3
		var info: Object = _hit_info.new(at, dir, tree, at + dir * 1.4)
		tree.call("hit", info)
		tree.call("pull", info)
		swings += 1
	var behind: Vector3 = tree.global_position + Vector3.UP * _ring_y(tree) - dir * 0.3
	var back: Object = _hit_info.new(behind, -dir, tree, behind - dir * 1.4)
	var ok: bool = tree.call("_is_back_cut", back)
	tree.queue_free()
	return ok


## The test grove (plans/v-cut.md): a row per feel, each a birch, an oak and a pine with its feel;
## a feel changes how fast lip strokes fell, but middle swings still take the plain count.
func _check_grove() -> void:
	var feels: Array = load("res://scripts/playground/playground.gd").get("V_FEELS")
	var grove := {}
	for c in (current_scene.get_node("Playground").get("course") as Node3D).get_children():
		if c.has_meta("v_feel"):
			grove[c.get_meta("v_feel")] = grove.get(c.get_meta("v_feel"), 0) + 1
	_check(grove.size() == feels.size() and grove.values().all(func(n: int) -> bool: return n == 3),
			"the grove has a row of three trees per feel (%s)" % [grove])
	var a := await _fell(BIRCH, [LIP, -LIP], 0, Vector3.ZERO, feels[0]["feel"])
	var b := await _fell(BIRCH, [LIP, -LIP], 0, Vector3.ZERO, feels[1]["feel"])
	_check(b["swings"] < a["swings"] and b["swings"] <= 6, "Slow and chunky fells in a few strokes (%d swings, as built %d)" % [b["swings"], a["swings"]])
	var none := await _fell(BIRCH, [LIP, -LIP], 1, Vector3.ZERO, feels[3]["feel"])
	_check(none["swings"] == a["swings"], "No beat: the beat changes nothing (%d swings on it, %d off)" % [none["swings"], a["swings"]])
	for f in feels:
		var plain := await _fell(BIRCH, [0.0], 0, Vector3.ZERO, f["feel"])
		_check(absi(plain["swings"] - plain["max"]) <= 1, "%s: middle swings still take about the plain count (%d of %d)" % [f["name"], plain["swings"], plain["max"]])


## The aim help (plans/v-cut.md): a chalk line before the first swing, then the lip you'd hit,
## nothing at the middle.
func _check_aim() -> void:
	var tree := await _plant(BIRCH)
	var dir := Vector3(-1, 0, 0)
	var eye := tree.global_position + dir * 1.5 + Vector3.UP * 1.6
	tree.call("aim_hint", tree.global_position + Vector3.UP * 1.0 + dir * 0.15, eye)
	var mark: Node3D = tree.get("_aim_mark")
	_check(mark != null and mark.visible and tree.get("_aim_mark_mat").albedo_color.a < 0.5, "a chalk line shows where the V will start")
	var at := tree.global_position + Vector3.UP * 1.0 + dir * 0.3
	var info: Object = _hit_info.new(at, dir, tree, at + dir * 1.4)
	tree.call("hit", info)
	tree.call("pull", info)
	var ring := _ring_y(tree)
	tree.call("aim_hint", tree.global_position + Vector3.UP * (ring + LIP) + dir * 0.15, eye)
	var trunk := tree.get("_trunk") as Node3D
	var mark_y: float = (trunk.global_transform * mark.position).y - tree.global_position.y
	_check(mark.visible and mark_y > ring, "aiming high lights the upper lip (%.2f over the ring %.2f)" % [mark_y, ring])
	tree.call("aim_hint", tree.global_position + Vector3.UP * (ring - LIP) + dir * 0.15, eye)
	mark_y = (trunk.global_transform * mark.position).y - tree.global_position.y
	_check(mark.visible and mark_y < ring, "aiming low lights the lower lip")
	tree.call("aim_hint", tree.global_position + Vector3.UP * ring + dir * 0.15, eye)
	_check(not mark.visible, "nothing at the middle")
	tree.call("set_highlighted", false)
	tree.queue_free()
