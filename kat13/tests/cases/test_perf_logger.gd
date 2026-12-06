extends TestCase
## Device test kit: performance sample, CSV log and the on-screen overlay setting.

const TMP := "user://test_perf_log.csv"


func after_each() -> void:
	SettingsManager.set_value("debug/perf_overlay", false)
	if FileAccess.file_exists(TMP):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))


func test_overlay_defaults_to_off() -> void:
	assert_eq(SettingsManager.SCHEMA["debug/perf_overlay"][0], false, "off by default")


func test_sample_has_all_fields() -> void:
	var s := PerfLogger.sample()
	for k in ["fps", "process_ms", "physics_ms", "draw_calls", "primitives", "nodes", "objects",
			"static_mem_mb", "vram_mb", "anomalies", "night"]:
		assert_true(s.has(k), "sample has %s" % k)
	assert_true(s.static_mem_mb > 0.0, "static memory measured")


func test_device_info_complete() -> void:
	var d := PerfLogger.device_info()
	for k in ["game_version", "engine", "os", "model", "gpu", "rendering_method", "rendering_driver",
			"window", "graphics_preset", "render_scale", "fps_cap", "user_dir"]:
		assert_true(d.has(k), "device info has %s" % k)
	assert_eq(d.fps_cap, SettingsManager.get_value("graphics/fps_cap"), "settings are recorded")


func test_logger_writes_header_and_rows() -> void:
	var l := PerfLogger.new()
	add_child(l)
	assert_false(l.logging, "idle while the setting is off")
	assert_true(l.start_logging(TMP), "opens the file")
	l._on_tick()
	l._on_tick()
	l.stop_logging()
	assert_eq(l.rows_written, 2, "two rows")
	var f := FileAccess.open(TMP, FileAccess.READ)
	var text := f.get_as_text()
	f.close()
	assert_true(text.contains("# model="), "device info in header")
	assert_true(text.contains("# fps_cap="), "settings in header")
	assert_true(text.contains(PerfLogger.HEADER), "csv header")
	var data_rows := 0
	for line in text.split("\n"):
		if line != "" and not line.begins_with("#") and line != PerfLogger.HEADER:
			data_rows += 1
			assert_eq(line.split(",").size(), PerfLogger.HEADER.split(",").size(), "column count")
	assert_eq(data_rows, 2, "data rows in file")
	l.queue_free()


func test_setting_toggles_logger_and_overlay() -> void:
	var game := TestHelpers.GAME_SCENE.instantiate() as GameRoot
	game.capture_mouse = false
	game.anomaly_options = {"count": 0}
	add_child(game)
	await wait_physics(3)
	assert_false(game.perf_logger.logging, "off at start")
	assert_false(game.hud._debug.visible, "overlay hidden")
	SettingsManager.set_value("debug/perf_overlay", true)
	assert_true(game.perf_logger.logging, "logging started by the setting")
	assert_true(game.hud._debug.visible, "overlay visible")
	SettingsManager.set_value("debug/perf_overlay", false)
	assert_false(game.perf_logger.logging, "logging stopped")
	assert_false(game.hud._debug.visible, "overlay hidden again")
	game.queue_free()
	await wait_frames(2)
