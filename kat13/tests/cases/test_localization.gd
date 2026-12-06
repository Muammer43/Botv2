extends TestCase
## Localisation: every key exists in both languages, format specifiers match,
## and every key literal used by the source/data files is defined.

const KEY_PATTERN := "\"((?:MSG|PROMPT|SET|MENU|PAUSE|OBJ|SIGN|SUB|ITEM|ACTION|ANOMALY|HUD|GAME)_[A-Z0-9_]+)\""


func _load_table() -> Dictionary:
	var f := FileAccess.open(SettingsManager.I18N_PATH, FileAccess.READ)
	return JSON.parse_string(f.get_as_text())


func test_both_languages_complete() -> void:
	var table := _load_table()
	assert_true(table.size() > 50, "strings table is suspiciously small")
	for key in table:
		for lang in SettingsManager.SUPPORTED_LOCALES:
			assert_true(table[key].has(lang) and str(table[key][lang]).strip_edges() != "", "%s missing '%s'" % [key, lang])


func test_format_specifiers_match() -> void:
	var table := _load_table()
	var rx := RegEx.create_from_string("%[sdf]")
	for key in table:
		var a := rx.search_all(table[key].en).size()
		var b := rx.search_all(table[key].tr).size()
		assert_eq(a, b, "%s: format specifier count differs between en and tr" % key)


func test_all_used_keys_are_defined() -> void:
	var table := _load_table()
	var rx := RegEx.create_from_string(KEY_PATTERN)
	var checked := 0
	for root in ["res://src", "res://tools"]:
		var stack: Array[String] = [root]
		while not stack.is_empty():
			var dir_path: String = stack.pop_back()
			var dir := DirAccess.open(dir_path)
			for d in dir.get_directories():
				stack.append(dir_path + "/" + d)
			for file in dir.get_files():
				if not (file.ends_with(".gd") or file.ends_with(".tres") or file.ends_with(".tscn")):
					continue
				var text := FileAccess.get_file_as_string(dir_path + "/" + file)
				for m in rx.search_all(text):
					checked += 1
					assert_true(table.has(m.get_string(1)), "%s/%s uses undefined key %s" % [dir_path, file, m.get_string(1)])
	assert_true(checked > 40, "key scan found too few literals (%d); pattern broken?" % checked)


func test_translation_server_switches_language() -> void:
	SettingsManager.set_language("en")
	assert_eq(tr("MENU_NEW_GAME"), "New Game", "english")
	SettingsManager.set_language("tr")
	assert_eq(tr("MENU_NEW_GAME"), "Yeni Oyun", "turkish")
	assert_eq(tr("SIGN_GROUND_FLOOR"), "ZEMİN KAT", "turkish glyphs")
	SettingsManager.set_language("en")
