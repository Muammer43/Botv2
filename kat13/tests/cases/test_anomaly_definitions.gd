extends TestCase
## Data validation of the anomaly catalogue.


func test_catalog_loads_and_validates() -> void:
	var defs := AnomalyCatalog.load_all()
	assert_eq(defs.size(), AnomalyCatalog.PATHS.size(), "every catalogue path loads")
	var ids := {}
	for d in defs:
		for err in d.validate():
			fail(err)
		assert_false(ids.has(d.id), "duplicate anomaly id %s" % d.id)
		ids[d.id] = true
		assert_true(d.difficulty >= 1 and d.difficulty <= 5, "%s difficulty range" % d.id)
		assert_true(tr(d.name_key) != d.name_key, "%s name_key not localised" % d.id)


func test_every_definition_has_a_valid_location_in_the_level() -> void:
	var level := BuildingSlice.new()
	add_child(level)
	await wait_frames(2)
	var defs := AnomalyCatalog.load_all()
	for d in defs:
		var n := 0
		for a in level.anchors:
			if d.is_allowed_on(a.tags):
				n += 1
		assert_true(n > 0, "%s has no anchors in the level" % d.id)
	level.queue_free()


func test_effect_scripts_are_anomaly_effects() -> void:
	for d in AnomalyCatalog.load_all():
		assert_true(d.effect_script.new() is AnomalyEffect, "%s effect type" % d.id)


func test_compatibility_rules() -> void:
	var a := AnomalyDefinition.new()
	a.id = &"a"
	a.incompatible_with = PackedStringArray(["category:LIGHT"])
	var b := AnomalyDefinition.new()
	b.id = &"b"
	b.category = AnomalyDefinition.Category.LIGHT
	var c := AnomalyDefinition.new()
	c.id = &"c"
	assert_false(a.is_compatible_with(b), "category rule blocks light anomalies")
	assert_false(b.is_compatible_with(a), "rule is symmetric")
	assert_true(a.is_compatible_with(c), "unrelated anomalies are compatible")
	assert_false(a.is_compatible_with(a), "same anomaly cannot overlap itself")
