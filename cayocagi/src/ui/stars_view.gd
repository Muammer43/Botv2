class_name StarsView
extends Control
## Three stars drawn as polygons (no font glyphs needed). `count` of them are lit.

var count := 0:
	set(v):
		count = clampi(v, 0, 3)
		queue_redraw()


func _init() -> void:
	custom_minimum_size = Vector2(300, 90)


func _draw() -> void:
	for i in 3:
		var centre := Vector2(50.0 + 100.0 * i, 46.0)
		var pts := PackedVector2Array()
		for k in 10:
			var r := 40.0 if k % 2 == 0 else 17.0
			var a := -PI / 2.0 + PI * float(k) / 5.0
			pts.append(centre + Vector2(cos(a), sin(a)) * r)
		draw_colored_polygon(pts, UI.GOLD if i < count else Color(0.35, 0.27, 0.2))
