class_name PauseMenu
extends CanvasLayer
## Pause overlay: resume, save, settings, quit to menu, plus a short shift summary.
## Opens with the "pause" action or when the window loses focus.

var _root: Control
var _panel: PanelContainer
var _summary: Label
var _title: Label
var _settings: SettingsMenu
var _save_callback: Callable            # () -> bool, supplied by game_root
var _buttons: Array[Button] = []


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.theme = UITheme.get_theme()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.65)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_panel.custom_minimum_size = Vector2(420, 0)
	_root.add_child(_panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	_panel.add_child(vb)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 30)
	_title.add_theme_color_override("font_color", UITheme.ACCENT)
	vb.add_child(_title)
	_summary = Label.new()
	_summary.add_theme_font_size_override("font_size", 15)
	_summary.add_theme_color_override("font_color", UITheme.TEXT_DIM)
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_summary)
	_add_button(vb, "PAUSE_RESUME", resume)
	_add_button(vb, "PAUSE_SAVE", _on_save)
	_add_button(vb, "MENU_SETTINGS", _open_settings)
	_add_button(vb, "PAUSE_QUIT_MENU", _on_quit)
	_settings = SettingsMenu.new()
	_settings.visible = false
	_settings.closed.connect(func() -> void:
		_panel.visible = true
		_buttons[0].grab_focus())
	_root.add_child(_settings)
	Events.language_changed.connect(func(_l: String) -> void: _refresh_texts())
	_root.visible = false
	_refresh_texts()


func set_save_callback(cb: Callable) -> void:
	_save_callback = cb


func _add_button(parent: Control, key: String, cb: Callable) -> void:
	var b := Button.new()
	b.set_meta(&"key", key)
	b.pressed.connect(func() -> void:
		AudioManager.play_ui(&"ui_click")
		cb.call())
	b.mouse_entered.connect(func() -> void: AudioManager.play_ui(&"ui_hover", -14.0))
	parent.add_child(b)
	_buttons.append(b)


func _refresh_texts() -> void:
	_title.text = tr("PAUSE_TITLE")
	for b in _buttons:
		b.text = tr(b.get_meta(&"key"))
	var s := GameManager.stats
	_summary.text = "%s\n%s" % [
		tr("PAUSE_SEED") % GameManager.run_seed,
		tr("PAUSE_SUMMARY") % [s.reported, s.false_reports, s.missed]]


func is_open() -> bool:
	return _root.visible


func open() -> void:
	if GameManager.state != GameManager.State.PLAYING:
		return
	_refresh_texts()
	_root.visible = true
	_panel.visible = true
	_settings.visible = false
	GameManager.set_paused(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_buttons[0].grab_focus()


func resume() -> void:
	_root.visible = false
	_settings.visible = false
	GameManager.set_paused(false)
	if not TouchMode.is_touch_ui():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"pause"):
		return
	if _settings.is_capturing():
		return
	get_viewport().set_input_as_handled()
	if not _root.visible:
		open()
	elif _settings.visible:
		_settings._on_back()
	else:
		resume()


func _notification(what: int) -> void:
	if _root == null:
		return
	if (what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED) and not _root.visible:
		open()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:      # Android back button / gesture
		if _settings.is_capturing():
			return
		if not _root.visible:
			open()
		elif _settings.visible:
			_settings._on_back()
		else:
			resume()


func _open_settings() -> void:
	_panel.visible = false
	_settings.open()


func _on_save() -> void:
	var ok: bool = _save_callback.call() if _save_callback.is_valid() else false
	Events.notification_requested.emit(tr("PAUSE_SAVED") if ok else tr("PAUSE_SAVE_FAILED"), 2.5)
	_refresh_texts()


func _on_quit() -> void:
	if _save_callback.is_valid():
		_save_callback.call()    # autosave on exit
	GameManager.quit_to_menu()
