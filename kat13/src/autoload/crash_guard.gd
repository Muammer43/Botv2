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
var phase := "boot"
var flag_path := FLAG_PATH
var override_path := OVERRIDE_PATH


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	previous_crash = read_flag()
	set_phase("boot")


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


# ----------------------------------------------------------------- renderer fallback

func compat_renderer_requested() -> bool:
	return FileAccess.file_exists(override_path)


func is_compat_renderer_active() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


## Takes effect at the next start of the app.
func request_compat_renderer(on: bool) -> void:
	if on:
		var cfg := ConfigFile.new()
		cfg.set_value("rendering", "renderer/rendering_method", "gl_compatibility")
		cfg.set_value("rendering", "renderer/rendering_method.mobile", "gl_compatibility")
		cfg.save(override_path)
	elif FileAccess.file_exists(override_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(override_path))
