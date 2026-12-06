extends Node
## Autoload "CrashGuard": finds out whether the previous run ended unexpectedly (crash or kill
## while in the foreground) and offers the renderer fallback.
##
## * A small flag file exists while the app is in the foreground; it holds the current phase
##   ("menu", "loading_game", "in_game"). It is removed when the app goes to the background or quits
##   normally. If it is still there at the next start, the previous run died in that phase.
## * Godot's file log (user://logs/) keeps older runs; `previous_log_tail()` shows the end of the
##   last one so a tester can send a screenshot instead of an adb logcat.
## * Renderer fallback: `project.godot` reads `application/config/project_settings_override`
##   = user://renderer_override.cfg at start-up. Writing it switches the next start to the
##   Compatibility (OpenGL ES 3) renderer.

const FLAG_PATH := "user://session_running.json"
const OVERRIDE_PATH := "user://renderer_override.cfg"
const LOG_DIR := "user://logs"

var previous_crash: Dictionary = {}    # empty = the last run ended cleanly (or first start)
const HEARTBEAT_SECONDS := 3.0
const MAX_EVENTS := 8

var phase := "boot"
var events: Array = []                 # newest last: "12s anomaly_activated light_dies@light_0"
var _heartbeat: Timer
var flag_path := FLAG_PATH
var override_path := OVERRIDE_PATH


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	previous_crash = read_flag()
	set_phase("boot")
	# Breadcrumbs for the next start: what the game was doing when it died. Every call is a small
	# file write at a rare event; the heartbeat adds uptime/fps/memory so a kill by Android
	# (low memory) can be told apart from an instant driver crash.
	Events.anomaly_activated.connect(func(id: StringName, a: StringName) -> void: note("anomaly %s@%s" % [id, a]))
	Events.anomaly_resolved.connect(func(id: StringName, _a: StringName, o: StringName) -> void: note("resolved %s %s" % [id, o]))
	Events.flashlight_toggled.connect(func(on: bool) -> void: note("flashlight %s" % ("on" if on else "off")))
	Events.power_changed.connect(func(z: StringName, on: bool) -> void: note("power %s %s" % [z, "on" if on else "off"]))
	Events.key_collected.connect(func(k: StringName) -> void: note("key %s" % k))
	Events.report_result.connect(func(r: StringName, a: StringName) -> void: note("report %s %s" % [r, a]))
	Events.game_state_changed.connect(func(s: int) -> void: note("state %d" % s))
	Events.pause_changed.connect(func(p: bool) -> void: note("pause %s" % p))
	_heartbeat = Timer.new()
	_heartbeat.wait_time = HEARTBEAT_SECONDS
	_heartbeat.timeout.connect(_write_flag)
	add_child(_heartbeat)
	_heartbeat.start()


func read_flag() -> Dictionary:
	if not FileAccess.file_exists(flag_path):
		return {}
	var f := FileAccess.open(flag_path, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	return parsed if parsed is Dictionary else {"phase": "?"}


func set_phase(p: String) -> void:
	phase = p
	_write_flag()


## Remember a notable event (also written to the flag file straight away).
func note(text: String) -> void:
	events.append("%ds %s" % [int(Time.get_ticks_msec() / 1000.0), text])
	if events.size() > MAX_EVENTS:
		events.pop_front()
	_write_flag()


func clear_previous_crash() -> void:
	previous_crash = {}


func _write_flag() -> void:
	var f := FileAccess.open(flag_path, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({
		"phase": phase,
		"version": GameManager.VERSION if GameManager else "?",
		"renderer": RenderingServer.get_current_rendering_method(),
		"time": Time.get_datetime_string_from_system(),
		"uptime_s": int(Time.get_ticks_msec() / 1000.0),
		"play_s": int(GameManager.play_time) if GameManager else 0,
		"fps": int(Engine.get_frames_per_second()),
		"mem_mb": int(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0),
		"vram_mb": int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0),
		"events": events,
	}))
	f.close()


func _remove_flag() -> void:
	if FileAccess.file_exists(flag_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(flag_path))


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_PREDELETE:
			_remove_flag()
		NOTIFICATION_APPLICATION_RESUMED:
			_write_flag()


# ----------------------------------------------------------------- logs

## Last `lines` lines of the newest log file of an EARLIER run (Godot renames the previous
## godot.log with a timestamp when a new run starts). Empty if none.
func previous_log_tail(lines: int = 30) -> String:
	var dir := DirAccess.open(LOG_DIR)
	if dir == null:
		return ""
	var best := ""
	var best_time := -1
	for f in dir.get_files():
		if f == "godot.log" or not f.ends_with(".log"):
			continue
		var t := FileAccess.get_modified_time(LOG_DIR.path_join(f))
		if t > best_time:
			best_time = t
			best = f
	if best == "":
		return ""
	var fa := FileAccess.open(LOG_DIR.path_join(best), FileAccess.READ)
	if fa == null:
		return ""
	var all := fa.get_as_text().split("\n")
	fa.close()
	var from := maxi(0, all.size() - lines)
	return "\n".join(all.slice(from))


# ----------------------------------------------------------------- renderer choice

## Android/iOS start with the Compatibility renderer (OpenGL ES 3) by default since 0.3.3: the
## Mobile (Vulkan) renderer closed the game a few seconds after "New game" on a Mali-G720 phone.
## An override file written here is read through `application/config/project_settings_override`
## at the next start and wins over the project default.

func override_method() -> String:
	if not FileAccess.file_exists(override_path):
		return ""
	var cfg := ConfigFile.new()
	if cfg.load(override_path) != OK:
		return ""
	return str(cfg.get_value("rendering", "renderer/rendering_method", ""))


func compat_renderer_requested() -> bool:
	return override_method() == "gl_compatibility"


func vulkan_renderer_requested() -> bool:
	return override_method() == "mobile"


func is_compat_renderer_active() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


## method: "gl_compatibility", "mobile" or "" (= remove the override, use the platform default).
## Takes effect at the next start of the app.
func request_renderer(method: String) -> void:
	if method == "":
		if FileAccess.file_exists(override_path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(override_path))
		return
	var cfg := ConfigFile.new()
	cfg.set_value("rendering", "renderer/rendering_method", method)
	cfg.set_value("rendering", "renderer/rendering_method.mobile", method)
	cfg.save(override_path)


func request_compat_renderer(on: bool) -> void:
	request_renderer("gl_compatibility" if on else "")
