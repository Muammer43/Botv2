class_name AnomalyManager
extends Node
## Dynamic Anomaly Engine runtime.
##
## 1. build_plan() turns (seed, night, definitions, anchors) into a deterministic
##    schedule. It is a pure static function, so a bad session can be reproduced
##    from its seed and the plan can be unit-tested without a scene.
## 2. The manager walks the plan with ONE one-shot timer (no per-frame work) and
##    activates each entry, re-checking dynamic conditions (flags, concurrency).
## 3. Each active anomaly owns a lifetime timer. If the player does not report it
##    in time it counts as missed and the world is restored: an anomaly can
##    never permanently block progress.

const OUTCOME_SUCCESS := &"success"
const OUTCOME_MISSED := &"missed"
const RESULT_HIT := &"hit"
const RESULT_FALSE_ALARM := &"false_alarm"
const DEFAULT_OPTIONS := {
	"count": 4,
	"first_delay_min": 30.0, "first_delay_max": 50.0,
	"gap_min": 45.0, "gap_max": 80.0,
	"max_concurrent": 2,
	"lifetime_scale": 1.0,
}

## Difficulty curve over the nights (1..7). Night 1 equals DEFAULT_OPTIONS: more anomalies, shorter
## gaps, a third simultaneous anomaly from night 4 and shorter lifetimes (down to 70 % on night 7).
static func options_for_night(night_number: int) -> Dictionary:
	var k := clampi(night_number, 1, 7) - 1
	return {
		"count": 4 + k,
		"first_delay_min": 30.0, "first_delay_max": 50.0 - 2.0 * k,
		"gap_min": 45.0 - 4.0 * k, "gap_max": 80.0 - 7.0 * k,
		"max_concurrent": 2 if k < 3 else 3,
		"lifetime_scale": 1.0 - 0.05 * k,
	}

signal activated(instance: Instance)
signal resolved(instance: Instance, outcome: StringName)
signal plan_finished

class Instance:
	extends RefCounted
	var def: AnomalyDefinition
	var anchor: AnomalyAnchor
	var effect: AnomalyEffect
	var timer: Timer
	var debug_forced := false


var definitions: Array[AnomalyDefinition] = []
var plan: Array[Dictionary] = []
var plan_index := 0
var active: Array[Instance] = []
var options: Dictionary = DEFAULT_OPTIONS.duplicate()
var run_seed := 0
var night := 1

var _anchors: Dictionary = {}      # StringName -> AnomalyAnchor
var _plan_timer: Timer
var _elapsed := 0.0                # plan time already consumed
var _next_time := 0.0
var _started := false
var _finished := false
var _debug_rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group("anomaly_manager")
	_plan_timer = Timer.new()
	_plan_timer.one_shot = true
	_plan_timer.timeout.connect(_on_plan_timer)
	add_child(_plan_timer)
	Events.report_requested.connect(_on_report_requested)
	_debug_rng.randomize()


# ----------------------------------------------------------------- planning

