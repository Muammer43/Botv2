extends TestCase
## V0.3: stray shoes, backwards clock, silhouette in the corridor, night scaling.

var game: GameRoot
var p: PlayerController


func before_each() -> void:
	game = TestHelpers.GAME_SCENE.instantiate() as GameRoot
	game.capture_mouse = false
	game.anomaly_options = {"count": 0}
	add_child(game)
	p = game.player
	await wait_physics(4)


func after_each() -> void:
	TestHelpers.release_inputs()
	game.queue_free()
	await wait_frames(2)


func _anchor(id: StringName) -> AnomalyAnchor:
	for a in game.level.anchors:
		if a.anchor_id == id:
			return a
	return null


func _look_at(point: Vector3, from: Vector3) -> void:
	p.global_position = from
	await wait_physics(3)
	TestHelpers.look_at_point(p, point)
	await wait_physics(5)


func test_new_anchors_exist() -> void:
	for id in [&"shoes_a", &"shoes_b", &"shoes_c", &"figure_a", &"figure_b", &"wall_clock"]:
		assert_true(_anchor(id) != null, "anchor %s" % id)
	assert_true(_anchor(&"wall_clock").get_target() is WallClock, "clock target type")


func test_clock_counts_and_runs_backwards() -> void:
	var c := _anchor(&"wall_clock").get_target() as WallClock
	var t0 := c.seconds
	c.tick()
	assert_eq(c.seconds, t0 + 1, "forward")
	c.set_reversed(true)
	c.tick()
	c.tick()
	assert_eq(c.seconds, t0 - 1, "backwards")
	assert_eq(c.label.text, c.time_text(), "label follows")
	c.seconds = 0
	c.tick()
	assert_eq(c.seconds, 24 * 3600 - 1, "wraps below midnight")


func test_clock_anomaly_reports_and_reverts() -> void:
	var c := _anchor(&"wall_clock").get_target() as WallClock
	assert_true(game.anomalies.activate(&"clock_backwards", &"wall_clock"), "starts")
	assert_true(c.reversed, "reversed")
	assert_false(game.anomalies.activate(&"clock_backwards", &"wall_clock", true), "no second activation on the same anchor")
	await _look_at(c.global_position, Vector3(c.global_position.x - 2.5, 0.05, 0.0))
	assert_eq(p.interaction.try_report(), &"wall_clock", "clock can be reported")
	assert_false(c.reversed, "forward again")


func test_shoes_spawn_report_and_expire() -> void:
	var spot := _anchor(&"shoes_b").get_target() as Node3D
	assert_false(spot.has_node("StrayShoes"), "empty at start")
	assert_true(game.anomalies.activate(&"stray_shoes", &"shoes_b"), "starts")
	assert_true(spot.has_node("StrayShoes"), "shoes present")
	await _look_at(spot.global_position + Vector3(0, 0.06, 0), Vector3(spot.global_position.x - 2.0, 0.05, 0.0))
	assert_eq(p.interaction.try_report(), &"shoes_b", "shoes can be reported")
	await wait_frames(3)
	assert_false(spot.has_node("StrayShoes"), "removed after the report")
	assert_true(game.anomalies.activate(&"stray_shoes", &"shoes_c"), "second spot")
	game.anomalies.active[0].timer.start(0.2)
	await wait_seconds(0.8)
	assert_false(_anchor(&"shoes_c").get_target().has_node("StrayShoes"), "removed on expiry")
	assert_eq(GameManager.stats.missed, 1, "missed counted")


func test_shoes_do_not_block_the_player() -> void:
	var spot := _anchor(&"shoes_a").get_target() as Node3D
	assert_true(game.anomalies.activate(&"stray_shoes", &"shoes_a"), "starts")
	var body := spot.get_node("StrayShoes/ShoeL") as StaticBody3D
	assert_eq(body.collision_layer, Layers.INTERACTABLE, "interactable layer only")
	assert_eq(p.collision_mask & body.collision_layer, 0, "player ignores it")


