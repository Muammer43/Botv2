extends TestCase
## Anomaly engine: deterministic plans (seed reproducibility), cooldown,
## compatibility, activation/report/expiry, save-restore and "never blocks progress".

var level: BuildingSlice
var manager: AnomalyManager


func before_each() -> void:
	level = BuildingSlice.new()
	add_child(level)
	manager = AnomalyManager.new()
	add_child(manager)
	await wait_frames(2)


func after_each() -> void:
	manager.queue_free()
	level.queue_free()
	await wait_frames(1)


func _infos() -> Array:
	var out: Array = []
	for a in level.anchors:
		out.append(a.to_info())
	return out


## Fresh copies: load() returns shared cached resources, so tests must not mutate them.
func _fresh_defs() -> Array[AnomalyDefinition]:
	var out: Array[AnomalyDefinition] = []
	for d in AnomalyCatalog.load_all():
		out.append(d.duplicate() as AnomalyDefinition)
	return out


func _def(id: String, tags: Array, lifetime: float = 30.0, cooldown: float = 0.0) -> AnomalyDefinition:
	var d := AnomalyCatalog.load_all()[0].duplicate() as AnomalyDefinition
	d.id = StringName(id)
	d.allowed_tags = PackedStringArray(tags)
	d.lifetime = lifetime
	d.cooldown = cooldown
	return d


# ------------------------------------------------------------- plan determinism

func test_same_seed_gives_identical_plan() -> void:
	var defs := AnomalyCatalog.load_all()
	for s in [0, 1, 42, 1313, 987654321]:
		var a := AnomalyManager.build_plan(s, 1, defs, _infos(), {"count": 8})
		var b := AnomalyManager.build_plan(s, 1, defs, _infos(), {"count": 8})
		assert_eq(a, b, "plan for seed %d must be reproducible" % s)
		assert_true(a.size() > 0, "plan for seed %d is empty" % s)


func test_different_seeds_and_nights_give_different_plans() -> void:
	var defs := AnomalyCatalog.load_all()
	var base := AnomalyManager.build_plan(1, 1, defs, _infos(), {"count": 8})
	var distinct := 0
	for s in range(2, 12):
		if AnomalyManager.build_plan(s, 1, defs, _infos(), {"count": 8}) != base:
			distinct += 1
	assert_true(distinct >= 8, "plans should vary with the seed (%d/10 differ)" % distinct)
	assert_true(AnomalyManager.build_plan(1, 2, defs, _infos(), {"count": 8}) != base, "night changes the plan")


func test_plan_entries_are_valid() -> void:
	var defs := AnomalyCatalog.load_all()
	var by_id := {}
	for d in defs:
		by_id[d.id] = d
	var tags := {}
	for a in level.anchors:
		tags[a.anchor_id] = a.tags
	for s in range(0, 30):
		var plan := AnomalyManager.build_plan(s, 1, defs, _infos(), {"count": 10})
		var prev := -1.0
		for e in plan:
			assert_true(float(e.time) > prev, "times strictly increase (seed %d)" % s)
			prev = e.time
			assert_true(by_id.has(e.def), "unknown def in plan")
			assert_true(by_id[e.def].is_allowed_on(tags[e.anchor]), "def %s not allowed on %s" % [e.def, e.anchor])


func test_plan_respects_cooldown() -> void:
	var d := _def("only", ["floor_sign"], 5.0, 1000.0)
	var plan := AnomalyManager.build_plan(5, 1, [d], _infos(), {"count": 6, "gap_min": 10.0, "gap_max": 20.0})
	assert_eq(plan.size(), 1, "a 1000 s cooldown allows one activation in a short shift")


