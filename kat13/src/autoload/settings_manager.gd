extends Node
## Autoload "SettingsManager": player settings, key bindings, localisation and
## quality presets. Values are validated/clamped, applied immediately and
## persisted to a ConfigFile. Other systems read values through get_value()
## and react to Events.settings_changed.

const SETTINGS_PATH := "user://settings.cfg"
const I18N_PATH := "res://data/i18n/strings.json"
const SUPPORTED_LOCALES: Array[String] = ["en", "tr"]

## key -> [default, min, max]  (min/max only for numbers). Keys are "section/name".
const SCHEMA := {
	"graphics/preset": [1, 0, 2],          # 0 low, 1 medium, 2 high (picking one sets shadows, msaa, render scale)
	"graphics/shadows": [1, 0, 2],          # 0 off, 1 flashlight only, 2 all lights
	"graphics/msaa": [0, 0, 2],            # 0 off, 1 2x, 2 4x
	"graphics/render_scale": [0.85, 0.5, 1.0],   # 3D resolution scale (UI stays sharp)
	"graphics/fps_cap": [60, 30, 60],      # 30 or 60 (60 default; Low profile on mobile starts at 30)
	"graphics/fullscreen": [false],        # desktop only
	"graphics/vsync": [true],              # desktop only
	"graphics/fov": [75.0, 60.0, 100.0],
	"graphics/brightness": [1.0, 0.6, 1.8],
	"audio/master": [0.9, 0.0, 1.0],
	"audio/music": [0.8, 0.0, 1.0],
	"audio/sfx": [1.0, 0.0, 1.0],
	"audio/ambience": [0.9, 0.0, 1.0],
	"audio/voice": [1.0, 0.0, 1.0],
	"audio/subtitles": [true],
	"controls/mouse_sensitivity": [1.0, 0.1, 3.0],
	"controls/gamepad_sensitivity": [1.0, 0.2, 3.0],
	"controls/invert_y": [false],
	"controls/crouch_toggle": [false],
	"controls/touch_ui": [0, 0, 2],               # 0 auto, 1 on, 2 off
	"controls/touch_look_sensitivity": [1.0, 0.2, 3.0],
	"controls/touch_stick_mode": [0, 0, 1],       # 0 floating (appears where the thumb lands), 1 fixed
	"controls/touch_button_scale": [1.0, 0.7, 1.5],
	"controls/touch_opacity": [0.6, 0.2, 1.0],
	"controls/left_handed": [false],              # mirrors the layout
	"accessibility/camera_motion": [true],     # head bob / camera shake on or off
	"accessibility/reduce_flashing": [false],  # no strobing light effects
	"debug/perf_overlay": [false],            # device test kit: on-screen stats + CSV log in user://
	"general/language": [""],                  # "" = auto (system), otherwise "en"/"tr"
}

## Graphics profiles. FPS is deliberately not part of a profile (player choice, see _reset_values).
const PRESETS := {
	0: {"graphics/shadows": 0, "graphics/msaa": 0, "graphics/render_scale": 0.67},
	1: {"graphics/shadows": 1, "graphics/msaa": 0, "graphics/render_scale": 0.85},
	2: {"graphics/shadows": 2, "graphics/msaa": 1, "graphics/render_scale": 1.0},
}

const BUS_FOR_KEY := {
	"audio/master": "Master", "audio/music": "Music", "audio/sfx": "SFX",
	"audio/ambience": "Ambience", "audio/voice": "Voice",
}

var config_path := SETTINGS_PATH
var _values: Dictionary = {}
var _bindings: Dictionary = {}   # action(String) -> Array (event_to_array form)
var _translations_loaded := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	InputDefaults.apply_defaults()
	_load_translations()
	_reset_values()
	load_settings()
	apply_all()


# ----------------------------------------------------------------- values

func _reset_values() -> void:
	_values.clear()
	for key in SCHEMA:
		_values[key] = SCHEMA[key][0]
	# Android / mobile gets a lighter profile by default (see PERFORMANCE.md).
	if OS.has_feature("android") or OS.has_feature("mobile"):
		for k in PRESETS[0]:
			_values[k] = PRESETS[0][k]
		_values["graphics/preset"] = 0
		_values["graphics/fps_cap"] = 30    # battery / heat first; the player can raise it
		_values["graphics/fov"] = 80.0


