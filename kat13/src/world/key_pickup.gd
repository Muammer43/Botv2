class_name KeyPickup
extends StaticBody3D
## A key the player can pick up. Persistence: once collected the key lives in
## GameManager.keys; on scene load an already-collected key removes itself.

@export var key_id: StringName = &"electrical_room"
@export var item_key := "ITEM_KEY_ELECTRICAL"


func _ready() -> void:
	collision_layer = Layers.INTERACTABLE
	collision_mask = 0
	if GameManager.has_key(key_id):
		queue_free()
		return
	add_to_group("interactable")
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.14, 0.05, 0.14)
	shape.shape = bs
	add_child(shape)
	# Placeholder model: ring + shaft + teeth made of primitive meshes.
	var mat := Blockout.material(&"key_metal")
	_part(Vector3(0, 0, 0), Vector3(0.05, 0.012, 0.05), mat)
	_part(Vector3(0, 0, 0.065), Vector3(0.012, 0.012, 0.09), mat)
	_part(Vector3(0.015, 0, 0.095), Vector3(0.025, 0.012, 0.012), mat)
	_part(Vector3(0.015, 0, 0.075), Vector3(0.02, 0.012, 0.012), mat)


func _part(pos: Vector3, size: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.layers = Blockout.ZONE_ALL
	add_child(mi)


func get_interact_prompt(_player: Node3D) -> String:
	return tr("PROMPT_PICKUP") % tr(item_key)


func interact(_player: Node3D) -> void:
	GameManager.add_key(key_id)
	AudioManager.play_ui(&"key_pickup")
	Events.notification_requested.emit(tr("MSG_KEY_COLLECTED") % tr(item_key), 3.0)
	queue_free()
