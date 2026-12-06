class_name ShopScene
extends Control
## The tea house during one day: seats with customers, the pot, the simit stand, the bin and your hands.
## All logic lives in ShopSim; this scene only draws it and forwards taps. Display refresh runs at 10 Hz
## (Timer) plus once after every tap; the only per-frame work is ShopSim.tick().

var sim: ShopSim
var paused := false
var navigate := true          # tests switch this off so finishing a day does not change scenes
var seed_override := -1

var _ending := false
var _prev_earned := 0
var _day_label: Label
var _money_label: Label
var _time_bar: ProgressBar
var _hint: Label
var _toast: Label
var _toast_tween: Tween
var _seats: Array[SeatView] = []
var _demlik: Button
var _simit: Button
var _trash: Button
var _hand_box: HBoxContainer
var _hand_slots: Array[Label] = []
var _pause_layer: Control
var _refresh_timer: Timer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sim = Game.make_sim(seed_override)
	_build()
	sim.event.connect(_on_event)
	_refresh_timer = Timer.new()
	_refresh_timer.wait_time = 0.1
	_refresh_timer.timeout.connect(refresh)
	add_child(_refresh_timer)
	_refresh_timer.start()
	refresh()


func _process(delta: float) -> void:
	if paused or _ending:
		return
	sim.tick(delta)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		set_paused(true)
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		set_paused(not paused)


# ----------------------------------------------------------------- layout

func _build() -> void:
	var bg := ColorRect.new()
	bg.color = UI.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	margin.add_child(col)

	var top := HBoxContainer.new()
	col.add_child(top)
	_day_label = UI.label("", 36)
	top.add_child(_day_label)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	_money_label = UI.label("", 36, UI.GOLD)
	top.add_child(_money_label)
	var pause_btn := UI.button("II", Vector2(84, 84), UI.PANEL, 34)
	pause_btn.name = "PauseButton"
	pause_btn.pressed.connect(func() -> void: set_paused(true))
	top.add_child(pause_btn)

	_time_bar = ProgressBar.new()
	_time_bar.custom_minimum_size = Vector2(0, 20)
	_time_bar.show_percentage = false
	_time_bar.max_value = sim.day_length
	_time_bar.add_theme_stylebox_override("background", UI.box(UI.PANEL, 8))
	_time_bar.add_theme_stylebox_override("fill", UI.box(UI.TEA, 8))
	col.add_child(_time_bar)

	_hint = UI.label("", 24, UI.DIM)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size = Vector2(0, 64)
	col.add_child(_hint)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(grid)
	for i in sim.seats:
		var s := SeatView.new(i)
		s.name = "Seat%d" % i
		s.seat_tapped.connect(_on_seat)
		grid.add_child(s)
		_seats.append(s)

	var stations := HBoxContainer.new()
	stations.add_theme_constant_override("separation", 12)
	col.add_child(stations)
	_demlik = UI.button("", Vector2(0, 220), UI.TEA, 30)
	_demlik.name = "Demlik"
	_demlik.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_demlik.pressed.connect(_on_demlik)
	stations.add_child(_demlik)
	_simit = UI.button("", Vector2(0, 220), UI.SIMIT_COLOR.darkened(0.15), 30)
	_simit.name = "Simit"
	_simit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_simit.pressed.connect(_on_simit)
	stations.add_child(_simit)
	_trash = UI.button("", Vector2(0, 220), Color(0.38, 0.30, 0.27), 30)
	_trash.name = "Trash"
	_trash.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_trash.pressed.connect(func() -> void:
		sim.trash()
		refresh())
	stations.add_child(_trash)

	var hand_row := HBoxContainer.new()
	hand_row.add_theme_constant_override("separation", 10)
	col.add_child(hand_row)
	hand_row.add_child(UI.label(Loc.t("HUD_HAND"), 28, UI.DIM))
	_hand_box = HBoxContainer.new()
	_hand_box.add_theme_constant_override("separation", 10)
	hand_row.add_child(_hand_box)
	for i in sim.hand_cap:
		var slot := Label.new()
		slot.custom_minimum_size = Vector2(120, 64)
		slot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		slot.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		slot.add_theme_font_size_override("font_size", 24)
		_hand_box.add_child(slot)
		_hand_slots.append(slot)

	_toast = UI.label("", 40, UI.GOLD)
	_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_toast.offset_top = 260
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_color_override("font_outline_color", Color.BLACK)
	_toast.add_theme_constant_override("outline_size", 8)
	_toast.modulate.a = 0.0
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toast)

	_build_pause()


