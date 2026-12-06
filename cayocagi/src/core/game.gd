extends Node
## Autoload "Game": progress (money, day, upgrades), saving and scene changes.

const VERSION := "0.1.0"
const SAVE_VERSION := 1
const DAY_LENGTH := 75.0
const MAIN_MENU := "res://src/ui/main_menu.tscn"
const SHOP := "res://src/ui/shop_scene.tscn"
const DAY_END := "res://src/ui/day_end.tscn"

## Upgrades. `cfg` is the ShopSim config key; values[level] is what it becomes, costs[level] is the
## price of going from `level` to `level + 1`.
const UPGRADES: Array[Dictionary] = [
	{"id": &"seats", "cfg": "seats", "values": [3, 4, 5, 6], "costs": [80, 160, 300], "name": "UP_SEATS"},
	{"id": &"hand", "cfg": "hand_cap", "values": [2, 3, 4], "costs": [60, 140], "name": "UP_HAND"},
	{"id": &"demlik", "cfg": "demlik_cap", "values": [4, 6, 8], "costs": [50, 120], "name": "UP_DEMLIK"},
	{"id": &"brew", "cfg": "brew_time", "values": [8.0, 6.0, 4.5, 3.0], "costs": [70, 150, 260], "name": "UP_BREW"},
	{"id": &"patience", "cfg": "patience", "values": [22.0, 28.0, 34.0], "costs": [60, 130], "name": "UP_PATIENCE"},
]

var money := 0
var day := 1
var levels: Dictionary = {}
var best_stars := 0
var last_summary: Dictionary = {}
var save_path := "user://save.json"


func _ready() -> void:
	reset_progress()
	load_game()


func reset_progress() -> void:
	money = 0
	day = 1
	best_stars = 0
	last_summary = {}
	levels = {}
	for u in UPGRADES:
		levels[u.id] = 0


func _def(id: StringName) -> Dictionary:
	for u in UPGRADES:
		if u.id == id:
			return u
	return {}


func level_of(id: StringName) -> int:
	return int(levels.get(id, 0))


func value_of(id: StringName, level: int = -1) -> Variant:
	var u := _def(id)
	var l := level_of(id) if level < 0 else level
	return u.values[clampi(l, 0, u.values.size() - 1)]


## Price of the next level, or -1 when maxed out.
func upgrade_cost(id: StringName) -> int:
	var u := _def(id)
	var l := level_of(id)
	if u.is_empty() or l >= u.costs.size():
		return -1
	return int(u.costs[l])


func can_buy(id: StringName) -> bool:
	var c := upgrade_cost(id)
	return c >= 0 and money >= c


func buy(id: StringName) -> bool:
	if not can_buy(id):
		return false
	money -= upgrade_cost(id)
	levels[id] = level_of(id) + 1
	save_game()
	return true


func config() -> Dictionary:
	var c := {"day_length": DAY_LENGTH}
	for u in UPGRADES:
		c[u.cfg] = u.values[level_of(u.id)]
	return c


func make_sim(seed_value: int = -1) -> ShopSim:
	var s := seed_value if seed_value >= 0 else (randi() % 1000000000)
	return ShopSim.new(config(), s, day)


## Called when a day is over: pays out, moves on to the next day and saves.
func finish_day(summary: Dictionary) -> void:
	last_summary = summary
	money += int(summary.get("earned", 0))
	best_stars = maxi(best_stars, int(summary.get("stars", 0)))
	day += 1
	save_game()


# ----------------------------------------------------------------- saving

func has_save() -> bool:
	return FileAccess.file_exists(save_path)


func save_game() -> void:
	var data := {"version": SAVE_VERSION, "money": money, "day": day, "levels": levels, "best_stars": best_stars}
	var tmp := save_path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("Game: cannot write %s" % tmp)
		return
	f.store_string(JSON.stringify(data))
	f.close()
	DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(save_path))


func load_game() -> bool:
	if not FileAccess.file_exists(save_path):
		return false
	var f := FileAccess.open(save_path, FileAccess.READ)
	if f == null:
		return false
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary) or int(parsed.get("version", 0)) != SAVE_VERSION:
		push_warning("Game: save file unreadable or from another version, ignored")
		return false
	reset_progress()
	money = maxi(0, int(parsed.get("money", 0)))
	day = maxi(1, int(parsed.get("day", 1)))
	best_stars = clampi(int(parsed.get("best_stars", 0)), 0, 3)
	var saved: Dictionary = parsed.get("levels", {})
	for u in UPGRADES:
		var max_level: int = u.values.size() - 1
		levels[u.id] = clampi(int(saved.get(str(u.id), 0)), 0, max_level)
	return true


func new_game() -> void:
	reset_progress()
	save_game()


func go(path: String) -> void:
	get_tree().change_scene_to_file(path)
