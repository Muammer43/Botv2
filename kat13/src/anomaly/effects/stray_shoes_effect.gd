class_name StrayShoesEffect
extends AnomalyEffect
## NEW_OBJECT: a pair of shoes stands in front of an apartment door where there were none.
## Placeholder geometry (boxes). The shoes get a collider on the interactable layer so they can be
## reported; they do not block the player (the player only collides with the world layer).

const ZONE := Blockout.ZONE_CORRIDOR

var _shoes: Node3D


func apply(anchor: AnomalyAnchor, _params: Dictionary) -> bool:
	var spot := anchor.get_target() as Node3D
	if spot == null or spot.has_node("StrayShoes"):
		return false
	_shoes = Node3D.new()
	_shoes.name = "StrayShoes"
	spot.add_child(_shoes)
	Blockout.box(_shoes, "ShoeL", Vector3(-0.09, 0.06, 0.0), Vector3(0.1, 0.12, 0.28), &"fabric", ZONE, true, Layers.INTERACTABLE)
	Blockout.box(_shoes, "ShoeR", Vector3(0.09, 0.06, 0.02), Vector3(0.1, 0.12, 0.28), &"fabric", ZONE, true, Layers.INTERACTABLE)
	return true


func revert(_anchor: AnomalyAnchor, _params: Dictionary) -> void:
	if _shoes != null and is_instance_valid(_shoes):
		_shoes.queue_free()
