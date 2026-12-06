class_name GameRoot
extends Node3D
## Composition root of a play session. It wires the level, the player, the
## anomaly engine, the HUD and the pause menu together and owns save/load of
## a session. Systems stay decoupled: they talk through Events, and only this
## script knows all of them.

## Overrides for AnomalyManager.DEFAULT_OPTIONS (e.g. tests use short delays).
@export var anomaly_options: Dictionary = {}
@export var capture_mouse := true

@onready var level: BuildingSlice = $Level
@onready var player: PlayerController = $Player
@onready var anomalies: AnomalyManager = $AnomalyManager
@onready var ambient: AmbientEvents = $AmbientEvents
@onready var hud: HUD = $HUD
@onready var touch: TouchControls = $TouchControls
@onready var pause_menu: PauseMenu = $PauseMenu
var perf_logger: PerfLogger

const AUTOSAVE_SECONDS := 90.0
var _autosave_timer: Timer


func _ready() -> void:
	var load_data := GameManager.pending_load
	GameManager.pending_load = {}

	player.global_position = level.spawn_position
	player.rotation.y = level.spawn_yaw

	var anomaly_opts := AnomalyManager.options_for_night(GameManager.night)
	anomaly_opts.merge(anomaly_options, true)
	anomalies.configure(GameManager.run_seed, GameManager.night, AnomalyCatalog.load_all(),
		level.anchors, anomaly_opts)
	hud.bind_anomaly_manager(anomalies)
	perf_logger = PerfLogger.new()
	perf_logger.name = "PerfLogger"
	add_child(perf_logger)
	pause_menu.set_save_callback(save_game)
	touch.player = player
	if CrashGuard.disabled("touch"):
		touch.set_enabled(false)
		touch.visible = false
		touch.process_mode = Node.PROCESS_MODE_DISABLED
	else:
		touch.set_enabled(true)
	if CrashGuard.disabled("labels"):
		for l in level.find_children("*", "Label3D", true, false):
			l.free()

	Events.report_result.connect(_on_report_result)
	Events.shift_completed.connect(_on_shift_completed)
	Events.key_collected.connect(_on_key_collected)

	if not load_data.is_empty():
		apply_save(load_data)
	anomalies.start()
	ambient.start(GameManager.run_seed)
	AudioManager.play_ambience(&"room_tone", -12.0)

	# Automatic save: every 90 s of play, when the app goes to the background (Android may
	# kill it without warning), when the shift is completed and on quit (pause menu).
	_autosave_timer = Timer.new()
	_autosave_timer.wait_time = AUTOSAVE_SECONDS
	_autosave_timer.timeout.connect(_autosave)
	add_child(_autosave_timer)
	_autosave_timer.start()

	GameManager.set_state(GameManager.State.PLAYING)
	CrashGuard.set_phase("in_game")
	if capture_mouse and not TouchMode.is_touch_ui():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if not GameManager.has_key(&"electrical_room"):
		Events.objective_changed.emit("OBJ_START")
	else:
		Events.objective_changed.emit("OBJ_KEY")


func _unhandled_key_input(event: InputEvent) -> void:
	# Developer shortcut (debug builds only): force an anomaly right now.
	var k := event as InputEventKey
	if k and k.pressed and not k.echo and k.keycode == KEY_F9 and OS.is_debug_build():
		anomalies.debug_activate_random()


func _autosave() -> void:
	if GameManager.state == GameManager.State.PLAYING and not level.is_queued_for_deletion():
		save_game()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		if is_inside_tree() and GameManager.state != GameManager.State.MENU:
			save_game()


func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if get_tree():
		get_tree().paused = false


# ----------------------------------------------------------------- reactions

func _on_report_result(result: StringName, _anchor: StringName) -> void:
	if result == AnomalyManager.RESULT_HIT:
		AudioManager.play_ui(&"report_ok")
		Events.notification_requested.emit(tr("MSG_REPORT_OK"), 3.0)
	else:
		AudioManager.play_ui(&"report_fail")
		Events.notification_requested.emit(tr("MSG_REPORT_FALSE"), 3.0)


func _on_shift_completed(_stats: Dictionary) -> void:
	save_game()
	Events.objective_changed.emit("OBJ_DONE")
	Events.notification_requested.emit(tr("MSG_SHIFT_DONE"), 5.0)


func _on_key_collected(id: StringName) -> void:
	if id == &"electrical_room":
		Events.objective_changed.emit("OBJ_KEY")


# ----------------------------------------------------------------- save / load

func collect_save() -> Dictionary:
	var door_states := {}
	for d in level.doors:
		door_states[String(d.door_id)] = d.get_save_state()
	return {
		"session": GameManager.build_session_save(),
		"player": player.get_save_state(),
		"doors": door_states,
		"lift": level.elevator.get_save_state(),
		"anomalies": anomalies.get_state(),
	}


func save_game() -> bool:
	return SaveManager.save_game(collect_save()) == OK


func apply_save(data: Dictionary) -> void:
	player.apply_save_state(data.get("player", {}))
	var door_states: Dictionary = data.get("doors", {})
	for id in door_states:
		var d := level.get_door(StringName(id))
		if d:
			d.apply_save_state(door_states[id])
	level.elevator.apply_save_state(data.get("lift", {}))
	if GameManager.has_flag(&"power_off_corridor"):
		level.breaker.set_power(false)
	anomalies.restore_state(data.get("anomalies", {}))
