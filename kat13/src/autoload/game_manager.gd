extends Node
## Autoload "GameManager": session state that must survive scene changes
## (seed, night, inventory, flags, statistics) plus high level game flow.
## It owns no gameplay nodes; scenes read from it and report back to it.

enum State { MENU, LOADING, PLAYING, PAUSED }

const VERSION := "0.3.2"
const GAME_SCENE := "res://src/game/game_root.tscn"
const MENU_SCENE := "res://src/ui/main_menu.tscn"

var state: State = State.MENU
var run_seed: int = 0
var night: int = 1
var flags: Dictionary = {}            # StringName -> bool
var keys: Array[StringName] = []
var stats: Dictionary = {"reported": 0, "false_reports": 0, "missed": 0}
var play_time: float = 0.0            # unpaused seconds in the current session
var pending_load: Dictionary = {}     # consumed by game_root.gd after the scene is ready


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	set_process(false)


func _process(delta: float) -> void:
	play_time += delta


# ----------------------------------------------------------------- flow

func new_game(seed_text: String = "") -> void:
	var s := seed_text.strip_edges()
	var seed_value := int(s) if s.is_valid_int() else (randi() % 1000000000)
	reset_session(seed_value, 1)
	pending_load = {}
	_enter_game()


func continue_game() -> bool:
	var data := SaveManager.load_game()
	if data.is_empty():
		return false
	apply_session_save(data.get("session", {}))
	pending_load = data
	_enter_game()
	return true


func quit_to_menu() -> void:
	get_tree().paused = false
	set_state(State.MENU)
	LevelManager.change_scene(MENU_SCENE)


func _enter_game() -> void:
	set_state(State.LOADING)
	CrashGuard.set_phase("loading_game")
	LevelManager.change_scene(GAME_SCENE)


func set_state(new_state: State) -> void:
	if state == new_state:
		return
	state = new_state
	set_process(state == State.PLAYING)
	Events.game_state_changed.emit(int(state))


## Pauses/unpauses the SceneTree and updates the state machine.
func set_paused(paused: bool) -> void:
	if state != State.PLAYING and state != State.PAUSED:
		return
	get_tree().paused = paused
	set_state(State.PAUSED if paused else State.PLAYING)
	Events.pause_changed.emit(paused)


# ----------------------------------------------------------------- session data

func reset_session(seed_value: int, night_number: int) -> void:
	run_seed = seed_value
	night = night_number
	flags = {}
	keys = []
	stats = {"reported": 0, "false_reports": 0, "missed": 0}
	play_time = 0.0


func add_key(id: StringName) -> void:
	if not keys.has(id):
		keys.append(id)
		Events.key_collected.emit(id)


func has_key(id: StringName) -> bool:
	return keys.has(id)


func set_flag(id: StringName, value: bool = true) -> void:
	flags[id] = value


func has_flag(id: StringName) -> bool:
	return bool(flags.get(id, false))


func build_session_save() -> Dictionary:
	var flag_list: Array = []
	for k in flags:
		if flags[k]:
			flag_list.append(String(k))
	var key_list: Array = []
	for k in keys:
		key_list.append(String(k))
	return {
		"seed": run_seed, "night": night, "flags": flag_list, "keys": key_list,
		"stats": stats.duplicate(), "play_time": play_time,
	}


func apply_session_save(d: Dictionary) -> void:
	reset_session(int(d.get("seed", 0)), int(d.get("night", 1)))
	for f in d.get("flags", []):
		flags[StringName(f)] = true
	for k in d.get("keys", []):
		keys.append(StringName(k))
	var s: Dictionary = d.get("stats", {})
	for k in stats:
		stats[k] = int(s.get(k, 0))
	play_time = float(d.get("play_time", 0.0))
