extends TestCase
## Both languages must define every key, with the same format specifiers, and every key used in code must exist.

func _specs(s: String) -> Array:
	var out: Array = []
	var rx := RegEx.new()
	rx.compile("%[sd]")
	for m in rx.search_all(s):
		out.append(m.get_string())
	return out


func test_every_key_has_both_languages() -> void:
	assert_true(Loc.table.size() > 30, "table loaded")
	for k in Loc.table:
		var e: Dictionary = Loc.table[k]
		assert_true(e.has("tr") and str(e.tr) != "", "%s has tr" % k)
		assert_true(e.has("en") and str(e.en) != "", "%s has en" % k)


func test_format_specifiers_match() -> void:
	for k in Loc.table:
		var e: Dictionary = Loc.table[k]
		assert_eq(_specs(str(e.get("tr", ""))), _specs(str(e.get("en", ""))), "specifiers of %s" % k)


func test_keys_used_in_code_exist() -> void:
	var rx := RegEx.new()
	rx.compile("Loc\\.t\\(\"([A-Z_]+)\"")
	var rx2 := RegEx.new()
	rx2.compile("\"((?:UP|ST|HINT|ITEM|HUD|END|MENU|PAUSE|TOAST|SEAT|TITLE|SUBTITLE)[A-Z_]*)\"")
	var dirs := ["res://src/ui", "res://src/core", "res://src/shop"]
	var used := 0
	for d in dirs:
		for f in DirAccess.get_files_at(d):
			if not f.ends_with(".gd"):
				continue
			var text := FileAccess.get_file_as_string("%s/%s" % [d, f])
			for m in rx.search_all(text):
				used += 1
				assert_true(Loc.table.has(m.get_string(1)), "%s uses unknown key %s" % [f, m.get_string(1)])
			for m in rx2.search_all(text):
				used += 1
				assert_true(Loc.table.has(m.get_string(1)), "%s mentions unknown key %s" % [f, m.get_string(1)])
	assert_true(used > 20, "found key usages (%d)" % used)


func test_language_switch_and_unknown_key() -> void:
	Loc.set_lang("tr")
	assert_eq(Loc.t("MENU_PLAY"), "Oyna")
	Loc.set_lang("en")
	assert_eq(Loc.t("MENU_PLAY"), "Play")
	assert_eq(Loc.t("NO_SUCH_KEY"), "NO_SUCH_KEY")
