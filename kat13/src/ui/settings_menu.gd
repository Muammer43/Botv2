class_name SettingsMenu
extends Control
## Settings screen (Graphics / Audio / Controls / Accessibility / Language),
## including keyboard rebinding. Built in code so every row is generated from
## SettingsManager.SCHEMA keys; rebuilt on language change.

signal closed

const LANGS := ["", "en", "tr"]

var _tabs: TabContainer
var _capturing := &""
var _capture_button: Button
var _rebuilding := false
var _first_focus: Control


func _ready() -> void:
	theme = UITheme.get_theme()
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Events.language_changed.connect(func(_l: String) -> void: _rebuild())
	_rebuild()


func open() -> void:
	visible = true
	if _first_focus:
		_first_focus.grab_focus()


func _rebuild() -> void:
	if _rebuilding:
		return
	_rebuilding = true
	var keep_tab := _tabs.current_tab if _tabs else 0
	for c in get_children():
		c.queue_free()
		remove_child(c)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.custom_minimum_size = Vector2(900 if TouchMode.is_touch_ui() else 760, 540)
	add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	panel.add_child(vb)
	var title := Label.new()
	title.text = tr("SET_TITLE")
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", UITheme.ACCENT)
	vb.add_child(title)

	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(_tabs)
	_build_graphics(_page(tr("SET_TAB_GRAPHICS")))
	_build_audio(_page(tr("SET_TAB_AUDIO")))
	_build_controls(_page(tr("SET_TAB_CONTROLS")))
	_build_touch(_page(tr("SET_TAB_TOUCH")))
	_build_access(_page(tr("SET_TAB_ACCESS")))
	_build_language(_page(tr("SET_TAB_LANGUAGE")))
	_tabs.current_tab = clampi(keep_tab, 0, _tabs.get_tab_count() - 1)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	vb.add_child(row)
	var reset := Button.new()
	reset.text = tr("SET_RESET_DEFAULTS")
	reset.pressed.connect(func() -> void:
		AudioManager.play_ui(&"ui_click")
		SettingsManager.reset_to_defaults()
		_rebuild())
	row.add_child(reset)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	var back := Button.new()
	back.text = tr("SET_BACK")
	back.custom_minimum_size = Vector2(160, 0)
	back.pressed.connect(_on_back)
	row.add_child(back)
	_first_focus = back
	_rebuilding = false


func _on_back() -> void:
	AudioManager.play_ui(&"ui_click")
	visible = false
	closed.emit()


func _page(title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tabs.add_child(scroll)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 10)
	scroll.add_child(v)
	return v