func test_plan_never_overlaps_same_anchor_or_incompatible_defs() -> void:
	var a := _def("a", ["floor_sign", "apartment_door"], 100.0, 0.0)
	var b := _def("b", ["floor_sign", "apartment_door"], 100.0, 0.0)
	a.incompatible_with = PackedStringArray(["b"])
	for s in range(0, 25):
		var plan := AnomalyManager.build_plan(s, 1, [a, b], _infos(),
			{"count": 8, "gap_min": 5.0, "gap_max": 15.0, "max_concurrent": 4})
		for i in plan.size():
			for j in range(i + 1, plan.size()):
				var t_i: float = plan[i].time
				var overlap: bool = float(plan[j].time) < t_i + 100.0
				if overlap:
					assert_true(plan[i].anchor != plan[j].anchor, "anchor reused while active (seed %d)" % s)
					var pair := [String(plan[i].def), String(plan[j].def)]
					assert_false(pair.has("a") and pair.has("b"), "incompatible a/b overlap (seed %d)" % s)


func test_plan_honours_night_range_and_min_time() -> void:
	var d := _def("late", ["floor_sign"], 10.0, 0.0)
	d.min_night = 3
	assert_eq(AnomalyManager.build_plan(1, 1, [d], _infos(), {"count": 5}).size(), 0, "not before min_night")
	assert_true(AnomalyManager.build_plan(1, 3, [d], _infos(), {"count": 5}).size() > 0, "allowed from min_night")
	d.min_night = 1
	d.min_shift_time = 10000.0
	assert_eq(AnomalyManager.build_plan(1, 1, [d], _infos(), {"count": 5}).size(), 0, "min_shift_time respected")


# ------------------------------------------------------------- runtime behaviour

func _configure(count: int = 0) -> void:
	manager.configure(7, 1, AnomalyCatalog.load_all(), level.anchors, {"count": count})


func test_sign_anomaly_changes_and_restores_world() -> void:
	_configure()
	var label := level.get_node("Props/FloorSign/Text") as Label3D
	var original := label.text
	assert_true(manager.activate(&"floor_sign_13", &"sign_wall"), "activation succeeds")
	assert_eq(label.text, "FLOOR 13", "sign shows 13")
	assert_eq(manager.active.size(), 1, "one active anomaly")
	assert_eq(manager.report(&"sign_wall"), AnomalyManager.RESULT_HIT, "report hits")
	assert_eq(label.text, original, "sign restored after report")
	assert_eq(GameManager.stats.reported, 1, "stat counted")
	assert_true(GameManager.has_flag(&"saw_floor_13"), "success flag set")
	assert_true(manager.active.is_empty(), "no active anomaly left")


func test_lift_indicator_uses_anchor_override() -> void:
	_configure()
	var label := level.get_node("Props/LiftIndicator/Text") as Label3D
	assert_eq(label.text, "0", "lift shows 0")
	manager.activate(&"floor_sign_13", &"sign_lift")
	assert_eq(label.text, "13", "lift indicator shows 13")
	manager.report(&"sign_lift")
	assert_eq(label.text, "0", "restored")


func test_false_report_is_counted_and_changes_nothing() -> void:
	_configure()
	manager.activate(&"floor_sign_13", &"sign_wall")
	assert_eq(manager.report(&"door_apt_1"), AnomalyManager.RESULT_FALSE_ALARM, "wrong target")
	assert_eq(GameManager.stats.false_reports, 1, "false report counted")
	assert_eq(manager.active.size(), 1, "real anomaly still active")


func test_door_ajar_anomaly() -> void:
	_configure()
	var door := level.get_door(&"apt_3")
	assert_eq(door.state, Door.State.CLOSED, "starts closed")
	assert_true(manager.activate(&"apartment_door_ajar", &"door_apt_3"), "activates on closed door")
	await wait_seconds(1.8)
	assert_true(absf(door._angle) > deg_to_rad(8.0), "door visibly ajar")
	assert_true(door.ajar, "flagged ajar")
	manager.report(&"door_apt_3")
	await wait_seconds(1.2)
	assert_near(door._angle, 0.0, 0.02, "door closed again after report")
	assert_eq(door.state, Door.State.CLOSED, "closed state")


func test_door_anomaly_refused_if_player_already_opened_it() -> void:
	_configure()
	var door := level.get_door(&"apt_1")
	door.snap(true, deg_to_rad(90))
	assert_false(manager.activate(&"apartment_door_ajar", &"door_apt_1"), "cannot ajar an open door")
	assert_true(manager.active.is_empty(), "nothing active")


