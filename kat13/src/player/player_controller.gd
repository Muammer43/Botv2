class_name PlayerController
extends CharacterBody3D
## First-person controller: walk / sprint (stamina) / crouch (ceiling aware),
## mouse + gamepad look, head bob (optional), flashlight, footsteps.
## Input comes from the InputMap actions registered in InputDefaults, so
## keyboard, gamepad and future touch controls share one code path.

@export_group("Movement")
@export var walk_speed := 2.7
@export var sprint_speed := 4.9
@export var crouch_speed := 1.35
@export var acceleration := 14.0
@export var air_control := 2.0
@export var gravity := 16.0
@export_group("Stamina")
@export var stamina_max := 100.0
@export var stamina_drain := 20.0
@export var stamina_regen := 16.0
@export var stamina_regen_delay := 1.2
@export var stamina_resume_threshold := 25.0
@export_group("Body")
@export var stand_height := 1.8
@export var crouch_height := 1.1
@export var eye_stand := 1.62
@export var eye_crouch := 0.95
@export_group("Look")
@export var mouse_base_sensitivity := 0.0022
@export var gamepad_look_speed := 2.6
@export var max_pitch_deg := 85.0

var input_enabled := true
var require_captured_mouse := true   # tests (headless has no real mouse capture) may disable this
var stamina := 100.0
var exhausted := false
var is_sprinting := false
var is_crouching := false
var flashlight_on := false
var pitch := 0.0

var _stamina_idle := 0.0
var _crouch_blend := 0.0   # 0 standing .. 1 crouched
var _bob_time := 0.0
var _step_distance := 0.0
var _last_step := 0
var _crouch_signalled := false

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var collision: CollisionShape3D = $CollisionShape3D
@onready var flashlight_pivot: Node3D = $Head/FlashlightPivot
@onready var flashlight: SpotLight3D = $Head/FlashlightPivot/Flashlight
@onready var ceiling_check: RayCast3D = $CeilingCheck
@onready var interaction: InteractionManager = $InteractionManager


func _ready() -> void:
	add_to_group("player")
	collision_layer = Layers.PLAYER
	collision_mask = Layers.WORLD
	stamina = stamina_max
	flashlight.visible = flashlight_on
	flashlight_pivot.top_level = true
	set_process(flashlight_on)
	snap_flashlight()
	flashlight.light_cull_mask = Blockout.ZONE_ALL
	flashlight.add_to_group("shadow_tier_1")
	flashlight.shadow_enabled = SettingsManager.shadows_enabled_for_tier(1)
	camera.fov = float(SettingsManager.get_value("graphics/fov"))
	interaction.setup(self, $Head/Camera3D/InteractRay as RayCast3D)
	Events.settings_changed.connect(_on_settings_changed)
	_apply_body(0.0)


func _on_settings_changed(key: String) -> void:
	if key == "graphics/fov":
		camera.fov = float(SettingsManager.get_value("graphics/fov"))
	elif key == "accessibility/camera_motion" and not SettingsManager.get_value(key):
		camera.position = Vector3.ZERO


# ----------------------------------------------------------------- input

func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled:
		return
	if event is InputEventMouseMotion and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or not require_captured_mouse):
		apply_look((event as InputEventMouseMotion).relative * mouse_base_sensitivity
			* float(SettingsManager.get_value("controls/mouse_sensitivity")))
	elif event.is_action_pressed(&"flashlight"):
		toggle_flashlight()
	elif event.is_action_pressed(&"interact"):
		interaction.try_interact()
	elif event.is_action_pressed(&"report"):
		interaction.try_report()
	elif event.is_action_pressed(&"crouch") and SettingsManager.get_value("controls/crouch_toggle"):
		if not is_crouching:
			is_crouching = true
		elif _can_stand():
			is_crouching = false


## `delta_angles` in radians: x = yaw (right positive), y = pitch (down positive).
func apply_look(delta_angles: Vector2) -> void:
	var inv := -1.0 if SettingsManager.get_value("controls/invert_y") else 1.0
	rotate_y(-delta_angles.x)
	pitch = clampf(pitch - delta_angles.y * inv, deg_to_rad(-max_pitch_deg), deg_to_rad(max_pitch_deg))
	head.rotation.x = pitch


func toggle_flashlight() -> void:
	set_flashlight(not flashlight_on)
	AudioManager.play_ui(&"flashlight_click", -6.0)


func set_flashlight(on: bool) -> void:
	flashlight_on = on
	flashlight.visible = on
	set_process(on)
	snap_flashlight()
	Events.flashlight_toggled.emit(on)


# ----------------------------------------------------------------- simulation

func _physics_process(delta: float) -> void:
	var move := Vector2.ZERO
	if input_enabled:
		move = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
		_gamepad_look(delta)
	_update_crouch(delta)
	_update_sprint(delta, move)

	var speed := walk_speed
	if is_crouching:
		speed = crouch_speed
	elif is_sprinting:
		speed = sprint_speed
	var wish := (global_transform.basis * Vector3(move.x, 0.0, move.y)) * speed
	var accel := acceleration if is_on_floor() else air_control
	velocity.x = move_toward(velocity.x, wish.x, accel * delta * maxf(speed, 1.0))
	velocity.z = move_toward(velocity.z, wish.z, accel * delta * maxf(speed, 1.0))
	if is_on_floor():
		velocity.y = -0.5
	else:
		velocity.y -= gravity * delta
	move_and_slide()

	var horizontal := Vector2(velocity.x, velocity.z).length()
	_update_footsteps(delta, horizontal)
	_update_head_bob(delta, horizontal)


