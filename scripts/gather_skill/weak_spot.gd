class_name WeakSpot
extends Node3D
## A weak spot on a tree or rock (plans/fundamentals.md, gathering skill: aim decides where).
## A hit on it counts GatherSkill.SPOT_EXTRA more cuts; then it moves, so you read the target
## rather than hammer one place. Placed on the node's collision surface (where the swing lands),
## on the side facing the player, in a band of heights (the trunk's chopping band, a rock's
## middle). Shown in one of several styles, to compare in the playground:
##   x      X marks the spot: a chalk X. Hit near its middle. Then a new X elsewhere.
##   crack  a crack with a glowing tip. Hit the tip and it runs on a step, turning; after
##          CRACK_STEPS it's done and a fresh one starts elsewhere.
##   fault  a pale seam across the face. Anywhere along it counts (easier, longer). Then a new one.
##   glint  a spark that twinkles now and then. Hit where it twinkled. Then it moves.
## The ResourceNode makes one when its spot_style is set, and asks it about every hit.

const STYLES: Array[StringName] = [&"x", &"crack", &"fault", &"glint"]
const NAMES := {&"x": "X marks the spot", &"crack": "Cracks", &"fault": "Fault lines", &"glint": "Glints"}
## How close to the spot a hit must land (m), before the level's aim perk widens it.
const RADIUS := {&"x": 0.14, &"crack": 0.13, &"glint": 0.15}
const FAULT_HALF := 0.3  # half the seam's length (m)
const FAULT_WIDTH := 0.08  # how close to the seam (m)
const CRACK_STEP := 0.2
const CRACK_STEPS := 4
const NEW_SPOT_AWAY := 0.35  # a fresh spot lands at least this far from the last
const CHALK := Color(0.97, 0.95, 0.88, 0.92)
const CRACK_DARK := Color(0.06, 0.045, 0.035, 0.95)
const TIP_GLOW := Color(1.0, 0.72, 0.36)
const SEAM := Color(1.0, 0.93, 0.72, 0.8)
const GLINT := Color(1.0, 0.95, 0.8)

static var _tex := {}

var style: StringName
var node: CollisionObject3D  # the ResourceNode
var band := Vector2(0.6, 1.4)  # heights above the node's origin the spot goes at
## The spot (global): the X's middle, the crack's tip, the seam's middle, the glint.
var point := Vector3.ZERO
var normal := Vector3.BACK
var along := Vector3.UP  # the seam's direction; the crack's last step
var hits := 0  # good hits (tests)
## A tree's notch, once started (global): fresh spots stay near it, along the cut, since the
## notch goes where you strike. INF = anywhere on the facing side.
var focus := Vector3.INF
var _toward := Vector3.ZERO
var _steps := 0
var _marks: Array[Node3D] = []
var _tip: Decal
var _star: Sprite3D


## The heights the spot goes at: a tree's chopping band (`trunk_band`), or a rock's middle (its
## top found by a ray from above).
func fit_band(trunk_band := Vector2.ZERO) -> void:
	if trunk_band != Vector2.ZERO:
		band = trunk_band
		return
	var c := node.global_position
	var top := _ray_to_node(c + Vector3.UP * 8.0, c)
	var h := maxf((top["position"] as Vector3).y - c.y, 0.6) if not top.is_empty() else 1.0
	band = Vector2(h * 0.25, h * 0.75)


## Puts a fresh spot on the side facing `toward`, away from `not_near` (the last spot).
func place(toward: Vector3, not_near := Vector3.INF) -> bool:
	_clear()
	_steps = 0
	_toward = toward
	var c := node.global_position
	var near_notch := focus != Vector3.INF
	var to := (focus if near_notch else toward) - c
	to.y = 0.0
	var base := atan2(to.x, to.z) if to.length_squared() > 0.0001 else randf() * TAU
	var spread := 0.6 if near_notch else 1.1
	var away := 0.1 if near_notch else NEW_SPOT_AWAY
	for attempt in 24:
		var a := base + randf_range(-spread, spread)
		var dir := Vector3(sin(a), 0.0, cos(a))
		var y := focus.y - c.y + randf_range(-0.1, 0.1) if near_notch else randf_range(band.x, band.y)
		var hit := _surface(c + Vector3.UP * y, dir)
		if hit.is_empty() or (hit["normal"] as Vector3).dot(dir) < 0.3:
			continue  # (missed it, or a face turned away from you)
		if not_near != Vector3.INF and (hit["position"] as Vector3).distance_to(not_near) < away:
			continue
		point = hit["position"]
		normal = hit["normal"]
		var t1 := Vector3.UP.cross(normal).normalized()
		var t2 := normal.cross(t1)
		# (round a tree's notch the seam and the crack run mostly across the trunk, along the cut)
		var lean := randf_range(0.0, 0.3) if near_notch else randf_range(0.5, 1.1)
		lean *= 1.0 if randf() < 0.5 else -1.0
		along = (t1 * cos(lean) + t2 * sin(lean)).normalized()
		_show()
		visible = true
		return true
	visible = false
	return false


