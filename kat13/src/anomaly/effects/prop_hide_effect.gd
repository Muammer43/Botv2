class_name PropHideEffect
extends AnomalyEffect
## MISSING_OBJECT: a wall prop (fire extinguisher) has vanished. Only the visual is hidden; the
## collider stays, so the player can still look at the empty spot and report it.

var _node: Node3D


func apply(anchor: AnomalyAnchor, _params: Dictionary) -> bool:
	_node = anchor.get_target() as Node3D
	if _node == null or not _node.visible:
		return false
	_node.visible = false
	return true


func revert(_anchor: AnomalyAnchor, _params: Dictionary) -> void:
	if _node != null and is_instance_valid(_node):
		_node.visible = true
