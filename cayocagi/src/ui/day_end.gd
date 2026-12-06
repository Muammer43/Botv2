class_name DayEnd
extends Control
## Summary of the finished day and the upgrade shop.

var navigate := true


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()


func _build() -> void:
	for c in get_children():
		c.queue_free()
		remove_child(c)
	var s: Dictionary = Game.last_summary
	var bg := ColorRect.new()
	bg.color = UI.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	margin.add_child(col)

	var title := UI.label(Loc.t("END_TITLE") % int(s.get("day", Game.day - 1)), 52)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	var stars := StarsView.new()
	stars.name = "Stars"
	stars.count = int(s.get("stars", 0))
	stars.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(stars)
	col.add_child(UI.label(Loc.t("END_SERVED") % int(s.get("served", 0)), 30))
	col.add_child(UI.label(Loc.t("END_LOST") % int(s.get("lost", 0)), 30, UI.DIM))
	col.add_child(UI.label(Loc.t("END_EARNED") % [int(s.get("earned", 0)), int(s.get("tips", 0))], 30, UI.GOLD))
	var cash := UI.label(Loc.t("END_MONEY") % Game.money, 40, UI.GOLD)
	cash.name = "Cash"
	col.add_child(cash)

	col.add_child(UI.label(Loc.t("END_UPGRADES"), 34))
	for u in Game.UPGRADES:
		var id: StringName = u.id
		var cost := Game.upgrade_cost(id)
		var cur: Variant = Game.value_of(id)
		var b: Button
		if cost < 0:
			b = UI.button(Loc.t("UP_MAXED") % [Loc.t(u.name), _fmt(cur)], Vector2(0, 92), UI.PANEL, 26)
			b.disabled = true
		else:
			var nxt: Variant = Game.value_of(id, Game.level_of(id) + 1)
			b = UI.button(Loc.t("UP_BUY") % [Loc.t(u.name), _fmt(cur), _fmt(nxt), cost], Vector2(0, 92),
				UI.GREEN.darkened(0.2), 26)
			b.disabled = not Game.can_buy(id)
			b.pressed.connect(func() -> void:
				if Game.buy(id):
					_build())
		b.name = "Buy_%s" % id
		col.add_child(b)

	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(fill)
	var next := UI.button(Loc.t("END_NEXT"), Vector2(0, 120), UI.TEA, 42)
	next.name = "NextDay"
	next.pressed.connect(func() -> void:
		if navigate:
			Game.go(Game.SHOP))
	col.add_child(next)
	var menu := UI.button(Loc.t("PAUSE_MENU"), Vector2(0, 80), UI.PANEL, 28)
	menu.name = "MenuButton"
	menu.pressed.connect(func() -> void:
		if navigate:
			Game.go(Game.MAIN_MENU))
	col.add_child(menu)


func _fmt(v: Variant) -> String:
	return str(int(v)) if float(v) == floorf(float(v)) else "%.1f" % float(v)
