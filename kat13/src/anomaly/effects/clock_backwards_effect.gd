class_name ClockBackwardsEffect
extends AnomalyEffect
## TIME: the wall clock starts running backwards. Reverts to normal (forward) when the anomaly ends.

var _clock: WallClock


func apply(anchor: AnomalyAnchor, _params: Dictionary) -> bool:
	_clock = anchor.get_target() as WallClock
	if _clock == null or _clock.reversed:
		return false
	_clock.set_reversed(true)
	return true


func revert(_anchor: AnomalyAnchor, _params: Dictionary) -> void:
	if _clock != null and is_instance_valid(_clock):
		_clock.set_reversed(false)
