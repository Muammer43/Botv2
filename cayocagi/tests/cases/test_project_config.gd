extends TestCase
## Guards project settings that silently do nothing when the key is misspelled.

func test_portrait_orientation_is_really_set() -> void:
	assert_true(ProjectSettings.has_setting("display/window/handheld/orientation"), "key exists (a wrong key is ignored by Godot)")
	assert_eq(ProjectSettings.get_setting("display/window/handheld/orientation"), 1, "1 = portrait")


func test_viewport_is_portrait() -> void:
	assert_eq(ProjectSettings.get_setting("display/window/size/viewport_width"), 720)
	assert_eq(ProjectSettings.get_setting("display/window/size/viewport_height"), 1280)


func test_back_button_does_not_quit() -> void:
	assert_false(ProjectSettings.get_setting("application/config/quit_on_go_back", true), "back pauses the game instead")


func test_version_matches_properties_file() -> void:
	var text := FileAccess.get_file_as_string("res://version.properties")
	assert_true(text.contains("VERSION_NAME=%s" % Game.VERSION), "Game.VERSION == version.properties")