func _process(delta: float) -> void:
	# The pivot is top_level, so it can lag slightly behind the camera
	# (cheap hand-held feel). Only runs while the flashlight is on.
	var target := head.global_transform
	if SettingsManager.get_value("accessibility/camera_motion"):
		var b := flashlight_pivot.global_basis.slerp(target.basis, clampf(delta * 14.0, 0.0, 1.0))
		flashlight_pivot.global_transform = Transform3D(b, target.origin)
	else:
		flashlight_pivot.global_transform = target


## Re-aligns the flashlight with the camera instantly (after toggling/teleporting).
func snap_flashlight() -> void:
	flashlight_pivot.global_transform = head.global_transform


func _gamepad_look(delta: float) -> void:
	var look := Input.get_vector(&"look_left", &"look_right", &"look_up", &"look_down")
	if look != Vector2.ZERO:
		apply_look(look * gamepad_look_speed * delta
			* float(SettingsManager.get_value("controls/gamepad_sensitivity")))


func _update_crouch(delta: float) -> void:
	if not SettingsManager.get_value("controls/crouch_toggle"):
		is_crouching = Input.is_action_pressed(&"crouch") if input_enabled else is_crouching
	if not is_crouching and _crouch_blend > 0.0 and not _can_stand():
		is_crouching = true   # something is overhead: stay crouched
	if is_crouching != _crouch_signalled:
		_crouch_signalled = is_crouching
		Events.crouch_changed.emit(is_crouching)
	var target := 1.0 if is_crouching else 0.0
	if not is_equal_approx(_crouch_blend, target):
		_crouch_blend = move_toward(_crouch_blend, target, delta * 6.0)
		_apply_body(_crouch_blend)


func _apply_body(blend: float) -> void:
	var h := lerpf(stand_height, crouch_height, blend)
	(collision.shape as CapsuleShape3D).height = h
	collision.position.y = h * 0.5
	head.position.y = lerpf(eye_stand, eye_crouch, blend)
	ceiling_check.position.y = crouch_height - 0.1
	ceiling_check.target_position = Vector3(0, stand_height - crouch_height + 0.25, 0)


func _can_stand() -> bool:
	ceiling_check.force_raycast_update()
	return not ceiling_check.is_colliding()


func _update_sprint(delta: float, move: Vector2) -> void:
	var wants := input_enabled and Input.is_action_pressed(&"sprint") and move.y < -0.1 and not is_crouching
	if exhausted and stamina >= stamina_resume_threshold:
		exhausted = false
	is_sprinting = wants and not exhausted and stamina > 0.0 and is_on_floor()
	if is_sprinting:
		stamina = maxf(0.0, stamina - stamina_drain * delta)
		_stamina_idle = 0.0
		if stamina <= 0.0:
			exhausted = true
			is_sprinting = false
	else:
		_stamina_idle += delta
		if _stamina_idle >= stamina_regen_delay and stamina < stamina_max:
			stamina = minf(stamina_max, stamina + stamina_regen * delta)
		else:
			return
	Events.stamina_changed.emit(stamina, stamina_max)


func _update_footsteps(delta: float, horizontal: float) -> void:
	if horizontal < 0.3 or not is_on_floor():
		return
	_step_distance += horizontal * delta
	var stride := 1.55
	var vol := -5.0
	if is_crouching:
		stride = 1.9
		vol = -14.0
	elif is_sprinting:
		stride = 1.35
		vol = 0.0
	if _step_distance >= stride:
		_step_distance = 0.0
		var n := randi_range(1, 4)
		if n == _last_step:
			n = (n % 4) + 1
		_last_step = n
		AudioManager.play_3d(StringName("footstep_%d" % n), global_position, vol, randf_range(0.93, 1.07))


func _update_head_bob(delta: float, horizontal: float) -> void:
	if not SettingsManager.get_value("accessibility/camera_motion"):
		camera.position = Vector3.ZERO
		return
	if horizontal > 0.3 and is_on_floor():
		_bob_time += delta * horizontal * 2.6
		var amp := 0.035 if is_sprinting else 0.022
		camera.position = Vector3(cos(_bob_time * 0.5) * amp * 0.6, sin(_bob_time) * amp, 0.0)
	else:
		camera.position = camera.position.lerp(Vector3.ZERO, clampf(delta * 8.0, 0.0, 1.0))


# ----------------------------------------------------------------- misc API

func set_input_enabled(enabled: bool) -> void:
	input_enabled = enabled
	interaction.enabled = enabled
	if not enabled:
		velocity = Vector3.ZERO


func get_eye_position() -> Vector3:
	return camera.global_position


func get_save_state() -> Dictionary:
	return {
		"pos": [global_position.x, global_position.y, global_position.z],
		"yaw": rotation.y, "pitch": pitch, "crouch": is_crouching,
		"stamina": stamina, "flashlight": flashlight_on,
	}


func apply_save_state(d: Dictionary) -> void:
	var p: Array = d.get("pos", [0, 1, 0])
	global_position = Vector3(float(p[0]), float(p[1]), float(p[2]))
	rotation.y = float(d.get("yaw", 0.0))
	pitch = float(d.get("pitch", 0.0))
	head.rotation.x = pitch
	stamina = float(d.get("stamina", stamina_max))
	is_crouching = bool(d.get("crouch", false))
	_crouch_blend = 1.0 if is_crouching else 0.0
	_apply_body(_crouch_blend)
	set_flashlight(bool(d.get("flashlight", false)))
	velocity = Vector3.ZERO
