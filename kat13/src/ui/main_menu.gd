class_name MainMenu
extends Control
## Title screen: Continue / New Game (with optional seed) / Settings / Quit.

var _buttons: Dictionary = {}
var _title13: Label
var _seed: LineEdit
var _settings: SettingsMenu
var _menu_box: VBoxContainer
var _flicker_timer: Timer
var _labels: Dictionary = {}


func _ready() -> void:
	theme = UITheme.get_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = false
	_build()
	Events.language_changed.connect(func(_l: String) -> void: _refresh_texts())
	_refresh_texts()
	_flicker_timer = Timer.new()
	_flicker_timer.one_shot = true
	_flicker_timer.timeout.connect(_flicker)
	add_child(_flicker_timer)
	_flicker_timer.start(randf_range(2.0, 5.0))
	_buttons[&"continue" if SaveManager.has_save() else &"new"].grab_focus()
	AudioManager.play_ambience(&"room_tone", -14.0)


func _build() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.015, 0.02, 0.02)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	# Faint vertical "corridor" gradient for depth (no image assets).
	var grad := Gradient.new()
	grad.set_color(0, Color(0.0, 0.0, 0.0, 0.0))
	grad.set_color(1, Color(0.05, 0.08, 0.07, 0.55))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	var glow := TextureRect.new()
	glow.texture = gt
	glow.stretch_mode = TextureRect.STRETCH_SCALE
	glow.set_anchors_preset(Control.PRESET_FULL_RECT)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(glow)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 90)
	margin.add_theme_constant_override("margin_top", 70)
	margin.add_theme_constant_override("margin_bottom", 40)
	add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	margin.add_child(col)

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 22)
	col.add_child(title_row)
	var t1 := Label.new()
	t1.text = "KAT"
	t1.add_theme_font_size_override("font_size", 96)
	t1.add_theme_color_override("font_color", Color(0.78, 0.85, 0.72))
	title_row.add_child(t1)
	_title13 = Label.new()
	_title13.text = "13"
	_title13.add_theme_font_size_override("font_size", 96)
	_title13.add_theme_color_override("font_color", Color(0.75, 0.22, 0.18))
	title_row.add_child(_title13)
	var bar := ColorRect.new()
	bar.color = Color(0.45, 0.14, 0.11)
	bar.custom_minimum_size = Vector2(420, 3)
	bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_child(bar)
	_labels[&"subtitle"] = _label(col, 26, UITheme.TEXT_DIM)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 30)
	col.add_child(gap)

	_menu_box = VBoxContainer.new()
	_menu_box.add_theme_constant_override("separation", 10)
	_menu_box.custom_minimum_size = Vector2(340, 0)
	_menu_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_child(_menu_box)
	_buttons[&"continue"] = _button("MENU_CONTINUE", _on_continue)
	_buttons[&"new"] = _button("MENU_NEW_GAME", _on_new)
	_seed = LineEdit.new()
	_seed.max_length = 12
	_seed.custom_minimum_size = Vector2(0, 36)
	_menu_box.add_child(_seed)
	_buttons[&"settings"] = _button("MENU_SETTINGS", _on_settings)
	_buttons[&"quit"] = _button("MENU_QUIT", func() -> void: get_tree().quit())
	_buttons[&"quit"].visible = not TouchMode.is_native_mobile()   # phones leave via Home/Back, not an Exit button
	(_buttons[&"continue"] as Button).disabled = not SaveManager.has_save()

	var filler := Control.new()
	filler.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(filler)
	_labels[&"footer"] = _label(col, 14, UITheme.TEXT_DIM)

	_settings = SettingsMenu.new()
	_settings.visible = false
	_settings.closed.connect(func() -> void:
		_menu_box.visible = true
		_buttons[&"settings"].grab_focus())
	add_child(_settings)


func _label(parent: Control, size: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


func _button(key: String, cb: Callable) -> Button:
	var b := Button.new()
	b.set_meta(&"key", key)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, 44)
	b.pressed.connect(func() -> void:
		AudioManager.play_ui(&"ui_click")
		cb.call())
	b.mouse_entered.connect(func() -> void: AudioManager.play_ui(&"ui_hover", -14.0))
	_menu_box.add_child(b)
	return b


func _refresh_texts() -> void:
	for b: Button in _buttons.values():
		b.text = tr(b.get_meta(&"key"))
	_seed.placeholder_text = tr("MENU_SEED")
	(_labels[&"subtitle"] as Label).text = tr("GAME_SUBTITLE")
	(_labels[&"footer"] as Label).text = "v%s  -  %s" % [GameManager.VERSION, tr("MENU_PLACEHOLDER_NOTICE")]


func _flicker() -> void:
	if not SettingsManager.get_value("accessibility/reduce_flashing"):
		var tw := create_tween()
		for i in randi_range(2, 4):
			tw.tween_property(_title13, "modulate:a", randf_range(0.15, 0.5), 0.04)
			tw.tween_property(_title13, "modulate:a", 1.0, 0.07)
	_flicker_timer.start(randf_range(3.0, 8.0))


func _on_continue() -> void:
	if not GameManager.continue_game():
		(_labels[&"footer"] as Label).text = tr("MENU_LOAD_FAILED")
		(_buttons[&"continue"] as Button).disabled = true


func _on_new() -> void:
	GameManager.new_game(_seed.text)


func _on_settings() -> void:
	_menu_box.visible = false
	_settings.open()
