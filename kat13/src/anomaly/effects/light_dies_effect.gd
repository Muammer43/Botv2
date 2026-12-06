class_name LightDiesEffect
extends AnomalyEffect
## LIGHT: one corridor ceiling fixture goes dead while the rest keep burning. It stays dark until
## the anomaly ends (report or expiry), regardless of the breaker.

var _light: FluorescentLight


func apply(anchor: AnomalyAnchor, _params: Dictionary) -> bool:
	_light = anchor.get_target() as FluorescentLight
	if _light == null or not _light.is_lit():
		return false
	_light.set_blackout(true)
	AudioManager.play_3d(&"power_off", _light.global_position, -8.0, 1.3, "SUB_LIGHT_DIES")
	return true


func revert(_anchor: AnomalyAnchor, _params: Dictionary) -> void:
	if _light != null and is_instance_valid(_light):
		_light.set_blackout(false)
