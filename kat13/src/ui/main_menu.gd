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
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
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
	CrashGuard.set_phase("menu")
	if not CrashGuard.previous_crash.is_empty():
		_show_crash_notice(CrashGuard.previous_crash)
		CrashGuard.clear_previous_crash()


func _build() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.015, 0.02, 0.02)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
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
	glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(glow)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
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


## Shown once after a run that ended unexpectedly: where it died, the end of its log, and a button
## that switches the next start to the OpenGL (Compatibility) renderer.
func _show_crash_notice(info: Dictionary) -> void:
	var layer := Control.new()
	layer.name = "CrashNotice"
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.8)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dim)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 60
	panel.offset_right = -60
	panel.offset_top = 40
	panel.offset_bottom = -40
	layer.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)
	var title := Label.new()
	title.text = tr("CRASH_TITLE")
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", UITheme.ACCENT)
	vb.add_child(title)
	var body := Label.new()
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.text = tr("CRASH_BODY") % [tr("CRASH_PHASE_" + String(info.get("phase", "?")).to_upper()),
		str(info.get("version", "?")), str(info.get("renderer", "?")), OS.get_model_name()]
	vb.add_child(body)
	var detail := Label.new()
	detail.name = "Detail"
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_theme_font_size_override("font_size", 16)
	detail.add_theme_color_override("font_color", UITheme.TEXT_DIM)
	var ev: Array = info.get("events", [])
	detail.text = tr("CRASH_DETAIL") % [int(info.get("uptime_s", 0)), int(info.get("play_s", 0)), int(info.get("fps", 0)),
		int(info.get("mem_mb", 0)), int(info.get("vram_mb", 0)), ", ".join(PackedStringArray(ev.slice(maxi(0, ev.size() - 5))))]
	vb.add_child(detail)
	var diag := Label.new()
	diag.name = "DiagInfo"
	diag.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	diag.add_theme_font_size_override("font_size", 16)
	diag.add_theme_color_override("font_color", Color(1.0, 0.7, 0.2))
	diag.text = tr("CRASH_DIAG") % [int(info.get("diag", 0)), CrashGuard.diag_names(int(info.get("diag", 0))),
		CrashGuard.diag_stage, CrashGuard.diag_names()]
	vb.add_child(diag)
	var log_box := TextEdit.new()
	log_box.name = "Log"
	log_box.editable = false
	log_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_box.add_theme_font_size_override("font_size", 14)
	var tail := CrashGuard.previous_log_tail(40)
	log_box.text = tail if tail != "" else tr("CRASH_NO_LOG")
	vb.add_child(log_box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	vb.add_child(row)
	if not CrashGuard.compat_renderer_requested() and not CrashGuard.is_compat_renderer_active():
		var gl := Button.new()
		gl.name = "UseCompat"
		gl.text = tr("CRASH_USE_COMPAT")
		gl.pressed.connect(func() -> void:
			CrashGuard.request_compat_renderer(true)
			gl.text = tr("CRASH_COMPAT_SET")
			gl.disabled = true)
		row.add_child(gl)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	var ok := Button.new()
	ok.name = "Close"
	ok.text = tr("CRASH_CLOSE")
	ok.custom_minimum_size = Vector2(160, 0)
	ok.pressed.connect(func() -> void:
		layer.queue_free()
		_buttons[&"new"].grab_focus())
	row.add_child(ok)
	ok.grab_focus.call_deferred()


func _on_settings() -> void:
	_menu_box.visible = false
	_settings.open()
