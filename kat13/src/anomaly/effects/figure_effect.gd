class_name FigureEffect
extends AnomalyEffect
## CHARACTER: a motionless dark silhouette stands in the corridor. It never moves or attacks; when
## the player comes within `trigger_range` a low thud plays once (polled by a Timer, no per-frame
## work). Placeholder geometry. Params: trigger_range (default 7 m).

var _figure: Node3D
var _timer: Timer
var _range := 7.0
var _triggered := false


func apply(anchor: AnomalyAnchor, params: Dictionary) -> bool:
	var spot := anchor.get_target() as Node3D
	if spot == null or spot.has_node("Figure"):
		return false
	_range = float(params.get("trigger_range", 7.0))
	_figure = Node3D.new()
	_figure.name = "Figure"
	spot.add_child(_figure)
	var z := Blockout.ZONE_CORRIDOR
	Blockout.box(_figure, "Legs", Vector3(0, 0.45, 0), Vector3(0.3, 0.9, 0.2), &"plastic_dark", z, true, Layers.INTERACTABLE)
	Blockout.box(_figure, "Torso", Vector3(0, 1.25, 0), Vector3(0.46, 0.7, 0.24), &"plastic_dark", z, true, Layers.INTERACTABLE)
	Blockout.box(_figure, "Head", Vector3(0, 1.75, 0), Vector3(0.22, 0.26, 0.22), &"plastic_dark", z, true, Layers.INTERACTABLE)
	_timer = Timer.new()
	_timer.wait_time = 0.3
	_timer.timeout.connect(_poll)
	anchor.add_child(_timer)
	_timer.start()
	return true


func _poll() -> void:
	if _triggered or _figure == null or not is_instance_valid(_figure) or not _figure.is_inside_tree():
		return
	var player := _figure.get_tree().get_first_node_in_group("player") as Node3D
	if player != null and player.global_position.distance_to(_figure.global_position) <= _range:
		_triggered = true
		AudioManager.play_3d(&"distant_thud", _figure.global_position, -2.0, 0.8, "SUB_FIGURE")


func revert(_anchor: AnomalyAnchor, _params: Dictionary) -> void:
	if _timer != null and is_instance_valid(_timer):
		_timer.stop()
		_timer.queue_free()
	if _figure != null and is_instance_valid(_figure):
		_figure.queue_free()
