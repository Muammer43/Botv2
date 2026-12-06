extends TestCase

const CFG := {"seats": 3, "hand_cap": 2, "demlik_cap": 4, "brew_time": 8.0, "patience": 22.0, "day_length": 75.0}


func _sim(seed_value: int = 7, day: int = 1, cfg: Dictionary = CFG) -> ShopSim:
	return ShopSim.new(cfg, seed_value, day)


func _run(s: ShopSim, seconds: float) -> void:
	var t := 0.0
	while t < seconds and not s.over:
		s.tick(0.1)
		t += 0.1


## Advance until a customer is sitting; returns the first seat that has one.
func _wait_customer(s: ShopSim) -> int:
	for i in 400:
		s.tick(0.1)
		for seat in s.seats:
			if s.customers[seat] != null:
				return seat
	return -1


func test_brew_flow() -> void:
	var s := _sim()
	assert_eq(s.tap_demlik(), &"brew_started")
	assert_eq(s.brew_state, ShopSim.Brew.BREWING)
	assert_eq(s.tap_demlik(), &"brewing")
	s.tick(0.25)
	assert_eq(s.brew_state, ShopSim.Brew.BREWING)
	_run(s, 8.2)
	assert_eq(s.brew_state, ShopSim.Brew.READY)
	assert_eq(s.servings, 4)


func test_hand_capacity_and_pot_runs_out() -> void:
	var s := _sim(7, 1, {"seats": 3, "hand_cap": 2, "demlik_cap": 2, "brew_time": 1.0})
	s.tap_demlik()
	_run(s, 1.2)
	assert_eq(s.tap_demlik(), &"took")
	assert_eq(s.tap_demlik(), &"took")
	assert_eq(s.hand.size(), 2)
	assert_eq(s.brew_state, ShopSim.Brew.EMPTY, "pot empties after the last glass")
	assert_eq(s.tap_simit(), &"hand_full")
	s.trash()
	assert_eq(s.hand.size(), 0)
	assert_eq(s.tap_simit(), &"took")


func test_hand_full_blocks_taking_tea() -> void:
	var s := _sim(7, 1, {"seats": 3, "hand_cap": 1, "demlik_cap": 4, "brew_time": 1.0})
	s.tap_demlik()
	_run(s, 1.2)
	assert_eq(s.tap_demlik(), &"took")
	assert_eq(s.tap_demlik(), &"hand_full")
	assert_eq(s.servings, 3, "a refused tap must not use up a glass")


func test_customer_arrives_and_is_served() -> void:
	var s := _sim()
	var seat := _wait_customer(s)
	assert_true(seat >= 0, "someone arrives")
	var c := s.customers[seat]
	# Give them exactly what they want, bypassing the pot.
	for w in c.wants:
		s.hand.append(w)
	s.hand_cap = 10
	assert_eq(s.serve(seat), &"served")
	assert_null(s.customers[seat], "seat is free again")
	assert_eq(s.served_customers, 1)
	assert_true(s.earned > 0)


func test_partial_serve_keeps_customer() -> void:
	var s := _sim()
	var seat := -1
	for tries in 40:
		s = _sim(100 + tries)
		seat = _wait_customer(s)
		if seat >= 0 and s.customers[seat].wants.size() >= 2:
			break
	assert_true(seat >= 0 and s.customers[seat].wants.size() >= 2, "found a two-item order")
	var c := s.customers[seat]
	s.hand.append(c.wants[0])
	assert_eq(s.serve(seat), &"served")
	assert_true(s.customers[seat] != null, "still waiting for the rest")
	assert_eq(s.customers[seat].remaining().size(), c.wants.size() - 1)
	assert_eq(s.served_customers, 0)


func test_serve_edge_cases() -> void:
	var s := _sim()
	assert_eq(s.serve(0), &"empty_seat")
	assert_eq(s.serve(-1), &"invalid")
	assert_eq(s.serve(99), &"invalid")
	var seat := _wait_customer(s)
	assert_eq(s.serve(seat), &"nothing_to_give", "empty hand")
	s.hand.append(&"nothing_wanted")
	assert_eq(s.serve(seat), &"nothing_to_give", "wrong item")