func get_value(key: String) -> Variant:
	return _values.get(key, SCHEMA[key][0] if SCHEMA.has(key) else null)


func set_value(key: String, value: Variant, persist: bool = true) -> void:
	if not SCHEMA.has(key):
		push_warning("SettingsManager: unknown setting '%s'" % key)
		return
	var v: Variant = _sanitize(key, value)
	if _values.get(key) == v:
		return
	_values[key] = v
	if key == "graphics/preset":
		# Choosing a preset overrides the individual quality options.
		var preset: Dictionary = PRESETS.get(int(v), {})
		for k in preset:
			_values[k] = preset[k]
			_apply_one(k)
			Events.settings_changed.emit(k)
	_apply_one(key)
	Events.settings_changed.emit(key)
	if persist:
		save()


func _sanitize(key: String, value: Variant) -> Variant:
	var spec: Array = SCHEMA[key]
	var def: Variant = spec[0]
	if typeof(def) == TYPE_BOOL:
		return bool(value)
	if key == "graphics/fps_cap":
		return 30 if int(value) < 45 else 60
	if typeof(def) == TYPE_INT:
		return clampi(int(value), int(spec[1]), int(spec[2]))
	if typeof(def) == TYPE_FLOAT:
		return clampf(float(value), float(spec[1]), float(spec[2]))
	if typeof(def) == TYPE_STRING:
		var s := str(value)
		if key == "general/language" and s != "" and not SUPPORTED_LOCALES.has(s):
			return def
		return s
	return value


func reset_to_defaults() -> void:
	_reset_values()
	_bindings.clear()
	InputDefaults.apply_defaults()
	apply_all()
	save()


# ----------------------------------------------------------------- persistence

func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(config_path) != OK:
		return
	for key in SCHEMA:
		var parts: PackedStringArray = key.split("/")
		if cfg.has_section_key(parts[0], parts[1]):
			_values[key] = _sanitize(key, cfg.get_value(parts[0], parts[1]))
	_bindings.clear()
	if cfg.has_section("bindings"):
		for action in cfg.get_section_keys("bindings"):
			var arr: Variant = cfg.get_value("bindings", action)
			if arr is Array and InputDefaults.REBINDABLE.has(StringName(action)):
				var ev := InputDefaults.array_to_event(arr)
				if ev != null:
					_bindings[action] = arr


func save() -> Error:
	var cfg := ConfigFile.new()
	for key in SCHEMA:
		var parts: PackedStringArray = key.split("/")
		cfg.set_value(parts[0], parts[1], _values[key])
	for action in _bindings:
		cfg.set_value("bindings", action, _bindings[action])
	return cfg.save(config_path)


# ----------------------------------------------------------------- apply

func apply_all() -> void:
	for key in SCHEMA:
		_apply_one(key)
	_apply_bindings()


func _apply_one(key: String) -> void:
	match key:
		"general/language":
			set_language(str(_values[key]))
		"graphics/fullscreen":
			if DisplayServer.get_name() != "headless":
				DisplayServer.window_set_mode(
					DisplayServer.WINDOW_MODE_FULLSCREEN if _values[key] else DisplayServer.WINDOW_MODE_WINDOWED)
		"graphics/vsync":
			if DisplayServer.get_name() != "headless":
				DisplayServer.window_set_vsync_mode(
					DisplayServer.VSYNC_ENABLED if _values[key] else DisplayServer.VSYNC_DISABLED)
		"graphics/msaa":
			var vp := get_viewport()
			if vp:
				vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][int(_values[key])]
		"graphics/shadows":
			apply_shadow_quality()
		"graphics/render_scale":
			var rvp := get_viewport()
			if rvp:
				rvp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
				rvp.scaling_3d_scale = float(_values[key])
		"graphics/fps_cap":
			Engine.max_fps = int(_values[key])
		_:
			if BUS_FOR_KEY.has(key):
				_apply_bus(BUS_FOR_KEY[key], float(_values[key]))