## Whether this hit landed on the spot. `window`: the level's aim perk, widening it.
func judge(info: HitInfo, window := 1.0) -> bool:
	if not visible:
		return false
	var p := info.position
	if style == &"fault":
		var d := p - point
		var t := clampf(d.dot(along), -FAULT_HALF, FAULT_HALF)
		return (d - along * t).length() < FAULT_WIDTH * window
	return p.distance_to(point) < float(RADIUS.get(style, 0.14)) * window


## A good hit: the spot moves on (the crack runs a step; the others start fresh elsewhere).
func advance(info: HitInfo) -> void:
	hits += 1
	if style == &"crack" and _steps < CRACK_STEPS - 1 and _grow():
		_steps += 1
		return
	place(info.from, point)


## Hidden while the node is down.
func hide_spot() -> void:
	visible = false


## After a hit: if what the spot sat on broke away (a rock's piece), a fresh one elsewhere.
func check() -> void:
	if visible and _surface_near(point, normal).is_empty():
		place(_toward, point)


# --- showing it ---------------------------------------------------------------------------------

func _show() -> void:
	match style:
		&"x":
			_decal(point, normal, along, Vector2(0.24, 0.24), _texture(&"x"), CHALK)
		&"fault":
			_decal(point, normal, along, Vector2(FAULT_HALF * 2.0 + 0.08, 0.07), _texture(&"seam"), SEAM, 0.6)
		&"crack":
			# a short split leading into the tip
			_decal(point - along * CRACK_STEP * 0.5, normal, along, Vector2(CRACK_STEP, 0.07), _texture(&"crack"), CRACK_DARK)
			_place_tip()
		&"glint":
			_star = Sprite3D.new()
			_star.texture = _texture(&"star")
			_star.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			_star.shaded = false
			_star.no_depth_test = false
			_star.pixel_size = 0.0045
			_star.modulate = GLINT
			_star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(_star)
			_star.global_position = point + normal * 0.04
			_marks.append(_star)
			var tw := _star.create_tween().set_loops()
			tw.tween_property(_star, "scale", Vector3.ONE * 0.35, 0.9 + randf() * 0.5)
			tw.tween_property(_star, "scale", Vector3.ONE * 1.4, 0.12).set_trans(Tween.TRANS_SINE)
			tw.tween_property(_star, "scale", Vector3.ONE * 0.35, 0.35).set_trans(Tween.TRANS_SINE)


## The crack runs on a step from its tip, turning a little; projected back onto the surface.
func _grow() -> bool:
	for attempt in 6:
		var turn := randf_range(0.35, 0.9) * (1.0 if randf() < 0.5 else -1.0)
		var dir := along.rotated(normal, turn).normalized()
		if focus != Vector3.INF and absf(dir.y) > 0.5:
			continue  # (a tree's crack keeps to the cut)
		var guess := point + dir * CRACK_STEP
		var hit := _surface_near(guess, normal)
		if hit.is_empty():
			continue
		var next: Vector3 = hit["position"]
		_decal((point + next) / 2.0, normal, next - point, Vector2(point.distance_to(next) + 0.03, 0.07),
			_texture(&"crack"), CRACK_DARK)
		point = next
		normal = hit["normal"]
		along = dir
		_place_tip()
		return true
	return false


func _place_tip() -> void:
	if _tip:
		_marks.erase(_tip)
		_tip.queue_free()
	_tip = _decal(point, normal, along, Vector2(0.13, 0.13), _texture(&"ring"), Color(TIP_GLOW, 0.95), 2.0)