func test_tip_depends_on_patience() -> void:
	var fast := _sim()
	var slow := _sim()
	var a := _wait_customer(fast)
	var b := _wait_customer(slow)
	assert_eq(a, b, "same seed, same seat")
	for s in [fast, slow]:
		var seat: int = a
		s.customers[seat].wants.clear()
		s.customers[seat].wants.append(ShopSim.CAY)
		s.customers[seat].served.clear()
		s.hand.append(ShopSim.CAY)
	slow.customers[b].patience = slow.customers[b].max_patience * 0.35
	fast.customers[a].patience = fast.customers[a].max_patience
	fast.serve(a)
	slow.serve(b)
	assert_eq(slow.tips, 0, "almost out of patience: no tip")
	assert_true(fast.tips > 0, "fresh customer tips")
	assert_eq(fast.earned, ShopSim.PRICES[&"cay"] + fast.tips)


func test_impatient_customer_leaves() -> void:
	var s := _sim()
	var lost := [0]
	s.event.connect(func(kind: StringName, _d: Dictionary) -> void:
		if kind == &"customer_lost":
			lost[0] += 1)
	_wait_customer(s)
	var t := 0.0
	while t < 40.0 and s.lost_customers == 0:
		s.tick(0.1)
		t += 0.1
	assert_true(s.lost_customers >= 1)
	assert_eq(lost[0], s.lost_customers, "one event per lost customer")


func test_day_over_clears_seats_without_counting_lost() -> void:
	var s := _sim(7, 1, {"seats": 3, "day_length": 30.0})
	var over_events := [0]
	s.event.connect(func(kind: StringName, _d: Dictionary) -> void:
		if kind == &"day_over":
			over_events[0] += 1)
	_run(s, 100.0)
	assert_true(s.over)
	assert_eq(over_events[0], 1, "day_over fires once")
	assert_eq(s.customer_count(), 0)
	var lost_before := s.lost_customers
	s.tick(1.0)
	assert_eq(s.lost_customers, lost_before)
	assert_eq(s.tap_demlik(), &"over")
	assert_eq(s.tap_simit(), &"over")
	assert_eq(s.serve(0), &"over")


func test_no_spawns_in_the_last_seconds() -> void:
	var s := _sim(3, 1, {"seats": 6, "day_length": 20.0})
	var late := [0]
	s.event.connect(func(kind: StringName, _d: Dictionary) -> void:
		if kind == &"customer_arrived" and s.time_left <= ShopSim.SPAWN_TAIL:
			late[0] += 1)
	_run(s, 30.0)
	assert_eq(late[0], 0)


func test_stars_thresholds() -> void:
	var s := _sim()
	assert_eq(s.stars(), 0, "nobody came")
	var table := [[10, 0, 3], [9, 1, 3], [7, 3, 2], [5, 5, 1], [3, 7, 0]]
	for row in table:
		s.served_customers = row[0]
		s.lost_customers = row[1]
		assert_eq(s.stars(), row[2], "%d happy / %d lost" % [row[0], row[1]])


func test_deterministic_for_a_seed() -> void:
	var a := _sim(42, 2)
	var b := _sim(42, 2)
	for i in 600:
		a.tick(0.1)
		b.tick(0.1)
		a.tap_demlik()
		b.tap_demlik()
		a.serve(i % 3)
		b.serve(i % 3)
	assert_eq(a.summary(), b.summary())
	# A different seed gives a different day (compare the arrival order of looks/orders).
	var log_a: Array = []
	var log_c: Array = []
	var c := _sim(43, 2)
	var d := _sim(42, 2)
	for i in 300:
		c.tick(0.1)
		d.tick(0.1)
		for k in 3:
			log_c.append(c.customers[k].wants.size() if c.customers[k] != null else 0)
			log_a.append(d.customers[k].wants.size() if d.customers[k] != null else 0)
	assert_true(log_a != log_c, "seeds differ")


func test_big_orders_only_on_later_days() -> void:
	var early_big := 0
	var late_big := 0
	for seed_value in 30:
		var e := _sim(seed_value, 1, {"seats": 6})
		var l := _sim(seed_value, 6, {"seats": 6})
		for i in 400:
			e.tick(0.1)
			l.tick(0.1)
			for c in e.customers:
				if c != null and (c.wants.size() > 2 or c.wants.count(ShopSim.CAY) > 1):
					early_big += 1
			for c in l.customers:
				if c != null and c.wants.size() > 2:
					late_big += 1
	assert_eq(early_big, 0, "no multi-tea orders on day 1")
	assert_true(late_big > 0, "3-item orders appear on day 6")


func test_huge_dt_is_clamped() -> void:
	var s := _sim()
	s.tick(1000.0)
	assert_true(s.time_left > 74.0, "a long frame cannot skip the day")
