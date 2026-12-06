class_name TouchControls
extends CanvasLayer
## On-screen controls for phones/tablets (landscape).
##
##  * Left side  : virtual joystick (floating: appears under the thumb; or fixed).
##  * Right side : drag anywhere that is not a button to look around.
##  * Buttons    : Use, Flashlight, Report, Sprint (latching), Crouch (latching), Pause.
##
## Every finger is tracked by its touch index, so the stick, the look area and any
## button can be used at the same time (multi-touch). The controls only ever emit the
## game's normal input actions (InputEventAction), exactly like a keyboard would, and
## call PlayerController.apply_look() for camera drags. All positions are in
## *viewport* units (the project stretches with canvas_items/expand, so the layout
## adapts to every aspect ratio); safe-area insets (notches) are honoured.
##
## Nothing here runs per frame: it reacts to input events and redraws only on change.

const LOOK_RAD_PER_UNIT := 0.0030        # radians per viewport unit at sensitivity 1.0
const STICK_DEAD_ZONE := 0.12
const STICK_RADIUS := 84.0
const STICK_ZONE_FRACTION := 0.42        # left part of the screen that starts the stick

## Names, in the order they are laid out.
const BUTTONS: Array[Dictionary] = [
	{"id": &"interact", "action": &"interact", "toggle": false, "radius": 62.0},
	{"id": &"flashlight", "action": &"flashlight", "toggle": false, "radius": 40.0},
	{"id": &"report", "action": &"report", "toggle": false, "radius": 40.0},
	{"id": &"sprint", "action": &"sprint", "toggle": true, "radius": 38.0},
	{"id": &"crouch", "action": &"crouch", "toggle": true, "radius": 38.0},
	{"id": &"pause", "action": &"pause", "toggle": false, "radius": 26.0},
]

class Pad:
	extends Control
	var owner_tc: TouchControls

	func _draw() -> void:
		if owner_tc:
			owner_tc._draw_pad(self)


var enabled := true               ## false while paused / in menus: touches are ignored
var player: PlayerController      ## receives look input (set by GameRoot)

var _pad: Pad
var _buttons: Array[Dictionary] = []      # runtime copies with center/radius/finger/latched
var _fingers: Dictionary = {}             # touch index -> {"role": "stick"/"look"/"button", ...}
var _stick_finger := -1
var _stick_center := Vector2.ZERO
var _stick_vec := Vector2.ZERO
var _look_finger := -1
var _action_strength: Dictionary = {}     # action -> last strength sent
var _has_focus := false
var _insets := Vector4.ZERO               # left, top, right, bottom (viewport units)
var _view := Vector2(1280, 720)


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_pad = Pad.new()
	_pad.owner_tc = self
	_pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_pad)
	for b in BUTTONS:
		var d := b.duplicate()
		d["center"] = Vector2.ZERO
		d["finger"] = -1
		d["latched"] = false
		_buttons.append(d)
	get_viewport().size_changed.connect(relayout)
	Events.settings_changed.connect(_on_settings_changed)
	Events.language_changed.connect(func(_l: String) -> void: _pad.queue_redraw())
	Events.interaction_focus_changed.connect(_on_focus)
	Events.pause_changed.connect(_on_pause_changed)
	Events.game_state_changed.connect(func(_s: int) -> void: _update_enabled())
	refresh_visibility()
	relayout()


# ----------------------------------------------------------------- state

## True when the touch UI should be shown and respond.
func is_active() -> bool:
	return visible and enabled


func refresh_visibility() -> void:
	visible = TouchMode.is_touch_ui()
	if not visible:
		release_all()
	_pad.queue_redraw()


func _update_enabled() -> void:
	var playing := GameManager.state == GameManager.State.PLAYING
	set_enabled(playing)


func set_enabled(value: bool) -> void:
	if enabled == value:
		return
	enabled = value
	if not enabled:
		release_all()
	_pad.queue_redraw()


func _on_pause_changed(paused: bool) -> void:
	set_enabled(not paused and GameManager.state == GameManager.State.PLAYING)


func _on_focus(prompt: String, _target: Node) -> void:
	var f := prompt != ""
	if f != _has_focus:
		_has_focus = f
		_pad.queue_redraw()


func _on_settings_changed(key: String) -> void:
	if key == "controls/touch_ui":
		refresh_visibility()
	if key.begins_with("controls/touch_") or key == "controls/left_handed":
		relayout()


## Releases every finger and every action this node holds down (pause, focus loss, hide).
func release_all() -> void:
	for id in _fingers.keys():
		_end_finger(id)
	_fingers.clear()
	_stick_finger = -1
	_look_finger = -1
	_stick_vec = Vector2.ZERO
	for b in _buttons:
		b.finger = -1
		if b.latched:
			b.latched = false
			_send(b.action, false)
	for a in [&"move_forward", &"move_back", &"move_left", &"move_right"]:
		_send(a, false)
	_pad.queue_redraw()


# ----------------------------------------------------------------- layout