func test_figure_stands_triggers_once_and_reverts() -> void:
	var spot := _anchor(&"figure_a").get_target() as Node3D
	p.global_position = Vector3(2.0, 0.05, 0.0)
	assert_true(game.anomalies.activate(&"figure_in_corridor", &"figure_a"), "starts")
	assert_true(spot.has_node("Figure"), "figure present")
	var fx := game.anomalies.active[0].effect as FigureEffect
	await wait_seconds(0.5)
	assert_false(fx._triggered, "far away: nothing happens")
	p.global_position = Vector3(spot.global_position.x - 4.0, 0.05, 0.0)
	await wait_seconds(0.6)
	assert_true(fx._triggered, "close: thud fired")
	await _look_at(spot.global_position + Vector3(0, 1.2, 0), Vector3(spot.global_position.x - 4.0, 0.05, 0.0))
	assert_eq(p.interaction.try_report(), &"figure_a", "figure can be reported")
	await wait_frames(3)
	assert_false(spot.has_node("Figure"), "gone after the report")


func test_figure_is_the_character_category() -> void:
	for d in AnomalyCatalog.load_all():
		if d.id == &"figure_in_corridor":
			assert_eq(d.category_name(), "CHARACTER", "category")
		if d.id == &"clock_backwards":
			assert_eq(d.category_name(), "TIME", "category")
		if d.id == &"stray_shoes":
			assert_eq(d.category_name(), "NEW_OBJECT", "category")


func test_night_one_equals_default_options() -> void:
	var o := AnomalyManager.options_for_night(1)
	for k in AnomalyManager.DEFAULT_OPTIONS:
		assert_eq(o[k], AnomalyManager.DEFAULT_OPTIONS[k], "night 1 %s" % k)


func test_nights_get_harder_monotonically() -> void:
	var prev := AnomalyManager.options_for_night(1)
	for n in range(2, 8):
		var o := AnomalyManager.options_for_night(n)
		assert_true(o.count >= prev.count, "count never drops (night %d)" % n)
		assert_true(o.gap_max <= prev.gap_max and o.gap_min <= prev.gap_min, "gaps shrink (night %d)" % n)
		assert_true(o.lifetime_scale <= prev.lifetime_scale, "lifetimes shrink (night %d)" % n)
		assert_true(o.gap_min < o.gap_max and o.first_delay_min < o.first_delay_max, "ranges valid (night %d)" % n)
		prev = o
	assert_eq(AnomalyManager.options_for_night(99), AnomalyManager.options_for_night(7), "clamped at 7")
	assert_eq(AnomalyManager.options_for_night(7).max_concurrent, 3, "three at once late")


func test_night_scaling_changes_plan_and_lifetime() -> void:
	var defs := AnomalyCatalog.load_all()
	var infos: Array = []
	for a in game.level.anchors:
		infos.append(a.to_info())
	var n1 := AnomalyManager.build_plan(5, 1, defs, infos, AnomalyManager.options_for_night(1))
	var n7 := AnomalyManager.build_plan(5, 7, defs, infos, AnomalyManager.options_for_night(7))
	assert_eq(n1.size(), 4, "night 1 plans 4")
	assert_true(n7.size() > n1.size(), "night 7 plans more (%d)" % n7.size())
	assert_true(n7[n7.size() - 1].time < 60.0 * 5.0 + 600.0, "plan stays inside a sane shift length")
	var m := game.anomalies
	m.options = AnomalyManager.options_for_night(7)
	assert_true(m.activate(&"extinguisher_missing", &"extinguisher", true), "starts")
	assert_near(m.active[0].timer.wait_time, 90.0 * 0.7, 0.01, "lifetime scaled to 70 %")


func test_plan_deterministic_per_night() -> void:
	var defs := AnomalyCatalog.load_all()
	var infos: Array = []
	for a in game.level.anchors:
		infos.append(a.to_info())
	var o := AnomalyManager.options_for_night(4)
	assert_eq(AnomalyManager.build_plan(9, 4, defs, infos, o), AnomalyManager.build_plan(9, 4, defs, infos, o), "same seed+night -> same plan")


func test_forced_activation_still_respects_anchor_tags() -> void:
	# Found in a soak run: force=true put the silhouette on an apartment door.
	assert_false(game.anomalies.activate(&"figure_in_corridor", &"door_apt_6", true), "figure refused on a door")
	assert_false(game.anomalies.activate(&"stray_shoes", &"wall_clock", true), "shoes refused on the clock")
	assert_true(game.anomalies.activate(&"figure_in_corridor", &"figure_a", true), "allowed on its own spot")