func test_unreported_anomaly_expires_and_never_blocks_progress() -> void:
	var defs := _fresh_defs()
	for d in defs:
		d.lifetime = 0.4
	manager.configure(7, 1, defs, level.anchors, {"count": 0})
	var label := level.get_node("Props/FloorSign/Text") as Label3D
	var original := label.text
	manager.activate(&"floor_sign_13", &"sign_wall")
	await wait_seconds(0.9)
	assert_true(manager.active.is_empty(), "anomaly expired by itself")
	assert_eq(label.text, original, "world restored on expiry")
	assert_eq(GameManager.stats.missed, 1, "counted as missed")
	assert_true(GameManager.has_flag(&"missed_floor_13"), "fail flag set")
	# The door anomaly also reverts on its own.
	manager.activate(&"apartment_door_ajar", &"door_apt_2")
	await wait_seconds(2.5)
	assert_true(manager.active.is_empty(), "door anomaly expired")
	assert_eq(level.get_door(&"apt_2").state, Door.State.CLOSED, "door closed again")


func test_no_duplicate_anchor_and_concurrency_limit() -> void:
	var defs := _fresh_defs()
	var third := defs[1].duplicate() as AnomalyDefinition   # another door anomaly under a new id
	third.id = &"door_ajar_b"
	defs.append(third)
	manager.configure(7, 1, defs, level.anchors, {"count": 0, "max_concurrent": 2})
	assert_true(manager.activate(&"floor_sign_13", &"sign_wall"), "first")
	assert_false(manager.activate(&"floor_sign_13", &"sign_wall"), "same anchor refused")
	assert_false(manager.activate(&"floor_sign_13", &"sign_lift"), "the same anomaly cannot run twice at once")
	assert_true(manager.activate(&"apartment_door_ajar", &"door_apt_5"), "second (different anomaly)")
	assert_false(manager.activate(&"door_ajar_b", &"door_apt_1"), "third exceeds the concurrency limit")
	assert_true(manager.activate(&"door_ajar_b", &"door_apt_1", true), "force bypasses the limit")
	assert_eq(manager.active.size(), 3, "three active")


func test_planned_schedule_runs_and_completes() -> void:
	var defs := _fresh_defs()
	for d in defs:
		d.lifetime = 0.5
		d.cooldown = 0.0
	var opts := {"count": 3, "first_delay_min": 0.2, "first_delay_max": 0.3, "gap_min": 0.6, "gap_max": 0.7, "max_concurrent": 2}
	manager.configure(99, 1, defs, level.anchors, opts)
	assert_eq(manager.plan.size(), 3, "three planned")
	var activated := []
	manager.activated.connect(func(inst: AnomalyManager.Instance) -> void: activated.append(inst.def.id))
	var done := [false]
	manager.plan_finished.connect(func() -> void: done[0] = true)
	manager.start()
	await wait_seconds(5.0)
	assert_eq(activated.size(), 3, "all planned anomalies activated")
	assert_true(done[0], "plan_finished emitted")
	assert_true(manager.active.is_empty(), "nothing left active")
	assert_eq(GameManager.stats.missed, 3, "all three missed (no player)")


func test_state_save_and_restore() -> void:
	manager.configure(7, 1, AnomalyCatalog.load_all(), level.anchors, {"count": 0})
	manager.activate(&"floor_sign_13", &"sign_wall")
	await wait_seconds(0.5)
	var state := manager.get_state()
	assert_eq(state.active.size(), 1, "one saved")
	assert_true(float(state.active[0].time_left) < 80.0 and float(state.active[0].time_left) > 70.0, "remaining lifetime saved")
	manager.report(&"sign_wall")
	assert_true(manager.active.is_empty(), "cleared")
	manager.restore_state(state)
	assert_eq(manager.active.size(), 1, "restored active anomaly")
	assert_eq((level.get_node("Props/FloorSign/Text") as Label3D).text, "FLOOR 13", "world re-applied")
