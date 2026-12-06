extends TestCase
## SettingsManager: defaults, clamping, persistence, presets, key rebinding,
## accessibility options.


func test_defaults_and_clamping() -> void:
	assert_eq(SettingsManager.get_value("graphics/fov"), 75.0, "default fov")
	SettingsManager.set_value("graphics/fov", 500.0, false)
	assert_eq(SettingsManager.get_value("graphics/fov"), 100.0, "fov clamped to max")
	SettingsManager.set_value("controls/mouse_sensitivity", -3.0, false)
	assert_eq(SettingsManager.get_value("controls/mouse_sensitivity"), 0.1, "sensitivity clamped to min")
	SettingsManager.set_value("audio/master", 7.0, false)
	assert_eq(SettingsManager.get_value("audio/master"), 1.0, "volume clamped to 1")
	SettingsManager.set_value("general/language", "xx", false)
	assert_eq(SettingsManager.get_value("general/language"), "", "unsupported language rejected")


func test_persistence_roundtrip() -> void:
	SettingsManager.set_value("graphics/fov", 90.0)
	SettingsManager.set_value("controls/invert_y", true)
	SettingsManager.set_value("accessibility/reduce_flashing", true)
	SettingsManager.set_value("audio/sfx", 0.35)
	# Simulate a restart: wipe in-memory values, reload from disk.
	SettingsManager._reset_values()
	assert_eq(SettingsManager.get_value("graphics/fov"), 75.0, "in-memory reset")
	SettingsManager.load_settings()
	assert_eq(SettingsManager.get_value("graphics/fov"), 90.0, "fov restored")
	assert_eq(SettingsManager.get_value("controls/invert_y"), true, "invert restored")
	assert_eq(SettingsManager.get_value("accessibility/reduce_flashing"), true, "flashing option restored")
	assert_near(SettingsManager.get_value("audio/sfx"), 0.35, 0.001, "sfx restored")


func test_corrupt_settings_file_falls_back_to_defaults() -> void:
	var f := FileAccess.open(SettingsManager.config_path, FileAccess.WRITE)
	f.store_string("this is [[ not a config file\n=== ")
	f.close()
	SettingsManager._reset_values()
	SettingsManager.load_settings()
	assert_eq(SettingsManager.get_value("graphics/fov"), 75.0, "defaults kept after corrupt file")


func test_quality_preset_sets_shadows_and_msaa() -> void:
	SettingsManager.set_value("graphics/preset", 0, false)
	assert_eq(SettingsManager.get_value("graphics/shadows"), 0, "low preset: shadows off")
	assert_false(SettingsManager.shadows_enabled_for_tier(1), "tier1 shadows off")
	SettingsManager.set_value("graphics/preset", 2, false)
	assert_true(SettingsManager.shadows_enabled_for_tier(2), "high preset enables all shadows")
	SettingsManager.set_value("graphics/preset", 1, false)
	assert_true(SettingsManager.shadows_enabled_for_tier(1), "medium: flashlight shadows")
	assert_false(SettingsManager.shadows_enabled_for_tier(2), "medium: fixture shadows off")


func test_shadow_setting_reaches_lights_in_tree() -> void:
	var light := OmniLight3D.new()
	light.add_to_group("shadow_tier_2")
	add_child(light)
	SettingsManager.set_value("graphics/shadows", 0, false)
	assert_false(light.shadow_enabled, "shadow disabled by setting")
	SettingsManager.set_value("graphics/shadows", 2, false)
	assert_true(light.shadow_enabled, "shadow enabled by setting")
	light.queue_free()


func test_audio_buses_exist_and_follow_settings() -> void:
	for bus in ["Master", "Music", "SFX", "Ambience", "Voice"]:
		assert_true(AudioServer.get_bus_index(bus) >= 0, "bus %s missing" % bus)
	SettingsManager.set_value("audio/sfx", 0.0, false)
	assert_true(AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")), "sfx muted at 0")
	SettingsManager.set_value("audio/sfx", 0.5, false)
	assert_false(AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")), "sfx unmuted")
	assert_near(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("SFX")), linear_to_db(0.5), 0.01, "sfx volume")


func test_default_actions_registered() -> void:
	for a in InputDefaults.ALL_ACTIONS:
		assert_true(InputMap.has_action(a), "action %s missing" % a)
	assert_eq(InputDefaults.display_text(&"interact"), "E", "default interact key")
	assert_eq(InputDefaults.display_text(&"flashlight"), "F", "default flashlight key")


func test_rebind_and_persist() -> void:
	var ev := InputDefaults.make_key_event(KEY_Q)
	var swapped := SettingsManager.set_binding(&"interact", ev)
	assert_eq(swapped, &"", "no conflict")
	assert_eq(InputDefaults.display_text(&"interact"), "Q", "interact now Q")
	SettingsManager.reset_bindings()
	assert_eq(InputDefaults.display_text(&"interact"), "E", "reset restores E")
	# persisted bindings are re-applied after restart
	SettingsManager.set_binding(&"report", InputDefaults.make_key_event(KEY_T))
	InputDefaults.apply_defaults()
	SettingsManager._reset_values()
	SettingsManager.load_settings()
	SettingsManager._apply_bindings()
	assert_eq(InputDefaults.display_text(&"report"), "T", "binding restored from disk")
	SettingsManager.reset_bindings()


func test_rebind_conflict_swaps_actions() -> void:
	# interact=E, flashlight=F. Bind interact to F -> flashlight takes E.
	var swapped := SettingsManager.set_binding(&"interact", InputDefaults.make_key_event(KEY_F))
	assert_eq(swapped, &"flashlight", "conflicting action reported")
	assert_eq(InputDefaults.display_text(&"interact"), "F", "interact -> F")
	assert_eq(InputDefaults.display_text(&"flashlight"), "E", "flashlight -> E (swap)")
	SettingsManager.reset_bindings()


func test_non_rebindable_action_is_refused() -> void:
	var r := SettingsManager.set_binding(&"pause", InputDefaults.make_key_event(KEY_P))
	assert_eq(r, &"", "pause not rebindable")
	assert_true(InputMap.action_has_event(&"pause", InputDefaults.make_key_event(KEY_ESCAPE)), "pause still Escape")


func test_reduce_flashing_disables_flicker() -> void:
	var f := FluorescentLight.new()
	f.flicker = true
	add_child(f)
	await wait_frames(2)
	assert_false(f._timer.is_stopped(), "flicker scheduled by default")
	SettingsManager.set_value("accessibility/reduce_flashing", true, false)
	assert_true(f._timer.is_stopped(), "flicker timer stopped when reduce_flashing is on")
	assert_true(f._light.light_energy > 0.0, "light stays on (steady)")
	SettingsManager.set_value("accessibility/reduce_flashing", false, false)
	assert_false(f._timer.is_stopped(), "flicker resumes when option is off")
	f.queue_free()