## Deterministic schedule. `anchor_infos` = [{id: StringName, tags: PackedStringArray}].
## Returns entries {time: float, def: StringName, anchor: StringName}.
static func build_plan(seed_value: int, night_number: int, defs: Array,
		anchor_infos: Array, opts: Dictionary = {}) -> Array[Dictionary]:
	var o := DEFAULT_OPTIONS.duplicate()
	o.merge(opts, true)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value ^ (night_number * 2654435761)

	var sorted_defs := defs.duplicate()
	sorted_defs.sort_custom(func(a: AnomalyDefinition, b: AnomalyDefinition) -> bool: return String(a.id) < String(b.id))
	var sorted_anchors := anchor_infos.duplicate()
	sorted_anchors.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return String(a.id) < String(b.id))

	var result: Array[Dictionary] = []
	var windows: Array[Dictionary] = []   # {def, anchor, start, end}
	var last_start: Dictionary = {}       # def id -> time
	var t: float = rng.randf_range(float(o.first_delay_min), float(o.first_delay_max))

	for i in int(o.count):
		var options_list: Array[Dictionary] = []   # {def, anchors:Array, weight}
		var overlapping := windows.filter(func(w: Dictionary) -> bool: return w.end > t)
		if overlapping.size() < int(o.max_concurrent):
			for def: AnomalyDefinition in sorted_defs:
				if night_number < def.min_night or night_number > def.max_night:
					continue
				if t < def.min_shift_time:
					continue
				if last_start.has(def.id) and t < float(last_start[def.id]) + def.cooldown:
					continue
				var blocked := false
				for w in overlapping:
					if not def.is_compatible_with(w.def):
						blocked = true
						break
				if blocked:
					continue
				var free_anchors: Array = []
				for a in sorted_anchors:
					if not def.is_allowed_on(a.tags):
						continue
					var taken := false
					for w in overlapping:
						if w.anchor == a.id:
							taken = true
							break
					if not taken:
						free_anchors.append(a.id)
				if not free_anchors.is_empty():
					options_list.append({"def": def, "anchors": free_anchors, "weight": def.weight})
		if not options_list.is_empty():
			var total := 0.0
			for opt in options_list:
				total += float(opt.weight)
			var roll := rng.randf() * total
			var chosen: Dictionary = options_list[options_list.size() - 1]
			for opt in options_list:
				roll -= float(opt.weight)
				if roll <= 0.0:
					chosen = opt
					break
			var def_c: AnomalyDefinition = chosen.def
			var anchor_id: StringName = chosen.anchors[rng.randi_range(0, chosen.anchors.size() - 1)]
			result.append({"time": t, "def": def_c.id, "anchor": anchor_id})
			windows.append({"def": def_c, "anchor": anchor_id, "start": t, "end": t + def_c.lifetime * float(o.lifetime_scale)})
			last_start[def_c.id] = t
		t += rng.randf_range(float(o.gap_min), float(o.gap_max))
	return result


## Wire the manager to the world. Call before start().
func configure(seed_value: int, night_number: int, defs: Array[AnomalyDefinition],
		anchors: Array, opts: Dictionary = {}) -> void:
	run_seed = seed_value
	night = night_number
	definitions = defs
	options = DEFAULT_OPTIONS.duplicate()
	options.merge(opts, true)
	_anchors.clear()
	var infos: Array = []
	for a: AnomalyAnchor in anchors:
		_anchors[a.anchor_id] = a
		infos.append(a.to_info())
	plan = build_plan(seed_value, night_number, defs, infos, options)
	plan_index = 0
	_elapsed = 0.0
	_finished = false


func start() -> void:
	_started = true
	_schedule_next()


func stop() -> void:
	_started = false
	if _plan_timer:
		_plan_timer.stop()


func _schedule_next() -> void:
	if not _started:
		return
	if plan_index >= plan.size():
		_check_finished()
		return
	_next_time = float(plan[plan_index].time)
	_plan_timer.start(maxf(_next_time - _elapsed, 0.05))


func _on_plan_timer() -> void:
	var entry := plan[plan_index]
	plan_index += 1
	_elapsed = float(entry.time)
	activate(entry.def, entry.anchor)
	_schedule_next()


# ----------------------------------------------------------------- activation

func _find_def(id: StringName) -> AnomalyDefinition:
	for d in definitions:
		if d.id == id:
			return d
	return null


## Activates an anomaly now. `force` skips flag/concurrency checks (debug, load).
## `lifetime_override` > 0 replaces the definition's lifetime (used when loading).
func activate(def_id: StringName, anchor_id: StringName, force: bool = false,
		lifetime_override: float = -1.0) -> bool:
	var def := _find_def(def_id)
	var anchor: AnomalyAnchor = _anchors.get(anchor_id)
	if def == null or anchor == null:
		return false
	if not def.is_allowed_on(anchor.tags):
		return false            # even when forced: an anomaly never runs on an anchor it was not made for
	for inst in active:
		if inst.anchor == anchor:
			return false
	if not force:
		if night < def.min_night or night > def.max_night:
			return false
		if active.size() >= int(options.max_concurrent):
			return false
		for f in def.required_flags:
			if not GameManager.has_flag(StringName(f)):
				return false
		for f in def.forbidden_flags:
			if GameManager.has_flag(StringName(f)):
				return false
		for inst in active:
			if not def.is_compatible_with(inst.def):
				return false
	var inst := Instance.new()
	inst.def = def
	inst.anchor = anchor
	inst.effect = def.effect_script.new() as AnomalyEffect
	if not inst.effect.apply(anchor, def.start_params):
		return false
	inst.timer = Timer.new()
	inst.timer.one_shot = true
	inst.timer.wait_time = lifetime_override if lifetime_override > 0.0 else def.lifetime * float(options.get("lifetime_scale", 1.0))
	inst.timer.timeout.connect(_on_lifetime_expired.bind(inst))
	add_child(inst.timer)
	inst.timer.start()
	active.append(inst)
	activated.emit(inst)
	Events.anomaly_activated.emit(def.id, anchor_id)
	return true


