class_name ResourceStrip
extends Control
## The HUD's calm resource corner (plans/satchel.md), top-left. Nothing sits there by default:
##   pins: up to Satchel.MAX_PINS items that stay: the tracked project's needs ("12 / 40", gold
##     once you have enough) and whatever you pinned from the satchel (just the count);
##   pickup toasts: under the pins, "+3 Pine logs" slides in when you gather something, keeps
##     adding up while you go on gathering it, and fades a few seconds after the last one.

const ICON := 36.0
const ROW := 42.0
const MARGIN := 16.0
## Seconds a pickup toast stays after its last pickup, then the fade.
const LINGER := 3.5
const FADE := 0.8
## The most toasts at once: an older one makes room.
const MAX_TOASTS := 4
## A pinned need met: the count turns this colour.
const MET := Color("ffd27a")

var _pins: VBoxContainer
var _toasts: VBoxContainer
## item -> its toast: {row, label, amount, tween}
var _live: Dictionary[StringName, Dictionary] = {}
var _counts: Dictionary[StringName, int] = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	position = Vector2(MARGIN, MARGIN)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)
	_pins = VBoxContainer.new()
	_pins.add_theme_constant_override("separation", 4)
	column.add_child(_pins)
	_toasts = VBoxContainer.new()
	_toasts.add_theme_constant_override("separation", 4)
	column.add_child(_toasts)
	for item in Inventory.items:
		_counts[item] = Inventory.count(item)
	Inventory.changed.connect(_on_changed)
	Satchel.pins_changed.connect(refresh_pins)
	refresh_pins()


## Rebuilds the pinned rows (cheap: five at most).
func refresh_pins() -> void:
	for c in _pins.get_children():
		c.queue_free()
	for pin in Satchel.pins():
		var item: StringName = pin["item"]
		var need: int = pin["need"]
		var have := Inventory.count(item)
		var text := str(have) if need <= 0 else "%d / %d" % [have, need]
		var row := _row(item, text, MET if need > 0 and have >= need else Color.WHITE)
		row.set_meta("item", item)
		_pins.add_child(row)


func pin_count() -> int:
	return _pins.get_child_count()


## The live toasts' texts, oldest first (for tests).
func toast_texts() -> Array[String]:
	var out: Array[String] = []
	for item in _live:
		out.append((_live[item]["label"] as Label).text)
	return out


func _row(item: StringName, text: String, colour: Color) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var icon := TextureRect.new()
	icon.texture = Items.icon(item)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(ICON, ICON)
	row.add_child(icon)
	var label := _label(text, colour)
	row.add_child(label)
	row.custom_minimum_size = Vector2(0, ROW)
	return row


func _label(text: String, colour: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_color", colour)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l


func _on_changed(item: StringName, count: int) -> void:
	var delta: int = count - _counts.get(item, 0)
	_counts[item] = count
	for row in _pins.get_children():
		if row.get_meta("item", &"") == item:
			refresh_pins()
			break
	if delta > 0:
		_toast(item, delta)


func _toast(item: StringName, amount: int) -> void:
	if _live.has(item):
		var t: Dictionary = _live[item]
		t["amount"] += amount
		(t["label"] as Label).text = _toast_text(item, t["amount"])
		var row := t["row"] as Control
		row.modulate.a = 1.0
		row.scale = Vector2(1.08, 1.08)
		create_tween().tween_property(row, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_SINE)
		_fade_later(item)
		return
	while _live.size() >= MAX_TOASTS:
		_drop(_live.keys()[0])
	var row := _row(item, _toast_text(item, amount), Color(1, 1, 1, 0.92))
	row.pivot_offset = Vector2(0, ROW / 2.0)
	_toasts.add_child(row)
	_live[item] = {"row": row, "label": row.get_child(1), "amount": amount, "tween": null}
	# slide in from the left
	row.modulate.a = 0.0
	var slide := row.create_tween().set_parallel()
	slide.tween_property(row, "modulate:a", 1.0, 0.25)
	_fade_later(item)


func _toast_text(item: StringName, amount: int) -> String:
	return "+%d  %s" % [amount, Items.display_name(item)]


func _fade_later(item: StringName) -> void:
	var t: Dictionary = _live[item]
	if t["tween"] != null and (t["tween"] as Tween).is_valid():
		(t["tween"] as Tween).kill()
	var row := t["row"] as Control
	var tween := row.create_tween()
	tween.tween_interval(LINGER)
	tween.tween_property(row, "modulate:a", 0.0, FADE)
	tween.tween_callback(_drop.bind(item))
	t["tween"] = tween


func _drop(item: StringName) -> void:
	if not _live.has(item):
		return
	var row := _live[item]["row"] as Control
	_live.erase(item)
	if is_instance_valid(row):
		row.queue_free()
