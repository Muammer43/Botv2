extends Node
## Developer tool: renders key views of the game and saves PNGs.
## Run (software GL under Xvfb is fine):
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 \
##       --path . res://tools/capture_screens.tscn -- --out=docs/screenshots
## NOTE: screenshots taken on a software renderer say nothing about performance.

var out_dir := "res://docs/screenshots"


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	SettingsManager.config_path = "user://capture_settings.cfg"
	SettingsManager.set_value("general/language", "en", false)
	SettingsManager.set_value("graphics/preset", 2, false)
	SettingsManager.set_value("audio/subtitles", true, false)
	await _run()
	get_tree().quit()


func _shot(name: String, frames: int = 8) -> void:
	for i in frames:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := "%s/%s.png" % [out_dir, name]
	img.save_png(path)
	print("saved ", path, " ", img.get_size())


func _run() -> void:
	# --- main menu
	var menu := (load("res://src/ui/main_menu.tscn") as PackedScene).instantiate()
	add_child(menu)
	await _shot("01_main_menu", 12)
	menu.queue_free()
	await get_tree().process_frame

	# --- game
	GameManager.reset_session(1313, 1)
	var game := (load("res://src/game/game_root.tscn") as PackedScene).instantiate() as GameRoot
	game.capture_mouse = false
	game.anomaly_options = {"count": 0}
	add_child(game)
	await get_tree().process_frame
	var p := game.player
	var cam := func(pos: Vector3, yaw_deg: float, pitch_deg: float = 0.0) -> void:
		p.global_position = pos
		p.rotation.y = deg_to_rad(yaw_deg)
		p.pitch = deg_to_rad(pitch_deg)
		p.head.rotation.x = p.pitch
		p.velocity = Vector3.ZERO

	cam.call(Vector3(3.2, 0.05, 4.6), 0.0, -4.0)
	await _shot("02_security_room")
	cam.call(Vector3(5.0, 0.05, 2.0), 90.0, -8.0)
	await _shot("03_security_desk")
	cam.call(Vector3(1.0, 0.05, 0.0), -90.0, 0.0)
	await _shot("04_corridor_east")
	cam.call(Vector3(24.5, 0.05, 0.0), 90.0, 0.0)
	await _shot("05_corridor_west")
	cam.call(Vector3(11.75, 0.05, 0.4), 0.0, 8.0)
	await _shot("06_floor_sign_normal")

	# anomaly: sign reads 13
	var m := game.anomalies
	m.activate(&"floor_sign_13", &"sign_wall", true)
	await _shot("07_floor_sign_anomaly")
	m.activate(&"apartment_door_ajar", &"door_apt_4", true)
	cam.call(Vector3(9.5, 0.05, 0.6), 0.0, 0.0)
	await _shot("08_door_ajar", 90)

	# electrical room + dark corridor with flashlight
	GameManager.add_key(&"electrical_room")
	cam.call(Vector3(18.5, 0.05, -2.6), 0.0, 0.0)
	game.level.get_door(&"electrical").locked = false
	game.level.get_door(&"electrical").snap(true, deg_to_rad(95))
	await _shot("09_electrical_room")
	game.level.breaker.set_power(false)
	cam.call(Vector3(2.0, 0.05, 0.0), -90.0, 0.0)
	p.set_flashlight(true)
	await _shot("10_dark_corridor_flashlight", 20)

	# lift (Android build): closed, then opened by the anomaly, with the touch controls shown
	game.level.breaker.set_power(true)
	p.set_flashlight(false)
	cam.call(Vector3(23.5, 0.05, 0.4), 0.0, 0.0)
	await _shot("12_lift_closed", 12)
	SettingsManager.set_value("controls/touch_ui", 1, false)      # show the on-screen controls
	game.touch.relayout()
	m.activate(&"elevator_opens_empty", &"lift_doors", true)
	await _shot("13_lift_anomaly_touch_hud", 90)
	SettingsManager.set_value("controls/touch_ui", 0, false)

	# V0.3 anomalies: backwards clock, stray shoes, silhouette in the corridor
	m.activate(&"clock_backwards", &"wall_clock", true)
	cam.call(Vector3(10.0, 0.05, -0.6), 180.0, 12.0)
	await _shot("15_clock_backwards", 70)
	m.activate(&"stray_shoes", &"shoes_b", true)
	cam.call(Vector3(13.5, 0.05, -0.7), 180.0, -38.0)
	await _shot("16_stray_shoes", 12)
	m.activate(&"figure_in_corridor", &"figure_b", true)
	cam.call(Vector3(10.0, 0.05, 0.0), -90.0, 2.0)
	await _shot("17_figure_in_corridor", 12)

	# settings screen
	game.queue_free()
	await get_tree().process_frame
	var s := SettingsMenu.new()
	add_child(s)
	await _shot("11_settings", 6)
	s.queue_free()
	SettingsManager.set_value("controls/touch_ui", 1, false)
	UITheme.invalidate()
	var s2 := SettingsMenu.new()
	add_child(s2)
	s2._tabs.current_tab = 3   # Touch tab
	await _shot("14_settings_touch_tab", 6)
	SettingsManager.set_value("controls/touch_ui", 0, false)
	UITheme.invalidate()