func _row(parent: Control, label_text: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	parent.add_child(h)
	var l := Label.new()
	l.text = label_text
	l.custom_minimum_size = Vector2(300, 0)
	h.add_child(l)
	return h


func _slider(parent: Control, label_key: String, setting: String, lo: float, hi: float, step: float, percent: bool) -> void:
	var h := _row(parent, tr(label_key))
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = float(SettingsManager.get_value(setting))
	s.custom_minimum_size = Vector2(240, 24)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(s)
	var val := Label.new()
	val.custom_minimum_size = Vector2(70, 0)
	h.add_child(val)
	var fmt := func(v: float) -> String: return ("%d%%" % roundi(v * 100.0)) if percent else ("%.1f" % v if step < 1.0 else "%d" % int(v))
	val.text = fmt.call(s.value)
	s.value_changed.connect(func(v: float) -> void:
		val.text = fmt.call(v)
		SettingsManager.set_value(setting, v))


func _check(parent: Control, label_key: String, setting: String) -> void:
	var c := CheckBox.new()
	c.text = tr(label_key)
	c.button_pressed = bool(SettingsManager.get_value(setting))
	c.toggled.connect(func(on: bool) -> void:
		AudioManager.play_ui(&"ui_click", -8.0)
		SettingsManager.set_value(setting, on))
	parent.add_child(c)


func _option(parent: Control, label_key: String, setting: String, items: Array, values: Array = []) -> void:
	var h := _row(parent, tr(label_key))
	var o := OptionButton.new()
	o.custom_minimum_size = Vector2(240, 0)
	for it in items:
		o.add_item(tr(it))
	var current: Variant = SettingsManager.get_value(setting)
	var idx := values.find(current) if not values.is_empty() else int(current)
	o.select(maxi(idx, 0))
	o.item_selected.connect(func(i: int) -> void:
		SettingsManager.set_value(setting, values[i] if not values.is_empty() else i)
		if setting == "graphics/preset":
			_rebuild())
	h.add_child(o)


func _build_graphics(p: VBoxContainer) -> void:
	_option(p, "SET_PRESET", "graphics/preset", ["SET_PRESET_LOW", "SET_PRESET_MED", "SET_PRESET_HIGH"])
	_option(p, "SET_SHADOWS", "graphics/shadows", ["SET_SHADOWS_OFF", "SET_SHADOWS_FLASH", "SET_SHADOWS_ALL"])
	_option(p, "SET_MSAA", "graphics/msaa", ["SET_OFF", "SET_MSAA_2X", "SET_MSAA_4X"])
	_slider(p, "SET_RENDER_SCALE", "graphics/render_scale", 0.5, 1.0, 0.05, true)
	_option(p, "SET_FPS", "graphics/fps_cap", ["SET_FPS_30", "SET_FPS_60"], [30, 60])
	_slider(p, "SET_FOV", "graphics/fov", 60, 100, 1, false)
	_slider(p, "SET_BRIGHTNESS", "graphics/brightness", 0.6, 1.8, 0.05, true)
	if not TouchMode.is_native_mobile():      # window management does not exist on phones
		_check(p, "SET_FULLSCREEN", "graphics/fullscreen")
		_check(p, "SET_VSYNC", "graphics/vsync")
	_check(p, "SET_PERF_OVERLAY", "debug/perf_overlay")
	# Renderer fallback (not a SettingsManager key: it lives in user://renderer_override.cfg and
	# is read by the engine at start-up, so it needs a restart).
	var r := CheckBox.new()
	r.name = "VulkanRenderer"
	r.text = tr("SET_VULKAN_RENDERER")
	r.button_pressed = CrashGuard.vulkan_renderer_requested()
	r.toggled.connect(func(on: bool) -> void:
		AudioManager.play_ui(&"ui_click", -8.0)
		CrashGuard.request_renderer("mobile" if on else ""))
	p.add_child(r)
	var diag := Button.new()
	diag.name = "ResetDiag"
	diag.text = tr("SET_DIAG_RESET") % [CrashGuard.diag_stage, CrashGuard.diag_names()]
	diag.disabled = CrashGuard.diag_stage == 0
	diag.pressed.connect(func() -> void:
		CrashGuard.set_diag_stage(0)
		_rebuild())
	p.add_child(diag)
	var note := Label.new()
	note.text = tr("SET_RENDERER_NOTE") % RenderingServer.get_current_rendering_method()
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 16)
	note.add_theme_color_override("font_color", UITheme.TEXT_DIM)
	p.add_child(note)


func _build_audio(p: VBoxContainer) -> void:
	_slider(p, "SET_VOL_MASTER", "audio/master", 0.0, 1.0, 0.05, true)
	_slider(p, "SET_VOL_MUSIC", "audio/music", 0.0, 1.0, 0.05, true)
	_slider(p, "SET_VOL_SFX", "audio/sfx", 0.0, 1.0, 0.05, true)
	_slider(p, "SET_VOL_AMBIENCE", "audio/ambience", 0.0, 1.0, 0.05, true)
	_slider(p, "SET_VOL_VOICE", "audio/voice", 0.0, 1.0, 0.05, true)