func _build_pause() -> void:
	_pause_layer = Control.new()
	_pause_layer.name = "PauseLayer"
	_pause_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_layer.visible = false
	add_child(_pause_layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.75)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_layer.add_child(dim)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.add_theme_constant_override("separation", 24)
	_pause_layer.add_child(box)
	var title := UI.label(Loc.t("PAUSE"), 56)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var resume := UI.button(Loc.t("PAUSE_RESUME"), Vector2(420, 120), UI.GREEN, 40)
	resume.name = "ResumeButton"
	resume.pressed.connect(func() -> void: set_paused(false))
	box.add_child(resume)
	var menu := UI.button(Loc.t("PAUSE_MENU"), Vector2(420, 100), UI.PANEL, 34)
	menu.name = "MenuButton"
	menu.pressed.connect(func() -> void:
		if navigate:
			Game.go(Game.MAIN_MENU))
	box.add_child(menu)


# ----------------------------------------------------------------- display

func refresh() -> void:
	_day_label.text = Loc.t("HUD_DAY") % sim.day
	_money_label.text = Loc.t("HUD_MONEY") % (Game.money + sim.earned)
	_time_bar.value = sim.time_left
	for i in _seats.size():
		_seats[i].set_customer(sim.customers[i])
	match sim.brew_state:
		ShopSim.Brew.EMPTY:
			_demlik.text = "%s\n%s" % [Loc.t("ST_BREW"), Loc.t("ST_BREW_HINT")]
			UI.paint(_demlik, UI.TEA.darkened(0.25))
		ShopSim.Brew.BREWING:
			_demlik.text = "%s\n%s" % [Loc.t("ST_BREWING"), Loc.t("ST_SECONDS") % int(ceil(sim.brew_timer))]
			UI.paint(_demlik, UI.TEA.darkened(0.45))
		_:
			_demlik.text = "%s\n%s" % [Loc.t("ST_READY"), Loc.t("ST_GLASSES") % sim.servings]
			UI.paint(_demlik, UI.TEA)
	_simit.text = "%s\n%s" % [Loc.t("ST_SIMIT"), Loc.t("ST_SIMIT_HINT")]
	_trash.text = "%s\n%s" % [Loc.t("ST_TRASH"), Loc.t("ST_TRASH_HINT")]
	for i in _hand_slots.size():
		var slot := _hand_slots[i]
		if i < sim.hand.size():
			var is_tea := sim.hand[i] == ShopSim.CAY
			slot.text = Loc.t("ITEM_CAY" if is_tea else "ITEM_SIMIT")
			slot.add_theme_stylebox_override("normal", UI.box(UI.TEA if is_tea else UI.SIMIT_COLOR, 14))
			slot.add_theme_color_override("font_color", Color(0.12, 0.07, 0.04))
		else:
			slot.text = ""
			slot.add_theme_stylebox_override("normal", UI.box(UI.PANEL, 14))
	_hint.text = _hint_text()


func _hint_text() -> String:
	if Game.day != 1 or sim.over:
		return ""
	if not sim.hand.is_empty() and sim.customer_count() > 0:
		return Loc.t("HINT_SERVE")
	if sim.brew_state == ShopSim.Brew.READY:
		return Loc.t("HINT_TAKE")
	if sim.brew_state == ShopSim.Brew.EMPTY and sim.hand.is_empty():
		return Loc.t("HINT_START")
	return ""


func toast(text: String, color: Color = UI.GOLD) -> void:
	_toast.text = text
	_toast.add_theme_color_override("font_color", color)
	_toast.modulate.a = 1.0
	if _toast_tween != null:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(0.5)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.5)


# ----------------------------------------------------------------- input / events

func _on_demlik() -> void:
	if paused:
		return
	if sim.tap_demlik() == &"hand_full":
		toast(Loc.t("HINT_HAND_FULL"), UI.RED)
	refresh()


func _on_simit() -> void:
	if paused:
		return
	if sim.tap_simit() == &"hand_full":
		toast(Loc.t("HINT_HAND_FULL"), UI.RED)
	refresh()


func _on_seat(seat: int) -> void:
	if paused:
		return
	sim.serve(seat)
	refresh()


func _on_event(kind: StringName, _data: Dictionary) -> void:
	match kind:
		&"customer_happy", &"item_served":
			var gain := sim.earned - _prev_earned
			_prev_earned = sim.earned
			toast("+%d TL" % gain)
		&"customer_lost":
			toast(Loc.t("TOAST_LOST"), UI.RED)
		&"day_over":
			_finish()


func set_paused(on: bool) -> void:
	if _ending:
		return
	paused = on
	_pause_layer.visible = on


func _finish() -> void:
	if _ending:
		return
	_ending = true
	refresh()
	Game.finish_day(sim.summary())
	if navigate:
		await get_tree().create_timer(0.9).timeout
		Game.go(Game.DAY_END)
