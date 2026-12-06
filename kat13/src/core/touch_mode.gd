class_name TouchMode
extends RefCounted
## Decides whether the touch UI (virtual stick, look area, buttons) is used.
## "controls/touch_ui": 0 = auto (Android / iOS / any touchscreen), 1 = always on, 2 = off.

static func is_touch_ui() -> bool:
	match int(SettingsManager.get_value("controls/touch_ui")):
		1: return true
		2: return false
	return is_native_mobile() or DisplayServer.is_touchscreen_available()


static func is_native_mobile() -> bool:
	return OS.has_feature("android") or OS.has_feature("ios") or OS.has_feature("mobile")
