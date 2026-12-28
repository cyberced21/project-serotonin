class_name BellPanel
extends CanvasLayer
## At Greta's mould (BellGantry): the line you choose for the great bell, what the casting costs, and
## the word to pour (plans/ending.md, phase 3). In the noticeboard's wood and paper.
## Frees the mouse while open; closes on E, Esc, a click beside it, or walking away.

const CLOSE_DISTANCE := 6.0

var gantry: BellGantry
var chosen := 0
var _shade: ColorRect
var _lines: Array[Button] = []
var _cost_box: VBoxContainer
var _cast: Button
var _closed_msec := -100000


static func open_for(g: BellGantry) -> void:
	var tree := g.get_tree()
	var panel := tree.get_first_node_in_group("bell_panel") as BellPanel
	if panel == null:
		panel = BellPanel.new()
		tree.current_scene.add_child(panel)
	if not panel.just_closed():
		panel.open(g)


func _ready() -> void:
	add_to_group("bell_panel")
	add_to_group("modal_panel")
	layer = 3
	_build()
	_shade.visible = false
	Inventory.changed.connect(func(_i: StringName, _c: int) -> void: _refresh())


func is_open() -> bool:
	return gantry != null


func just_closed() -> bool:
	return Time.get_ticks_msec() - _closed_msec < 250


func open(g: BellGantry) -> void:
	gantry = g
	_shade.visible = true
	_refresh()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.play_ui(&"open")


func close() -> void:
	if gantry == null:
		return
	gantry = null
	_closed_msec = Time.get_ticks_msec()
	_shade.visible = false
	Sfx.play_ui(&"close")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func choose(i: int) -> void:
	chosen = i
	Sfx.play_ui(&"click")
	_refresh()


func cast() -> void:
	var g := gantry
	if g == null or not Projects.can_pay(Bell.CAST):
		return
	close()
	BellScene.cast(g, chosen)


func _input(event: InputEvent) -> void:
	if gantry and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("interact")):
		close()
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if gantry == null:
		return
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if not is_instance_valid(gantry) or (player and player.global_position.distance_to(gantry.global_position) > CLOSE_DISTANCE):
		close()


func _build() -> void:
	_shade = ColorRect.new()
	_shade.color = Color(0, 0, 0, 0.5)
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and (e as InputEventMouseButton).pressed:
			close())
	add_child(_shade)
	var frame := PanelContainer.new()
	var wood := NoticeboardPanel._box(NoticeboardPanel.WOOD, NoticeboardPanel.BRONZE, 3, 20)
	wood.set_corner_radius_all(6)
	frame.add_theme_stylebox_override("panel", wood)
	MenuUI.place(frame, Rect2(0.27, 0.16, 0.46, 0.68))
	_shade.add_child(frame)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	frame.add_child(box)
	box.add_child(NoticeboardPanel._label("The great bell", 30, NoticeboardPanel.GOLD, true))
	box.add_child(_text("Greta: \"The mould's ready. She keeps her old words on the back: I CALL THEM HOME. But a new bell gets a new line. What should she say?\"", 17, NoticeboardPanel.LATER))
	var group := ButtonGroup.new()
	for i in Bell.LINES.size():
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.text = Bell.LINES[i]
		b.custom_minimum_size.y = 48
		b.size_flags_vertical = Control.SIZE_EXPAND_FILL
		b.add_theme_font_override("font", MapView.map_font(true))
		b.add_theme_font_size_override("font_size", 20)
		for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
			var on := state.contains("pressed")
			b.add_theme_stylebox_override(state, NoticeboardPanel._box(NoticeboardPanel.PAPER if on else NoticeboardPanel.TAB.lightened(0.08 if state == "hover" else 0.0),
					NoticeboardPanel.GOLD if on else NoticeboardPanel.BRONZE, 3 if on else 1, 8))
			b.add_theme_color_override("font_%scolor" % ("" if state == "normal" else state + "_"), NoticeboardPanel.INK if on else NoticeboardPanel.GOLD)
		b.pressed.connect(choose.bind(i))
		box.add_child(b)
		_lines.append(b)
	var note := NoticeboardPanel._paper()
	box.add_child(note)
	_cost_box = VBoxContainer.new()
	note.add_child(_cost_box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	var hint := NoticeboardPanel._label("E / Esc close", 15, Color(NoticeboardPanel.GOLD, 0.6))
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(hint)
	row.add_child(MenuUI.button("Track", func() -> void:
		Satchel.track(Bell.CAST)
		close(), 17))
	_cast = MenuUI.button("Cast her", cast, 20)
	row.add_child(_cast)


func _text(text: String, size: int, color: Color) -> Label:
	var l := NoticeboardPanel._label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _refresh() -> void:
	if gantry == null:
		return
	for i in _lines.size():
		_lines[i].set_pressed_no_signal(i == chosen)
	for c in _cost_box.get_children():
		c.queue_free()
	var p := Projects.get_project(Bell.CAST)
	_cast.disabled = not Projects.can_pay(Bell.CAST)
	if p.is_empty():
		return
	_cost_box.add_child(NoticeboardPanel._label("New metal to go with the old, and coal to melt it", 16, NoticeboardPanel.INK, true))
	_cost_box.add_child(NoticeboardPanel._cost(p["cost"]))
