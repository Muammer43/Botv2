extends TestCase
## Scene transitions (LevelManager/GameManager), menus, pause flow, HUD reactions.


func _wait_transition(timeout_s: float = 10.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while LevelManager.is_transitioning:
		await get_tree().process_frame
		if (Time.get_ticks_msec() - t0) / 1000.0 > timeout_s:
			return false
	await wait_frames(2)
	return true


func _drop_current_scene() -> void:
	var cs := get_tree().current_scene
	if cs:
		cs.queue_free()
		get_tree().current_scene = null
	await wait_frames(2)


func test_main_menu_builds_and_continue_follows_save_state() -> void:
	var menu := (load("res://src/ui/main_menu.tscn") as PackedScene).instantiate() as MainMenu
	add_child(menu)
	await wait_frames(3)
	assert_true((menu._buttons[&"continue"] as Button).disabled, "Continue disabled without a save")
	assert_eq((menu._buttons[&"new"] as Button).text, "New Game", "english label")
	SettingsManager.set_language("tr")
	await wait_frames(2)
	assert_eq((menu._buttons[&"new"] as Button).text, "Yeni Oyun", "language switch updates the menu live")
	SettingsManager.set_language("en")
	menu.queue_free()
	SaveManager.save_game({"session": {"seed": 5}})
	var menu2 := (load("res://src/ui/main_menu.tscn") as PackedScene).instantiate() as MainMenu
	add_child(menu2)
	await wait_frames(3)
	assert_false((menu2._buttons[&"continue"] as Button).disabled, "Continue enabled with a save")
	menu2.queue_free()
	await wait_frames(1)


func test_game_scene_starts_cleanly() -> void:
	var g := TestHelpers.GAME_SCENE.instantiate() as GameRoot
	g.capture_mouse = false
	add_child(g)
	await wait_frames(30)
	assert_eq(GameManager.state, GameManager.State.PLAYING, "state is PLAYING")
	assert_true(g.level.doors.size() >= 10, "level has its doors (%d)" % g.level.doors.size())
	assert_eq(g.level.anchors.size(), 21, "twenty-one anomaly anchors")
	assert_true(g.anomalies.plan.size() > 0, "anomaly plan generated from the seed")
	g.queue_free()
	await wait_frames(2)


func test_level_manager_full_transition_cycle() -> void:
	LevelManager.change_scene(GameManager.MENU_SCENE, false)
	assert_true(await _wait_transition(), "menu transition finished")
	assert_true(get_tree().current_scene is MainMenu, "main menu is current")
	GameManager.new_game("77")
	assert_true(await _wait_transition(), "game transition finished")
	assert_true(get_tree().current_scene is GameRoot, "game is current")
	assert_eq(GameManager.run_seed, 77, "seed from the menu field")
	await wait_frames(10)
	assert_eq(GameManager.state, GameManager.State.PLAYING, "playing")
	GameManager.quit_to_menu()
	assert_true(await _wait_transition(), "back to menu")
	assert_true(get_tree().current_scene is MainMenu, "menu again")
	assert_eq(GameManager.state, GameManager.State.MENU, "state MENU")
	assert_false(get_tree().paused, "tree unpaused")
	await _drop_current_scene()


func test_new_game_without_seed_randomises_and_continue_uses_save() -> void:
	GameManager.new_game("")
	assert_true(await _wait_transition(), "transition")
	var seed1 := GameManager.run_seed
	assert_true(seed1 >= 0, "random seed generated")
	var g := get_tree().current_scene as GameRoot
	assert_true(g.save_game(), "save from the running game")
	GameManager.quit_to_menu()
	await _wait_transition()
	await _drop_current_scene()
	GameManager.reset_session(1, 1)
	assert_true(GameManager.continue_game(), "continue_game succeeds")
	assert_true(await _wait_transition(), "continue transition")
	assert_eq(GameManager.run_seed, seed1, "seed restored via Continue")
	await _drop_current_scene()


func test_pause_menu_pauses_and_resumes() -> void:
	var g := TestHelpers.GAME_SCENE.instantiate() as GameRoot
	g.capture_mouse = false
	add_child(g)
	await wait_frames(5)
	g.pause_menu.open()
	assert_true(get_tree().paused, "tree paused")
	assert_eq(GameManager.state, GameManager.State.PAUSED, "state PAUSED")
	assert_true(g.pause_menu.is_open(), "menu visible")
	g.pause_menu.resume()
	assert_false(get_tree().paused, "unpaused")
	assert_eq(GameManager.state, GameManager.State.PLAYING, "state PLAYING")
	assert_false(g.pause_menu.is_open(), "menu hidden")
	# via the input action
	var ev := InputEventAction.new()
	ev.action = &"pause"
	ev.pressed = true
	Input.parse_input_event(ev)
	await wait_frames(3)
	assert_true(get_tree().paused, "pause action opens the menu")
	var ev2 := InputEventAction.new()
	ev2.action = &"pause"
	ev2.pressed = true
	Input.parse_input_event(ev2)
	await wait_frames(3)
	assert_false(get_tree().paused, "pause action again resumes")
	g.queue_free()
	await wait_frames(2)


func test_game_timers_freeze_while_paused() -> void:
	var g := TestHelpers.GAME_SCENE.instantiate() as GameRoot
	g.capture_mouse = false
	g.anomaly_options = {"count": 0}
	add_child(g)
	await wait_frames(5)
	g.anomalies.activate(&"floor_sign_13", &"sign_wall")
	var before: float = g.anomalies.active[0].timer.time_left
	g.pause_menu.open()
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 700:
		await get_tree().process_frame
	var during: float = g.anomalies.active[0].timer.time_left
	g.pause_menu.resume()
	assert_near(during, before, 0.05, "anomaly lifetime does not run down while paused")
	g.queue_free()
	await wait_frames(2)


func test_settings_menu_builds_and_rebinds_through_the_ui() -> void:
	var m := SettingsMenu.new()
	add_child(m)
	await wait_frames(2)
	assert_eq(m._tabs.get_tab_count(), 6, "six tabs")
	m._begin_capture(&"interact", Button.new())
	assert_true(m.is_capturing(), "capturing")
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_G
	ev.keycode = KEY_G
	ev.pressed = true
	m._input(ev)
	assert_false(m.is_capturing(), "capture finished")
	assert_eq(InputDefaults.display_text(&"interact"), "G", "rebound through the UI")
	m._begin_capture(&"interact", Button.new())
	var esc := InputEventKey.new()
	esc.physical_keycode = KEY_ESCAPE
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	m._input(esc)
	assert_eq(InputDefaults.display_text(&"interact"), "G", "Escape cancels without changing")
	SettingsManager.reset_bindings()
	m.queue_free()
	await wait_frames(1)


func test_hud_reacts_to_events() -> void:
	var h := HUD.new()
	add_child(h)
	await wait_frames(2)
	Events.interaction_focus_changed.emit("Open", null)
	assert_eq(h._prompt.text, "[E]  Open", "prompt with bound key")
	Events.interaction_focus_changed.emit("", null)
	assert_eq(h._prompt.text, "", "prompt cleared")
	Events.notification_requested.emit("hello", 1.0)
	assert_eq(h._toasts.get_child_count(), 1, "toast shown")
	Events.stamina_changed.emit(40.0, 100.0)
	assert_eq(h._stamina.value, 40.0, "stamina bar")
	Events.subtitle_requested.emit("[A door creaks]", 1.0)
	assert_eq(h._subtitle.text, "[A door creaks]", "subtitle")
	Events.objective_changed.emit("OBJ_START")
	assert_true(h._objective.text.contains("[R]"), "objective uses the current report key")
	SettingsManager.set_binding(&"report", InputDefaults.make_key_event(KEY_T))
	Events.objective_changed.emit("OBJ_START")
	assert_true(h._objective.text.contains("[T]"), "objective follows rebinding")
	SettingsManager.reset_bindings()
	h.queue_free()
	await wait_frames(1)


func test_subtitles_respect_setting() -> void:
	var got := []
	var cb := func(t: String, _d: float) -> void: got.append(t)
	Events.subtitle_requested.connect(cb)
	SettingsManager.set_value("audio/subtitles", false, false)
	AudioManager.caption("SUB_DOOR_CREAK")
	assert_eq(got.size(), 0, "no caption when subtitles are off")
	SettingsManager.set_value("audio/subtitles", true, false)
	AudioManager.caption("SUB_DOOR_CREAK")
	assert_eq(got, ["[A door creaks]"], "caption shown when on")
	Events.subtitle_requested.disconnect(cb)
