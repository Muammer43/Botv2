extends TestCase
## Touch UI: layout on many aspect ratios + safe-area insets, multi-touch routing
## (stick + look + buttons at once), latching buttons, pause behaviour, and a real
## "tap USE to pick up the key" interaction. Events are injected exactly like the OS does.

var game: GameRoot
var touch: TouchControls
var p: PlayerController


func before_each() -> void:
	SettingsManager.set_value("controls/touch_ui", 1, false)
	SettingsManager.set_value("controls/left_handed", false, false)
	SettingsManager.set_value("controls/touch_stick_mode", 0, false)
	SettingsManager.set_value("controls/touch_button_scale", 1.0, false)
	game = TestHelpers.GAME_SCENE.instantiate() as GameRoot
	game.capture_mouse = false
	game.anomaly_options = {"count": 0}
	add_child(game)
	touch = game.touch
	p = game.player
	await wait_physics(3)
	touch.layout(Vector2(1280, 720))


func after_each() -> void:
	touch.release_all()
	TestHelpers.release_inputs()
	SettingsManager.set_value("controls/touch_ui", 0, false)
	SettingsManager.set_value("controls/left_handed", false, false)
	game.queue_free()
	await wait_frames(2)


# NOTE: the headless display server reports a 0x0 window, which makes the viewport rescale
# injected screen events (x20). So events are handed straight to the node's _input(), which is
# exactly what the viewport does after its own coordinate transform on a real device.
func _touch(index: int, pos: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = pos
	e.pressed = pressed
	touch._input(e)
	Input.flush_buffered_events()       # the emitted InputEventActions are dispatched here


func _drag(index: int, pos: Vector2, rel: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = pos
	e.relative = rel
	touch._input(e)


func test_touch_ui_visibility_follows_setting() -> void:
	assert_true(touch.visible, "forced on")
	SettingsManager.set_value("controls/touch_ui", 2, false)
	assert_false(touch.visible, "forced off")
	assert_false(TouchMode.is_touch_ui(), "TouchMode agrees")
	SettingsManager.set_value("controls/touch_ui", 1, false)
	assert_true(touch.visible, "back on")


func test_layout_fits_every_aspect_ratio() -> void:
	# Viewport sizes produced by the project's canvas_items + expand stretch for common phones/tablets.
	var views := {
		"16:9": Vector2(1280, 720), "18:9": Vector2(1440, 720), "19.5:9": Vector2(1560, 720),
		"21:9": Vector2(1680, 720), "16:10": Vector2(1280, 800), "4:3": Vector2(1280, 960),
	}
	for left_handed in [false, true]:
		SettingsManager.set_value("controls/left_handed", left_handed, false)
		for label in views:
			var v: Vector2 = views[label]
			for scale_value in [0.7, 1.0, 1.5]:
				SettingsManager.set_value("controls/touch_button_scale", scale_value, false)
				touch.layout(v, Vector4(0, 0, 0, 0))
				_assert_layout_ok(v, Vector4.ZERO, "%s lh=%s s=%.1f" % [label, left_handed, scale_value])


func _assert_layout_ok(v: Vector2, insets: Vector4, tag: String) -> void:
	var ids: Array[StringName] = [&"interact", &"flashlight", &"report", &"sprint", &"crouch", &"pause"]
	for i in ids.size():
		var c := touch.button_center(ids[i])
		var r := touch.button_radius(ids[i])
		assert_true(c.x - r >= insets.x and c.x + r <= v.x - insets.z, "%s: %s inside horizontally" % [tag, ids[i]])
		assert_true(c.y - r >= insets.y and c.y + r <= v.y - insets.w, "%s: %s inside vertically" % [tag, ids[i]])
		for j in range(i + 1, ids.size()):
			var d := c.distance_to(touch.button_center(ids[j]))
			assert_true(d >= r + touch.button_radius(ids[j]) + 4.0, "%s: %s/%s do not overlap" % [tag, ids[i], ids[j]])


func test_safe_area_insets_are_respected() -> void:
	# a 2400x1080 phone with a camera notch: 90 px left, 60 px right, 0 top, 36 px bottom gesture bar
	var window := Vector2(2400, 1080)
	var safe := Rect2i(90, 0, 2400 - 90 - 60, 1080 - 36)
	var ins := TouchControls.compute_insets(Vector2(1600, 720), window, safe)
	assert_near(ins.x, 90.0 * 1600.0 / 2400.0, 0.01, "left inset scaled to viewport units")
	assert_near(ins.z, 60.0 * 1600.0 / 2400.0, 0.01, "right inset")
	assert_near(ins.w, 36.0 * 720.0 / 1080.0, 0.01, "bottom inset")
	assert_near(ins.y, 0.0, 0.01, "top inset")
	touch.layout(Vector2(1600, 720), ins)
	_assert_layout_ok(Vector2(1600, 720), ins, "notch")
	assert_eq(TouchControls.compute_insets(Vector2(1280, 720), Vector2.ZERO, Rect2i()), Vector4.ZERO, "zero window is safe")


func test_left_handed_mirrors_layout() -> void:
	var right := touch.button_center(&"interact")
	SettingsManager.set_value("controls/left_handed", true, false)
	touch.layout(Vector2(1280, 720))
	var left := touch.button_center(&"interact")
	assert_near(left.x, 1280.0 - right.x, 0.01, "mirrored x")
	assert_near(left.y, right.y, 0.01, "same y")
	assert_true(touch.fixed_stick_center().x > 640.0, "stick moves to the right side")


func test_stick_moves_the_player_and_releases() -> void:
	var start := Vector2(200, 500)
	_touch(0, start, true)
	_drag(0, start + Vector2(0, -70), Vector2(0, -70))     # push up = forward
	assert_true(Input.is_action_pressed(&"move_forward"), "forward pressed")
	assert_true(Input.get_action_strength(&"move_forward") > 0.5, "analogue strength")
	assert_false(Input.is_action_pressed(&"move_back"), "back not pressed")
	var z0 := p.global_position.z
	await wait_physics(30)
	assert_true(p.global_position.z < z0 - 0.3, "player walked forward (-z); dz=%.2f" % (p.global_position.z - z0))
	_drag(0, start + Vector2(70, 0), Vector2(70, -70))     # right
	assert_true(Input.is_action_pressed(&"move_right"), "right pressed")
	assert_false(Input.is_action_pressed(&"move_forward"), "forward released when stick is right")
	_touch(0, start, false)
	assert_false(Input.is_action_pressed(&"move_right"), "released on lift")
	assert_false(Input.is_action_pressed(&"move_forward"), "released on lift (forward)")


func test_stick_dead_zone() -> void:
	_touch(0, Vector2(200, 500), true)
	_drag(0, Vector2(200 + 4, 500 - 4), Vector2(4, -4))
	assert_false(Input.is_action_pressed(&"move_forward"), "tiny thumb movement is ignored")
	_touch(0, Vector2(200, 500), false)


func test_look_drag_turns_camera_and_respects_sensitivity() -> void:
	var yaw0 := p.rotation.y
	_touch(1, Vector2(900, 300), true)
	_drag(1, Vector2(1000, 300), Vector2(100, 0))
	var d1 := absf(p.rotation.y - yaw0)
	assert_true(d1 > 0.1, "yaw changed by a drag (%.3f rad)" % d1)
	assert_true(p.rotation.y < yaw0, "dragging right turns right (negative yaw)")
	_touch(1, Vector2(1000, 300), false)
	SettingsManager.set_value("controls/touch_look_sensitivity", 2.0, false)
	var yaw1 := p.rotation.y
	_touch(1, Vector2(900, 300), true)
	_drag(1, Vector2(1000, 300), Vector2(100, 0))
	var d2 := absf(p.rotation.y - yaw1)
	assert_near(d2 / d1, 2.0, 0.05, "double sensitivity doubles the turn")
	_touch(1, Vector2(1000, 300), false)
	SettingsManager.set_value("controls/touch_look_sensitivity", 1.0, false)
	# vertical drag moves pitch, clamped
	var pitch0 := p.pitch
	_touch(1, Vector2(900, 300), true)
	_drag(1, Vector2(900, 500), Vector2(0, 200))
	assert_true(p.pitch < pitch0, "dragging down looks down")
	_touch(1, Vector2(900, 500), false)


func test_multitouch_stick_look_and_button_at_once() -> void:
	_touch(0, Vector2(200, 500), true)                           # finger 0: stick
	_drag(0, Vector2(200, 430), Vector2(0, -70))
	_touch(1, Vector2(800, 250), true)                           # finger 1: look
	var yaw0 := p.rotation.y
	_drag(1, Vector2(860, 250), Vector2(60, 0))
	var fl := touch.button_center(&"flashlight")
	assert_false(p.flashlight_on, "flashlight starts off")
	_touch(2, fl, true)                                          # finger 2: flashlight button
	_touch(2, fl, false)
	assert_true(p.flashlight_on, "flashlight toggled by the button while stick + look are held")
	assert_true(Input.is_action_pressed(&"move_forward"), "stick still held")
	_drag(1, Vector2(920, 250), Vector2(60, 0))
	assert_true(p.rotation.y < yaw0 - 0.2, "look still works")
	_touch(2, fl, true)
	_touch(2, fl, false)
	assert_false(p.flashlight_on, "toggles off again")
	_touch(0, Vector2(200, 430), false)
	_touch(1, Vector2(920, 250), false)
	assert_false(Input.is_action_pressed(&"move_forward"), "released")


func test_sprint_and_crouch_latch_and_sprint_stops_with_stick() -> void:
	var sp := touch.button_center(&"sprint")
	var cr := touch.button_center(&"crouch")
	_touch(0, sp, true)
	_touch(0, sp, false)
	assert_true(touch.is_latched(&"sprint"), "sprint latched")
	assert_true(Input.is_action_pressed(&"sprint"), "sprint action held")
	_touch(0, cr, true)
	_touch(0, cr, false)
	assert_true(touch.is_latched(&"crouch"), "crouch latched")
	await wait_physics(30)
	assert_true(p.is_crouching, "player crouches")
	_touch(0, cr, true)
	_touch(0, cr, false)
	await wait_physics(40)
	assert_false(touch.is_latched(&"crouch"), "crouch unlatched")
	assert_false(p.is_crouching, "player stands")
	# the sprint latch is cleared when the thumb leaves the stick
	_touch(1, Vector2(200, 500), true)
	_touch(1, Vector2(200, 500), false)
	assert_false(touch.is_latched(&"sprint"), "sprint released with the stick")


func test_buttons_do_not_start_look_and_stick_zone_does_not_look() -> void:
	var yaw0 := p.rotation.y
	_touch(0, touch.button_center(&"report"), true)
	_drag(0, touch.button_center(&"report") + Vector2(80, 0), Vector2(80, 0))
	_touch(0, touch.button_center(&"report"), false)
	assert_near(p.rotation.y, yaw0, 0.0001, "dragging from a button does not turn the camera")
	_touch(1, Vector2(150, 300), true)       # stick zone
	_drag(1, Vector2(250, 300), Vector2(100, 0))
	_touch(1, Vector2(250, 300), false)
	assert_near(p.rotation.y, yaw0, 0.0001, "stick zone never looks")


func test_pause_releases_and_ignores_touches() -> void:
	_touch(0, Vector2(200, 500), true)
	_drag(0, Vector2(200, 430), Vector2(0, -70))
	assert_true(Input.is_action_pressed(&"move_forward"), "moving")
	GameManager.set_paused(true)
	assert_false(Input.is_action_pressed(&"move_forward"), "paused: stick released")
	assert_false(touch.enabled, "controls disabled while paused")
	var yaw0 := p.rotation.y
	_touch(1, Vector2(900, 300), true)
	_drag(1, Vector2(1000, 300), Vector2(100, 0))
	assert_near(p.rotation.y, yaw0, 0.0001, "no look while paused")
	GameManager.set_paused(false)
	assert_true(touch.enabled, "re-enabled on resume")
	_touch(1, Vector2(1000, 300), false)


func test_pause_button_opens_the_pause_menu() -> void:
	var pb := touch.button_center(&"pause")
	_touch(0, pb, true)
	_touch(0, pb, false)
	await wait_frames(2)
	assert_true(game.pause_menu.is_open(), "pause button opens the menu")
	game.pause_menu.resume()


func test_tap_use_button_picks_up_the_key() -> void:
	var key := game.level.get_node("Props/ElectricalKey")
	p.global_position = Vector3(4.5, 0.05, 2.45)
	await wait_physics(8)
	TestHelpers.look_at_point(p, key.global_position)
	await wait_physics(5)
	assert_eq(p.interaction.current, key, "key focused")
	var ub := touch.button_center(&"interact")
	_touch(0, ub, true)
	_touch(0, ub, false)
	assert_true(GameManager.has_key(&"electrical_room"), "key collected by tapping USE")


func test_prompts_name_the_touch_button() -> void:
	SettingsManager.set_value("general/language", "en", false)
	assert_eq(SettingsManager.action_text(&"report"), "REPORT", "touch label in prompts")
	SettingsManager.set_value("general/language", "tr", false)
	assert_eq(SettingsManager.action_text(&"report"), "BİLDİR", "Turkish label")
	SettingsManager.set_value("general/language", "en", false)
	SettingsManager.set_value("controls/touch_ui", 2, false)
	assert_eq(SettingsManager.action_text(&"report"), "R", "keyboard label without touch UI")
