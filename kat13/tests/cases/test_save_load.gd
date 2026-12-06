extends TestCase
## SaveManager file handling and a full game-session save/load round trip.


func test_save_manager_roundtrip_and_metadata() -> void:
	assert_false(SaveManager.has_save(), "clean start")
	assert_eq(SaveManager.save_game({"hello": "world", "n": 3}), OK, "save ok")
	assert_true(SaveManager.has_save(), "file exists")
	var d := SaveManager.load_game()
	assert_eq(d.hello, "world", "payload")
	assert_eq(int(d.n), 3, "number payload")
	assert_eq(int(d.save_version), SaveManager.SAVE_VERSION, "version stamped")
	assert_false(FileAccess.file_exists(SaveManager.save_path + ".tmp"), "no temp file left behind")


func test_overwrite_keeps_a_valid_file() -> void:
	SaveManager.save_game({"slot": 1})
	SaveManager.save_game({"slot": 2})
	assert_eq(int(SaveManager.load_game().slot), 2, "latest save wins")


func test_corrupt_and_future_saves_are_rejected() -> void:
	var f := FileAccess.open(SaveManager.save_path, FileAccess.WRITE)
	f.store_string("{ not json")
	f.close()
	assert_true(SaveManager.load_game().is_empty(), "corrupt file ignored")
	f = FileAccess.open(SaveManager.save_path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"save_version": 999, "x": 1}))
	f.close()
	assert_true(SaveManager.load_game().is_empty(), "newer save version refused")
	f = FileAccess.open(SaveManager.save_path, FileAccess.WRITE)
	f.store_string("[1,2,3]")
	f.close()
	assert_true(SaveManager.load_game().is_empty(), "non-dictionary refused")
	assert_false(GameManager.continue_game(), "continue_game fails gracefully on bad save")


func test_session_roundtrip() -> void:
	GameManager.reset_session(555, 2)
	GameManager.add_key(&"electrical_room")
	GameManager.set_flag(&"saw_floor_13")
	GameManager.stats.reported = 3
	GameManager.stats.missed = 1
	GameManager.play_time = 42.5
	var d: Dictionary = JSON.parse_string(JSON.stringify(GameManager.build_session_save()))
	GameManager.reset_session(1, 1)
	GameManager.apply_session_save(d)
	assert_eq(GameManager.run_seed, 555, "seed")
	assert_eq(GameManager.night, 2, "night")
	assert_true(GameManager.has_key(&"electrical_room"), "key")
	assert_true(GameManager.has_flag(&"saw_floor_13"), "flag")
	assert_eq(GameManager.stats.reported, 3, "reported")
	assert_eq(GameManager.stats.missed, 1, "missed")
	assert_near(GameManager.play_time, 42.5, 0.001, "play time")


func _new_game() -> GameRoot:
	var g := TestHelpers.GAME_SCENE.instantiate() as GameRoot
	g.capture_mouse = false
	g.anomaly_options = {"count": 0}
	add_child(g)
	return g


func test_full_game_round_trip() -> void:
	var g := _new_game()
	await wait_frames(3)
	g.player.global_position = Vector3(10.0, 0.05, 0.3)
	g.player.rotation.y = 1.2
	g.player.pitch = 0.2
	g.player.set_flashlight(true)
	g.level.get_door(&"apt_2").snap(true, deg_to_rad(90))
	GameManager.add_key(&"electrical_room")
	GameManager.stats.reported = 2
	g.level.breaker.set_power(false)
	g.anomalies.activate(&"floor_sign_13", &"sign_wall")
	assert_true(g.save_game(), "save_game succeeds")
	g.queue_free()
	await wait_frames(3)

	# Simulate quitting and pressing "Continue" (without the scene change).
	GameManager.reset_session(0, 1)
	var data := SaveManager.load_game()
	assert_false(data.is_empty(), "save file loads")
	GameManager.apply_session_save(data.session)
	GameManager.pending_load = data
	var g2 := _new_game()
	await wait_frames(3)

	assert_eq(GameManager.run_seed, 1313, "seed restored")
	assert_near(g2.player.global_position.x, 10.0, 0.01, "player x")
	assert_near(g2.player.global_position.z, 0.3, 0.01, "player z")
	assert_near(g2.player.rotation.y, 1.2, 0.001, "yaw")
	assert_true(g2.player.flashlight_on, "flashlight state")
	assert_eq(g2.level.get_door(&"apt_2").state, Door.State.OPEN, "door state")
	assert_near(absf(g2.level.get_door(&"apt_2")._angle), deg_to_rad(90), 0.01, "door angle")
	assert_true(GameManager.has_key(&"electrical_room"), "key kept")
	assert_false(g2.level.has_node("Props/ElectricalKey"), "collected key not respawned")
	assert_eq(GameManager.stats.reported, 2, "stats")
	var lights := g2.level.get_node("Lights").get_children().filter(func(n: Node) -> bool: return n is FluorescentLight and n.zone == &"corridor")
	assert_eq(lights.size(), 5, "five corridor fixtures")
	for l in lights:
		assert_false(l.powered, "corridor power state restored (off)")
	assert_eq(g2.anomalies.active.size(), 1, "active anomaly restored")
	assert_eq((g2.level.get_node("Props/FloorSign/Text") as Label3D).text, "FLOOR 13", "anomaly effect re-applied")
	g2.queue_free()
	await wait_frames(2)


func test_door_state_with_active_ajar_anomaly_is_saved_as_closed() -> void:
	var g := _new_game()
	await wait_frames(3)
	g.anomalies.activate(&"apartment_door_ajar", &"door_apt_4")
	await wait_seconds(1.8)
	var door := g.level.get_door(&"apt_4")
	assert_true(door.ajar, "door held ajar by the anomaly")
	var s := door.get_save_state()
	assert_false(s.open, "anomaly-held door is stored closed (the anomaly state re-applies it)")
	g.queue_free()
	await wait_frames(2)
