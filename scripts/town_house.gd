class_name TownHouse
extends Fixture
## A house in the old town's rows (plans/old-town.md, phase 5), or its market hall: one of the kit's
## models (tools/blender/oldtown_kit.py) with nobody in it you know and its door shut. It goes by the
## upgradable building nearest it: faded while that's at its first tier, mended at its second, loved
## from its third, so the town comes back street by street as you build. Lit windows and smoke once
## it's mended. Each state's pieces are drawn as one mesh (StaticMerge, shared by every house of the
## model) and made only when it's first shown; a house you can't go into is a plain solid block.
## LayoutAnchors makes them from the layout's anchors (a catalog building type with a `house` box).

## Smoke from one chimney in this many.
const SMOKES := 8
## The roof's ridge over its eaves, a share of the house's depth (the kit's PITCH, halved).
const RIDGE := 0.18

## Where it stands, in its own frame (x, z), and how high its walls go (0: it's open, a hall: its
## pieces are what you bump into).
@export var box := Rect2(-3.5, -4.0, 7.0, 8.0)
@export var eaves := 0.0

## Where each house's front door is, along its front (the kit's HOUSES), and how far out you'd stop.
const DOORS := {"house_a": -2.0, "house_b": 1.55, "house_c": 0.05, "house_d": 1.9, "house_e": -1.8, "house_f": 0.2}
const DOORSTEP := 0.75

func _ready() -> void:
	add_to_group("fixture")
	add_to_group("town_house")
	_settle.call_deferred()
	_begin.call_deferred()  # (once the buildings are in place: the nearest is its own)


func _begin() -> void:
	follows = _nearest_building()
	_show(_wanted(), false)
	Village.tier_changed.connect(func(id: StringName, _t: int) -> void:
		if id == follows:
			_show(_wanted(), true))


## The doorstep (for the townsfolk who live there: TownCrowd), or null: the market hall has none.
func doorstep() -> Variant:
	for h: String in DOORS:
		if model and model.resource_path.contains(h):
			return global_transform * Vector3(DOORS[h], 0.0, box.end.y + DOORSTEP)
	return null


func footprint_radius() -> float:
	return maxf(box.position.length(), box.end.length())


## Whether `p` (world XZ) is within `margin` m of its walls.
func covers(p: Vector2, margin := 0.0) -> bool:
	var l := global_transform.affine_inverse() * Vector3(p.x, global_position.y, p.y)
	return box.grow(margin).has_point(Vector2(l.x, l.z))


func _wanted() -> int:
	return variant if variant > 0 else clampi(Village.tier(follows), 1, LAST)


func _show(t: int, pop: bool) -> void:
	if not _states.has(t):
		_make_state(t)
	super(t, pop)


func _make_state(t: int) -> void:
	var group := Node3D.new()
	group.name = "State%d" % t
	group.visible = false
	add_child(group)
	_states[t] = group
	var body := StaticBody3D.new()
	body.name = "State%dBody" % t
	body.collision_layer = WORLD_LAYER
	body.collision_mask = 0
	add_child(body)
	_bodies[t] = body
	if eaves > 0.0:
		var shape := CollisionShape3D.new()
		shape.shape = _block(box, eaves)
		shape.disabled = true
		body.add_child(shape)
	var inst := model.instantiate()
	for n in inst.find_children("*", "Node3D", true, false):
		if Building._tier_of(n.name) != t:
			continue
		var xform := Building._model_transform(n, inst)
		if n is MeshInstance3D:
			var m := n as MeshInstance3D
			m.get_parent().remove_child(m)
			m.owner = null
			group.add_child(m)
			m.transform = xform
			if OldTownLook.is_glass(m):
				PaletteMaterial.apply(m)
				if t > 1:  # (nobody's lit a lamp in a faded one)
					Building._mark_night_glow(m)
				continue
			OldTownLook.apply(m)
			if eaves <= 0.0 and OldTownLook.is_solid(m):
				var shape := CollisionShape3D.new()
				shape.shape = MeshReads.trimesh(m.mesh)
				shape.transform = xform
				shape.disabled = true
				body.add_child(shape)
		elif String(n.name).to_lower().contains("smoke") and hash(String(name)) % SMOKES == 0:
			var smoke := Building._make_smoke()
			group.add_child(smoke)
			smoke.transform = Transform3D(Basis.IDENTITY, xform.origin)
	inst.free()
	StaticMerge.merge(group, "%s:%d" % [model.resource_path, t], func(m: MeshInstance3D) -> bool: return OldTownLook.is_glass(m))


static var _blocks := {}  # [box, eaves] -> its shape


## The house as a block: its walls up to the eaves and a ridge along its middle.
static func _block(b: Rect2, high: float) -> ConvexPolygonShape3D:
	var key := [b, high]
	if not _blocks.has(key):
		var pts := PackedVector3Array()
		for x: float in [b.position.x, b.end.x]:
			for z: float in [b.position.y, b.end.y]:
				pts.append(Vector3(x, -0.5, z))
				pts.append(Vector3(x, high, z))
			pts.append(Vector3(x, high + b.size.y * RIDGE, b.get_center().y))
		var s := ConvexPolygonShape3D.new()
		s.points = pts
		_blocks[key] = s
	return _blocks[key]