func _apply_bus(bus_name: String, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	AudioServer.set_bus_mute(idx, linear <= 0.001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.0001)))


## Lights opt in via groups: "shadow_tier_1" (flashlight, key lights) and
## "shadow_tier_2" (ordinary fixtures). Tier 1 needs shadows>=1, tier 2 needs 2.
func apply_shadow_quality() -> void:
	var tree := get_tree()
	if tree == null:
		return
	for l in tree.get_nodes_in_group("shadow_tier_1"):
		(l as Light3D).shadow_enabled = shadows_enabled_for_tier(1)
	for l in tree.get_nodes_in_group("shadow_tier_2"):
		(l as Light3D).shadow_enabled = shadows_enabled_for_tier(2)


func shadows_enabled_for_tier(tier: int) -> bool:
	return int(get_value("graphics/shadows")) >= tier


# ----------------------------------------------------------------- key bindings

func _apply_bindings() -> void:
	for action in _bindings:
		var ev := InputDefaults.array_to_event(_bindings[action])
		if ev != null:
			InputDefaults.rebind(StringName(action), ev)


## Bind `event` to `action`. If another rebindable action already uses the same
## input, the two actions swap bindings (never leaves an action unbound).
## Returns the action that was swapped, or &"" when there was no conflict.
func set_binding(action: StringName, event: InputEvent) -> StringName:
	if not InputDefaults.REBINDABLE.has(action):
		return &""
	var other := &""
	for a in InputDefaults.REBINDABLE:
		if a != action:
			var ev := InputDefaults.primary_event(a)
			if ev != null and _same_input(ev, event):
				other = a
				break
	var previous := InputDefaults.primary_event(action)
	InputDefaults.rebind(action, event)
	_bindings[String(action)] = InputDefaults.event_to_array(event)
	if other != &"" and previous != null:
		InputDefaults.rebind(other, previous)
		_bindings[String(other)] = InputDefaults.event_to_array(previous)
	save()
	Events.settings_changed.emit("bindings/" + String(action))
	return other


func reset_bindings() -> void:
	_bindings.clear()
	InputDefaults.apply_defaults()
	save()
	Events.settings_changed.emit("bindings")


func _same_input(a: InputEvent, b: InputEvent) -> bool:
	return InputDefaults.event_to_array(a) == InputDefaults.event_to_array(b)


## Text naming an input for prompts: the on-screen button label with the touch UI, else the key.
func action_text(action: StringName) -> String:
	if TouchMode.is_touch_ui():
		var key := "TOUCH_BTN_" + String(action).to_upper()
		var label := TranslationServer.translate(key)
		if label != key:
			return label
	return InputDefaults.display_text(action)


# ----------------------------------------------------------------- localisation

func _load_translations() -> void:
	if _translations_loaded:
		return
	var file := FileAccess.open(I18N_PATH, FileAccess.READ)
	if file == null:
		push_error("SettingsManager: cannot open %s" % I18N_PATH)
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not (parsed is Dictionary):
		push_error("SettingsManager: %s is not valid JSON" % I18N_PATH)
		return
	var tables: Dictionary = {}
	for locale in SUPPORTED_LOCALES:
		var t := Translation.new()
		t.locale = locale
		tables[locale] = t
	for key in parsed:
		var entry: Dictionary = parsed[key]
		for locale in SUPPORTED_LOCALES:
			if entry.has(locale):
				(tables[locale] as Translation).add_message(key, str(entry[locale]))
	for locale in SUPPORTED_LOCALES:
		TranslationServer.add_translation(tables[locale])
	_translations_loaded = true


func current_language() -> String:
	var lang := str(get_value("general/language"))
	if lang != "":
		return lang
	var sys := OS.get_locale_language()
	return sys if SUPPORTED_LOCALES.has(sys) else "en"


func set_language(lang: String) -> void:
	_values["general/language"] = lang if SUPPORTED_LOCALES.has(lang) else ""
	var effective := current_language()
	TranslationServer.set_locale(effective)
	Events.language_changed.emit(effective)
