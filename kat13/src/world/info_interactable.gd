class_name InfoInteractable
extends StaticBody3D
## A solid prop the player can examine: shows a localised message.
## Used for the sealed elevator, the locked front door, the fuse panel text, etc.

@export var prompt_key := "PROMPT_EXAMINE"
@export var message_key := ""
@export var sound: StringName = &""


func _ready() -> void:
	add_to_group("interactable")
	collision_layer = Layers.WORLD | Layers.INTERACTABLE
	collision_mask = 0


func get_interact_prompt(_player: Node3D) -> String:
	return tr(prompt_key)


func interact(_player: Node3D) -> void:
	if sound != &"":
		AudioManager.play_3d(sound, global_position)
	if message_key != "":
		Events.notification_requested.emit(tr(message_key), 3.5)
