class_name ElevatorOpensEffect
extends AnomalyEffect
## SPATIAL / SOUND: the lift doors slide open on their own, the bell rings, the empty cabin's
## light stutters. Not applied unless the doors are closed. Reverts by closing the doors again
## (only if the player has not already used the lift).

var _lift: Elevator


func apply(anchor: AnomalyAnchor, _params: Dictionary) -> bool:
	_lift = anchor.get_target() as Elevator
	if _lift == null or _lift.state != Elevator.State.CLOSED:
		return false
	if not _lift.open(true):
		return false
	_lift.flicker_cabin()
	return true


func revert(_anchor: AnomalyAnchor, _params: Dictionary) -> void:
	if _lift != null and is_instance_valid(_lift) and _lift.anomaly_open and (_lift.state == Elevator.State.OPEN or _lift.state == Elevator.State.OPENING):
		_lift.close()
