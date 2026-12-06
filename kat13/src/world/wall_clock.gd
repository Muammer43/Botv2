class_name WallClock
extends Node3D
## Digital wall clock (HH:MM:SS). Normally counts up once a second; the TIME anomaly makes it run
## backwards. Time only advances through the Timer, so it freezes with the pause menu.

const START_SECONDS := 2 * 3600 + 47 * 60 + 5     # 02:47:05

var reversed := false
var seconds := START_SECONDS
var label: Label3D

var _timer: Timer


func _ready() -> void:
	label = get_node_or_null("Text") as Label3D
	_timer = Timer.new()
	_timer.wait_time = 1.0
	_timer.timeout.connect(tick)
	add_child(_timer)
	_timer.start()
	_refresh()


func tick() -> void:
	seconds += -1 if reversed else 1
	seconds = posmod(seconds, 24 * 3600)
	_refresh()


func set_reversed(on: bool) -> void:
	reversed = on


func time_text() -> String:
	return "%02d:%02d:%02d" % [seconds / 3600, (seconds / 60) % 60, seconds % 60]


func _refresh() -> void:
	if label == null:
		label = get_node_or_null("Text") as Label3D    # added by the level after this node entered the tree
	if label != null:
		label.text = time_text()
