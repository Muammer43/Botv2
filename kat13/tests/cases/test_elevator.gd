extends TestCase
## Lift: doors collide, call button, cabin entry, ride, dead "13" button, saving and the
## "lift opens by itself" anomaly.

var game: GameRoot
var lift: Elevator
var p: PlayerController


func before_each() -> void:
	game = TestHelpers.GAME_SCENE.instantiate() as GameRoot
	game.capture_mouse = false
	game.anomaly_options = {"count": 0}
	add_child(game)
	lift = game.level.elevator
	p = game.player
	await wait_physics(4)
	Engine.time_scale = 4.0


func after_each() -> void:
	Engine.time_scale = 1.0
	TestHelpers.release_inputs()
	game.queue_free()
	await wait_frames(2)


func _walk(target: Vector3, max_ticks: int = 600) -> bool:
	Input.action_press(&"move_forward")
	var ok := false
	for i in max_ticks:
		var d := target - p.global_position
		d.y = 0.0
		if d.length() < 0.3:
			ok = true
			break
		p.rotation.y = atan2(-d.x, -d.z)
		await get_tree().physics_frame
	Input.action_release(&"move_forward")
	await wait_physics(4)
	return ok


func _button(kind: StringName) -> ElevatorButton:
	for c in lift.get_children():
		if c is ElevatorButton and c.kind == kind:
			return c
	return null


func test_lift_exists_with_buttons_and_anchor() -> void:
	assert_true(lift != null, "level has a lift")
	assert_eq(lift.state, Elevator.State.CLOSED, "starts closed")
	for k in [&"call", &"floor0", &"floor13"]:
		assert_true(_button(k) != null, "button %s" % k)
	var found := false
	for a in game.level.anchors:
		if a.anchor_id == &"lift_doors":
			found = a.get_target() == lift
	assert_true(found, "anchor lift_doors targets the lift")


func test_closed_doors_block_and_open_doors_admit_the_player() -> void:
	var front := Vector3(23.5, 0.05, -0.5)
	p.global_position = front
	await wait_physics(4)
	await _walk(Vector3(23.5, 0, -2.5), 240)
	assert_true(p.global_position.z > -1.3, "closed doors stop the player (z=%.2f)" % p.global_position.z)
	p.global_position = front
	lift.snap(true)
	await wait_physics(4)
	assert_true(await _walk(Vector3(23.5, 0, -2.4)), "open doors let the player into the cabin")
	assert_true(p.global_position.z < -1.8, "player stands inside the cabin (z=%.2f)" % p.global_position.z)


func test_call_button_opens_and_closes() -> void:
	p.global_position = Vector3(24.3, 0.05, 0.0)
	await wait_physics(4)
	var btn := _button(&"call")
	TestHelpers.look_at_point(p, btn.global_position)
	await wait_physics(5)
	assert_eq(p.interaction.current, btn, "call button focused")
	assert_eq(btn.get_interact_prompt(p), "Call the lift", "prompt")
	p.interaction.try_interact()
	assert_eq(lift.state, Elevator.State.OPENING, "opening")
	await wait_seconds(1.5)
	assert_eq(lift.state, Elevator.State.OPEN, "open")
	assert_eq(btn.get_interact_prompt(p), "Close the doors", "prompt while open")
	assert_false(lift.anomaly_open, "player-opened, not an anomaly")
	btn.interact(p)
	await wait_seconds(1.5)
	assert_eq(lift.state, Elevator.State.CLOSED, "closed again")


func test_ride_returns_to_same_floor_and_keeps_player_inside() -> void:
	lift.snap(true)
	p.global_position = Vector3(23.5, 0.05, -2.0)
	await wait_physics(4)
	var b0 := _button(&"floor0")
	b0.interact(p)
	assert_eq(lift.state, Elevator.State.RIDING, "riding")
	assert_eq(_button(&"call").get_interact_prompt(p), "", "no prompt while riding")
	await wait_seconds(0.7)       # wait_seconds is real time; the game runs 4x (time_scale)
	assert_eq(lift.state, Elevator.State.RIDING, "still riding mid-way")
	await wait_seconds(1.6)
	assert_eq(lift.state, Elevator.State.OPEN, "doors open again")
	assert_true(p.global_position.z < -1.5, "player was not moved")


func test_floor13_button_is_dead() -> void:
	lift.snap(true)
	var notes: Array[String] = []
	Events.notification_requested.connect(func(t: String, _d: float) -> void: notes.append(t))
	_button(&"floor13").interact(p)
	assert_eq(lift.state, Elevator.State.OPEN, "nothing happens")
	assert_eq(notes.size(), 1, "a message is shown")
	assert_true(notes[0].contains("dark"), "message text: %s" % notes[0])


func test_save_state_roundtrip() -> void:
	lift.snap(true)
	var d := game.collect_save()
	assert_eq(d.lift.open, true, "open lift saved")
	lift.snap(false)
	game.apply_save(d)
	assert_eq(lift.state, Elevator.State.OPEN, "restored open")


func test_anomaly_opens_reports_and_reverts() -> void:
	var m := game.anomalies
	assert_true(m.activate(&"elevator_opens_empty", &"lift_doors"), "anomaly starts")
	assert_true(lift.anomaly_open, "flagged as anomaly")
	await wait_seconds(1.5)
	assert_eq(lift.state, Elevator.State.OPEN, "doors opened by themselves")
	assert_eq(game.collect_save().lift.open, false, "an anomaly-opened lift is saved as closed")
	# look at the open cabin and report
	p.global_position = Vector3(23.5, 0.05, 1.0)
	p.rotation.y = 0.0
	await wait_physics(3)
	TestHelpers.look_at_point(p, Vector3(23.5, 1.2, -2.0))
	await wait_physics(5)
	assert_eq(p.interaction.try_report(), &"lift_doors", "report ray resolves the lift (through the open doors)")
	await wait_seconds(1.5)
	assert_eq(lift.state, Elevator.State.CLOSED, "doors closed after the report")
	assert_eq(GameManager.stats.reported, 1, "counted")


func test_anomaly_refused_when_lift_already_open_and_expires() -> void:
	var m := game.anomalies
	lift.snap(true)
	assert_false(m.activate(&"elevator_opens_empty", &"lift_doors"), "refused while open")
	lift.snap(false)
	assert_true(m.activate(&"elevator_opens_empty", &"lift_doors", false), "ok when closed")
	var inst: AnomalyManager.Instance = m.active[0]
	inst.timer.start(0.2)
	await wait_seconds(2.5)
	assert_true(m.active.is_empty(), "expired")
	assert_eq(lift.state, Elevator.State.CLOSED, "closed again on expiry")
	assert_eq(GameManager.stats.missed, 1, "counted as missed")
