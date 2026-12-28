class_name RowanPanel
extends CanvasLayer
## Rowan asks, you answer (plans/ending.md, phase 6): his line and two buttons, low on the screen so
## you still see him. E, Esc or walking off closes it, and nothing changes.

const CLOSE_DISTANCE := 7.0

var who: RowanWalker
var _box: PanelContainer
var _line: Label
var _yes: Button
var _no: Button
var _closed_msec := -100000


static func ask(rowan: RowanWalker, line: String, yes: String, no: String) -> void:
	var tree := rowan.get_tree()
	var panel := tree.get_first_node_in_group("rowan_panel") as RowanPanel
	if panel == null:
		panel = RowanPanel.new()
		tree.current_scene.add_child(panel)
	if not panel.just_closed():
		panel.open(rowan, line, yes, no)


func _ready() -> void:
	add_to_group("rowan_panel")
	add_to_group("modal_panel")
	layer = 3
	_box = PanelContainer.new()
	var wood := NoticeboardPanel._box(NoticeboardPanel.WOOD, NoticeboardPanel.BRONZE, 3, 20)
	wood.set_corner_radius_all(6)
	_box.add_theme_stylebox_override("panel", wood)
	MenuUI.place(_box, Rect2(0.3, 0.68, 0.4, 0.2), true)
	add_child(_box)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	_box.add_child(col)
	col.add_child(NoticeboardPanel._label(Tutorial.ELDER_NAME, 24, NoticeboardPanel.GOLD, true))
	_line = NoticeboardPanel._label("", 19, NoticeboardPanel.LATER)
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_line)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.alignment = BoxContainer.ALIGNMENT_END
	col.add_child(row)
	_no = MenuUI.button("Later", answer.bind(false), 18)
	row.add_child(_no)
	_yes = MenuUI.button("Walk with him", answer.bind(true), 20)
	row.add_child(_yes)
	_box.visible = false


func is_open() -> bool:
	return who != null


func just_closed() -> bool:
	return Time.get_ticks_msec() - _closed_msec < 250


func open(rowan: RowanWalker, line: String, yes: String, no: String) -> void:
	who = rowan
	_line.text = "\"%s\"" % line
	_yes.text = yes
	_no.text = no
	_box.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.play_ui(&"open")


## The button you pressed.
func answer(yes: bool) -> void:
	var rowan := who
	close()
	if is_instance_valid(rowan):
		rowan.answer(yes)


func close() -> void:
	if who == null:
		return
	who = null
	_closed_msec = Time.get_ticks_msec()
	_box.visible = false
	Sfx.play_ui(&"close")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _input(event: InputEvent) -> void:
	if who and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("interact")):
		close()
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if who == null:
		return
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if not is_instance_valid(who) or player and player.global_position.distance_to(who.global_position) > CLOSE_DISTANCE:
		close()