func _decal(at: Vector3, n: Vector3, x_dir: Vector3, size: Vector2, tex: Texture2D, color: Color, glow := 0.0) -> Decal:
	var d := Decal.new()
	d.texture_albedo = tex
	d.modulate = color
	if glow > 0.0:
		d.texture_emission = tex
		d.emission_energy = glow
	d.size = Vector3(size.x, 0.3, size.y)
	d.upper_fade = 0.2
	d.lower_fade = 0.2
	d.cull_mask = 1
	add_child(d)
	var y := n.normalized()
	var x := (x_dir - y * x_dir.dot(y)).normalized()
	if x.length_squared() < 0.5:
		x = y.cross(Vector3.UP if absf(y.y) < 0.9 else Vector3.RIGHT).normalized()
	d.global_transform = Transform3D(Basis(x, y, x.cross(y)), at)
	_marks.append(d)
	return d


func _clear() -> void:
	for m in _marks:
		if is_instance_valid(m):
			m.queue_free()
	_marks.clear()
	_tip = null
	_star = null


# --- finding the surface ----------------------------------------------------------------------

## The node's surface where a ray from `dir` outside it, aimed at `axis`, first meets it.
func _surface(axis: Vector3, dir: Vector3) -> Dictionary:
	return _ray_to_node(axis + dir * 4.0, axis)


## The surface near `p`, looking in along `n`.
func _surface_near(p: Vector3, n: Vector3) -> Dictionary:
	return _ray_to_node(p + n * 0.4, p - n * 0.6)


func _ray_to_node(from: Vector3, to: Vector3) -> Dictionary:
	var space := node.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, to, node.collision_layer)
	var skip: Array[RID] = []
	for i in 4:
		q.exclude = skip
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return {}
		if hit["collider"] == node:
			return hit
		skip.append(hit["rid"])
	return {}


# --- textures (drawn once) --------------------------------------------------------------------

static func _texture(kind: StringName) -> Texture2D:
	if _tex.has(kind):
		return _tex[kind]
	var img: Image
	match kind:
		&"x":
			img = _paint(128, 128, func(u: float, v: float) -> float:
				var d := minf(absf(u - v), absf(u + v - 1.0)) * 128.0 / sqrt(2.0)
				var edge := 1.0 - smoothstep(5.0, 9.0, d)
				var chalky := 0.7 + 0.3 * _hash(u * 37.0, v * 41.0)
				var ends := 1.0 - smoothstep(0.38, 0.46, maxf(absf(u - 0.5), absf(v - 0.5)))
				return edge * chalky * ends)
		&"seam":
			img = _paint(256, 16, func(u: float, v: float) -> float:
				var across := absf(v - 0.5) * 2.0
				var ends := smoothstep(0.0, 0.12, u) * smoothstep(1.0, 0.88, u)
				return exp(-across * across * 9.0) * ends)
		&"crack":
			img = _paint(128, 16, func(u: float, v: float) -> float:
				var mid := 0.5 + 0.22 * sin(u * 23.0) * sin(u * 7.0 + 1.3)
				var d := absf(v - mid) * 16.0
				return 1.0 - smoothstep(1.2, 2.6, d))
		&"ring":
			img = _paint(64, 64, func(u: float, v: float) -> float:
				var r := Vector2(u - 0.5, v - 0.5).length() * 2.0
				return maxf(exp(-pow((r - 0.7) * 9.0, 2.0)), exp(-r * r * 30.0)))
		&"star":
			img = _paint(64, 64, func(u: float, v: float) -> float:
				var x := absf(u - 0.5) * 2.0
				var y := absf(v - 0.5) * 2.0
				var rays := maxf(exp(-x * 14.0) * exp(-y * 2.6), exp(-y * 14.0) * exp(-x * 2.6))
				return clampf(rays + exp(-(x * x + y * y) * 18.0), 0.0, 1.0))
	var tex := ImageTexture.create_from_image(img)
	_tex[kind] = tex
	return tex


static func _paint(w: int, h: int, alpha: Callable) -> Image:
	var img := Image.create(w, h, true, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			img.set_pixel(x, y, Color(1, 1, 1, clampf(alpha.call((x + 0.5) / w, (y + 0.5) / h), 0.0, 1.0)))
	img.generate_mipmaps()
	return img


static func _hash(x: float, y: float) -> float:
	return fposmod(sin(floorf(x) * 12.9898 + floorf(y) * 78.233) * 43758.5453, 1.0)