func _on_lifetime_expired(inst: Instance) -> void:
	_resolve(inst, OUTCOME_MISSED)


## Player report. Returns RESULT_HIT or RESULT_FALSE_ALARM.
func report(anchor_id: StringName) -> StringName:
	for inst in active:
		if inst.anchor.anchor_id == anchor_id:
			_resolve(inst, OUTCOME_SUCCESS)
			Events.report_result.emit(RESULT_HIT, anchor_id)
			return RESULT_HIT
	GameManager.stats.false_reports += 1
	Events.report_result.emit(RESULT_FALSE_ALARM, anchor_id)
	return RESULT_FALSE_ALARM


func _on_report_requested(anchor_id: StringName) -> void:
	report(anchor_id)


func _resolve(inst: Instance, outcome: StringName) -> void:
	if not active.has(inst):
		return
	active.erase(inst)
	inst.timer.stop()
	inst.timer.queue_free()
	inst.effect.revert(inst.anchor, inst.def.end_params)
	var flag_list := inst.def.success_flags if outcome == OUTCOME_SUCCESS else inst.def.fail_flags
	for f in flag_list:
		GameManager.set_flag(StringName(f))
	if not inst.debug_forced:
		if outcome == OUTCOME_SUCCESS:
			GameManager.stats.reported += 1
		else:
			GameManager.stats.missed += 1
	resolved.emit(inst, outcome)
	Events.anomaly_resolved.emit(inst.def.id, inst.anchor.anchor_id, outcome)
	_check_finished()


func _check_finished() -> void:
	if _finished or not _started or plan.is_empty() or plan_index < plan.size() or not active.is_empty():
		return
	_finished = true
	plan_finished.emit()
	Events.shift_completed.emit(GameManager.stats.duplicate())


## Debug helper: activates a random valid (def, anchor) pair outside the plan.
func debug_activate_random() -> bool:
	var pairs: Array = []
	for d in definitions:
		for id in _anchors:
			if d.is_allowed_on(_anchors[id].tags):
				pairs.append([d.id, id])
	pairs.shuffle()
	for p in pairs:
		if activate(p[0], p[1], false):
			active.back().debug_forced = true
			return true
	return false


# ----------------------------------------------------------------- persistence

func get_state() -> Dictionary:
	var elapsed := _elapsed
	if _plan_timer and not _plan_timer.is_stopped():
		elapsed = _next_time - _plan_timer.time_left
	var list: Array = []
	for inst in active:
		list.append({"def": String(inst.def.id), "anchor": String(inst.anchor.anchor_id),
			"time_left": inst.timer.time_left})
	return {"plan_index": plan_index, "elapsed": elapsed, "active": list}


func restore_state(d: Dictionary) -> void:
	plan_index = clampi(int(d.get("plan_index", 0)), 0, plan.size())
	_elapsed = float(d.get("elapsed", 0.0))
	for entry in d.get("active", []):
		activate(StringName(entry.def), StringName(entry.anchor), true, float(entry.time_left))


func describe() -> String:
	var parts: PackedStringArray = []
	for inst in active:
		parts.append("%s@%s(%.0fs)" % [inst.def.id, inst.anchor.anchor_id, inst.timer.time_left])
	return "plan %d/%d  active[%s]" % [plan_index, plan.size(), ", ".join(parts)]
