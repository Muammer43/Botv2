extends Node
## Developer tool: opens the main menu + settings at the current window size with the touch UI forced
## on and saves screenshots (used to reproduce phone layout bugs on the desktop).
var out_dir := "res://docs/screenshots"

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
	SettingsManager.config_path = "user://probe_settings.cfg"
	SettingsManager.set_value("general/language", "tr", false)
	SettingsManager.set_value("controls/touch_ui", 1, false)
	var menu := (load("res://src/ui/main_menu.tscn") as PackedScene).instantiate() as MainMenu
	add_child(menu)
	await _shot("probe_menu")
	menu._on_settings()
	await _shot("probe_settings")
	print("viewport ", get_viewport().get_visible_rect().size, " settings size ", menu._settings.size, " window ", DisplayServer.window_get_size())
	get_tree().quit()

func _shot(n: String) -> void:
	for i in 10:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out_dir, n])
