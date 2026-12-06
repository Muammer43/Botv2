class_name SeatView
extends Button
## One seat: a tappable card that draws its customer (face, what they still want, patience bar).

signal seat_tapped(seat: int)

const LOOKS: Array[Color] = [Color("e8b894"), Color("d9a27a"), Color("c68b6a"), Color("f0c8a8"), Color("b9795a"), Color("e0b090")]

var seat := 0
var customer: ShopSim.Customer


func _init(seat_index: int = 0) -> void:
	seat = seat_index
	custom_minimum_size = Vector2(216, 262)
	focus_mode = Control.FOCUS_NONE
	flat = false
	UI.paint(self, UI.PANEL)
	pressed.connect(func() -> void: seat_tapped.emit(seat))


func set_customer(c: ShopSim.Customer) -> void:
	customer = c
	queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var w := size.x
	if customer == null:
		draw_arc(Vector2(w * 0.5, 120.0), 46.0, 0.0, TAU, 32, UI.DIM.darkened(0.4), 4.0)
		draw_string(font, Vector2(0.0, 132.0), Loc.t("SEAT_EMPTY"), HORIZONTAL_ALIGNMENT_CENTER, w, 26, UI.DIM.darkened(0.3))
		return
	var f := customer.fraction()
	var face := LOOKS[customer.look % LOOKS.size()]
	draw_circle(Vector2(w * 0.5, 66.0), 46.0, face)
	draw_circle(Vector2(w * 0.5 - 16.0, 58.0), 5.0, Color(0.1, 0.07, 0.05))
	draw_circle(Vector2(w * 0.5 + 16.0, 58.0), 5.0, Color(0.1, 0.07, 0.05))
	# mouth: smile when patient, flat in the middle, frown when about to leave
	var mouth := Vector2(w * 0.5, 84.0)
	var bend := lerpf(-8.0, 9.0, clampf((f - 0.3) / 0.7, 0.0, 1.0))
	draw_polyline(PackedVector2Array([mouth + Vector2(-14, 0), mouth + Vector2(0, bend), mouth + Vector2(14, 0)]), Color(0.3, 0.1, 0.08), 3.0)
	# what they still want
	var y := 128.0
	for item in customer.remaining():
		var is_tea := item == ShopSim.CAY
		var chip := Rect2(18.0, y, w - 36.0, 34.0)
		draw_rect(chip, UI.TEA if is_tea else UI.SIMIT_COLOR)
		draw_string(font, Vector2(chip.position.x, y + 25.0), Loc.t("ITEM_CAY" if is_tea else "ITEM_SIMIT"),
			HORIZONTAL_ALIGNMENT_CENTER, chip.size.x, 24, Color(0.12, 0.07, 0.04))
		y += 38.0
	# patience bar
	var bar := Rect2(14.0, size.y - 22.0, w - 28.0, 10.0)
	draw_rect(bar, Color(0.12, 0.08, 0.05))
	var col := UI.GREEN if f > 0.55 else (UI.GOLD if f > 0.28 else UI.RED)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * f, bar.size.y)), col)
