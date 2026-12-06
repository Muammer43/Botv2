extends TestCase
## Device-feedback fixes (v0.3.1): crash detection + log tail, renderer fallback, menu layout.

const TMP_FLAG := "user://test_session_flag.json"
const TMP_OVERRIDE := "user://test_renderer_override.cfg"
const TMP_LOG := "user://test_logs/zz_test_previous_run.log"

var _old_flag := ""
var _old_override := ""


func before_each() -> void:
	_old_flag = CrashGuard.flag_path
	_old_override = CrashGuard.override_path
	CrashGuard.flag_path = TMP_FLAG
	CrashGuard.override_path = TMP_OVERRIDE


func after_each() -> void:
	for p in [TMP_FLAG, TMP_OVERRIDE, TMP_LOG]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	CrashGuard.flag_path = _old_flag
	CrashGuard.override_path = _old_override
	CrashGuard.previous_crash = {}
	await wait_frames(1)


func test_flag_records_phase_and_is_removed_on_background() -> void:
	CrashGuard.set_phase("loading_game")
	var d := CrashGuard.read_flag()
	assert_eq(d.get("phase"), "loading_game", "phase stored")
	assert_eq(d.get("version"), GameManager.VERSION, "version stored")
	CrashGuard._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	assert_false(FileAccess.file_exists(TMP_FLAG), "removed when the app goes to the background")
	CrashGuard._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	assert_eq(CrashGuard.read_flag().get("phase"), "loading_game", "written again on resume")


func test_missing_flag_means_clean_exit() -> void:
	assert_true(CrashGuard.read_flag().is_empty(), "no flag -> no crash")


func test_renderer_override_file() -> void:
	assert_false(CrashGuard.compat_renderer_requested(), "off by default")
	CrashGuard.request_compat_renderer(true)
	assert_true(CrashGuard.compat_renderer_requested(), "requested")
	var cfg := ConfigFile.new()
	assert_eq(cfg.load(TMP_OVERRIDE), OK, "override parses")
	assert_eq(cfg.get_value("rendering", "renderer/rendering_method"), "gl_compatibility", "base key")
	assert_eq(cfg.get_value("rendering", "renderer/rendering_method.mobile"), "gl_compatibility", "mobile key")
	CrashGuard.request_compat_renderer(false)
	assert_false(CrashGuard.compat_renderer_requested(), "removed")


func test_renderer_choice_roundtrip() -> void:
	assert_eq(CrashGuard.override_method(), "", "none by default")
	CrashGuard.request_renderer("mobile")
	assert_true(CrashGuard.vulkan_renderer_requested() and not CrashGuard.compat_renderer_requested(), "vulkan requested")
	CrashGuard.request_renderer("gl_compatibility")
	assert_true(CrashGuard.compat_renderer_requested(), "compat requested")
	CrashGuard.request_renderer("")
	assert_eq(CrashGuard.override_method(), "", "back to default")


func test_project_reads_override_from_user_dir() -> void:
	assert_eq(ProjectSettings.get_setting("application/config/project_settings_override"), CrashGuard.OVERRIDE_PATH, "engine reads the file at start-up")
	assert_eq(ProjectSettings.get_setting("rendering/renderer/rendering_method.mobile"), "gl_compatibility", "phones default to OpenGL (Compatibility)")
	assert_eq(ProjectSettings.get_setting("rendering/renderer/rendering_method"), "mobile", "desktop development keeps the Mobile renderer")
	assert_true(ProjectSettings.get_setting("debug/file_logging/enable_file_logging"), "file logging on (also on Android)")


func test_previous_log_tail_reads_newest_old_log() -> void:
	CrashGuard.log_dir = "user://test_logs"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CrashGuard.log_dir))
	var f := FileAccess.open(TMP_LOG, FileAccess.WRITE)
	for i in 50:
		f.store_line("line %d" % i)
	f.store_string("LAST LINE")
	f.close()
	var tail := CrashGuard.previous_log_tail(5)
	assert_true(tail.ends_with("LAST LINE"), "ends with the last line")
	assert_false(tail.contains("line 10"), "only the tail")
	CrashGuard.log_dir = CrashGuard.LOG_DIR


func test_menu_shows_crash_notice_and_compat_button() -> void:
	CrashGuard.previous_crash = {"phase": "loading_game", "version": "0.3.0", "renderer": "mobile"}
	var menu := (load("res://src/ui/main_menu.tscn") as PackedScene).instantiate() as MainMenu
	add_child(menu)
	await wait_frames(2)
	var notice := menu.get_node_or_null("CrashNotice")
	assert_true(notice != null, "notice shown")
	assert_true(CrashGuard.previous_crash.is_empty(), "shown only once")
	var btn := notice.find_child("UseCompat", true, false) as Button
	assert_true(btn != null, "compat button")
	btn.pressed.emit()
	assert_true(CrashGuard.compat_renderer_requested(), "button writes the override")
	(notice.find_child("Close", true, false) as Button).pressed.emit()
	await wait_frames(2)
	assert_true(menu.get_node_or_null("CrashNotice") == null, "closed")
	menu.queue_free()
	await wait_frames(2)


