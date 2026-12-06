class_name HUD
extends CanvasLayer
## In-game overlay: crosshair, interaction prompt, toasts, stamina bar,
## objective, subtitles and a developer overlay (F3). Purely reactive: it
## listens to Events and owns no game state.

var _prompt: Label
var _stamina: ProgressBar
var _toasts: VBoxContainer
var _objective: Label
var _subtitle: Label
var _debug: Label
var _flash_hint: Label
var _stamina_tween: Tween
var _subtitle_tween: Tween
var _debug_timer: Timer
var _objective_key := ""
var _objective_args: Array = []
var _anomaly_manager: AnomalyManager


func _ready() -> void:
	layer = 10
	_build()
	Events.interaction_focus_changed.connect(_on_focus)
	Events.notification_requested.connect(_on_notification)
	Events.subtitle_requested.connect(_on_subtitle)
	Events.stamina_changed.connect(_on_stamina)
	Events.objective_changed.connect(_on_objective)
	Events.flashlight_toggled.connect(_on_flashlight)
	Events.language_changed.connect(func(_l: String) -> void: _refresh_objective())
	Events.settings_changed.connect(func(key: String) -> void:
		if key == "controls/touch_ui":
			_refresh_objective()
		elif key == "debug/perf_overlay":
			_sync_overlay())
	_debug_timer = Timer.new()
	_debug_timer.wait_time = 0.4
	_debug_timer.timeout.connect(_update_debug)
	add_child(_debug_timer)
	_sync_overlay()


func bind_anomaly_manager(m: AnomalyManager) -> void:
	_anomaly_manager = m


func _build() -> void:
	var root := Control.new()
	root.theme = UITheme.get_theme()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var cross := ColorRect.new()
	cross.color = Color(0.9, 0.95, 0.85, 0.55)
	cross.custom_minimum_size = Vector2(4, 4)
	cross.set_anchors_preset(Control.PRESET_CENTER)
	cross.offset_left = -2
	cross.offset_right = 2
	cross.offset_top = -2
	cross.offset_bottom = 2
	cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(cross)

	_prompt = Label.new()
	_prompt.set_anchors_preset(Control.PRESET_CENTER)
	_prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt.offset_top = 40
	_prompt.offset_bottom = 70
	_prompt.offset_left = -300
	_prompt.offset_right = 300
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.add_theme_color_override("font_outline_color", Color.BLACK)
	_prompt.add_theme_constant_override("outline_size", 6)
	root.add_child(_prompt)

	_toasts = VBoxContainer.new()
	_toasts.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_toasts.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_toasts.offset_left = -480
	_toasts.offset_right = -24
	_toasts.offset_top = 24
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_toasts)

	_objective = Label.new()
	_objective.position = Vector2(24, 20)
	_objective.size = Vector2(520, 60)
	_objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_objective.add_theme_font_size_override("font_size", 16)
	_objective.add_theme_color_override("font_color", UITheme.TEXT_DIM)
	_objective.add_theme_color_override("font_outline_color", Color.BLACK)
	_objective.add_theme_constant_override("outline_size", 4)
	root.add_child(_objective)

	_stamina = ProgressBar.new()
	_stamina.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_stamina.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_stamina.offset_left = -110
	_stamina.offset_right = 110
	_stamina.offset_top = -46
	_stamina.offset_bottom = -38
	_stamina.show_percentage = false
	_stamina.max_value = 100.0
	_stamina.value = 100.0
	_stamina.modulate.a = 0.0
	_stamina.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_stamina)

	_subtitle = Label.new()
	_subtitle.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_subtitle.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_subtitle.offset_left = -400
	_subtitle.offset_right = 400
	_subtitle.offset_top = -110
	_subtitle.offset_bottom = -70
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.add_theme_color_override("font_outline_color", Color.BLACK)
	_subtitle.add_theme_constant_override("outline_size", 8)
	_subtitle.modulate.a = 0.0
	root.add_child(_subtitle)

	_flash_hint = Label.new()
	_flash_hint.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_flash_hint.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_flash_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_flash_hint.offset_left = -260
	_flash_hint.offset_right = -24
	_flash_hint.offset_top = -48
	_flash_hint.offset_bottom = -20
	_flash_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_flash_hint.add_theme_font_size_override("font_size", 16)
	_flash_hint.add_theme_color_override("font_color", UITheme.TEXT_DIM)
	_flash_hint.visible = false
	root.add_child(_flash_hint)

	if CrashGuard.diag_stage > 0:
		var banner := Label.new()
		banner.name = "DiagBanner"
		banner.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		banner.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		banner.offset_right = -110
		banner.offset_top = 22
		banner.text = tr("DIAG_BANNER") % [CrashGuard.diag_stage, CrashGuard.diag_names()]
		banner.add_theme_font_size_override("font_size", 15)
		banner.add_theme_color_override("font_color", Color(1.0, 0.7, 0.2))
		banner.add_theme_color_override("font_outline_color", Color.BLACK)
		banner.add_theme_constant_override("outline_size", 4)
		root.add_child(banner)

	_debug = Label.new()
	_debug.position = Vector2(24, 100)
	_debug.add_theme_font_size_override("font_size", 14)
	_debug.add_theme_color_override("font_color", Color(0.6, 1.0, 0.7))
	_debug.add_theme_color_override("font_outline_color", Color.BLACK)
	_debug.add_theme_constant_override("outline_size", 4)
	_debug.visible = false
	root.add_child(_debug)


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k and k.pressed and not k.echo and k.keycode == KEY_F3:
		set_debug_visible(not _debug.visible)


