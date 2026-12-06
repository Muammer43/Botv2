class_name Door
extends Node3D
## Hinged door. The node origin is the hinge; in the closed pose the leaf runs
## along local +X and local +Z is the "approach" side (e.g. the corridor).
## Interactable duck-type: get_interact_prompt(player), interact(player).

enum State { CLOSED, OPENING, OPEN, CLOSING }

signal state_changed(door: Door, new_state: State)

@export var door_id: StringName = &""
@export var width := 1.0
@export var height := 2.1
@export var open_angle_deg := 100.0
@export var locked := false
@export var key_id: StringName = &""
@export var locked_message_key := "MSG_DOOR_LOCKED"
@export var vis_layers := Blockout.ZONE_CORRIDOR
@export var swing_time := 0.7

var state: State = State.CLOSED
var ajar := false                     # true while an anomaly holds the door slightly open
var _leaf: AnimatableBody3D
var _tween: Tween
var _angle := 0.0                     # signed current hinge angle in radians


func _ready() -> void:
	add_to_group("interactable")
	add_to_group("doors")
	_build()


func _build() -> void:
	# The leaf body sits at the hinge and is rotated directly: AnimatableBody3D only
	# syncs its collider to physics when ITS OWN local transform changes (not when
	# a parent node moves), so no intermediate pivot node may be used.
	_leaf = AnimatableBody3D.new()
	_leaf.name = "Leaf"
	_leaf.sync_to_physics = true
	_leaf.collision_layer = Layers.WORLD | Layers.INTERACTABLE
	_leaf.collision_mask = 0
	add_child(_leaf)
	var leaf_w := width - 0.02
	var mesh := BoxMesh.new()
	mesh.size = Vector3(leaf_w, height, 0.045)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = Blockout.material(&"door")
	mi.position = Vector3(width * 0.5, height * 0.5, 0.0)
	mi.layers = vis_layers
	_leaf.add_child(mi)
	var shape := BoxShape3D.new()
	shape.size = mesh.size
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = mi.position
	_leaf.add_child(cs)
	for side in [-1.0, 1.0]:
		var handle := MeshInstance3D.new()
		var hm := BoxMesh.new()
		hm.size = Vector3(0.12, 0.03, 0.05)
		handle.mesh = hm
		handle.material_override = Blockout.material(&"metal")
		handle.position = Vector3(width - 0.12, 1.0, side * 0.045)
		handle.layers = vis_layers
		_leaf.add_child(handle)


## The leaf body; lets the level attach plates/labels that swing with the door.
func get_leaf() -> Node3D:
	return _leaf


func is_open() -> bool:
	return state == State.OPEN or state == State.OPENING


# ----------------------------------------------------------------- interaction

func get_interact_prompt(_player: Node3D) -> String:
	if locked:
		return tr("PROMPT_UNLOCK") if _can_unlock() else tr("PROMPT_LOCKED")
	return tr("PROMPT_CLOSE") if is_open() else tr("PROMPT_OPEN")


func interact(player: Node3D) -> void:
	if state == State.OPENING or state == State.CLOSING:
		return
	if state == State.OPEN:
		close()
		return
	if locked:
		if _can_unlock():
			locked = false
			AudioManager.play_3d(&"door_unlock", global_position + Vector3(0, 1, 0))
			Events.notification_requested.emit(tr("MSG_UNLOCKED"), 2.5)
			open(player)
		else:
			AudioManager.play_3d(&"door_locked", global_position + Vector3(0, 1, 0))
			Events.notification_requested.emit(tr(locked_message_key), 2.5)
		return
	open(player)


func _can_unlock() -> bool:
	return key_id != &"" and GameManager.has_key(key_id)


## Opens away from `player` (or toward +angle when no player is given).
func open(player: Node3D = null) -> void:
	ajar = false
	var sign_dir := 1.0
	if player != null:
		sign_dir = 1.0 if to_local(player.global_position).z > 0.0 else -1.0
	_swing_to(sign_dir * deg_to_rad(open_angle_deg), State.OPENING, State.OPEN, &"door_open")


func close() -> void:
	ajar = false
	_swing_to(0.0, State.CLOSING, State.CLOSED, &"door_close")


## Holds the door slightly open toward the -Z (inside) side. Used by anomalies.
func set_ajar(angle_deg: float) -> void:
	ajar = true
	_set_state(State.OPEN)
	_swing_to(deg_to_rad(angle_deg), State.OPEN, State.OPEN, &"door_open", 1.4)
	ajar = true


func _swing_to(target: float, moving: State, done: State, sound: StringName, time_override: float = -1.0) -> void:
	if _tween:
		_tween.kill()
	_set_state(moving)
	AudioManager.play_3d(sound, global_position + Vector3(0, 1.0, 0))
	var t := swing_time if time_override < 0.0 else time_override
	_tween = create_tween()
	_tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_method(_set_angle, _angle, target, t)
	_tween.finished.connect(func() -> void: _set_state(done))


func _set_angle(a: float) -> void:
	_angle = a
	_leaf.rotation.y = a


func _set_state(s: State) -> void:
	if state != s:
		state = s
		state_changed.emit(self, s)


## Snaps to a pose without animation (used by load and by tests).
func snap(open_state: bool, angle_rad: float = 0.0) -> void:
	if _tween:
		_tween.kill()
	_set_angle(angle_rad if open_state else 0.0)
	state = State.OPEN if open_state else State.CLOSED


# ----------------------------------------------------------------- persistence

func get_save_state() -> Dictionary:
	# An anomaly-held door is saved as closed: the anomaly state re-applies it.
	var open_now := is_open() and not ajar
	return {"open": open_now, "angle": _angle if open_now else 0.0, "locked": locked}


func apply_save_state(d: Dictionary) -> void:
	locked = bool(d.get("locked", locked))
	snap(bool(d.get("open", false)), float(d.get("angle", 0.0)))