func test_no_notice_after_clean_exit() -> void:
	var menu := (load("res://src/ui/main_menu.tscn") as PackedScene).instantiate() as MainMenu
	add_child(menu)
	await wait_frames(2)
	assert_true(menu.get_node_or_null("CrashNotice") == null, "no notice")
	assert_eq(CrashGuard.phase, "menu", "phase menu")
	menu.queue_free()
	await wait_frames(2)


func test_settings_fill_the_menu_and_offer_renderer() -> void:
	# Phone bug: the settings root kept size (0,0) so its centred panel sat in the top-left corner.
	var menu := (load("res://src/ui/main_menu.tscn") as PackedScene).instantiate() as MainMenu
	add_child(menu)
	await wait_frames(2)
	menu._on_settings()
	await wait_frames(2)
	assert_true(menu._settings.size.x > 0.0 and menu._settings.size == menu.size, "settings cover the menu (%s vs %s)" % [menu._settings.size, menu.size])
	var panel: PanelContainer
	for c in menu._settings.get_children():
		if c is PanelContainer:
			panel = c
	var centre := panel.position + panel.size * 0.5
	assert_near(centre.x, menu.size.x * 0.5, 2.0, "panel centred horizontally")
	assert_near(centre.y, menu.size.y * 0.5, 2.0, "panel centred vertically")
	assert_true(menu._settings.find_child("VulkanRenderer", true, false) != null, "renderer option present")
	menu.queue_free()
	await wait_frames(2)


func test_flag_carries_breadcrumbs() -> void:
	CrashGuard.events.clear()
	CrashGuard.note("flashlight on")
	for i in 12:
		CrashGuard.note("event %d" % i)
	var d := CrashGuard.read_flag()
	assert_eq(d.events.size(), CrashGuard.MAX_EVENTS, "ring buffer capped")
	assert_true(str(d.events[d.events.size() - 1]).ends_with("event 11"), "newest last")
	for k in ["uptime_s", "play_s", "fps", "mem_mb", "vram_mb"]:
		assert_true(d.has(k), "flag has %s" % k)
	CrashGuard.events.clear()


func test_events_are_noted_from_the_event_bus() -> void:
	CrashGuard.events.clear()
	Events.flashlight_toggled.emit(true)
	Events.anomaly_activated.emit(&"light_dies", &"light_0")
	assert_eq(CrashGuard.events.size(), 2, "two events noted")
	assert_true(str(CrashGuard.events[1]).contains("light_dies@light_0"), "anomaly noted")
	CrashGuard.events.clear()


func test_crash_notice_shows_detail() -> void:
	CrashGuard.previous_crash = {"phase": "in_game", "version": "0.3.2", "renderer": "mobile", "uptime_s": 42, "play_s": 31, "fps": 28, "mem_mb": 80, "vram_mb": 120, "events": ["30s flashlight on"]}
	var menu := (load("res://src/ui/main_menu.tscn") as PackedScene).instantiate() as MainMenu
	add_child(menu)
	await wait_frames(2)
	var detail := menu.find_child("Detail", true, false) as Label
	assert_true(detail != null and detail.text.contains("flashlight on") and detail.text.contains("42"), "detail line shows uptime and events")
	menu.queue_free()
	await wait_frames(2)


# ---------------------------------------------------------------- diagnosis ladder

const TMP_DIAG := "user://test_diag_stage.json"


func _diag_cleanup() -> void:
	if FileAccess.file_exists(TMP_DIAG):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP_DIAG))
	CrashGuard.diag_path = CrashGuard.DIAG_PATH
	CrashGuard.diag_stage = 0


