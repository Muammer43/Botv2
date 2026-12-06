extends TestCase
## Device-feedback fixes (v0.3.1): crash detection + log tail, renderer fallback, menu layout.

const TMP_FLAG := "user://test_session_flag.json"
const TMP_OVERRIDE := "user://test_renderer_override.cfg"
const TMP_LOG := "user://logs/zz_test_previous_run.log"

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
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://logs"))
	var f := FileAccess.open(TMP_LOG, FileAccess.WRITE)
	for i in 50:
		f.store_line("line %d" % i)
	f.store_string("LAST LINE")
	f.close()
	var tail := CrashGuard.previous_log_tail(5)
	assert_true(tail.ends_with("LAST LINE"), "ends with the last line")
	assert_false(tail.contains("line 10"), "only the tail")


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
