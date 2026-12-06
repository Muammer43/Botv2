extends Node
## Developer tool: starts a new game with phone-like settings (Low preset, 30 FPS, touch UI) and
## lets it run for --seconds=N (anomalies forced every few seconds), then saves a screenshot.
## Used to look for crashes in the real renderer, outside the headless test runner.
var seconds := 60.0
var out_dir := "user://"

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seconds="):
			seconds = float(a.substr(10))
		if a.begins_with("--out="):
			out_dir = a.substr(6)
	SettingsManager.config_path = "user://soak_settings.cfg"
	SettingsManager.set_value("graphics/preset", 0, false)
	SettingsManager.set_value("graphics/fps_cap", 30, false)
	SettingsManager.set_value("controls/touch_ui", 1, false)
	SettingsManager.set_value("debug/perf_overlay", true, false)
	# Detach from the scene tree's "current scene" so the scene change does not free this tool.
	await get_tree().process_frame
	get_tree().current_scene = null
	GameManager.new_game("4242")
	await get_tree().create_timer(5.0).timeout
	var t := 5.0
	var i := 0
	var ids := ["light_dies", "door_knock", "stray_shoes", "clock_backwards", "figure_in_corridor", "floor_sign_13", "elevator_opens_empty", "extinguisher_missing", "apartment_door_ajar"]
	while t < seconds:
		var root := get_tree().current_scene as GameRoot
		if root != null:
			for a in root.level.anchors:
				if root.anomalies.activate(StringName(ids[i % ids.size()]), a.anchor_id, true):
					break
			i += 1
		await get_tree().create_timer(4.0).timeout
		t += 4.0
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/soak_end.png" % out_dir)
	print("SOAK OK fps=", Engine.get_frames_per_second(), " method=", RenderingServer.get_current_rendering_method(), " scene=", get_tree().current_scene.name)
	get_tree().quit()
