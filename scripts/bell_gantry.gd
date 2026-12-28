class_name BellGantry
extends StaticBody3D
## Greta's timber frame beside the smithy (plans/ending.md, phase 3). Once all three pieces are in her
## yard and she has a Crystal Forge, it stands there with the clay mould under it and the pot over it: E
## to choose the bell's words and have it cast (BellPanel, then BellScene). After that the bell hangs
## in it, till it goes up into the tower. Put up by BellQuest.

const PARTS := "res://models/bell/%s.glb"
## Where things hang (this frame): the beam's underside, the bell's top once it's lifted, the bell's
## top while it's in the mould, the pot's pins and the mould's mouth.
const BEAM_Y := 2.75
const HANGS := Vector3(0, 1.95, 0)
const IN_MOULD := Vector3(0, 1.26, 0)
const POT := Vector3(0.25, 2.12, 0)
const MOUTH := Vector3(0, 1.5, 0)

var bell: GreatBell
var mould: Node3D
var pot: Node3D
## A scene is on: it moves the parts, Bell's news waits (settle()).
var staged := false
var _chain: MeshInstance3D  # from the beam to the pot
var _straps: MeshInstance3D  # from the beam to the bell


static func make() -> BellGantry:
	var g := BellGantry.new()
	g.name = "BellGantry"
	g.add_to_group("bell_gantry")
	g.collision_layer = LookObject.LAYER | 1
	g.collision_mask = 0
	var frame := g._part("gantry")
	for m: MeshInstance3D in frame.find_children("*", "MeshInstance3D", true, false):
		var s := CollisionShape3D.new()
		s.shape = m.mesh.create_trimesh_shape()
		g.add_child(s)
	var round_ := CollisionShape3D.new()  # (the mould, or the bell under the beam)
	var can := CylinderShape3D.new()
	can.radius = 0.85
	can.height = 2.0
	round_.shape = can
	round_.position.y = 1.0
	g.add_child(round_)
	g.mould = g._part("mould")
	g.pot = g._part("crucible")
	g.pot.position = POT
	g.bell = GreatBell.make()
	g.add_child(g.bell)
	g._chain = g._rod()
	g._straps = g._rod()
	return g


func _part(id: String) -> Node3D:
	var n := (load(PARTS % id) as PackedScene).instantiate() as Node3D
	n.name = id.capitalize()
	add_child(n)
	for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		m.visibility_range_end = 120.0
	return n


## A length of chain, seen as a dark iron rod.
func _rod() -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.018
	c.bottom_radius = 0.018
	c.height = 1.0
	c.radial_segments = 8
	c.rings = 1
	m.mesh = c
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color("2b2724")
	iron.metallic = 0.4
	iron.roughness = 0.6
	m.material_override = iron
	add_child(m)
	return m


func _ready() -> void:
	Bell.changed.connect(settle)
	settle()


## As it stands now, by Bell.
func settle() -> void:
	if staged:
		return
	var cast := Bell.is_cast()
	mould.visible = not cast
	pot.visible = not cast
	pot.position = POT
	pot.rotation = Vector3.ZERO
	bell.visible = cast
	hang_bell(HANGS)


## Hangs the bell at `at`, the chain with it.
func hang_bell(at: Vector3) -> void:
	bell.position = at
	_reach(_straps, at)
	_straps.visible = bell.visible
	_reach(_chain, pot.position + Vector3.UP * 0.46)
	_chain.visible = pot.visible


func _reach(rod: MeshInstance3D, to: Vector3) -> void:
	var up := maxf(BEAM_Y - to.y, 0.01)
	rod.position = Vector3(to.x, to.y + up / 2.0, to.z)
	rod.scale.y = up


func prompt() -> String:
	return "E  Look at the great bell" if Bell.is_cast() else "E  Cast the great bell"


func interact() -> void:
	if staged:
		return
	if Bell.is_cast():
		Villager.speech(self, "She's whole. An oak frame and a long rope, and she can go home: it's up on the noticeboard.")
		return
	BellPanel.open_for(self)


func set_highlighted(_on: bool) -> void:
	pass
