extends TestCase
## Interaction ray, doors (open/close/lock/key), key pickup, breaker, info
## props and the report ray.

var world: Node3D
var player: PlayerController


func before_each() -> void:
	world = Node3D.new()
	add_child(world)
	TestHelpers.make_floor(world)
	player = TestHelpers.spawn_player(world, Vector3(0, 0.05, -0.8))
	await wait_physics(3)


func after_each() -> void:
	TestHelpers.release_inputs()
	world.queue_free()
	await wait_frames(1)


## Door whose closed leaf spans x in [-0.5, 0.5] at the given z (hinge at x=-0.5).
func _door(z: float, yaw_deg: float = 0.0, locked: bool = false, key: StringName = &"") -> Door:
	var d := Door.new()
	d.door_id = &"t"
	d.locked = locked
	d.key_id = key
	d.position = Vector3(-0.5, 0, z) if yaw_deg == 0.0 else Vector3(0.5, 0, z)
	d.rotation.y = deg_to_rad(yaw_deg)
	world.add_child(d)
	return d


func _aim_at_door(z: float) -> void:
	TestHelpers.look_at_point(player, Vector3(0, 1.0, z))
	await wait_physics(3)


func test_focus_and_prompt() -> void:
	var d := _door(-2.5)
	var prompts := []
	var cb := func(p: String, _t: Node) -> void: prompts.append(p)
	Events.interaction_focus_changed.connect(cb)
	await _aim_at_door(-2.5)
	assert_eq(player.interaction.current, d, "door is focused")
	assert_true(prompts.has("Open"), "prompt 'Open' announced (%s)" % str(prompts))
	TestHelpers.look_at_point(player, Vector3(5, 1.0, -0.8))
	await wait_physics(3)
	assert_null(player.interaction.current, "focus cleared when looking away")
	assert_eq(prompts.back(), "", "empty prompt announced")
	Events.interaction_focus_changed.disconnect(cb)


func test_door_opens_and_closes() -> void:
	var d := _door(-2.5)
	await _aim_at_door(-2.5)
	assert_true(player.interaction.try_interact(), "interact accepted")
	await wait_seconds(1.0)
	assert_eq(d.state, Door.State.OPEN, "open")
	assert_near(absf(d._angle), deg_to_rad(100.0), 0.03, "open angle")
	assert_eq(d.get_interact_prompt(player), "Close", "prompt flips to Close")
	d.interact(player)
	await wait_seconds(1.0)
	assert_eq(d.state, Door.State.CLOSED, "closed again")
	assert_near(d._angle, 0.0, 0.02, "angle back to 0")


func test_door_swings_away_from_the_player_on_both_sides() -> void:
	var d := _door(-2.5)
	d.open(player)   # player at z=-0.8: +Z side of the door
	await wait_seconds(1.0)
	var angle_front := d._angle
	d.snap(false)
	player.global_position = Vector3(0, 0.05, -4.2)   # now on the -Z side
	d.open(player)
	await wait_seconds(1.0)
	var angle_back := d._angle
	assert_true(angle_front > 0.0 and angle_back < 0.0, "opposite swing directions (%.2f / %.2f)" % [angle_front, angle_back])


func test_closed_door_blocks_open_door_lets_player_through() -> void:
	var d := _door(-2.5)
	await wait_physics(3)
	Input.action_press(&"move_forward")
	await wait_seconds(2.0)
	assert_true(player.global_position.z > -2.4, "blocked by closed door (z=%.2f)" % player.global_position.z)
	Input.action_release(&"move_forward")
	d.snap(true, deg_to_rad(100))
	await wait_physics(3)
	Input.action_press(&"move_forward")
	await wait_seconds(2.0)
	assert_true(player.global_position.z < -3.2, "walked through the open door (z=%.2f)" % player.global_position.z)


func test_locked_door_requires_key() -> void:
	var d := _door(-2.5, 0.0, true, &"test_key")
	var notes := []
	var cb := func(t: String, _d: float) -> void: notes.append(t)
	Events.notification_requested.connect(cb)
	await _aim_at_door(-2.5)
	assert_eq(d.get_interact_prompt(player), "Locked", "locked prompt")
	player.interaction.try_interact()
	await wait_seconds(0.5)
	assert_eq(d.state, Door.State.CLOSED, "stays closed without the key")
	assert_true(d.locked, "still locked")
	assert_eq(notes.size(), 1, "player told why")
	GameManager.add_key(&"test_key")
	assert_eq(d.get_interact_prompt(player), "Unlock with key", "unlock prompt with key")
	player.interaction.try_interact()
	await wait_seconds(1.0)
	assert_false(d.locked, "unlocked by key")
	assert_eq(d.state, Door.State.OPEN, "opened")
	Events.notification_requested.disconnect(cb)


