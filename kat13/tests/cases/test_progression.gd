extends TestCase
## End-to-end progression through the real game scene with the real player
## controller and physics: pick up the key, leave the guard room, unlock the
## electrical room, throw the breaker, then find and report an anomaly.

var game: GameRoot
var p: PlayerController


func before_each() -> void:
	game = TestHelpers.GAME_SCENE.instantiate() as GameRoot
	game.capture_mouse = false
	game.anomaly_options = {"count": 0}      # we trigger the anomaly ourselves
	add_child(game)
	p = game.player
	await wait_physics(5)
	Engine.time_scale = 3.0


func after_each() -> void:
	Engine.time_scale = 1.0
	TestHelpers.release_inputs()
	game.queue_free()
	await wait_frames(2)


## Steer towards a point on the floor and walk until close (or give up).
func _walk_to(target: Vector3, tolerance: float = 0.35, max_ticks: int = 1500) -> bool:
	Input.action_press(&"move_forward")
	var reached := false
	for i in max_ticks:
		var d := target - p.global_position
		d.y = 0.0
		if d.length() < tolerance:
			reached = true
			break
		p.rotation.y = atan2(-d.x, -d.z)
		await get_tree().physics_frame
	Input.action_release(&"move_forward")
	if not reached:
		print("    [walk] gave up heading to %s at %s" % [target, p.global_position])
	await wait_physics(6)
	return reached


func _face(point: Vector3) -> void:
	TestHelpers.look_at_point(p, point)
	await wait_physics(4)


func test_full_vertical_slice_playthrough() -> void:
	var level := game.level
	assert_near(p.global_position.distance_to(level.spawn_position), 0.0, 0.2, "starts at the spawn point")

	# 1. Take the electrical room key from the guard desk.
	assert_true(await _walk_to(Vector3(3.6, 0, 2.45)), "reached desk approach (1)")
	assert_true(await _walk_to(Vector3(4.5, 0, 2.45)), "reached desk")
	var key := level.get_node("Props/ElectricalKey")
	await _face(key.global_position)
	assert_eq(p.interaction.current, key, "key is the focused interactable")
	p.interaction.try_interact()
	assert_true(GameManager.has_key(&"electrical_room"), "key collected")

	# 2. Leave the guard room through its door.
	assert_true(await _walk_to(Vector3(2.2, 0, 2.4)), "reached the room door")
	var sec := level.get_door(&"security")
	await _face(Vector3(2.2, 1.0, 1.3))
	assert_eq(p.interaction.current, sec, "security door focused")
	p.interaction.try_interact()
	await wait_seconds(1.2)
	assert_eq(sec.state, Door.State.OPEN, "security door opened")
	assert_true(await _walk_to(Vector3(2.2, 0, -0.5)), "stepped into the corridor (clear of the open door leaf)")

	# 3. Walk the corridor to the electrical room and unlock it with the key.
	assert_true(await _walk_to(Vector3(18.5, 0, 0.0), 0.5, 2500), "walked the corridor")
	var elec := level.get_door(&"electrical")
	assert_true(elec.locked, "electrical door starts locked")
	await _face(Vector3(18.5, 1.0, -1.3))
	assert_eq(p.interaction.current, elec, "electrical door focused")
	assert_eq(elec.get_interact_prompt(p), "Unlock with key", "prompt tells the player the key fits")
	p.interaction.try_interact()
	await wait_seconds(1.4)
	assert_false(elec.locked, "unlocked with the key")
	assert_eq(elec.state, Door.State.OPEN, "electrical door open")

	# 4. Enter the room and cut the corridor power.
	assert_true(await _walk_to(Vector3(18.5, 0, -3.6)), "entered the electrical room")
	await _face(level.breaker.global_position)
	assert_eq(p.interaction.current, level.breaker, "breaker focused")
	p.interaction.try_interact()
	assert_true(GameManager.has_flag(&"power_off_corridor"), "power is off")
	for l in level.get_node("Lights").get_children():
		if l is FluorescentLight and l.zone == &"corridor":
			assert_false(l.powered, "%s is dark" % l.name)
	# ...and restore it.
	p.interaction.try_interact()
	assert_false(GameManager.has_flag(&"power_off_corridor"), "power restored")

	# 5. An anomaly appears; find it and report it.
	assert_true(await _walk_to(Vector3(18.5, 0, -0.3)), "left the electrical room")
	var label := level.get_node("Props/FloorSign/Text") as Label3D
	var normal_text := label.text
	assert_true(game.anomalies.activate(&"floor_sign_13", &"sign_wall"), "anomaly appears")
	assert_true(await _walk_to(Vector3(11.75, 0, 0.1), 0.4, 2000), "walked to the sign")
	await _face(Vector3(11.75, 1.95, -1.28))
	assert_eq(label.text, "FLOOR 13", "player can read the wrong sign")
	assert_eq(p.interaction.try_report(), &"sign_wall", "report ray targets the sign")
	assert_eq(GameManager.stats.reported, 1, "report counted")
	assert_eq(label.text, normal_text, "world restored after a correct report")
	assert_true(game.anomalies.active.is_empty(), "no anomaly left")


func test_locked_end_doors_cannot_be_used_to_leave() -> void:
	for id in [&"entrance", &"stairs"]:
		var d := game.level.get_door(id)
		assert_true(d.locked, "%s locked in V0.1" % id)
		d.interact(p)
		await wait_seconds(0.3)
		assert_eq(d.state, Door.State.CLOSED, "%s stays closed" % id)


func test_player_cannot_leave_the_building_shell() -> void:
	# Walk into each outer wall; the player must never end up outside the slice.
	var targets := [Vector3(-3, 0, 0), Vector3(30, 0, 0), Vector3(10, 0, 8), Vector3(10, 0, -9)]
	p.global_position = Vector3(10, 0.05, 0.0)
	for t in targets:
		await _walk_to(t, 0.3, 600)
		var pos := p.global_position
		assert_true(pos.x > -0.1 and pos.x < 26.1 and pos.z > -5.5 and pos.z < 5.5 and pos.y > -0.2,
			"stayed inside the building walking towards %s (at %s)" % [str(t), str(pos)])
		p.global_position = Vector3(10, 0.05, 0.0)
		await wait_physics(2)
