class_name SatchelScreen
extends PanelContainer
## The satchel (plans/satchel.md): every resource on shelves by kind (Items.KINDS), as big icon
## tiles with counts, and the one you pick, large, on the right: what it looks like, where it's
## found, what it's worth in trade, the projects that want it, and a Pin toggle for the HUD.
## Things never found show as a dark silhouette with a hint (a rare find shows nothing until
## found). Opened with I from play (PauseMenu) or the pause menu's Satchel button.

signal closed

const TILE := Vector2(104, 122)
const ICON := 84.0
const BIG_ICON := 200.0
## An unfound item's silhouette: the icon in one dark colour.
const SHADOW := Color(0.02, 0.015, 0.01, 0.75)

var selected: StringName = &""

var _shelves: VBoxContainer
var _tiles: Dictionary[StringName, Button] = {}
var _big_icon: TextureRect
var _name: Label
var _looks: Label
var _where: Label
var _worth: Label
var _wanted: Label
var _pin: Button
var _pin_note: Label


func _init() -> void:
	add_theme_stylebox_override("panel", MenuUI.box(MenuUI.BG, 24.0, MenuUI.BORDER))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	add_child(box)
	box.add_child(MenuUI.title("Satchel", 34))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(row)
	_shelves = VBoxContainer.new()
	_shelves.add_theme_constant_override("separation", 14)
	var scroll := MenuUI.scroll(_shelves)
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_stretch_ratio = 1.7
	row.add_child(scroll)
	row.add_child(_build_detail())
	var back := MenuUI.button("Back", func() -> void: closed.emit(), 19)
	back.size_flags_horizontal = Control.SIZE_SHRINK_END
	back.custom_minimum_size = Vector2(130, 0)
	box.add_child(back)
	visibility_changed.connect(func() -> void:
		if visible:
			refresh())


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		closed.emit()
		get_viewport().set_input_as_handled()


## Rebuilds the shelves (counts and found change while it's closed) and keeps the selection.
func refresh() -> void:
	for c in _shelves.get_children():
		c.queue_free()
	_tiles.clear()
	for kind in Items.KINDS:
		var ids: Array[StringName] = []
		for id in Items.of_kind(kind):
			if Satchel.is_found(id) or not Items.fact(id, "secret", false):
				ids.append(id)
		if ids.is_empty():
			continue
		var found := ids.filter(func(id: StringName) -> bool: return Satchel.is_found(id)).size()
		var head := HBoxContainer.new()
		head.add_child(MenuUI.label(Items.KINDS[kind], 22, MenuUI.ACCENT))
		var count := MenuUI.label("  %d of %d found" % [found, ids.size()], 15, MenuUI.DIM)
		count.size_flags_vertical = Control.SIZE_SHRINK_END
		head.add_child(count)
		_shelves.add_child(head)
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 10)
		flow.add_theme_constant_override("v_separation", 10)
		_shelves.add_child(flow)
		for id in ids:
			var tile := _tile(id)
			flow.add_child(tile)
			_tiles[id] = tile
	if selected == &"" or not _tiles.has(selected):
		selected = _first_tile()
	select(selected)


func _first_tile() -> StringName:
	for id in _tiles:  # the first held, else the first found, else the first
		if Inventory.count(id) > 0:
			return id
	for id in _tiles:
		if Satchel.is_found(id):
			return id
	return _tiles.keys()[0] if not _tiles.is_empty() else &""


