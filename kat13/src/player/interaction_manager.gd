class_name InteractionManager
extends Node
## Looks along the camera ray, tracks the focused interactable and forwards
## interact / report requests. Interactables are plain nodes in the group
## "interactable" implementing get_interact_prompt(player) and interact(player);
## reportable objects carry the meta "anomaly_anchor" (set by AnomalyAnchor).

@export var interact_range := 2.2
@export var report_range := 5.0
var ray: RayCast3D
var player: Node3D

var enabled := true
var current: Node = null
var _last_prompt := ""


## Called by the owning player once its nodes exist.
func setup(owner_player: Node3D, view_ray: RayCast3D) -> void:
	player = owner_player
	ray = view_ray
	ray.collision_mask = Layers.WORLD_AND_INTERACTABLE
	ray.target_position = Vector3(0, 0, -report_range)
	ray.enabled = true
	ray.exclude_parent = true


func _physics_process(_delta: float) -> void:
	if not enabled or ray == null:
		_set_focus(null)
		return
	var hit := _raycast()
	var target: Node = null
	if hit.node != null and hit.distance <= interact_range:
		target = _find_ancestor_in_group(hit.node, "interactable")
	_set_focus(target)


## Returns {node: Node or null, distance: float}.
func _raycast() -> Dictionary:
	ray.force_raycast_update()
	if not ray.is_colliding():
		return {"node": null, "distance": INF}
	var collider := ray.get_collider() as Node
	var dist := ray.global_position.distance_to(ray.get_collision_point())
	return {"node": collider, "distance": dist}


func _find_ancestor_in_group(n: Node, group: StringName) -> Node:
	while n != null and not n.is_in_group(group):
		n = n.get_parent()
	return n


func _find_anchor(n: Node) -> Node:
	while n != null and not n.has_meta(&"anomaly_anchor"):
		n = n.get_parent()
	return n


func _set_focus(target: Node) -> void:
	var prompt := ""
	if target != null and target.has_method("get_interact_prompt"):
		prompt = target.get_interact_prompt(player)
	if target == current and prompt == _last_prompt:
		return
	current = target
	_last_prompt = prompt
	Events.interaction_focus_changed.emit(prompt, target)


func try_interact() -> bool:
	if not enabled or current == null or not is_instance_valid(current):
		return false
	current.interact(player)
	_last_prompt = ""   # force the prompt to refresh (door open -> close, ...)
	return true


## Reports the anomaly anchor under the crosshair. Returns the anchor id or &"".
func try_report() -> StringName:
	if not enabled or ray == null:
		return &""
	var hit := _raycast()
	if hit.node == null or hit.distance > report_range:
		return &""
	var anchor := _find_anchor(hit.node)
	if anchor == null:
		return &""
	var anchor_id: StringName = anchor.get_meta(&"anomaly_anchor")
	Events.report_requested.emit(anchor_id)
	return anchor_id
