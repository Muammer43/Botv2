class_name DoorKnockEffect
extends AnomalyEffect
## SOUND: someone knocks on a closed apartment door from the inside. The player has to find which
## door it is and report it. Params: interval (seconds between knocks, default 3.5).

var _door: Door
var _timer: Timer


func apply(anchor: AnomalyAnchor, params: Dictionary) -> bool:
	_door = anchor.get_target() as Door
	if _door == null or _door.state != Door.State.CLOSED:
		return false
	_timer = Timer.new()
	_timer.wait_time = float(params.get("interval", 3.5))
	_timer.timeout.connect(_knock)
	anchor.add_child(_timer)
	_timer.start()
	_knock()
	return true


func _knock() -> void:
	if _door != null and is_instance_valid(_door) and _door.state == Door.State.CLOSED:
		AudioManager.play_3d(&"knock", _door.global_position + Vector3(0, 1.3, 0), 2.0, 1.0, "SUB_KNOCK")


func revert(_anchor: AnomalyAnchor, _params: Dictionary) -> void:
	if _timer != null and is_instance_valid(_timer):
		_timer.stop()
		_timer.queue_free()
