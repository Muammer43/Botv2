extends TestCase
## Scene smoke tests: build each scene with navigation switched off and drive it through its buttons.

func _spawn(path: String) -> Control:
	var scene: Control = (load(path) as PackedScene).instantiate()
	scene.navigate = false
	add_child(scene)
	await wait_frames(2)
	return scene


func _texts(node: Node, out: Array[String] = []) -> Array[String]:
	if node is Label or node is Button:
		out.append(node.text)
	for c in node.get_children():
		_texts(c, out)
	return out


func test_main_menu_builds_and_shows_progress() -> void:
	Game.day = 4
	Game.money = 123
	var m := await _spawn(Game.MAIN_MENU)
	assert_true(m.size.x > 100 and m.size.y > 100, "menu has a real size (not 0x0)")
	var prog := m.find_child("Progress", true, false) as Label
	assert_eq(prog.text, "Day 4  -  Cash: 123 TL")
	m.queue_free()


func test_new_game_needs_two_taps() -> void:
	Game.day = 4
	Game.money = 123
	var m := await _spawn(Game.MAIN_MENU)
	var btn := m.find_child("NewButton", true, false) as Button
	btn.pressed.emit()
	assert_eq(Game.money, 123, "first tap only asks")
	assert_eq(btn.text, Loc.t("MENU_NEW_SURE"))
	btn.pressed.emit()
	assert_eq(Game.money, 0)
	assert_eq(Game.day, 1)
	assert_eq((m.find_child("Progress", true, false) as Label).text, "Day 1  -  Cash: 0 TL")
	m.queue_free()


func _shop() -> ShopScene:
	var scene := (load(Game.SHOP) as PackedScene).instantiate() as ShopScene
	scene.navigate = false
	scene.seed_override = 11
	add_child(scene)
	await wait_frames(2)
	return scene


func test_shop_layout_has_size_and_all_widgets() -> void:
	var s := await _shop()
	assert_true(s.size.x > 100 and s.size.y > 100, "shop has a real size")
	for n in ["Seat0", "Seat1", "Seat2", "Demlik", "Simit", "Trash", "PauseButton", "ResumeButton"]:
		assert_true(s.find_child(n, true, false) != null, "has %s" % n)
	assert_eq(s._seats.size(), 3)
	assert_eq(s._hand_slots.size(), 2)
	s.queue_free()


func test_shop_tap_flow() -> void:
	var s := await _shop()
	var demlik := s.find_child("Demlik", true, false) as Button
	demlik.pressed.emit()
	assert_eq(s.sim.brew_state, ShopSim.Brew.BREWING)
	for i in 100:
		s.sim.tick(0.1)
	s.refresh()
	assert_eq(s.sim.brew_state, ShopSim.Brew.READY)
	demlik.pressed.emit()
	assert_eq(s.sim.hand.size(), 1)
	assert_eq(s._hand_slots[0].text, "TEA")
	(s.find_child("Simit", true, false) as Button).pressed.emit()
	assert_eq(s.sim.hand.size(), 2)
	demlik.pressed.emit()
	assert_eq(s.sim.hand.size(), 2, "hand full")
	(s.find_child("Trash", true, false) as Button).pressed.emit()
	assert_eq(s.sim.hand.size(), 0)
	s.queue_free()


func test_shop_serving_through_the_ui() -> void:
	var s := await _shop()
	var seat := -1
	for i in 300:
		s.sim.tick(0.1)
		for k in 3:
			if s.sim.customers[k] != null:
				seat = k
		if seat >= 0:
			break
	assert_true(seat >= 0)
	for w in s.sim.customers[seat].wants:
		s.sim.hand_cap = 10
		s.sim.hand.append(w)
	(s.find_child("Seat%d" % seat, true, false) as SeatView).seat_tapped.emit(seat)
	assert_null(s.sim.customers[seat])
	assert_true(s.sim.earned > 0)
	s.queue_free()


func test_pause_stops_the_clock() -> void:
	var s := await _shop()
	var layer := s.find_child("PauseLayer", true, false) as Control
	assert_false(layer.visible)
	(s.find_child("PauseButton", true, false) as Button).pressed.emit()
	assert_true(s.paused and layer.visible)
	var t := s.sim.time_left
	await wait_frames(10)
	assert_eq(s.sim.time_left, t, "no time passes while paused")
	(s.find_child("ResumeButton", true, false) as Button).pressed.emit()
	assert_false(s.paused or layer.visible)
	await wait_frames(10)
	assert_true(s.sim.time_left < t, "time flows again")
	s.queue_free()


func test_back_request_toggles_pause() -> void:
	var s := await _shop()
	s.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_true(s.paused)
	s.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_false(s.paused)
	s.notification(NOTIFICATION_APPLICATION_PAUSED)
	assert_true(s.paused, "leaving the app pauses")
	s.queue_free()


func test_finishing_the_day_pays_once() -> void:
	Game.levels[&"seats"] = 0
	var s := await _shop()
	s.sim.earned = 40
	s.sim.time_left = 0.05
	s.sim.tick(0.1)
	assert_true(s.sim.over)
	assert_eq(Game.money, 40)
	assert_eq(Game.day, 2)
	s.sim.tick(0.1)
	s._finish()
	assert_eq(Game.money, 40, "finishing twice must not pay twice")
	assert_eq(Game.last_summary.earned, 40)
	s.queue_free()


func test_day_end_shows_summary_and_buys() -> void:
	Game.money = 200
	Game.day = 2
	Game.last_summary = {"day": 1, "served": 6, "lost": 1, "earned": 55, "tips": 5, "stars": 2}
	var d := await _spawn(Game.DAY_END)
	assert_true(d.size.x > 100 and d.size.y > 100)
	assert_eq((d.find_child("Stars", true, false) as StarsView).count, 2)
	assert_eq((d.find_child("Cash", true, false) as Label).text, "Cash: 200 TL")
	var buy := d.find_child("Buy_demlik", true, false) as Button
	assert_false(buy.disabled)
	assert_true((d.find_child("Buy_seats", true, false) as Button).disabled == false)
	buy.pressed.emit()
	assert_eq(Game.level_of(&"demlik"), 1)
	assert_eq(Game.money, 150)
	await wait_frames(2)
	assert_eq((d.find_child("Cash", true, false) as Label).text, "Cash: 150 TL", "view rebuilt after buying")
	d.queue_free()


func test_day_end_disables_unaffordable() -> void:
	Game.money = 10
	Game.last_summary = {"day": 1}
	var d := await _spawn(Game.DAY_END)
	for u in Game.UPGRADES:
		assert_true((d.find_child("Buy_%s" % u.id, true, false) as Button).disabled, "%s too expensive" % u.id)
	d.queue_free()


func test_both_languages_render_every_scene() -> void:
	for lang in ["tr", "en"]:
		Loc.set_lang(lang)
		Game.last_summary = {"day": 1, "stars": 1}
		for path in [Game.MAIN_MENU, Game.DAY_END]:
			var n := await _spawn(path)
			for t in _texts(n):
				assert_false(t.begins_with("UP_") or t.begins_with("END_") or t.begins_with("MENU_"), "raw key shown: %s" % t)
			n.queue_free()
		var s := await _shop()
		for t in _texts(s):
			assert_false(t.begins_with("ST_") or t.begins_with("HUD_") or t.begins_with("PAUSE"), "raw key shown: %s" % t)
		s.queue_free()
