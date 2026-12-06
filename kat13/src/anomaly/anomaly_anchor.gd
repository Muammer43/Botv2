class_name AnomalyAnchor
extends Node3D
## A place where anomalies may occur. Levels place anchors next to objects and
## tag them; AnomalyDefinition.allowed_tags selects which anomalies fit.
## The anchor tags its target node with meta "anomaly_anchor" so the interaction
## ray can resolve what the player is reporting.

@export var anchor_id: StringName = &""
@export var tags: PackedStringArray = []
@export var target: Node
## Free-form per-anchor overrides read by effects (e.g. "anomaly_text_key").
@export var data: Dictionary = {}


func _ready() -> void:
	add_to_group("anomaly_anchor")
	if target != null:
		target.set_meta(&"anomaly_anchor", anchor_id)


func get_target() -> Node:
	return target


func to_info() -> Dictionary:
	return {"id": anchor_id, "tags": tags}
