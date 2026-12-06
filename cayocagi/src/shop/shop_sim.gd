class_name ShopSim
extends RefCounted
## One day in the tea house, as plain logic (no nodes, no timers): the view calls tick(dt) and the
## tap_* / serve / trash actions. Deterministic for a given seed, so it is fully unit-testable.
##
## Loop: tap the demlik (tea pot) to brew -> when ready, each tap takes a glass into your hand ->
## tap a customer to serve what they still want (çay, simit). Patience runs out -> they leave angry.

signal event(kind: StringName, data: Dictionary)

enum Brew { EMPTY, BREWING, READY }

const CAY := &"cay"
const SIMIT := &"simit"
const PRICES := {&"cay": 6, &"simit": 9}
const SPAWN_TAIL := 8.0          # no new customers in the last seconds of the day
const FIRST_SPAWN := 1.5

class Customer:
	extends RefCounted
	var id := 0
	var seat := 0
	var look := 0                # index into the view's colour table
	var wants: Array[StringName] = []
	var served: Array[StringName] = []
	var patience := 0.0
	var max_patience := 1.0

	func remaining() -> Array[StringName]:
		var r: Array[StringName] = wants.duplicate()
		for s in served:
			r.erase(s)
		return r

	func fraction() -> float:
		return clampf(patience / max_patience, 0.0, 1.0)


# --- configuration (from upgrades) ---
var day := 1
var seats := 3
var hand_cap := 2
var demlik_cap := 4
var brew_time := 8.0
var patience_base := 22.0
var day_length := 75.0

# --- state ---
var time_left := 75.0
var customers: Array[Customer] = []      # index = seat, null = empty
var hand: Array[StringName] = []
var brew_state := Brew.EMPTY
var brew_timer := 0.0
var servings := 0
var over := false
var earned := 0                          # money made today incl. tips
var tips := 0
var served_customers := 0
var lost_customers := 0

var _rng := RandomNumberGenerator.new()
var _spawn_timer := FIRST_SPAWN
var _next_id := 1


func _init(config: Dictionary = {}, seed_value: int = 1, day_number: int = 1) -> void:
	day = day_number
	seats = int(config.get("seats", seats))
	hand_cap = int(config.get("hand_cap", hand_cap))
	demlik_cap = int(config.get("demlik_cap", demlik_cap))
	brew_time = float(config.get("brew_time", brew_time))
	patience_base = float(config.get("patience", patience_base))
	day_length = float(config.get("day_length", day_length))
	time_left = day_length
	_rng.seed = seed_value
	customers.resize(seats)


# ----------------------------------------------------------------- time

func tick(dt: float) -> void:
	if over:
		return
	dt = clampf(dt, 0.0, 0.25)
	time_left -= dt
	if brew_state == Brew.BREWING:
		brew_timer -= dt
		if brew_timer <= 0.0:
			brew_state = Brew.READY
			servings = demlik_cap
			event.emit(&"brew_ready", {})
	for i in seats:
		var c := customers[i]
		if c == null:
			continue
		c.patience -= dt
		if c.patience <= 0.0:
			customers[i] = null
			lost_customers += 1
			event.emit(&"customer_lost", {"seat": i, "id": c.id})
	_spawn_timer -= dt
	if _spawn_timer <= 0.0:
		_try_spawn()
	if time_left <= 0.0:
		time_left = 0.0
		over = true
		for i in seats:
			customers[i] = null          # whoever is still sitting simply leaves; not counted as lost
		event.emit(&"day_over", {})


func _try_spawn() -> void:
	if time_left <= SPAWN_TAIL:
		_spawn_timer = 1.0
		return
	var free: Array[int] = []
	for i in seats:
		if customers[i] == null:
			free.append(i)
	if free.is_empty():
		_spawn_timer = 1.0
		return
	var c := Customer.new()
	c.id = _next_id
	_next_id += 1
	c.seat = free[_rng.randi_range(0, free.size() - 1)]
	c.look = _rng.randi_range(0, 5)
	c.wants = _roll_wants()
	c.max_patience = patience_base + 4.0 * float(c.wants.size() - 1)
	c.patience = c.max_patience
	customers[c.seat] = c
	var base := maxf(3.0, 7.0 - 0.4 * float(day - 1))
	_spawn_timer = _rng.randf_range(base * 0.7, base * 1.3)
	event.emit(&"customer_arrived", {"seat": c.seat, "id": c.id})


func _roll_wants() -> Array[StringName]:
	# [order, weight]; bigger orders appear on later days
	var table: Array = [[[CAY], 0.55], [[SIMIT], 0.15], [[CAY, SIMIT], 0.20]]
	if day >= 3:
		table.append([[CAY, CAY], 0.12])
	if day >= 5:
		table.append([[CAY, CAY, SIMIT], 0.10])
	var total := 0.0
	for row in table:
		total += float(row[1])
	var roll := _rng.randf() * total
	var chosen: Array = table[0][0]
	for row in table:
		roll -= float(row[1])
		if roll <= 0.0:
			chosen = row[0]
			break
	var out: Array[StringName] = []
	for w in chosen:
		out.append(w)
	return out


# ----------------------------------------------------------------- actions

## Tap on the tea pot. Returns what happened: brew_started / brewing / hand_full / took / over.
func tap_demlik() -> StringName:
	if over:
		return &"over"
	match brew_state:
		Brew.EMPTY:
			brew_state = Brew.BREWING
			brew_timer = brew_time
			return &"brew_started"
		Brew.BREWING:
			return &"brewing"
		_:
			if hand.size() >= hand_cap:
				return &"hand_full"
			hand.append(CAY)
			servings -= 1
			if servings <= 0:
				brew_state = Brew.EMPTY
			return &"took"


func tap_simit() -> StringName:
	if over:
		return &"over"
	if hand.size() >= hand_cap:
		return &"hand_full"
	hand.append(SIMIT)
	return &"took"


## Tap on a seat: gives the customer everything in the hand that they still want.
## Returns served / nothing_to_give / empty_seat / invalid / over.
func serve(seat: int) -> StringName:
	if over:
		return &"over"
	if seat < 0 or seat >= seats:
		return &"invalid"
	var c := customers[seat]
	if c == null:
		return &"empty_seat"
	var gave := 0
	for item in c.remaining():
		if not hand.has(item):
			continue
		hand.erase(item)
		c.served.append(item)
		var price: int = PRICES[item]
		var tip := int(round(float(price) * 0.5 * clampf((c.fraction() - 0.4) / 0.6, 0.0, 1.0)))
		earned += price + tip
		tips += tip
		gave += 1
	if gave == 0:
		return &"nothing_to_give"
	if c.remaining().is_empty():
		customers[seat] = null
		served_customers += 1
		event.emit(&"customer_happy", {"seat": seat, "id": c.id})
	else:
		event.emit(&"item_served", {"seat": seat, "id": c.id})
	return &"served"


func trash() -> void:
	hand.clear()


# ----------------------------------------------------------------- results

func stars() -> int:
	var total := served_customers + lost_customers
	if total == 0:
		return 0
	var ratio := float(served_customers) / float(total)
	if ratio >= 0.9:
		return 3
	if ratio >= 0.7:
		return 2
	if ratio >= 0.4:
		return 1
	return 0


func summary() -> Dictionary:
	return {"day": day, "served": served_customers, "lost": lost_customers, "earned": earned,
		"tips": tips, "stars": stars()}


func customer_count() -> int:
	var n := 0
	for c in customers:
		if c != null:
			n += 1
	return n