func _tile(id: StringName) -> Button:
	var found := Satchel.is_found(id)
	var b := Button.new()
	b.toggle_mode = true
	b.custom_minimum_size = TILE
	b.tooltip_text = Items.display_name(id) if found else "Not found yet"
	b.add_theme_stylebox_override("normal", MenuUI.box(MenuUI.CARD, 6.0, Color.TRANSPARENT, 8))
	b.add_theme_stylebox_override("hover", MenuUI.box(MenuUI.CARD_SELECTED, 6.0, Color.TRANSPARENT, 8))
	b.add_theme_stylebox_override("pressed", MenuUI.box(MenuUI.CARD_SELECTED, 6.0, MenuUI.ACCENT, 8))
	b.add_theme_stylebox_override("hover_pressed", MenuUI.box(MenuUI.CARD_SELECTED, 6.0, MenuUI.ACCENT, 8))
	b.add_theme_stylebox_override("focus", MenuUI.box(Color.TRANSPARENT, 6.0, MenuUI.BORDER, 8))
	var icon := TextureRect.new()
	icon.texture = Items.icon(id)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.position = Vector2((TILE.x - ICON) / 2.0, 6)
	icon.size = Vector2(ICON, ICON)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not found:
		icon.modulate = SHADOW
	b.add_child(icon)
	var n := Inventory.count(id)
	var label := MenuUI.label(str(n) if found else "???", 18, Color.WHITE if n > 0 else MenuUI.DIM)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.position = Vector2(0, ICON + 6)
	label.size = Vector2(TILE.x, 26)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(label)
	if Satchel.is_pinned(id):
		var pin := MenuUI.label("●", 14, MenuUI.ACCENT)
		pin.position = Vector2(TILE.x - 20, 2)
		pin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(pin)
	b.pressed.connect(select.bind(id))
	return b


func _build_detail() -> Control:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", MenuUI.box(MenuUI.CARD, 18.0))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	card.add_child(box)
	_big_icon = TextureRect.new()
	_big_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_big_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_big_icon.custom_minimum_size = Vector2(BIG_ICON, BIG_ICON)
	box.add_child(_big_icon)
	_name = MenuUI.title("", 28)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_name)
	_looks = _para(18, Color(1, 0.95, 0.85))
	box.add_child(_looks)
	_where = _para(17, Color(1, 1, 1, 0.85))
	box.add_child(_where)
	box.add_child(MenuUI.spacer(2))
	_worth = _para(15, MenuUI.DIM)
	box.add_child(_worth)
	_wanted = _para(15, MenuUI.DIM)
	box.add_child(_wanted)
	var grow := Control.new()
	grow.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(grow)
	_pin = MenuUI.button("Pin to the screen", _toggle_pin, 18)
	box.add_child(_pin)
	_pin_note = _para(14, MenuUI.DIM)
	_pin_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_pin_note)
	return card


func _para(font_size: int, color: Color) -> Label:
	var l := MenuUI.label("", font_size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(240, 0)
	return l


## Shows `id` on the right (and marks its tile).
func select(id: StringName) -> void:
	selected = id
	for t in _tiles:
		_tiles[t].set_pressed_no_signal(t == id)
	if id == &"":
		return
	var found := Satchel.is_found(id)
	_big_icon.texture = Items.icon(id)
	_big_icon.modulate = Color.WHITE if found else SHADOW
	_name.text = Items.display_name(id) if found else "???"
	_looks.text = Items.fact(id, "looks") if found else "Not found yet."
	_where.text = Items.fact(id, "where") if found else Items.fact(id, "hint")
	var worth: float = Market.VALUES.get(id, 0.0)
	_worth.visible = found and worth > 0.0
	_worth.text = "In trade: worth %s at the market." % _logs(worth)
	var wanted := wanted_by(id)
	_wanted.visible = found and not wanted.is_empty()
	_wanted.text = "Wanted for: " + ", ".join(wanted.slice(0, 4)) + (", and more" if wanted.size() > 4 else "")
	_pin.visible = found
	_pin.text = "Unpin from the screen" if Satchel.is_pinned(id) else "Pin to the screen"
	_pin.disabled = not Satchel.is_pinned(id) and not Satchel.can_pin()
	_pin_note.visible = found
	_pin_note.text = ("The screen holds %d at most." % Satchel.MAX_PINS) if _pin.disabled else "Pinned ones stay on the screen while you play."


static func _logs(worth: float) -> String:
	if worth == 1.0:
		return "a log"
	if worth < 1.0:
		return "half a log"
	return ("%d logs" % worth) if is_equal_approx(worth, roundf(worth)) else ("%.1f logs" % worth)


## The open (not done) projects whose cost includes `id`, by title.
static func wanted_by(id: StringName) -> Array[String]:
	var out: Array[String] = []
	for p in Projects.all():
		if not p["done"] and (p["cost"] as Dictionary).has(id):
			out.append(p["title"])
	return out


func _toggle_pin() -> void:
	Satchel.set_pinned(selected, not Satchel.is_pinned(selected))
	refresh()
