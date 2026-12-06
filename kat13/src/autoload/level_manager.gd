extends Node
## Autoload "LevelManager": scene transitions with a fade overlay and threaded
## loading. Gameplay code asks for a scene by path and never touches the tree.

signal transition_started(path: String)
signal transition_finished(path: String)

const FADE_TIME := 0.3

var is_transitioning := false
var _layer: CanvasLayer
var _rect: ColorRect
var _path := ""
var _use_fade := true
var _fade_out_done := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_layer = CanvasLayer.new()
	_layer.layer = 100
	add_child(_layer)
	_rect = ColorRect.new()
	_rect.color = Color.BLACK
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rect.modulate.a = 0.0
	_layer.add_child(_rect)
	set_process(false)


## Switch to `path`. Emits transition_finished when the new scene is current.
func change_scene(path: String, fade: bool = true) -> void:
	if is_transitioning:
		return
	if not ResourceLoader.exists(path):
		push_error("LevelManager: scene not found: %s" % path)
		return
	is_transitioning = true
	_path = path
	_use_fade = fade
	_fade_out_done = not fade
	transition_started.emit(path)
	ResourceLoader.load_threaded_request(path)
	if fade:
		var tw := create_tween()
		tw.tween_property(_rect, "modulate:a", 1.0, FADE_TIME)
		tw.finished.connect(func() -> void: _fade_out_done = true)
	set_process(true)


func _process(_delta: float) -> void:
	if not _fade_out_done:
		return
	var status := ResourceLoader.load_threaded_get_status(_path)
	if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	set_process(false)
	if status != ResourceLoader.THREAD_LOAD_LOADED:
		push_error("LevelManager: failed to load %s" % _path)
		_rect.modulate.a = 0.0
		is_transitioning = false
		return
	var packed := ResourceLoader.load_threaded_get(_path) as PackedScene
	get_tree().change_scene_to_packed(packed)
	await get_tree().process_frame
	if _use_fade:
		var tw := create_tween()
		tw.tween_property(_rect, "modulate:a", 0.0, FADE_TIME)
		await tw.finished
	is_transitioning = false
	transition_finished.emit(_path)
