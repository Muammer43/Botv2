class_name AnomalyEffect
extends RefCounted
## Base class for anomaly behaviours. One instance is created per activation, so
## subclasses may keep the original state between apply() and revert().

## Change the world. Return false when the effect cannot be applied right now
## (the manager then aborts the activation without counting it).
func apply(_anchor: AnomalyAnchor, _params: Dictionary) -> bool:
	return false


## Restore the world. Must be safe to call even if the player interacted meanwhile.
func revert(_anchor: AnomalyAnchor, _params: Dictionary) -> void:
	pass