func _build_touch(p: VBoxContainer) -> void:
	_option(p, "SET_TOUCH_MODE", "controls/touch_ui", ["SET_TOUCH_AUTO", "SET_TOUCH_ON", "SET_TOUCH_OFF"])
	_slider(p, "SET_TOUCH_LOOK", "controls/touch_look_sensitivity", 0.2, 3.0, 0.1, false)
	_option(p, "SET_TOUCH_STICK", "controls/touch_stick_mode", ["SET_TOUCH_STICK_FLOATING", "SET_TOUCH_STICK_FIXED"])
	_slider(p, "SET_TOUCH_SCALE", "controls/touch_button_scale", 0.7, 1.5, 0.05, true)
	_slider(p, "SET_TOUCH_OPACITY", "controls/touch_opacity", 0.2, 1.0, 0.05, true)
	_check(p, "SET_LEFT_HANDED", "controls/left_handed")
	_check(p, "SET_INVERT_Y", "controls/invert_y")


func _build_controls(p: VBoxContainer) -> void:
	_slider(p, "SET_GAMEPAD_SENS", "controls/gamepad_sensitivity", 0.2, 3.0, 0.1, false)
	if TouchMode.is_native_mobile():
		return    # keyboard / mouse options are meaningless on a phone
	_slider(p, "SET_MOUSE_SENS", "controls/mouse_sensitivity", 0.1, 3.0, 0.1, false)
	_check(p, "SET_INVERT_Y", "controls/invert_y")
	_check(p, "SET_CROUCH_TOGGLE", "controls/crouch_toggle")
	var hint := Label.new()
	hint.text = tr("SET_REBIND_HINT")
	hint.add_theme_color_override("font_color", UITheme.TEXT_DIM)
	hint.add_theme_font_size_override("font_size", 16)
	p.add_child(hint)
	for action in InputDefaults.REBINDABLE:
		var h := _row(p, tr("ACTION_" + String(action).to_upper()))
		var b := Button.new()
		b.custom_minimum_size = Vector2(200, 0)
		b.text = SettingsManager.action_text(action)
		b.pressed.connect(_begin_capture.bind(action, b))
		h.add_child(b)
	var reset := Button.new()
	reset.text = tr("SET_RESET_BINDINGS")
	reset.pressed.connect(func() -> void:
		SettingsManager.reset_bindings()
		_rebuild())
	p.add_child(reset)


func _build_access(p: VBoxContainer) -> void:
	_check(p, "SET_CAMERA_MOTION", "accessibility/camera_motion")
	_check(p, "SET_REDUCE_FLASHING", "accessibility/reduce_flashing")
	_check(p, "SET_SUBTITLES", "audio/subtitles")


func _build_language(p: VBoxContainer) -> void:
	_option(p, "SET_LANGUAGE", "general/language", ["SET_LANG_AUTO", "SET_LANG_EN", "SET_LANG_TR"], LANGS)


# ----------------------------------------------------------------- rebinding

func _begin_capture(action: StringName, button: Button) -> void:
	AudioManager.play_ui(&"ui_click")
	_capturing = action
	_capture_button = button
	button.text = tr("SET_PRESS_KEY")


func _input(event: InputEvent) -> void:
	if _capturing == &"":
		return
	var ev: InputEvent = null
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ESCAPE or event.keycode == KEY_ESCAPE:
			_end_capture()
			get_viewport().set_input_as_handled()
			return
		ev = InputDefaults.make_key_event(event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode)
	elif event is InputEventMouseButton and event.pressed:
		var m := InputEventMouseButton.new()
		m.button_index = event.button_index
		ev = m
	if ev != null:
		SettingsManager.set_binding(_capturing, ev)
		_end_capture()
		get_viewport().set_input_as_handled()
		_rebuild()   # refresh the labels of a possibly swapped action


func _end_capture() -> void:
	if _capture_button and is_instance_valid(_capture_button):
		_capture_button.text = SettingsManager.action_text(_capturing)
	_capturing = &""
	_capture_button = null


func is_capturing() -> bool:
	return _capturing != &""
