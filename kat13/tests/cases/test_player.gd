extends TestCase
## First-person controller on a flat test floor: movement, sprint/stamina,
## crouch (incl. ceiling check), look limits, flashlight, camera motion option.

var world: Node3D
var player: PlayerController


func before_each() -> void:
	world = Node3D.new()
	add_child(world)
	TestHelpers.make_floor(world)
	player = TestHelpers.spawn_player(world)
	await wait_physics(5)


func after_each() -> void:
	TestHelpers.release_inputs()
	world.queue_free()
	await wait_frames(1)


func _reset_at(pos: Vector3) -> void:
	player.global_position = pos
	player.velocity = Vector3.ZERO
	await wait_physics(3)


func test_stays_on_floor_and_lands_after_fall() -> void:
	assert_near(player.global_position.y, 0.0, 0.03, "standing on the floor")
	await _reset_at(Vector3(0, 3.0, 0))
	await wait_seconds(1.2)
	assert_near(player.global_position.y, 0.0, 0.03, "landed after a fall")
	assert_true(player.is_on_floor(), "is_on_floor")


func test_walk_forward() -> void:
	Input.action_press(&"move_forward")
	await wait_seconds(1.0)
	var z := player.global_position.z
	assert_true(z < -1.5 and z > -3.0, "walked roughly walk_speed metres (z=%.2f)" % z)
	assert_near(player.global_position.x, 0.0, 0.05, "no sideways drift")


func test_strafe_and_back() -> void:
	Input.action_press(&"move_right")
	await wait_seconds(0.6)
	assert_true(player.global_position.x > 0.8, "strafed right")
	Input.action_release(&"move_right")
	Input.action_press(&"move_back")
	await wait_seconds(0.6)
	assert_true(player.global_position.z > 0.8, "moved backwards (+Z)")


func test_sprint_is_faster_and_drains_stamina() -> void:
	Input.action_press(&"move_forward")
	await wait_seconds(0.8)
	var walked := -player.global_position.z
	Input.action_release(&"move_forward")
	await _reset_at(Vector3.ZERO)
	await wait_seconds(0.5)
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	await wait_seconds(0.8)
	var sprinted := -player.global_position.z
	assert_true(sprinted > walked * 1.35, "sprint distance %.2f vs walk %.2f" % [sprinted, walked])
	assert_true(player.is_sprinting, "sprinting")
	assert_true(player.stamina < player.stamina_max - 5.0, "stamina drained (%.1f)" % player.stamina)


func test_stamina_exhaustion_and_regeneration() -> void:
	player.stamina = 2.0
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	await wait_seconds(0.4)
	assert_true(player.exhausted, "exhausted at 0 stamina")
	assert_false(player.is_sprinting, "cannot sprint while exhausted")
	Input.action_release(&"sprint")
	Input.action_release(&"move_forward")
	await wait_seconds(3.4)
	assert_true(player.stamina > player.stamina_resume_threshold, "regenerated (%.1f)" % player.stamina)
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	await wait_seconds(0.3)
	assert_true(player.is_sprinting, "can sprint again after regenerating")
	assert_false(player.exhausted, "no longer exhausted")


func test_crouch_changes_height_and_speed() -> void:
	var shape := player.collision.shape as CapsuleShape3D
	assert_near(shape.height, 1.8, 0.01, "standing height")
	Input.action_press(&"crouch")
	await wait_seconds(0.5)
	assert_true(player.is_crouching, "crouching")
	assert_near(shape.height, 1.1, 0.05, "crouched capsule")
	assert_near(player.head.position.y, 0.95, 0.05, "eye height lowered")
	Input.action_press(&"move_forward")
	await wait_seconds(1.0)
	assert_true(-player.global_position.z < 1.6, "crouch walk is slower (%.2f m)" % -player.global_position.z)
	Input.action_release(&"crouch")
	Input.action_release(&"move_forward")
	await wait_seconds(0.5)
	assert_false(player.is_crouching, "stood up again")
	assert_near(shape.height, 1.8, 0.05, "capsule restored")


func test_cannot_stand_up_under_low_ceiling() -> void:
	Input.action_press(&"crouch")
	await wait_seconds(0.5)
	var ceiling := TestHelpers.make_box(world, Vector3(0, 1.5, 0), Vector3(4, 0.3, 4))   # underside at y = 1.35
	await wait_physics(3)
	Input.action_release(&"crouch")
	await wait_seconds(0.6)
	assert_true(player.is_crouching, "stays crouched under a 1.35 m ceiling")
	ceiling.queue_free()
	await wait_seconds(0.6)
	assert_false(player.is_crouching, "stands once the ceiling is gone")


func test_crouch_toggle_option() -> void:
	SettingsManager.set_value("controls/crouch_toggle", true, false)
	var ev := InputEventAction.new()
	ev.action = &"crouch"
	ev.pressed = true
	player._unhandled_input(ev)
	await wait_seconds(0.4)
	assert_true(player.is_crouching, "toggled on")
	player._unhandled_input(ev)
	await wait_seconds(0.4)
	assert_false(player.is_crouching, "toggled off")


