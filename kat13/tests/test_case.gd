class_name TestCase
extends Node
## Minimal test base class. Methods named test_* are discovered and awaited by
## test_runner.gd. Assertions record failures instead of aborting, so one run
## reports everything that is broken.

var failures: Array[String] = []
var assertions := 0
var current_test := ""
var skip_reason := ""


func before_each() -> void:
	pass


func after_each() -> void:
	pass


func fail(msg: String) -> void:
	assertions += 1
	failures.append("%s: %s" % [current_test, msg])


func assert_true(cond: bool, msg: String = "expected true") -> void:
	assertions += 1
	if not cond:
		failures.append("%s: %s" % [current_test, msg])


func assert_false(cond: bool, msg: String = "expected false") -> void:
	assert_true(not cond, msg)


func assert_eq(actual: Variant, expected: Variant, msg: String = "") -> void:
	assertions += 1
	if typeof(actual) != typeof(expected) or actual != expected:
		failures.append("%s: %s expected <%s> got <%s>" % [current_test, msg, str(expected), str(actual)])


func assert_null(value: Variant, msg: String = "expected null") -> void:
	assertions += 1
	if value != null:
		failures.append("%s: %s (got %s)" % [current_test, msg, str(value)])


func assert_near(actual: float, expected: float, eps: float, msg: String = "") -> void:
	assertions += 1
	if absf(actual - expected) > eps:
		failures.append("%s: %s expected %.4f +/- %.4f got %.4f" % [current_test, msg, expected, eps, actual])


func skip(reason: String) -> void:
	skip_reason = reason


## Await N rendered/idle frames.
func wait_frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## Await N physics ticks.
func wait_physics(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


## Await game-time seconds in physics ticks (honours Engine.time_scale).
func wait_seconds(seconds: float) -> void:
	var ticks := int(ceil(seconds * Engine.physics_ticks_per_second))
	await wait_physics(ticks)
