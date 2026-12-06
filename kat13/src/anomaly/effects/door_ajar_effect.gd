class_name DoorAjarEffect
extends AnomalyEffect
## SPATIAL: a door that was closed is found slightly open.
## Params: angle_deg (default 14). Not applied if the door is not closed.

var _door: Door


func apply(anchor: AnomalyAnchor, params: Dictionary) -> bool:
	_door = anchor.get_target() as Door
	if _door == null or _door.state != Door.State.CLOSED or _door.locked:
		return false
	_door.set_ajar(float(params.get("angle_deg", 14.0)))
	AudioManager.play_3d(&"door_open", _door.global_position + Vector3(0, 1.0, 0), -4.0, 0.9, "SUB_DOOR_CREAK")
	return true


func revert(_anchor: AnomalyAnchor, _params: Dictionary) -> void:
	# Only undo it if the player has not touched the door in the meantime.
	if _door != null and is_instance_valid(_door) and _door.ajar:
		_door.close()