func _sync_overlay() -> void:
	set_debug_visible(bool(SettingsManager.get_value("debug/perf_overlay")))


func set_debug_visible(v: bool) -> void:
	_debug.visible = v
	if v:
		_debug_timer.start()
		_update_debug()
	else:
		_debug_timer.stop()


func _update_debug() -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var pos := player.global_position if player else Vector3.ZERO
	var m := PerfLogger.sample()
	var lines: PackedStringArray = [
		"KAT 13 v%s  (%s %s)" % [GameManager.VERSION, RenderingServer.get_current_rendering_method(),
			RenderingServer.get_current_rendering_driver_name()],
		"fps %d   cpu %.1f ms   physics %.1f ms" % [m.fps, m.process_ms, m.physics_ms],
		"draw %d   prims %d   objects %d   mem %.0f MB   vram %.0f MB" % [
			m.draw_calls, m.primitives, m.objects, m.static_mem_mb, m.vram_mb],
		"seed %d  night %d  play %.0fs" % [GameManager.run_seed, GameManager.night, GameManager.play_time],
		"pos %.1f %.1f %.1f" % [pos.x, pos.y, pos.z],
		"stats %s" % str(GameManager.stats),
	]
	if _anomaly_manager:
		lines.append(_anomaly_manager.describe())
	_debug.text = "\n".join(lines)


# ----------------------------------------------------------------- reactions

func _on_focus(prompt: String, _target: Node) -> void:
	if prompt == "":
		_prompt.text = ""
	else:
		_prompt.text = "[%s]  %s" % [SettingsManager.action_text(&"interact"), prompt]


func _on_notification(text: String, duration: float) -> void:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	_toasts.add_child(l)
	while _toasts.get_child_count() > 4:
		_toasts.get_child(0).queue_free()
		_toasts.remove_child(_toasts.get_child(0))
	var tw := l.create_tween()
	tw.tween_interval(duration)
	tw.tween_property(l, "modulate:a", 0.0, 0.6)
	tw.tween_callback(l.queue_free)


func _on_subtitle(text: String, duration: float) -> void:
	_subtitle.text = text
	_subtitle.modulate.a = 1.0
	if _subtitle_tween:
		_subtitle_tween.kill()
	_subtitle_tween = create_tween()
	_subtitle_tween.tween_interval(duration)
	_subtitle_tween.tween_property(_subtitle, "modulate:a", 0.0, 0.5)


func _on_stamina(value: float, max_value: float) -> void:
	_stamina.max_value = max_value
	_stamina.value = value
	if _stamina_tween:
		_stamina_tween.kill()
	if value >= max_value - 0.5:
		_stamina_tween = create_tween()
		_stamina_tween.tween_property(_stamina, "modulate:a", 0.0, 0.6)
	else:
		_stamina.modulate.a = 0.9


func _on_objective(text_key: String) -> void:
	_objective_key = text_key
	_refresh_objective()


func _refresh_objective() -> void:
	if _objective_key == "":
		_objective.text = ""
		return
	var text := tr(_objective_key)
	if "%s" in text:
		text = text % [SettingsManager.action_text(&"report")]
	_objective.text = text


func _on_flashlight(is_on: bool) -> void:
	_flash_hint.visible = is_on
	_flash_hint.text = "[%s] %s" % [SettingsManager.action_text(&"flashlight"), tr("HUD_FLASHLIGHT_ON")]