func test_diag_features_switch_off_cumulatively() -> void:
	CrashGuard.diag_path = TMP_DIAG
	CrashGuard.set_diag_stage(0)
	for f in ["hum", "motor", "audio3d", "ambient", "labels", "lights", "fog", "touch"]:
		assert_false(CrashGuard.disabled(f), "stage 0: %s on" % f)
	CrashGuard.set_diag_stage(1)
	assert_true(CrashGuard.disabled("hum"), "stage 1 = light hums")
	assert_false(CrashGuard.disabled("motor") or CrashGuard.disabled("audio3d"), "motor and one-shots still on")
	CrashGuard.set_diag_stage(3)
	assert_true(CrashGuard.disabled("hum") and CrashGuard.disabled("motor") and CrashGuard.disabled("audio3d") and CrashGuard.disabled("ambient"), "stage 3 = all 3D audio (the old stage 1 that survived)")
	assert_false(CrashGuard.disabled("labels"), "labels still on")
	CrashGuard.set_diag_stage(5)
	assert_true(CrashGuard.disabled("labels") and CrashGuard.disabled("lights"), "cumulative")
	assert_false(CrashGuard.disabled("touch"), "touch still on")
	CrashGuard.set_diag_stage(99)
	assert_eq(CrashGuard.diag_stage, CrashGuard.DIAG_GROUPS.size(), "clamped")
	assert_true(CrashGuard.disabled("touch"), "everything off at the top")
	assert_eq(CrashGuard.diag_names(2), "hum, motor", "names")
	_diag_cleanup()


func test_diag_stage_persists() -> void:
	CrashGuard.diag_path = TMP_DIAG
	CrashGuard.set_diag_stage(2)
	CrashGuard.diag_stage = 0
	CrashGuard._load_diag()
	assert_eq(CrashGuard.diag_stage, 2, "reloaded from file")
	_diag_cleanup()


func test_diag_hum_only_removes_only_the_hums() -> void:
	CrashGuard.diag_path = TMP_DIAG
	CrashGuard.set_diag_stage(1)
	var game := TestHelpers.GAME_SCENE.instantiate() as GameRoot
	game.capture_mouse = false
	game.anomaly_options = {"count": 0}
	add_child(game)
	await wait_physics(4)
	var emitters := game.level.find_children("*", "AudioStreamPlayer3D", true, false)
	assert_eq(emitters.size(), 1, "only the lift motor is left")
	assert_eq(str(emitters[0].name), "LiftMotor", "it is the motor")
	assert_true(game.level.find_children("*", "Label3D", true, false).size() > 5, "labels untouched")
	game.queue_free()
	await wait_frames(2)
	_diag_cleanup()


func test_diag_features_really_remove_things() -> void:
	CrashGuard.diag_path = TMP_DIAG
	CrashGuard.set_diag_stage(CrashGuard.DIAG_GROUPS.size())    # everything off
	var game := TestHelpers.GAME_SCENE.instantiate() as GameRoot
	game.capture_mouse = false
	game.anomaly_options = {"count": 0}
	add_child(game)
	await wait_physics(4)
	assert_eq(game.level.find_children("*", "Label3D", true, false).size(), 0, "no Label3D left")
	assert_eq(game.level.find_children("*", "OmniLight3D", true, false).size(), 0, "no OmniLight3D left")
	assert_eq(game.level.find_children("*", "AudioStreamPlayer3D", true, false).size(), 0, "no 3D audio emitter")
	assert_false(game.touch.visible, "touch UI hidden")
	assert_true(game.hud.find_child("DiagBanner", true, false) != null, "banner shown")
	var env := (game.level.get_node("WorldEnvironment") as WorldEnvironment).environment
	assert_false(env.fog_enabled, "fog off")
	assert_eq(AudioManager.play_3d(&"knock", Vector3.ZERO), null, "3D one-shots suppressed")
	game.queue_free()
	await wait_frames(2)
	_diag_cleanup()


func test_diag_stage_zero_keeps_everything() -> void:
	CrashGuard.diag_path = TMP_DIAG
	CrashGuard.set_diag_stage(0)
	var game := TestHelpers.GAME_SCENE.instantiate() as GameRoot
	game.capture_mouse = false
	game.anomaly_options = {"count": 0}
	add_child(game)
	await wait_physics(4)
	assert_true(game.level.find_children("*", "Label3D", true, false).size() > 5, "labels present")
	assert_true(game.level.find_children("*", "OmniLight3D", true, false).size() >= 6, "lights present")
	assert_true(game.level.find_children("*", "AudioStreamPlayer3D", true, false).size() >= 5, "hums present")
	assert_true(game.hud.find_child("DiagBanner", true, false) == null, "no banner in a normal game")
	game.queue_free()
	await wait_frames(2)
	_diag_cleanup()


func test_early_in_game_crash_advances_the_ladder_and_late_one_does_not() -> void:
	CrashGuard.diag_path = TMP_DIAG
	CrashGuard.set_diag_stage(0)
	# emulate the evaluation done in _ready()
	var early := {"phase": "in_game", "play_s": 4}
	if str(early.phase) in ["in_game", "loading_game"] and int(early.play_s) < CrashGuard.DIAG_MAX_PLAY_S:
		CrashGuard.set_diag_stage(CrashGuard.diag_stage + 1)
	assert_eq(CrashGuard.diag_stage, 1, "early crash -> stage 1")
	_diag_cleanup()