static func compute_insets(view: Vector2, window: Vector2, safe: Rect2i) -> Vector4:
	if window.x <= 0.0 or window.y <= 0.0:
		return Vector4.ZERO
	var sx := view.x / window.x
	var sy := view.y / window.y
	var left := maxf(0.0, float(safe.position.x)) * sx
	var top := maxf(0.0, float(safe.position.y)) * sy
	var right := maxf(0.0, window.x - float(safe.position.x + safe.size.x)) * sx
	var bottom := maxf(0.0, window.y - float(safe.position.y + safe.size.y)) * sy
	return Vector4(left, top, right, bottom)


func relayout() -> void:
	if _pad == null:
		return
	_view = get_viewport().get_visible_rect().size
	_insets = Vector4.ZERO
	if TouchMode.is_native_mobile():
		_insets = compute_insets(_view, Vector2(DisplayServer.window_get_size()),
			DisplayServer.get_display_safe_area())
	layout(_view, _insets)


## Positions the buttons for a viewport of `view` units with safe-area `insets`
## (left, top, right, bottom). Public so tests can check any aspect ratio.
func layout(view: Vector2, insets: Vector4 = Vector4.ZERO) -> void:
	_view = view
	_insets = insets
	var s := float(SettingsManager.get_value("controls/touch_button_scale"))
	var mr := 30.0 + insets.z
	var mb := 26.0 + insets.w
	var base := Vector2(view.x - mr, view.y - mb)
	var offsets := {
		&"interact": Vector2(-86, -86),
		&"flashlight": Vector2(-205, -48),
		&"report": Vector2(-62, -208),
		&"sprint": Vector2(-186, -160),
		&"crouch": Vector2(-318, -48),
	}
	for b in _buttons:
		b.scale = s
		b.rad = float(b.radius) * s
		if b.id == &"pause":
			b.center = Vector2(view.x - 30.0 - insets.z - 34.0 * s, 30.0 + insets.y + 34.0 * s)
		else:
			b.center = base + (offsets[b.id] as Vector2) * s
		if _mirrored():
			b.center.x = view.x - b.center.x
	_pad.queue_redraw()


func _mirrored() -> bool:
	return bool(SettingsManager.get_value("controls/left_handed"))


func button_center(id: StringName) -> Vector2:
	for b in _buttons:
		if b.id == id:
			return b.center
	return Vector2.ZERO


func button_radius(id: StringName) -> float:
	for b in _buttons:
		if b.id == id:
			return b.rad
	return 0.0


func is_latched(id: StringName) -> bool:
	for b in _buttons:
		if b.id == id:
			return b.latched
	return false


## Centre of the stick when it is in fixed mode (also the resting hint position).
func fixed_stick_center() -> Vector2:
	var s := float(SettingsManager.get_value("controls/touch_button_scale"))
	var x := 40.0 + _insets.x + STICK_RADIUS * s + 30.0
	var c := Vector2(x, _view.y - 26.0 - _insets.w - STICK_RADIUS * s - 30.0)
	if _mirrored():
		c.x = _view.x - c.x
	return c


func _stick_zone_contains(p: Vector2) -> bool:
	var w := _view.x * STICK_ZONE_FRACTION
	return p.x >= _view.x - w if _mirrored() else p.x <= w


# ----------------------------------------------------------------- input

func _input(event: InputEvent) -> void:
	if not is_active():
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			if _touch_down(t.index, t.position):
				get_viewport().set_input_as_handled()
		else:
			if _touch_up(t.index):
				get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if _touch_move(d.index, d.position, d.relative):
			get_viewport().set_input_as_handled()


func _touch_down(index: int, pos: Vector2) -> bool:
	if _fingers.has(index):
		return true
	# 1. buttons (a little forgiving around the edge)
	for b in _buttons:
		if b.finger == -1 and pos.distance_to(b.center) <= float(b.rad) * 1.2:
			b.finger = index
			_fingers[index] = {"role": "button", "id": b.id}
			_press_button(b)
			_pad.queue_redraw()
			return true
	# 2. stick
	var in_fixed := pos.distance_to(fixed_stick_center()) <= STICK_RADIUS * 1.8 * float(SettingsManager.get_value("controls/touch_button_scale"))
	var floating := int(SettingsManager.get_value("controls/touch_stick_mode")) == 0
	if _stick_finger == -1 and _stick_zone_contains(pos) and (floating or in_fixed):
		_stick_finger = index
		_stick_center = pos if floating else fixed_stick_center()
		_fingers[index] = {"role": "stick"}
		_update_stick(pos)
		_pad.queue_redraw()
		return true
	# 3. look
	if _look_finger == -1 and not _stick_zone_contains(pos):
		_look_finger = index
		_fingers[index] = {"role": "look"}
		return true
	return false


func _touch_up(index: int) -> bool:
	if not _fingers.has(index):
		return false
	_end_finger(index)
	_fingers.erase(index)
	_pad.queue_redraw()
	return true


