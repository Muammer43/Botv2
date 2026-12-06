class_name Elevator
extends Node3D
## Passenger lift set into the north corridor wall (local +Z faces the corridor,
## the cabin extends towards -Z). Self-contained: doors (two sliding leaves with
## colliders), cabin shell, its own light zone and the three buttons. Everything is a
## child of this node, so anything the report ray hits resolves to this node's
## anomaly anchor.
##
## V0.1 behaviour: call button opens/closes the doors; the cabin "Ground floor" button runs
## a short ride that ends on the same floor; the "13" button is dead. All timing uses a Tween
## (nothing runs per frame while idle).

enum State { CLOSED, OPENING, OPEN, CLOSING, RIDING }

signal state_changed(new_state: State)

const OPENING_W := 1.6
const LEAF_W := 0.8
const DOOR_H := 2.2
const CABIN_H := 2.4
const CABIN_X := 1.0                  # half width of the cabin
const CABIN_DEPTH := 2.2
const SLIDE_TIME := 1.1
const RIDE_TIME := 3.2
const CLOSED_X := 0.4                 # leaf centre when closed
const OPEN_X := 1.2                   # leaf centre when open (hidden in the wall pocket)

var state: State = State.CLOSED
## True while the doors are open because of an anomaly (not because the player used them).
var anomaly_open := false

var _leaf_l: AnimatableBody3D
var _leaf_r: AnimatableBody3D
var _tween: Tween
var _light: FluorescentLight


func _ready() -> void:
	_build_cabin()
	_build_doors()
	_build_buttons()


# ----------------------------------------------------------------- construction

func _build_cabin() -> void:
	var L := Blockout.ZONE_LIFT
	Blockout.floor_slab(self, "CabinFloor", Rect2(-CABIN_X, -CABIN_DEPTH, CABIN_X * 2.0, CABIN_DEPTH), &"floor", L)
	Blockout.ceiling_slab(self, "CabinCeiling", Rect2(-CABIN_X, -CABIN_DEPTH, CABIN_X * 2.0, CABIN_DEPTH), CABIN_H, &"metal", L)
	Blockout.box(self, "CabinBack", Vector3(0, CABIN_H * 0.5, -CABIN_DEPTH - 0.05), Vector3(CABIN_X * 2.0 + 0.2, CABIN_H, 0.1), &"metal", L)
	for side in [-1.0, 1.0]:
		Blockout.box(self, "CabinSide", Vector3(side * (CABIN_X + 0.05), CABIN_H * 0.5, -CABIN_DEPTH * 0.5 - 0.05),
			Vector3(0.1, CABIN_H, CABIN_DEPTH + 0.1), &"metal", L)
	# the strip of wall between the cabin and the corridor on both sides of the opening is part of the corridor wall
	Blockout.door_frame(self, "LiftFrame", Vector2(0, 0), true, OPENING_W, DOOR_H, 0.2, Blockout.ZONE_CORRIDOR)
	_light = FluorescentLight.new()
	_light.name = "CabinLight"
	_light.zone = &"lift"
	_light.light_mask = Blockout.ZONE_LIFT
	_light.energy = 0.8
	_light.light_range = 3.4
	_light.housing_size = Vector3(0.6, 0.05, 0.6)
	_light.hum = false
	_light.shadow_tier = 0
	_light.position = Vector3(0, CABIN_H - 0.03, -CABIN_DEPTH * 0.5)
	add_child(_light)


func _build_doors() -> void:
	_leaf_l = _make_leaf("LeafL", -CLOSED_X)
	_leaf_r = _make_leaf("LeafR", CLOSED_X)


func _make_leaf(leaf_name: String, x: float) -> AnimatableBody3D:
	var body := AnimatableBody3D.new()
	body.name = leaf_name
	body.sync_to_physics = true
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	body.position = Vector3(x, DOOR_H * 0.5, 0.0)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(LEAF_W, DOOR_H, 0.06)
	mi.mesh = bm
	mi.material_override = Blockout.material(&"metal")
	mi.layers = Blockout.ZONE_CORRIDOR | Blockout.ZONE_LIFT
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(LEAF_W, DOOR_H, 0.06)
	cs.shape = shape
	body.add_child(cs)
	add_child(body)
	return body


func _build_buttons() -> void:
	_add_button("CallButton", &"call", Vector3(1.3, 1.1, 0.12), 0.0)
	_add_button("Floor0Button", &"floor0", Vector3(CABIN_X - 0.02, 1.05, -0.75), -PI * 0.5)
	_add_button("Floor13Button", &"floor13", Vector3(CABIN_X - 0.02, 1.3, -0.75), -PI * 0.5)


