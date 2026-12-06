class_name UITheme
extends RefCounted
## Shared dark UI theme (flat boxes, no external assets).

const TEXT := Color(0.82, 0.87, 0.8)
const TEXT_DIM := Color(0.55, 0.6, 0.56)
const ACCENT := Color(0.72, 0.86, 0.62)
const DANGER := Color(0.78, 0.25, 0.2)

static var _theme: Theme
static var _touch := false          # bigger hit targets when the touch UI is active


static func get_theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	_touch = TouchMode.is_touch_ui()
	t.default_font_size = 26 if _touch else 20
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_color", "CheckBox", TEXT)
	t.set_color("font_hover_color", "CheckBox", ACCENT)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", ACCENT)
	t.set_color("font_focus_color", "Button", ACCENT)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color(0.35, 0.38, 0.36))
	t.set_stylebox("normal", "Button", _box(Color(0.06, 0.07, 0.07, 0.9), Color(0.22, 0.27, 0.25)))
	t.set_stylebox("hover", "Button", _box(Color(0.1, 0.13, 0.11, 0.95), ACCENT))
	t.set_stylebox("focus", "Button", _box(Color(0.1, 0.13, 0.11, 0.95), ACCENT, 2))
	t.set_stylebox("pressed", "Button", _box(Color(0.15, 0.2, 0.16, 1.0), ACCENT))
	t.set_stylebox("disabled", "Button", _box(Color(0.04, 0.04, 0.04, 0.7), Color(0.12, 0.13, 0.12)))
	t.set_stylebox("panel", "PanelContainer", _box(Color(0.03, 0.035, 0.035, 0.94), Color(0.2, 0.25, 0.23), 1, 18))
	t.set_stylebox("panel", "TabContainer", _box(Color(0.04, 0.045, 0.045, 0.9), Color(0.2, 0.25, 0.23), 1, 12))
	t.set_stylebox("tab_selected", "TabContainer", _box(Color(0.08, 0.1, 0.09), ACCENT, 1, 8))
	t.set_stylebox("tab_unselected", "TabContainer", _box(Color(0.04, 0.045, 0.045), Color(0.2, 0.25, 0.23), 1, 8))
	t.set_stylebox("tab_hovered", "TabContainer", _box(Color(0.07, 0.09, 0.08), ACCENT, 1, 8))
	t.set_stylebox("tab_focus", "TabContainer", _box(Color(0.08, 0.1, 0.09), ACCENT, 2, 8))
	t.set_color("font_selected_color", "TabContainer", ACCENT)
	t.set_color("font_unselected_color", "TabContainer", TEXT_DIM)
	t.set_color("font_hovered_color", "TabContainer", TEXT)
	t.set_stylebox("slider", "HSlider", _box(Color(0.12, 0.14, 0.13), Color(0.12, 0.14, 0.13), 0, 3))
	t.set_stylebox("grabber_area", "HSlider", _box(ACCENT * Color(1, 1, 1, 0.5), ACCENT * Color(1, 1, 1, 0.5), 0, 3))
	t.set_stylebox("grabber_area_highlight", "HSlider", _box(ACCENT * Color(1, 1, 1, 0.8), ACCENT, 0, 3))
	t.set_stylebox("background", "ProgressBar", _box(Color(0.05, 0.05, 0.05, 0.7), Color(0.2, 0.2, 0.2), 1, 2))
	t.set_stylebox("fill", "ProgressBar", _box(Color(0.72, 0.86, 0.62, 0.85), Color(0.72, 0.86, 0.62, 0.85), 0, 2))
	t.set_stylebox("normal", "LineEdit", _box(Color(0.03, 0.03, 0.03, 0.9), Color(0.22, 0.27, 0.25), 1, 6))
	t.set_stylebox("focus", "LineEdit", _box(Color(0.03, 0.03, 0.03, 0.9), ACCENT, 1, 6))
	t.set_stylebox("normal", "OptionButton", _box(Color(0.06, 0.07, 0.07, 0.9), Color(0.22, 0.27, 0.25)))
	t.set_stylebox("hover", "OptionButton", _box(Color(0.1, 0.13, 0.11, 0.95), ACCENT))
	t.set_stylebox("focus", "OptionButton", _box(Color(0.1, 0.13, 0.11, 0.95), ACCENT, 2))
	t.set_stylebox("pressed", "OptionButton", _box(Color(0.15, 0.2, 0.16), ACCENT))
	if _touch:
		var knob := _circle_texture(40)
		for n in ["grabber", "grabber_highlight", "grabber_disabled"]:
			t.set_icon(n, "HSlider", knob)
		t.set_constant("separation", "VBoxContainer", 12)
	_theme = t
	return t


## Forget the cached theme (call after the touch-UI setting changed; new controls pick it up).
static func invalidate() -> void:
	_theme = null


static func _circle_texture(size: int) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c := (size - 1) * 0.5
	for y in size:
		for x in size:
			var d := Vector2(x - c, y - c).length()
			var a := clampf(c - d + 0.5, 0.0, 1.0)
			img.set_pixel(x, y, Color(ACCENT.r, ACCENT.g, ACCENT.b, a))
	return ImageTexture.create_from_image(img)


static func _box(bg: Color, border: Color, border_w: int = 1, pad: int = 10) -> StyleBoxFlat:
	if _touch:
		pad += 5
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(3)
	s.content_margin_left = pad + 4
	s.content_margin_right = pad + 4
	s.content_margin_top = maxi(pad - 3, 4)
	s.content_margin_bottom = maxi(pad - 3, 4)
	return s
