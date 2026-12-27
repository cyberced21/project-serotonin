class_name MarketStall
extends Prop
## The market stall in the square (plans/market.md), a village project: a striped awning over a
## counter of goods, the stallkeeper behind it. Look at it and press E to barter (MarketPanel).

const KEEPER := preload("res://models/people/keeper.glb")
## How near you come before she looks up.
const NOTICES := 6.0
const MODEL := preload("res://models/village/props/market_stall.glb")


func _init() -> void:
	model = MODEL
	snap_to_ground = true


var _keeper: PersonBody
var _mood_in := 0.0


func _ready() -> void:
	super()
	add_to_group("market_stall")
	var spot := Node3D.new()
	spot.name = "Keeper"
	add_child(spot)
	spot.position = Vector3(0.3, 0.0, -0.75)  # behind the counter, facing the square
	var keeper := KEEPER.instantiate() as Node3D
	spot.add_child(keeper)
	_keeper = PersonBody.of(keeper)


## Behind her counter: a word and a look for you, else folding her arms or seeing to the goods.
func _process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null or _keeper == null:
		return
	var to := _keeper.skeleton.global_basis.inverse() * (player.global_position + Vector3.UP * 1.5 - _keeper.eyes())
	var yaw := atan2(to.x, to.z)
	var near := to.length() < NOTICES and absf(yaw) < 1.7
	_keeper.look(clampf(yaw, -1.0, 1.0) if near else 0.0, clampf(-atan2(to.y, Vector2(to.x, to.z).length()), -0.4, 0.4) if near else 0.15)
	_keeper.joy = 0.4 if near else 0.0
	_mood_in -= delta
	if _mood_in <= 0.0:
		_mood_in = randf_range(5.0, 11.0)
		_keeper.play((&"offer" if randf() < 0.5 else &"idle") if near else ([&"idle", &"fold_arms", &"idle"] as Array[StringName]).pick_random())


## Shown under the crosshair (player.gd treats anything with interact() like a villager).
func prompt() -> String:
	var trader := get_tree().get_first_node_in_group("trader")
	return "E  Trade at the market" + ("  (the trader's in: better rates)" if trader and trader.call("is_in") else "")


func interact() -> void:
	MarketPanel.open_for(self)


func set_highlighted(on: bool) -> void:
	for g in find_children("*", "GeometryInstance3D", true, false):
		(g as GeometryInstance3D).set_instance_shader_parameter("highlight", 1.0 if on else 0.0)
		OldTownLook.highlight(g, on)
