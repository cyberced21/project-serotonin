extends CanvasLayer
## The calm resource corner (top-left, ResourceStrip: pinned items and short-lived pickup toasts;
## everything else is in the satchel on I, plans/satchel.md), a controls hint, a context XP bar (bottom-centre) for the skill you just trained, and
## a level-up banner, and the time of day (top-right). Bottom-right, how many trophies you're
## carrying home for your wall (Trophies, plans/trophies.md).


const BAR_WIDTH := 320.0
## Distance from the bottom of the screen to the XP bar.
const BAR_BOTTOM := 90.0
const BAR_LINGER := 3.0
## How long the "ESC menu" hint stays at the bottom of the screen after a world opens.
const HINT_LINGER := 12.0

var strip: ResourceStrip

var _xp_panel: Control
var _xp_label: Label
var _xp_fill: ColorRect
var _xp_skill: StringName = &""
var _xp_level := 0
var _xp_fade_tween: Tween
var _xp_fill_tween: Tween

var _banner: Label
var _perk_line: Label  # under the banner: the perk this level brought (Perks)
var _banner_tween: Tween
var _trophies: Label



func _ready() -> void:
	add_to_group("hud")
	strip = ResourceStrip.new()
	add_child(strip)

	# every control is on the pause menu's Controls page: here, just how to get there, for a moment
	var hint := _make_label(16)
	hint.text = "ESC menu & controls  ·  I satchel  ·  K skills  ·  M map"
	hint.modulate = Color(1, 1, 1, 0.7)
	add_child(hint)
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_KEEP_SIZE, 16)
	hint.grow_vertical = Control.GROW_DIRECTION_BEGIN  # grows upward from the bottom edge
	var fade := create_tween()
	fade.tween_interval(HINT_LINGER)
	fade.tween_property(hint, "modulate:a", 0.0, 1.5)
	fade.tween_callback(hint.queue_free)

	_build_xp_bar()
	_build_banner()
	# the maps (scripts/map): what they draw, the round one in the corner (it shows the time of
	# day too), and the whole world on M
	add_child(MapData.new())
	add_child(Minimap.new())
	add_child(WorldMapScreen.new())
	add_child(TalentCards.new())

	_trophies = _make_label(20)
	_trophies.modulate = Trophies.FOUND_COLOR
	add_child(_trophies)
	_trophies.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_KEEP_SIZE, 18)
	_trophies.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_trophies.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_to_group("trophies_listener")
	trophies_changed.call_deferred()

	Skills.xp_gained.connect(_on_xp_gained)
	Skills.leveled_up.connect(_on_leveled_up)


## Trophies changed: the count of the ones you're carrying (hidden with none).
func trophies_changed() -> void:
	var n := Trophies.carried.size()
	_trophies.visible = n > 0
	_trophies.text = "%d troph%s to hang at home" % [n, "y" if n == 1 else "ies"]


func _make_label(font_size: int) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _build_xp_bar() -> void:
	_xp_panel = Control.new()
	_xp_panel.anchor_left = 0.5
	_xp_panel.anchor_right = 0.5
	_xp_panel.anchor_top = 1.0
	_xp_panel.anchor_bottom = 1.0
	_xp_panel.offset_left = -BAR_WIDTH / 2.0
	_xp_panel.offset_right = BAR_WIDTH / 2.0
	_xp_panel.offset_top = -BAR_BOTTOM
	_xp_panel.offset_bottom = -BAR_BOTTOM + 44
	_xp_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_xp_panel.modulate.a = 0.0
	add_child(_xp_panel)

	_xp_label = _make_label(22)
	_xp_label.size = Vector2(BAR_WIDTH, 30)
	_xp_label.position = Vector2(0, -4)
	_xp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_xp_panel.add_child(_xp_label)

	var back := ColorRect.new()
	back.color = Color(0, 0, 0, 0.55)
	back.position = Vector2(0, 30)
	back.size = Vector2(BAR_WIDTH, 12)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_xp_panel.add_child(back)

	_xp_fill = ColorRect.new()
	_xp_fill.position = Vector2(2, 32)
	_xp_fill.size = Vector2(0, 8)
	_xp_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_xp_panel.add_child(_xp_fill)


func _build_banner() -> void:
	_banner = _make_label(44)
	_banner.anchor_right = 1.0
	_banner.anchor_top = 0.25
	_banner.anchor_bottom = 0.25
	_banner.offset_bottom = 80
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.resized.connect(func() -> void: _banner.pivot_offset = _banner.size / 2.0)
	_banner.add_theme_constant_override("shadow_offset_x", 3)
	_banner.add_theme_constant_override("shadow_offset_y", 4)
	_banner.modulate.a = 0.0
	add_child(_banner)
	_perk_line = _make_label(24)
	_perk_line.anchor_right = 1.0
	_perk_line.anchor_top = 1.0
	_perk_line.anchor_bottom = 1.0
	_perk_line.offset_bottom = 34
	_perk_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_child(_perk_line)  # scales and fades with the banner


func _on_xp_gained(skill: StringName, _amount: int, _total: int) -> void:
	var lvl := Skills.level(skill)
	var lvl_text := "max" if lvl >= Skills.MAX_LEVEL else str(lvl)
	_xp_label.text = "%s %s" % [Skills.display_name(skill), lvl_text]
	_xp_fill.color = Skills.color(skill)

	var width := roundf((BAR_WIDTH - 4) * Skills.progress(skill))
	if _xp_fill_tween:
		_xp_fill_tween.kill()
	if skill != _xp_skill or lvl != _xp_level:
		_xp_fill.size.x = width  # new skill or new level: snap instead of animating backwards
	else:
		_xp_fill_tween = create_tween()
		_xp_fill_tween.tween_property(_xp_fill, "size:x", width, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_xp_skill = skill
	_xp_level = lvl

	# show, then fade out after a few seconds without XP
	if _xp_fade_tween:
		_xp_fade_tween.kill()
	_xp_panel.modulate.a = 1.0
	_xp_fade_tween = create_tween()
	_xp_fade_tween.tween_interval(BAR_LINGER)
	_xp_fade_tween.tween_property(_xp_panel, "modulate:a", 0.0, 0.4)


func _on_leveled_up(skill: StringName, lvl: int) -> void:
	var perk := Perks.perk_at(skill, lvl)
	announce("%s %d!" % [Skills.display_name(skill), lvl],
			"%s: %s" % [perk["name"], perk["text"]] if not perk.is_empty() else "", Skills.color(skill), &"level_up")


## The big centre banner, with a line under it: a level-up, a gift. `cue`: a Music moment cue.
func announce(title: String, line: String, color: Color, cue: StringName = &"") -> void:
	_banner.text = title
	_banner.add_theme_color_override("font_color", color)
	_perk_line.text = line
	if _banner_tween:
		_banner_tween.kill()
	_banner.modulate.a = 0.0
	_banner.scale = Vector2.ONE
	_banner_tween = create_tween()  # a soft fade in and out, no pop (plans/calm-feel.md)
	_banner_tween.tween_property(_banner, "modulate:a", 1.0, 0.5).set_trans(Tween.TRANS_SINE)
	_banner_tween.tween_interval(3.0)  # long enough to read the perk line
	_banner_tween.tween_property(_banner, "modulate:a", 0.0, 0.8).set_trans(Tween.TRANS_SINE)
	if cue != &"":
		Music.play_cue(cue)