func _add_button(node_name: String, kind: StringName, pos: Vector3, yaw: float) -> void:
	var b := ElevatorButton.new()
	b.name = node_name
	b.elevator = self
	b.kind = kind
	b.position = pos
	b.rotation.y = yaw
	add_child(b)
	var zone := Blockout.ZONE_CORRIDOR if kind == &"call" else Blockout.ZONE_LIFT
	Blockout.box(b, "Plate", Vector3.ZERO, Vector3(0.12, 0.2 if kind == &"call" else 0.14, 0.04), &"plastic_dark", zone, false)
	if kind != &"call":
		var l := Label3D.new()
		l.text = "0" if kind == &"floor0" else "13"
		l.font_size = 40
		l.pixel_size = 0.0016
		l.layers = zone
		l.modulate = Color(0.95, 0.75, 0.3) if kind == &"floor0" else Color(0.35, 0.3, 0.25)
		l.position = Vector3(0, 0, 0.03)
		b.add_child(l)


# ----------------------------------------------------------------- behaviour

func is_busy() -> bool:
	return state == State.OPENING or state == State.CLOSING or state == State.RIDING


## Opens the doors. Returns false if they are not closed.
func open(from_anomaly: bool = false) -> bool:
	if state != State.CLOSED:
		return false
	anomaly_open = from_anomaly
	_slide(true, 0.0)
	AudioManager.play_3d(&"lift_doors", global_position + Vector3(0, 1.2, 0.3), -2.0)
	AudioManager.play_3d(&"lift_ding", global_position + Vector3(0, 2.4, 0.3), -4.0, 1.0,
		"SUB_LIFT_DING")
	return true


func close() -> bool:
	if state != State.OPEN and state != State.OPENING:
		return false
	anomaly_open = false
	_slide(false, 0.0)
	AudioManager.play_3d(&"lift_doors", global_position + Vector3(0, 1.2, 0.3), -2.0)
	return true


## Cabin "ground floor" button: doors close, the cabin hums, the doors open again on the same floor.
func ride() -> bool:
	if state != State.OPEN:
		return false
	anomaly_open = false
	_set_state(State.RIDING)
	Events.notification_requested.emit(tr("MSG_ELEVATOR_RIDE"), 3.0)
	AudioManager.play_3d(&"lift_doors", global_position + Vector3(0, 1.2, 0.3), -2.0)
	_kill_tween()
	_tween = create_tween()
	_tween.tween_method(_set_leaf_offset, OPEN_X, CLOSED_X, SLIDE_TIME)
	_tween.tween_interval(RIDE_TIME)
	_tween.tween_callback(func() -> void:
		AudioManager.play_3d(&"lift_ding", global_position + Vector3(0, 2.4, -1.0), -4.0, 0.9, "SUB_LIFT_DING")
		AudioManager.play_3d(&"lift_doors", global_position + Vector3(0, 1.2, 0.3), -2.0))
	_tween.tween_method(_set_leaf_offset, CLOSED_X, OPEN_X, SLIDE_TIME)
	_tween.tween_callback(func() -> void: _set_state(State.OPEN))
	return true


func _slide(opening: bool, _unused: float) -> void:
	_set_state(State.OPENING if opening else State.CLOSING)
	_kill_tween()
	var from := _leaf_r.position.x     # continue from wherever the leaves are now
	var to := OPEN_X if opening else CLOSED_X
	_tween = create_tween()
	_tween.tween_method(_set_leaf_offset, from, to, SLIDE_TIME)
	_tween.tween_callback(func() -> void: _set_state(State.OPEN if opening else State.CLOSED))


func _set_leaf_offset(x: float) -> void:
	_leaf_l.position.x = -x
	_leaf_r.position.x = x


## Jumps to a final state without animation (loading a save, tests).
func snap(open_doors: bool) -> void:
	_kill_tween()
	anomaly_open = false
	_set_leaf_offset(OPEN_X if open_doors else CLOSED_X)
	_set_state(State.OPEN if open_doors else State.CLOSED)


func _kill_tween() -> void:
	if _tween and _tween.is_valid():
		_tween.kill()


func _set_state(s: State) -> void:
	if s == state:
		return
	state = s
	state_changed.emit(s)


## Brief cabin-light stutter used by the anomaly.
func flicker_cabin() -> void:
	if _light == null:
		return
	var tw := create_tween()
	for i in 3:
		tw.tween_callback(func() -> void: _light.set_powered(false))
		tw.tween_interval(0.07)
		tw.tween_callback(func() -> void: _light.set_powered(true))
		tw.tween_interval(0.12)


func get_save_state() -> Dictionary:
	# an anomaly-opened lift is saved as closed (the anomaly itself is saved separately)
	return {"open": state == State.OPEN and not anomaly_open}


func apply_save_state(d: Dictionary) -> void:
	snap(bool(d.get("open", false)))
