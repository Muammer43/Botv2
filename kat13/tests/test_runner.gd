extends Node
## Test runner. Run with:
##   godot --headless --path . res://tests/test_runner.tscn [-- --filter=name --report=path.json]
## Exit code 0 = all tests passed, 1 = failures, 2 = runner error.
## Each test file in CASES is a TestCase subclass; test_* methods are awaited.

const CASES: Array[String] = [
	"res://tests/cases/test_localization.gd",
	"res://tests/cases/test_settings.gd",
	"res://tests/cases/test_anomaly_definitions.gd",
	"res://tests/cases/test_anomaly_engine.gd",
	"res://tests/cases/test_player.gd",
	"res://tests/cases/test_interaction.gd",
	"res://tests/cases/test_touch_controls.gd",
	"res://tests/cases/test_elevator.gd",
	"res://tests/cases/test_anomalies_v02.gd",
	"res://tests/cases/test_anomalies_v03.gd",
	"res://tests/cases/test_perf_logger.gd",
	"res://tests/cases/test_crash_guard.gd",
	"res://tests/cases/test_save_load.gd",
	"res://tests/cases/test_scene_flow.gd",
	"res://tests/cases/test_progression.gd",
	"res://tests/cases/test_performance.gd",
]

var filter := ""
var report_path := "user://test_report.json"
var _results: Array[Dictionary] = []


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--filter="):
			filter = a.substr(9)
		elif a.begins_with("--report="):
			report_path = a.substr(9)
	# Detach from current_scene so scene-change tests cannot free the runner.
	await get_tree().process_frame
	get_tree().current_scene = null
	var code := await _run_all()
	get_tree().quit(code)


func _isolate() -> void:
	SettingsManager.config_path = "user://test_settings.cfg"
	SaveManager.save_path = "user://test_save.json"
	for f in [SettingsManager.config_path, SaveManager.save_path, SaveManager.save_path + ".tmp"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	SettingsManager.reset_to_defaults()
	SettingsManager.set_language("en")
	GameManager.reset_session(1313, 1)
	GameManager.pending_load = {}
	GameManager.set_state(GameManager.State.MENU)
	get_tree().paused = false
	TestHelpers.release_inputs()
	Engine.time_scale = 1.0


func _run_all() -> int:
	var started := Time.get_ticks_msec()
	var total_pass := 0
	var total_fail := 0
	var total_skip := 0
	var total_assert := 0
	print("=== KAT 13 test run (Godot %s, driver %s) ===" % [Engine.get_version_info().string, DisplayServer.get_name()])
	for path in CASES:
		var script := load(path) as GDScript
		if script == null:
			print("RUNNER ERROR: cannot load %s" % path)
			return 2
		var case_name := path.get_file().get_basename()
		var case: TestCase = script.new()
		case.name = case_name
		add_child(case)
		for m in case.get_method_list():
			var mname: String = m.name
			if not mname.begins_with("test_"):
				continue
			var full := "%s.%s" % [case_name, mname]
			if filter != "" and not full.contains(filter):
				continue
			_isolate()
			case.failures.clear()
			case.skip_reason = ""
			case.current_test = full
			var before_assertions := case.assertions
			var t0 := Time.get_ticks_msec()
			await case.before_each()
			await case.call(mname)
			await case.after_each()
			var ms := Time.get_ticks_msec() - t0
			var status := "PASS"
			if case.skip_reason != "":
				status = "SKIP"
				total_skip += 1
			elif case.failures.is_empty():
				total_pass += 1
			else:
				status = "FAIL"
				total_fail += 1
			total_assert += case.assertions - before_assertions
			print("[%s] %s (%d ms)%s" % [status, full, ms, (" - " + case.skip_reason) if status == "SKIP" else ""])
			for f in case.failures:
				print("    ! " + f)
			_results.append({"test": full, "status": status, "ms": ms, "failures": case.failures.duplicate(),
				"skip_reason": case.skip_reason})
			TestHelpers.release_inputs()
			Engine.time_scale = 1.0
			get_tree().paused = false
			await get_tree().process_frame
		case.queue_free()
		await get_tree().process_frame
	var elapsed := (Time.get_ticks_msec() - started) / 1000.0
	print("=== %d passed, %d failed, %d skipped, %d assertions, %.1fs ===" % [total_pass, total_fail, total_skip, total_assert, elapsed])
	var f := FileAccess.open(report_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({
			"godot": Engine.get_version_info().string, "display_driver": DisplayServer.get_name(),
			"passed": total_pass, "failed": total_fail, "skipped": total_skip, "assertions": total_assert,
			"seconds": elapsed, "results": _results}, "\t"))
	return 0 if total_fail == 0 else 1
