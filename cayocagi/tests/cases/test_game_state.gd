extends TestCase


func test_defaults() -> void:
	assert_eq(Game.money, 0)
	assert_eq(Game.day, 1)
	var c := Game.config()
	assert_eq(c.seats, 3)
	assert_eq(c.hand_cap, 2)
	assert_eq(c.demlik_cap, 4)
	assert_near(c.brew_time, 8.0, 0.001)
	assert_near(c.patience, 22.0, 0.001)


func test_buy_needs_money_and_spends_it() -> void:
	assert_false(Game.buy(&"seats"), "no money")
	assert_eq(Game.level_of(&"seats"), 0)
	Game.money = 100
	assert_true(Game.buy(&"seats"))
	assert_eq(Game.money, 20)
	assert_eq(Game.level_of(&"seats"), 1)
	assert_eq(Game.config().seats, 4)
	assert_false(Game.buy(&"seats"), "next level costs 160")


func test_upgrades_cap_out() -> void:
	Game.money = 100000
	for u in Game.UPGRADES:
		for i in 10:
			Game.buy(u.id)
		assert_eq(Game.upgrade_cost(u.id), -1, "%s maxed" % u.id)
		assert_false(Game.can_buy(u.id))
		assert_eq(Game.level_of(u.id), u.values.size() - 1)
	assert_eq(Game.config().seats, 6)
	assert_eq(Game.config().hand_cap, 4)


func test_unknown_upgrade_is_harmless() -> void:
	assert_eq(Game.upgrade_cost(&"bogus"), -1)
	assert_false(Game.buy(&"bogus"))


func test_finish_day_pays_and_advances() -> void:
	Game.finish_day({"day": 1, "served": 5, "lost": 1, "earned": 77, "tips": 7, "stars": 2})
	assert_eq(Game.money, 77)
	assert_eq(Game.day, 2)
	assert_eq(Game.best_stars, 2)
	Game.finish_day({"earned": 10, "stars": 1})
	assert_eq(Game.best_stars, 2, "best stays")


func test_save_load_roundtrip() -> void:
	Game.money = 345
	Game.day = 9
	Game.levels[&"brew"] = 2
	Game.best_stars = 3
	Game.save_game()
	assert_true(Game.has_save())
	Game.reset_progress()
	assert_eq(Game.money, 0)
	assert_true(Game.load_game())
	assert_eq(Game.money, 345)
	assert_eq(Game.day, 9)
	assert_eq(Game.level_of(&"brew"), 2)
	assert_eq(Game.best_stars, 3)


func test_corrupt_save_is_ignored() -> void:
	var f := FileAccess.open(Game.save_path, FileAccess.WRITE)
	f.store_string("{ not json")
	f.close()
	assert_false(Game.load_game())
	assert_eq(Game.money, 0)
	f = FileAccess.open(Game.save_path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": 999, "money": 5}))
	f.close()
	assert_false(Game.load_game(), "other version")


func test_hostile_values_are_clamped() -> void:
	var f := FileAccess.open(Game.save_path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": Game.SAVE_VERSION, "money": -50, "day": -3, "best_stars": 99,
		"levels": {"seats": 99, "hand": -4}}))
	f.close()
	assert_true(Game.load_game())
	assert_eq(Game.money, 0)
	assert_eq(Game.day, 1)
	assert_eq(Game.best_stars, 3)
	assert_eq(Game.level_of(&"seats"), 3)
	assert_eq(Game.level_of(&"hand"), 0)


func test_new_game_wipes_progress() -> void:
	Game.money = 500
	Game.day = 4
	Game.save_game()
	Game.new_game()
	assert_eq(Game.money, 0)
	assert_eq(Game.day, 1)
	Game.reset_progress()
	assert_true(Game.load_game())
	assert_eq(Game.money, 0, "the saved file was reset too")


func test_make_sim_uses_upgrades_and_day() -> void:
	Game.levels[&"seats"] = 2
	Game.levels[&"hand"] = 1
	Game.day = 3
	var s := Game.make_sim(5)
	assert_eq(s.seats, 5)
	assert_eq(s.hand_cap, 3)
	assert_eq(s.day, 3)
	assert_eq(s.customers.size(), 5)