func test_interaction_range_and_line_of_sight() -> void:
	var d := _door(-4.5)   # 3.7 m away: out of reach
	await _aim_at_door(-4.5)
	assert_null(player.interaction.current, "too far to interact")
	player.global_position = Vector3(0, 0.05, -3.2)
	await _aim_at_door(-4.5)
	assert_eq(player.interaction.current, d, "in range")
	TestHelpers.make_box(world, Vector3(0, 1.0, -3.9), Vector3(3, 2.0, 0.1))   # wall between
	await _aim_at_door(-4.5)
	assert_null(player.interaction.current, "wall blocks the interaction ray")


func test_key_pickup() -> void:
	var k := KeyPickup.new()
	k.key_id = &"electrical_room"
	k.position = Vector3(0, 1.1, -1.9)
	world.add_child(k)
	await wait_physics(2)
	TestHelpers.look_at_point(player, k.global_position)
	await wait_physics(3)
	assert_eq(player.interaction.current, k, "key focused")
	assert_eq(k.get_interact_prompt(player), "Pick up Electrical room key", "prompt")
	player.interaction.try_interact()
	assert_true(GameManager.has_key(&"electrical_room"), "key in inventory")
	await wait_frames(2)
	assert_false(is_instance_valid(k), "pickup removed from the world")
	# A key that was already collected does not respawn.
	var k2 := KeyPickup.new()
	k2.key_id = &"electrical_room"
	world.add_child(k2)
	await wait_frames(2)
	assert_false(is_instance_valid(k2), "collected key does not reappear")


func test_breaker_switch_controls_corridor_lights() -> void:
	var light := FluorescentLight.new()
	light.zone = &"corridor"
	world.add_child(light)
	var b := BreakerSwitch.new()
	b.zone = &"corridor"
	var lever := MeshInstance3D.new()
	lever.name = "Lever"
	b.add_child(lever)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.4, 0.4, 0.2)
	cs.shape = bs
	b.add_child(cs)
	b.position = Vector3(0, 1.2, -1.6)
	world.add_child(b)
	await wait_physics(2)
	TestHelpers.look_at_point(player, b.global_position)
	await wait_physics(3)
	assert_eq(player.interaction.current, b, "breaker focused")
	var events := []
	var cb := func(zone: StringName, on: bool) -> void: events.append([zone, on])
	Events.power_changed.connect(cb)
	player.interaction.try_interact()
	assert_eq(events, [[&"corridor", false]], "power-off broadcast")
	assert_false(light.powered, "light is off")
	assert_true(GameManager.has_flag(&"power_off_corridor"), "state stored in session flags")
	assert_eq(b.get_interact_prompt(player), "Restore the corridor power", "prompt flips")
	player.interaction.try_interact()
	assert_true(light.powered, "light back on")
	assert_false(GameManager.has_flag(&"power_off_corridor"), "flag cleared")
	Events.power_changed.disconnect(cb)


func test_info_interactable_shows_message() -> void:
	var i := InfoInteractable.new()
	i.message_key = "MSG_ELEVATOR_OUT"
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.4, 0.4, 0.2)
	cs.shape = bs
	i.add_child(cs)
	i.position = Vector3(0, 1.2, -1.6)
	world.add_child(i)
	await wait_physics(2)
	TestHelpers.look_at_point(player, i.global_position)
	await wait_physics(3)
	var notes := []
	var cb := func(t: String, _d: float) -> void: notes.append(t)
	Events.notification_requested.connect(cb)
	player.interaction.try_interact()
	assert_eq(notes, ["Out of service for maintenance."], "message shown")
	Events.notification_requested.disconnect(cb)


func test_report_ray_resolves_anchor() -> void:
	var d := _door(-3.5)
	var a := AnomalyAnchor.new()
	a.anchor_id = &"door_x"
	a.target = d
	world.add_child(a)
	await wait_physics(2)
	var got := []
	var cb := func(id: StringName) -> void: got.append(id)
	Events.report_requested.connect(cb)
	TestHelpers.look_at_point(player, Vector3(0, 1.0, -3.5))
	await wait_physics(2)
	assert_eq(player.interaction.try_report(), &"door_x", "report returns the anchor id (3 m away, beyond interact range)")
	assert_eq(got, [&"door_x"], "report_requested emitted")
	TestHelpers.look_at_point(player, Vector3(8, 1.0, 0.0))
	await wait_physics(2)
	assert_eq(player.interaction.try_report(), &"", "nothing reportable ahead")
	Events.report_requested.disconnect(cb)
