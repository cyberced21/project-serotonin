extends SceneTree
## Headless checks for the V cut (plans/v-cut.md) on each tree's own trunk: a swing above the ring
## deepens the upper face, below it the lower; alternating lip strokes fell a tree in well under a
## plain chop's swings; a lopsided V (one face only) is messy and slower; a balanced one is clean;
## the lips sit either side of the ring; both faces save and load, and an older save's notch turns
## into an even V.
##   godot --headless --path . -s res://tools/test_vcut.gd -- --save-root=user://tmp
## (No game class names: an -s script compiles before the autoloads exist.)

const TREES := [  # model, bark thickness, max hits
	["res://models/tree.glb", 0.03, 15],
	["res://models/birch.glb", 0.015, 15],
	["res://models/oak.glb", 0.045, 20],
	["res://models/pine.glb", 0.035, 25],
]
const BAND := Vector2(0.6, 1.4)
const FALL := 0.65
const RING_Y := 1.0
const LIP := 0.09  # how far above / below the ring a lip stroke lands (m)

var _fails := 0
var _carve_script: GDScript = load("res://scripts/trunk_carve.gd")


func _initialize() -> void:
	for t in TREES:
		_test_tree(t[0], t[1], t[2])
	print("test_vcut: %s" % ("all passed" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails > 0 else 0)


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		_fails += 1


func _trunk_mesh(path: String) -> ArrayMesh:
	var model: Node = (load(path) as PackedScene).instantiate()
	var trunk := model.find_child("Body_Trunk", true, false) as MeshInstance3D
	var mesh := trunk.mesh as ArrayMesh if trunk else null
	model.free()
	return mesh


func _new(mesh: ArrayMesh, bark: float, max_hits: int) -> RefCounted:
	return _carve_script.new(mesh, BAND, bark, FALL, max_hits)


## Swings until the tree goes (stability at or under `fall_at`), the first at the ring then each
## at `ys` in turn (relative to the ring); `limit` if it never does.
func _swings_to_fall(carve: RefCounted, dir: Vector3, ys: Array, fall_at: float, limit: int) -> int:
	carve.hit(RING_Y, dir, 1.0)
	var n := 1
	while n < limit and carve.stability() > fall_at:
		carve.hit(carve.ring + float(ys[(n - 1) % ys.size()]), dir, 1.0)
		n += 1
	return n


func _test_tree(path: String, bark: float, max_hits: int) -> void:
	var name := path.get_file().get_basename()
	var mesh := _trunk_mesh(path)
	if mesh == null:
		_check(false, "%s: has a Body_Trunk mesh" % name)
		return
	var dir := Vector3(1, 0, 0.3).normalized()
	# the fall point: where a plain chop (all middle swings) is on its last cut
	var plain: PackedFloat32Array = _new(mesh, bark, max_hits).plain_chop(RING_Y, dir, max_hits)
	var fall_at := (plain[max_hits - 1] + plain[max_hits]) * 0.5

	# strokes go to their face
	var c: RefCounted = _new(mesh, bark, max_hits)
	c.hit(RING_Y, dir, 1.0)
	var up0: float = c.depth_up[0]
	var low0: float = c.depth_low[0]
	c.hit(c.ring + LIP, dir, 1.0)
	_check(c.last_stroke == _carve_script.STROKE_UPPER and c.depth_up[0] > up0 and is_equal_approx(c.depth_low[0], low0),
			"%s: a swing above the ring deepens the upper face only" % name)
	var up1: float = c.depth_up[0]
	c.hit(c.ring - LIP, dir, 1.0)
	_check(c.last_stroke == _carve_script.STROKE_LOWER and c.depth_low[0] > low0 and is_equal_approx(c.depth_up[0], up1),
			"%s: a swing below the ring deepens the lower face only" % name)
	var lips: Dictionary = c.lips(dir)
	_check(lips["upper"] > c.ring and lips["lower"] < c.ring, "%s: the lips sit either side of the ring" % name)

	# alternating lip strokes: clean, and well under a plain chop's swings
	var alt: RefCounted = _new(mesh, bark, max_hits)
	var n_alt := _swings_to_fall(alt, dir, [LIP, -LIP], fall_at, max_hits * 3)
	_check(n_alt <= roundi(max_hits * 0.7) and n_alt >= roundi(max_hits * 0.45),
			"%s: alternating lip strokes fell it in %d swings (a plain chop: %d)" % [name, n_alt, max_hits])
	_check(alt.is_clean(dir) and alt.balance(dir) > 0.8, "%s: ...and the V is clean (balance %.2f)" % [name, alt.balance(dir)])

	# twisted grain: the same V, held to a neater standard
	var even := _new(mesh, bark, max_hits)
	even.hit(RING_Y, dir, 1.0)
	even.depth_up.fill(0.1)
	even.depth_low.fill(0.078)  # (balance 0.78: between the two standards)
	even.grow_lean(0.0, 0.0, false)
	var plain_ok: bool = even.is_clean(dir)
	even.grow_lean(0.0, 0.0, true)
	_check(plain_ok and not even.is_clean(dir), "%s: a V clean on straight grain (balance %.2f) isn't on twisted grain" % [name, even.balance(dir)])

	# one face only: messy, and slower than alternating
	var one: RefCounted = _new(mesh, bark, max_hits)
	var n_one := _swings_to_fall(one, dir, [LIP], fall_at, max_hits * 3)
	_check(not one.is_clean(dir), "%s: upper strokes only make a messy V (balance %.2f)" % [name, one.balance(dir)])
	_check(n_one >= max_hits and n_one < max_hits * 2, "%s: ...which is no quicker to fell than a plain chop (%d swings; plain %d, alternating %d)" % [name, n_one, max_hits, n_alt])
	# (a slim birch loses only part of a swing by it, so count from every side: never quicker from
	# any, slower over all of them; and a plain chop is fair, within a swing whichever side you stand)
	var all_one := 0
	var all_plain := 0
	for side in 8:
		var from := Vector3.RIGHT.rotated(Vector3.UP, side * TAU / 8.0)
		var a := _swings_to_fall(_new(mesh, bark, max_hits), from, [LIP], fall_at, max_hits * 3)
		var b := _swings_to_fall(_new(mesh, bark, max_hits), from, [0.0], fall_at, max_hits * 3)
		_check(a >= b, "%s: one face only is no quicker from side %d (%d swings, plain %d)" % [name, side, a, b])
		_check(absi(b - max_hits) <= 1, "%s: a plain chop from side %d takes about its count (%d of %d)" % [name, side, b, max_hits])
		all_one += a
		all_plain += b
	_check(all_one > all_plain, "%s: one face only is slower than a plain chop (%d swings over 8 sides, plain %d)" % [name, all_one, all_plain])

	# a plain chop still fells on its last swing
	var mash: RefCounted = _new(mesh, bark, max_hits)
	var n_mash := _swings_to_fall(mash, dir, [0.0], fall_at, max_hits * 3)
	_check(n_mash == max_hits, "%s: middle swings fell on the plain chop's count (%d of %d)" % [name, n_mash, max_hits])

	# saving: both faces kept; an older save's notch becomes an even V
	var saved: Dictionary = JSON.parse_string(JSON.stringify(one.to_dict()))
	var back: RefCounted = _new(mesh, bark, max_hits)
	back.from_dict(saved)
	_check(absf(back.depth_toward(dir) - one.depth_toward(dir)) < 0.002 and absf(back.depth_up[0] - one.depth_up[0]) < 0.002
			and absf(back.depth_low[0] - one.depth_low[0]) < 0.002, "%s: both faces save and load" % name)
	saved.erase("up")
	saved.erase("low")
	var old: RefCounted = _new(mesh, bark, max_hits)
	old.from_dict(saved)
	_check(old.is_started() and absf(old.balance(dir) - 1.0) < 0.001, "%s: an older save's notch loads as an even V" % name)
