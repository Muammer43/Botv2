extends Node
## Global signal bus (Autoload "Events").
## Signals only: no state and no logic. Systems talk through these instead of
## holding direct references to each other's scenes.


# --- settings / localisation
@warning_ignore("unused_signal")
signal settings_changed(key: String)
@warning_ignore("unused_signal")
signal language_changed(locale: String)

# --- player & interaction
@warning_ignore("unused_signal")
signal interaction_focus_changed(prompt: String, target: Node)
@warning_ignore("unused_signal")
signal stamina_changed(value: float, max_value: float)
@warning_ignore("unused_signal")
signal flashlight_toggled(is_on: bool)
@warning_ignore("unused_signal")
signal crouch_changed(is_crouching: bool)
@warning_ignore("unused_signal")
signal key_collected(key_id: StringName)

# --- feedback to the player
@warning_ignore("unused_signal")
signal notification_requested(text: String, duration: float)
@warning_ignore("unused_signal")
signal subtitle_requested(text: String, duration: float)
@warning_ignore("unused_signal")
signal objective_changed(text: String)

# --- world
@warning_ignore("unused_signal")
signal power_changed(zone: StringName, is_on: bool)

# --- anomalies
@warning_ignore("unused_signal")
signal anomaly_activated(anomaly_id: StringName, anchor_id: StringName)
@warning_ignore("unused_signal")
signal anomaly_resolved(anomaly_id: StringName, anchor_id: StringName, outcome: StringName)
@warning_ignore("unused_signal")
signal report_requested(anchor_id: StringName)
@warning_ignore("unused_signal")
signal report_result(result: StringName, anchor_id: StringName)
@warning_ignore("unused_signal")
signal shift_completed(stats: Dictionary)

# --- game flow
@warning_ignore("unused_signal")
signal game_state_changed(state: int)
@warning_ignore("unused_signal")
signal pause_changed(is_paused: bool)

