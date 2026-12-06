extends Node
## Autoload "SaveManager": versioned JSON save file with atomic writes.
## It only stores/loads dictionaries; what goes into them is decided by
## GameManager and the game scene (see game_root.gd: _collect_save()).

const SAVE_VERSION := 1

var save_path := "user://savegame.json"


func has_save() -> bool:
	return FileAccess.file_exists(save_path)


## Writes `data` (a JSON-safe Dictionary). Returns OK or an Error code.
func save_game(data: Dictionary) -> Error:
	var payload := data.duplicate(true)
	payload["save_version"] = SAVE_VERSION
	payload["saved_at_unix"] = Time.get_unix_time_from_system()
	var tmp := save_path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(payload, "\t"))
	f.close()
	# Atomic-ish replace: a crash mid-write never destroys the previous save.
	var dir := DirAccess.open(save_path.get_base_dir())
	if dir == null:
		return ERR_FILE_CANT_OPEN
	if FileAccess.file_exists(save_path):
		dir.remove(save_path.get_file())
	return dir.rename(tmp.get_file(), save_path.get_file())


## Returns the saved dictionary, or {} when missing, corrupt or from a newer version.
func load_game() -> Dictionary:
	if not has_save():
		return {}
	var f := FileAccess.open(save_path, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if not (parsed is Dictionary):
		push_warning("SaveManager: save file is corrupt, ignoring it")
		return {}
	var data: Dictionary = parsed
	if int(data.get("save_version", 0)) < 1 or int(data.get("save_version", 0)) > SAVE_VERSION:
		push_warning("SaveManager: unsupported save version")
		return {}
	return data


func delete_save() -> void:
	if has_save():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
