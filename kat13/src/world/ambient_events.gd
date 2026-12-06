class_name AmbientEvents
extends Node
## Sparse, seeded background sound events ("distant voices", a thud from above).
## Positions are outside the playable slice so they read as the rest of the
## building. This is a V0.1 stand-in: from V0.4 the Fear Director will own
## event selection. Uses a single one-shot Timer (no per-frame work).

@export var min_interval := 25.0
@export var max_interval := 70.0

const EVENTS := [
	{"sound": &"distant_murmur", "pos": Vector3(13, 1.5, -9), "db": -8.0, "caption": "SUB_MURMUR"},
	{"sound": &"distant_thud", "pos": Vector3(8, 6.0, 0), "db": -4.0, "caption": "SUB_THUD"},
	{"sound": &"distant_murmur", "pos": Vector3(20, 1.5, 9), "db": -10.0, "caption": "SUB_MURMUR"},
]

var _rng := RandomNumberGenerator.new()
var _timer: Timer


func start(seed_value: int) -> void:
	if CrashGuard.disabled("ambient"):
		return
	_rng.seed = seed_value ^ 0x13
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.timeout.connect(_fire)
	add_child(_timer)
	_timer.start(_rng.randf_range(min_interval, max_interval))


func _fire() -> void:
	var e: Dictionary = EVENTS[_rng.randi_range(0, EVENTS.size() - 1)]
	AudioManager.play_3d(e.sound, e.pos, e.db, 1.0, e.caption)
	_timer.start(_rng.randf_range(min_interval, max_interval))
