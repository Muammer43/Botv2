class_name InputDefaults
extends RefCounted
## Default input map, registered from code so it is reviewable in diffs and so
## key rebinding (SettingsManager) can restore it. Gamepad bindings are fixed;
## keyboard/mouse bindings of REBINDABLE actions can be changed by the player.
## Touch controls (future Android work) should emit these same actions.

const REBINDABLE: Array[StringName] = [
	&"move_forward", &"move_back", &"move_left", &"move_right",
	&"sprint", &"crouch", &"interact", &"flashlight", &"report",
]

const ALL_ACTIONS: Array[StringName] = [
	&"move_forward", &"move_back", &"move_left", &"move_right",
	&"sprint", &"crouch", &"interact", &"flashlight", &"report", &"pause",
	&"look_left", &"look_right", &"look_up", &"look_down",
]

const DEADZONE := 0.2


static func default_key(action: StringName) -> Key:
	match action:
		&"move_forward": return KEY_W
		&"move_back": return KEY_S
		&"move_left": return KEY_A
		&"move_right": return KEY_D
		&"sprint": return KEY_SHIFT
		&"crouch": return KEY_C
		&"interact": return KEY_E
		&"flashlight": return KEY_F
		&"report": return KEY_R
		&"pause": return KEY_ESCAPE
	return KEY_NONE


static func make_key_event(physical_keycode: int) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.physical_keycode = physical_keycode as Key
	return ev


static func _joy_button(index: JoyButton) -> InputEventJoypadButton:
	var ev := InputEventJoypadButton.new()
	ev.button_index = index
	return ev


static func _joy_axis(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = value
	return ev


## Registers every action (idempotent: existing actions are reset to defaults).
static func apply_defaults() -> void:
	for action in ALL_ACTIONS:
		if InputMap.has_action(action):
			InputMap.erase_action(action)
		InputMap.add_action(action, DEADZONE)

	for action in REBINDABLE:
		InputMap.action_add_event(action, make_key_event(default_key(action)))
	InputMap.action_add_event(&"crouch", make_key_event(KEY_CTRL))
	InputMap.action_add_event(&"pause", make_key_event(KEY_ESCAPE))

	# Gamepad (fixed layout, standard XInput-style indices)
	InputMap.action_add_event(&"move_left", _joy_axis(JOY_AXIS_LEFT_X, -1.0))
	InputMap.action_add_event(&"move_right", _joy_axis(JOY_AXIS_LEFT_X, 1.0))
	InputMap.action_add_event(&"move_forward", _joy_axis(JOY_AXIS_LEFT_Y, -1.0))
	InputMap.action_add_event(&"move_back", _joy_axis(JOY_AXIS_LEFT_Y, 1.0))
	InputMap.action_add_event(&"look_left", _joy_axis(JOY_AXIS_RIGHT_X, -1.0))
	InputMap.action_add_event(&"look_right", _joy_axis(JOY_AXIS_RIGHT_X, 1.0))
	InputMap.action_add_event(&"look_up", _joy_axis(JOY_AXIS_RIGHT_Y, -1.0))
	InputMap.action_add_event(&"look_down", _joy_axis(JOY_AXIS_RIGHT_Y, 1.0))
	InputMap.action_add_event(&"interact", _joy_button(JOY_BUTTON_A))
	InputMap.action_add_event(&"crouch", _joy_button(JOY_BUTTON_B))
	InputMap.action_add_event(&"flashlight", _joy_button(JOY_BUTTON_X))
	InputMap.action_add_event(&"report", _joy_button(JOY_BUTTON_Y))
	InputMap.action_add_event(&"sprint", _joy_button(JOY_BUTTON_LEFT_STICK))
	InputMap.action_add_event(&"pause", _joy_button(JOY_BUTTON_START))


## Replace the keyboard/mouse events of one rebindable action with `event`.
static func rebind(action: StringName, event: InputEvent) -> void:
	if not InputMap.has_action(action):
		return
	for existing in InputMap.action_get_events(action):
		if existing is InputEventKey or existing is InputEventMouseButton:
			InputMap.action_erase_event(action, existing)
	InputMap.action_add_event(action, event)


## First keyboard/mouse event bound to the action (null if none).
static func primary_event(action: StringName) -> InputEvent:
	if not InputMap.has_action(action):
		return null
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey or ev is InputEventMouseButton:
			return ev
	return null


## Human readable label for the action's keyboard/mouse binding.
static func display_text(action: StringName) -> String:
	var ev := primary_event(action)
	if ev == null:
		return "?"
	if ev is InputEventKey:
		var k := ev as InputEventKey
		var code: int = k.physical_keycode if k.physical_keycode != KEY_NONE else k.keycode
		var label := OS.get_keycode_string(code as Key)
		return label if label != "" else "?"
	if ev is InputEventMouseButton:
		return "Mouse %d" % (ev as InputEventMouseButton).button_index
	return ev.as_text()


## Serialisable form used by the settings file.
static func event_to_array(ev: InputEvent) -> Array:
	if ev is InputEventKey:
		var k := ev as InputEventKey
		return ["key", int(k.physical_keycode if k.physical_keycode != KEY_NONE else k.keycode)]
	if ev is InputEventMouseButton:
		return ["mouse", int((ev as InputEventMouseButton).button_index)]
	return []


static func array_to_event(a: Array) -> InputEvent:
	if a.size() != 2:
		return null
	if a[0] == "key":
		return make_key_event(int(a[1]))
	if a[0] == "mouse":
		var m := InputEventMouseButton.new()
		m.button_index = int(a[1]) as MouseButton
		return m
	return null
