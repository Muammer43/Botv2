extends Node
## Autoload "Loc": tiny localisation (Turkish first, English fallback) from data/strings.json.
## Every player-visible string goes through Loc.t(key); tests check both languages.

const PATH := "res://data/strings.json"

var table: Dictionary = {}
var lang := "tr"


func _ready() -> void:
	load_table()
	lang = "tr" if OS.get_locale_language() in ["tr", ""] else "en"


func load_table() -> void:
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		push_error("Loc: cannot open %s" % PATH)
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Dictionary:
		table = parsed


func set_lang(l: String) -> void:
	lang = l if l in ["tr", "en"] else "tr"


## Translated text; unknown keys come back as the key itself (and tests fail on them).
func t(key: String) -> String:
	var entry: Variant = table.get(key)
	if entry == null:
		return key
	return str(entry.get(lang, entry.get("en", key)))
