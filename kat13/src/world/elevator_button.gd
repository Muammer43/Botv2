class_name ElevatorButton
extends StaticBody3D
## One of the lift's three buttons. kind: &"call" (corridor), &"floor0" (cabin), &"floor13" (cabin, dead).

@export var kind: StringName = &"call"
var elevator: Elevator


func _ready() -> void:
	add_to_group("interactable")
	collision_layer = Layers.WORLD | Layers.INTERACTABLE
	collision_mask = 0
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.2, 0.26, 0.12)
	cs.shape = shape
	add_child(cs)


func get_interact_prompt(_player: Node3D) -> String:
	if elevator == null or elevator.state == Elevator.State.RIDING:
		return ""
	match kind:
		&"call":
			match elevator.state:
				Elevator.State.CLOSED: return tr("PROMPT_ELEVATOR_CALL")
				Elevator.State.OPEN: return tr("PROMPT_ELEVATOR_CLOSE")
				_: return ""
		&"floor0":
			return tr("PROMPT_FLOOR_0")
		&"floor13":
			return tr("PROMPT_FLOOR_13")
	return ""


func interact(_player: Node3D) -> void:
	if elevator == null:
		return
	match kind:
		&"call":
			if elevator.state == Elevator.State.CLOSED:
				elevator.open()
			elif elevator.state == Elevator.State.OPEN:
				elevator.close()
		&"floor0":
			if not elevator.ride():
				AudioManager.play_3d(&"door_locked", global_position, -6.0)
		&"floor13":
			AudioManager.play_3d(&"door_locked", global_position, -4.0)
			Events.notification_requested.emit(tr("MSG_ELEVATOR_13_DEAD"), 3.5)
