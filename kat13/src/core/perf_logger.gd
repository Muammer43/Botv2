class_name PerfLogger
extends Node
## Device test kit: while the setting "debug/perf_overlay" is on, samples engine monitors once a
## second and appends them to a CSV in user:// (flushed every few rows, so the file survives the
## app being killed). The numbers are only meaningful when the game runs on the target phone, which
## is why the file starts with device info. No per-frame work: a single Timer.
##
## Battery / temperature are NOT available from GDScript without a native plugin, so they are not
## recorded; see docs/PERFORMANCE.md for how to read them with adb instead.

const PATH := "user://perf_log.csv"
const SAMPLE_SECONDS := 1.0
const FLUSH_EVERY := 5
const MAX_ROWS := 14400       # 4 h at 1 Hz; the file is rewritten at every session start anyway
const HEADER := "t_s,fps,process_ms,physics_ms,draw_calls,primitives,nodes,objects,static_mem_mb,vram_mb,anomalies_active,night"

var logging := false
var rows_written := 0
var path := PATH

var _file: FileAccess
var _timer: Timer
var _t0_msec := 0


static func device_info() -> Dictionary:
	var win := DisplayServer.window_get_size()
	return {
		"game_version": GameManager.VERSION,
		"engine": Engine.get_version_info().get("string", "?"),
		"os": "%s %s" % [OS.get_name(), OS.get_version()],
		"model": OS.get_model_name(),
		"gpu": RenderingServer.get_video_adapter_name(),
		"gpu_vendor": RenderingServer.get_video_adapter_vendor(),
		"rendering_method": RenderingServer.get_current_rendering_method(),
		"rendering_driver": RenderingServer.get_current_rendering_driver_name(),
		"cpu_cores": OS.get_processor_count(),
		"window": "%dx%d" % [win.x, win.y],
		"graphics_preset": SettingsManager.get_value("graphics/preset"),
		"render_scale": SettingsManager.get_value("graphics/render_scale"),
		"fps_cap": SettingsManager.get_value("graphics/fps_cap"),
		"shadows": SettingsManager.get_value("graphics/shadows"),
		"msaa": SettingsManager.get_value("graphics/msaa"),
		"user_dir": OS.get_user_data_dir(),
	}


## One measurement row (also used by the on-screen overlay and the tests).
static func sample() -> Dictionary:
	var anomalies := 0
	var mgr := Engine.get_main_loop() as SceneTree
	if mgr != null and mgr.current_scene != null:
		var am := mgr.current_scene.get_node_or_null("AnomalyManager") as AnomalyManager
		if am != null:
			anomalies = am.active.size()
	return {
		"fps": Engine.get_frames_per_second(),
		"process_ms": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		"physics_ms": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		"draw_calls": int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)),
		"primitives": int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"static_mem_mb": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		"vram_mb": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		"anomalies": anomalies,
		"night": GameManager.night,
	}


func _ready() -> void:
	_timer = Timer.new()
	_timer.wait_time = SAMPLE_SECONDS
	_timer.timeout.connect(_on_tick)
	add_child(_timer)
	Events.settings_changed.connect(func(key: String) -> void:
		if key == "debug/perf_overlay":
			_apply())
	_apply()


func _apply() -> void:
	if SettingsManager.get_value("debug/perf_overlay"):
		start_logging()
	else:
		stop_logging()


func start_logging(file_path: String = PATH) -> bool:
	if logging:
		return true
	path = file_path
	_file = FileAccess.open(path, FileAccess.WRITE)
	if _file == null:
		push_warning("PerfLogger: cannot open %s (error %d)" % [path, FileAccess.get_open_error()])
		return false
	var info := device_info()
	_file.store_line("# KAT 13 performance log - sampled %.0f s, written on the device itself" % SAMPLE_SECONDS)
	for k in info:
		_file.store_line("# %s=%s" % [k, str(info[k])])
	_file.store_line(HEADER)
	_file.flush()
	rows_written = 0
	_t0_msec = Time.get_ticks_msec()
	logging = true
	_timer.start()
	return true


func stop_logging() -> void:
	if not logging:
		return
	_timer.stop()
	if _file != null:
		_file.flush()
		_file.close()
		_file = null
	logging = false


func _on_tick() -> void:
	if not logging or _file == null:
		return
	if rows_written >= MAX_ROWS:
		stop_logging()
		return
	var s := sample()
	_file.store_line("%.1f,%d,%.2f,%.2f,%d,%d,%d,%d,%.1f,%.1f,%d,%d" % [
		(Time.get_ticks_msec() - _t0_msec) / 1000.0, s.fps, s.process_ms, s.physics_ms,
		s.draw_calls, s.primitives, s.nodes, s.objects, s.static_mem_mb, s.vram_mb,
		s.anomalies, s.night])
	rows_written += 1
	if rows_written % FLUSH_EVERY == 0:
		_file.flush()


func _exit_tree() -> void:
	stop_logging()
