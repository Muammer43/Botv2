class_name UI
extends RefCounted
## Shared look of the game: colours and small widget factories (everything is built in code).

const BG := Color(0.17, 0.11, 0.08)
const PANEL := Color(0.26, 0.17, 0.12)
const CREAM := Color(0.96, 0.89, 0.72)
const DIM := Color(0.70, 0.60, 0.47)
const TEA := Color(0.78, 0.33, 0.12)
const GOLD := Color(0.98, 0.78, 0.25)
const GREEN := Color(0.36, 0.62, 0.34)
const RED := Color(0.78, 0.25, 0.20)
const SIMIT_COLOR := Color(0.85, 0.62, 0.30)


static func box(color: Color, radius: int = 18) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s


## Paints a Button with one base colour (pressed = darker, disabled = greyed).
static func paint(b: Button, color: Color, font_color: Color = CREAM) -> void:
	b.add_theme_stylebox_override("normal", box(color))
	b.add_theme_stylebox_override("hover", box(color.lightened(0.08)))
	b.add_theme_stylebox_override("pressed", box(color.darkened(0.25)))
	b.add_theme_stylebox_override("disabled", box(color.darkened(0.45)))
	b.add_theme_stylebox_override("focus", box(Color(0, 0, 0, 0)))
	b.add_theme_color_override("font_color", font_color)
	b.add_theme_color_override("font_hover_color", font_color)
	b.add_theme_color_override("font_pressed_color", font_color)
	b.add_theme_color_override("font_disabled_color", font_color.darkened(0.4))


static func button(text: String, min_size: Vector2, color: Color, font_size: int = 30) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.add_theme_font_size_override("font_size", font_size)
	b.focus_mode = Control.FOCUS_NONE        # touch game: no keyboard focus ring
	paint(b, color)
	return b


static func label(text: String, size: int, color: Color = CREAM) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l