func _end_finger(index: int) -> void:
	var info: Dictionary = _fingers.get(index, {})
	match info.get("role", ""):
		"stick":
			_stick_finger = -1
			_stick_vec = Vector2.ZERO
			_apply_stick()
			_unlatch(&"sprint")     # stop running when the thumb leaves the stick
		"look":
			_look_finger = -1
		"button":
			for b in _buttons:
				if b.id == info.id:
					b.finger = -1
					if not b.toggle:
						_send(b.action, false)


func _touch_move(index: int, pos: Vector2, relative: Vector2) -> bool:
	var info: Dictionary = _fingers.get(index, {})
	match info.get("role", ""):
		"stick":
			_update_stick(pos)
			return true
		"look":
			if player != null and is_instance_valid(player):
				var k := LOOK_RAD_PER_UNIT * float(SettingsManager.get_value("controls/touch_look_sensitivity"))
				player.apply_look(relative * k)
			return true
		"button":
			return true
	return false


func _update_stick(pos: Vector2) -> void:
	var s := float(SettingsManager.get_value("controls/touch_button_scale"))
	var radius := STICK_RADIUS * s
	var v := (pos - _stick_center) / radius
	if v.length() > 1.0:
		if int(SettingsManager.get_value("controls/touch_stick_mode")) == 0:
			# floating: drag the base along so the thumb never leaves it
			_stick_center = pos - v.normalized() * radius
		v = v.normalized()
	_stick_vec = v
	_apply_stick()
	_pad.queue_redraw()


func _apply_stick() -> void:
	var v := _stick_vec
	var len := v.length()
	if len < STICK_DEAD_ZONE:
		v = Vector2.ZERO
	else:
		v = v.normalized() * ((len - STICK_DEAD_ZONE) / (1.0 - STICK_DEAD_ZONE))
	_send(&"move_left", v.x < 0.0, -v.x)
	_send(&"move_right", v.x > 0.0, v.x)
	_send(&"move_forward", v.y < 0.0, -v.y)
	_send(&"move_back", v.y > 0.0, v.y)


func _press_button(b: Dictionary) -> void:
	if b.toggle:
		b.latched = not b.latched
		_send(b.action, b.latched)
	else:
		_send(b.action, true)


func _unlatch(id: StringName) -> void:
	for b in _buttons:
		if b.id == id and b.latched:
			b.latched = false
			_send(b.action, false)


## Sends an input action as a real input event (and sets the polled state too).
func _send(action: StringName, pressed: bool, strength: float = 1.0) -> void:
	var st := strength if pressed else 0.0
	if absf(float(_action_strength.get(action, 0.0)) - st) < 0.01:
		return
	_action_strength[action] = st
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = pressed
	ev.strength = st
	Input.parse_input_event(ev)
	if pressed:
		Input.action_press(action, st)
	else:
		Input.action_release(action)


# ----------------------------------------------------------------- drawing

func _label_for(id: StringName) -> String:
	match id:
		&"interact": return tr("TOUCH_BTN_INTERACT")
		&"flashlight": return tr("TOUCH_BTN_FLASHLIGHT")
		&"report": return tr("TOUCH_BTN_REPORT")
		&"sprint": return tr("TOUCH_BTN_SPRINT")
		&"crouch": return tr("TOUCH_BTN_CROUCH")
		&"pause": return "II"
	return String(id)


func _draw_pad(c: Control) -> void:
	if not visible:
		return
	var a := float(SettingsManager.get_value("controls/touch_opacity"))
	var font := ThemeDB.fallback_font
	# stick
	var s := float(SettingsManager.get_value("controls/touch_button_scale"))
	var center := _stick_center if _stick_finger != -1 else fixed_stick_center()
	var radius := STICK_RADIUS * s
	var active := _stick_finger != -1
	c.draw_circle(center, radius, Color(1, 1, 1, (0.10 if active else 0.05) * (a / 0.6)))
	c.draw_arc(center, radius, 0.0, TAU, 48, Color(1, 1, 1, (0.45 if active else 0.22) * (a / 0.6)), 3.0, true)
	var knob := center + _stick_vec.limit_length(1.0) * radius
	c.draw_circle(knob, radius * 0.38, Color(1, 1, 1, (0.40 if active else 0.18) * (a / 0.6)))
	# buttons
	for b in _buttons:
		var pressed: bool = b.finger != -1 or b.latched
		var dim := 1.0
		if b.id == &"interact" and not _has_focus:
			dim = 0.55
		var fill := Color(0.8, 0.9, 0.7, 0.34 * a) if pressed else Color(1, 1, 1, 0.12 * a * dim)
		c.draw_circle(b.center, b.rad, fill)
		c.draw_arc(b.center, b.rad, 0.0, TAU, 40, Color(1, 1, 1, 0.55 * a * dim), 3.0, true)
		var label := _label_for(b.id)
		var fs := int(clampf(b.rad * 0.36, 12.0, 24.0))
		var ts := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		c.draw_string(font, b.center + Vector2(-ts.x * 0.5, fs * 0.35), label,
			HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, clampf(0.95 * a * dim + 0.2, 0.0, 1.0)))
