extends TestCase
## V0.2 anomalies: light dies, fire extinguisher missing, knocking behind a door.

var game: GameRoot
var p: PlayerController


func before_each() -> void:
	game = TestHelpers.GAME_SCENE.instantiate() as GameRoot
	game.capture_mouse = false
	game.anomaly_options = {"count": 0}
	add_child(game)
	p = game.player
	await wait_physics(4)


func after_each() -> void:
	TestHelpers.release_inputs()
	game.queue_free()
	await wait_frames(2)


func _anchor(id: StringName) -> AnomalyAnchor:
	for a in game.level.anchors:
		if a.anchor_id == id:
			return a
	return null


func _look_at(anchor_id: StringName, from: Vector3) -> void:
	var t := _anchor(anchor_id).get_target() as Node3D
	p.global_position = from
	await wait_physics(3)
	TestHelpers.look_at_point(p, t.global_position)
	await wait_physics(5)


func test_new_anchors_exist() -> void:
	for i in 5:
		var a := _anchor(StringName("light_%d" % i))
		assert_true(a != null and a.get_target() is FluorescentLight, "light anchor %d" % i)
	assert_true(_anchor(&"extinguisher") != null, "extinguisher anchor")


func test_blackout_state_on_fluorescent_light() -> void:
	var l := _anchor(&"light_1").get_target() as FluorescentLight
	assert_true(l.is_lit(), "lit at start")
	l.set_blackout(true)
	assert_false(l.is_lit(), "blackout turns it off")
	l.set_powered(false)
	l.set_blackout(false)
	assert_false(l.is_lit(), "no power -> still dark after blackout ends")
	l.set_powered(true)
	assert_true(l.is_lit(), "power back")


func test_light_dies_reports_and_reverts() -> void:
	var m := game.anomalies
	var l := _anchor(&"light_1").get_target() as FluorescentLight
	assert_true(m.activate(&"light_dies", &"light_1"), "starts")
	assert_false(l.is_lit(), "fixture dark")
	assert_false(_anchor(&"light_0").get_target().blackout, "neighbour untouched")
	await _look_at(&"light_1", Vector3(l.global_position.x - 3.0, 0.05, l.global_position.z))
	assert_eq(p.interaction.try_report(), &"light_1", "report ray resolves the dead light")
	assert_true(l.is_lit(), "light back after report")
	assert_eq(GameManager.stats.reported, 1, "counted")


func test_light_dies_refused_when_already_dark() -> void:
	var l := _anchor(&"light_2").get_target() as FluorescentLight
	l.set_powered(false)
	assert_false(game.anomalies.activate(&"light_dies", &"light_2"), "refused when breaker is off")


func test_extinguisher_missing_hides_visual_but_stays_reportable() -> void:
	var m := game.anomalies
	var ext := _anchor(&"extinguisher").get_target() as Node3D
	assert_true(m.activate(&"extinguisher_missing", &"extinguisher"), "starts")
	assert_false(ext.visible, "hidden")
	await _look_at(&"extinguisher", Vector3(ext.global_position.x - 2.5, 0.05, 0.0))
	assert_eq(p.interaction.try_report(), &"extinguisher", "empty bracket can still be reported")
	assert_true(ext.visible, "back after report")


func test_extinguisher_expiry_restores_and_counts_missed() -> void:
	var m := game.anomalies
	var ext := _anchor(&"extinguisher").get_target() as Node3D
	assert_true(m.activate(&"extinguisher_missing", &"extinguisher"), "starts")
	m.active[0].timer.start(0.2)
	await wait_seconds(0.8)
	assert_true(ext.visible, "restored on expiry")
	assert_eq(GameManager.stats.missed, 1, "missed")


func test_door_knock_starts_and_stops_timer() -> void:
	var m := game.anomalies
	var a := _anchor(&"door_apt_3")
	assert_true(m.activate(&"door_knock", &"door_apt_3"), "starts")
	var timers := 0
	for c in a.get_children():
		if c is Timer:
			timers += 1
	assert_eq(timers, 1, "one knock timer")
	assert_eq(m.report(&"door_apt_3"), AnomalyManager.RESULT_HIT, "report resolves")
	await wait_frames(3)
	timers = 0
	for c in a.get_children():
		if c is Timer:
			timers += 1
	assert_eq(timers, 0, "timer removed after revert")


func test_door_knock_refused_on_open_door() -> void:
	var a := _anchor(&"door_apt_2")
	var d := a.get_target() as Door
	d.open(p)
	await wait_seconds(0.3)
	assert_false(game.anomalies.activate(&"door_knock", &"door_apt_2"), "no knock on an open door")


func test_knock_sound_registered() -> void:
	assert_true(AudioManager.get_stream(&"knock") != null, "knock stream loads")