func test_look_limits_and_inversion() -> void:
	player.apply_look(Vector2(0.0, 10.0))
	assert_near(player.pitch, deg_to_rad(-85.0), 0.001, "pitch clamped looking down")
	player.apply_look(Vector2(0.0, -20.0))
	assert_near(player.pitch, deg_to_rad(85.0), 0.001, "pitch clamped looking up")
	player.pitch = 0.0
	var yaw0 := player.rotation.y
	player.apply_look(Vector2(0.5, 0.0))
	assert_near(player.rotation.y, yaw0 - 0.5, 0.001, "mouse right turns right")
	player.pitch = 0.0
	SettingsManager.set_value("controls/invert_y", true, false)
	player.apply_look(Vector2(0.0, 0.2))
	assert_near(player.pitch, 0.2, 0.001, "invert-Y reverses pitch")


func test_mouse_motion_uses_sensitivity_setting() -> void:
	player.require_captured_mouse = false   # headless has no real mouse capture
	var ev := InputEventMouseMotion.new()
	ev.relative = Vector2(100, 0)
	var y0 := player.rotation.y
	player._unhandled_input(ev)
	var d1 := y0 - player.rotation.y
	SettingsManager.set_value("controls/mouse_sensitivity", 2.0, false)
	y0 = player.rotation.y
	player._unhandled_input(ev)
	var d2 := y0 - player.rotation.y
	assert_near(d1, 100.0 * player.mouse_base_sensitivity, 0.001, "base sensitivity")
	assert_near(d2, d1 * 2.0, 0.001, "sensitivity setting doubles the turn")


func test_flashlight_toggle() -> void:
	var seen := []
	var cb := func(on: bool) -> void: seen.append(on)
	Events.flashlight_toggled.connect(cb)
	assert_false(player.flashlight.visible, "starts off")
	player.toggle_flashlight()
	assert_true(player.flashlight_on and player.flashlight.visible, "on")
	player.toggle_flashlight()
	assert_false(player.flashlight_on or player.flashlight.visible, "off")
	assert_eq(seen, [true, false], "signal sequence")
	Events.flashlight_toggled.disconnect(cb)


func test_flashlight_follows_camera_direction() -> void:
	player.set_flashlight(true)
	player.apply_look(Vector2(0.0, 0.0))
	player.rotation.y = deg_to_rad(90)
	await wait_seconds(0.8)   # smoothing catches up
	var cam_fwd := -player.head.global_basis.z
	var light_fwd := -player.flashlight_pivot.global_basis.z
	assert_true(cam_fwd.dot(light_fwd) > 0.995, "flashlight aligned with view (dot %.4f)" % cam_fwd.dot(light_fwd))


func test_camera_motion_option_disables_head_bob() -> void:
	Input.action_press(&"move_forward")
	var max_offset := 0.0
	for i in 40:
		await wait_physics(1)
		max_offset = maxf(max_offset, player.camera.position.length())
	assert_true(max_offset > 0.002, "head bob active by default (%.4f)" % max_offset)
	SettingsManager.set_value("accessibility/camera_motion", false, false)
	for i in 10:
		await wait_physics(1)
		assert_eq(player.camera.position, Vector3.ZERO, "no camera motion when option is off")


func test_input_disabled_blocks_movement_and_interaction() -> void:
	player.set_input_enabled(false)
	Input.action_press(&"move_forward")
	await wait_seconds(0.5)
	assert_near(player.global_position.z, 0.0, 0.05, "does not move")
	assert_false(player.interaction.enabled, "interaction disabled too")
	player.set_input_enabled(true)
	await wait_seconds(0.5)
	assert_true(player.global_position.z < -0.5, "moves after re-enabling")


func test_walls_block_the_player() -> void:
	TestHelpers.make_box(world, Vector3(0, 1.5, -3.0), Vector3(10, 3.0, 0.2))
	await wait_physics(2)
	Input.action_press(&"move_forward")
	await wait_seconds(2.5)
	assert_true(player.global_position.z > -2.75, "stopped by the wall (z=%.2f)" % player.global_position.z)
	assert_true(player.global_position.z < -2.4, "reached the wall (z=%.2f)" % player.global_position.z)


func test_save_state_roundtrip() -> void:
	player.global_position = Vector3(4.0, 0.0, -2.0)
	player.rotation.y = 1.1
	player.pitch = -0.3
	player.stamina = 40.0
	player.set_flashlight(true)
	var s := player.get_save_state()
	var json_roundtrip: Dictionary = JSON.parse_string(JSON.stringify(s))
	player.global_position = Vector3.ZERO
	player.rotation.y = 0.0
	player.set_flashlight(false)
	player.apply_save_state(json_roundtrip)
	assert_near(player.global_position.x, 4.0, 0.001, "x")
	assert_near(player.global_position.z, -2.0, 0.001, "z")
	assert_near(player.rotation.y, 1.1, 0.001, "yaw")
	assert_near(player.pitch, -0.3, 0.001, "pitch")
	assert_near(player.stamina, 40.0, 0.001, "stamina")
	assert_true(player.flashlight_on, "flashlight")
