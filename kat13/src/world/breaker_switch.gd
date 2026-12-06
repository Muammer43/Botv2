class_name BreakerSwitch
extends StaticBody3D
## Main breaker lever for a power zone. Toggling it broadcasts
## Events.power_changed(zone, is_on); lights listen and switch themselves.

@export var zone: StringName = &"corridor"
@export var is_on := true

var _lever: MeshInstance3D


func _ready() -> void:
	add_to_group("interactable")
	collision_layer = Layers.WORLD | Layers.INTERACTABLE
	collision_mask = 0
	_lever = get_node_or_null("Lever") as MeshInstance3D
	_update_visual()
	if GameManager.has_flag(&"power_off_" + zone):
		is_on = false
		_update_visual()


func get_interact_prompt(_player: Node3D) -> String:
	return tr("PROMPT_BREAKER_OFF") if is_on else tr("PROMPT_BREAKER_ON")


func interact(_player: Node3D) -> void:
	set_power(not is_on, true)


func set_power(on: bool, with_feedback: bool = false) -> void:
	is_on = on
	GameManager.set_flag(&"power_off_" + zone, not on)
	_update_visual()
	if with_feedback:
		AudioManager.play_3d(&"power_on" if on else &"power_off", global_position)
		Events.notification_requested.emit(tr("MSG_BREAKER_ON") if on else tr("MSG_BREAKER_OFF"), 3.0)
	Events.power_changed.emit(zone, on)


func _update_visual() -> void:
	if _lever:
		_lever.rotation_degrees.x = -35.0 if is_on else 35.0
