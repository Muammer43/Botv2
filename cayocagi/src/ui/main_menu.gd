class_name MainMenu
extends Control
## Title screen: Play (continues the saved progress) and New Game (asks for a second tap).

var navigate := true
var _new_armed := false
var _new_btn: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = UI.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 22)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	margin.add_child(col)

	var icon := TextureRect.new()
	icon.texture = load("res://icon.svg") as Texture2D
	icon.custom_minimum_size = Vector2(240, 240)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	col.add_child(icon)
	var title := UI.label(Loc.t("TITLE"), 84, UI.CREAM)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	var sub := UI.label(Loc.t("SUBTITLE"), 28, UI.DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(sub)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 40)
	col.add_child(gap)

	var play := UI.button(Loc.t("MENU_PLAY"), Vector2(0, 130), UI.TEA, 48)
	play.name = "PlayButton"
	play.pressed.connect(_on_play)
	col.add_child(play)
	var prog := UI.label(Loc.t("MENU_PROGRESS") % [Game.day, Game.money], 28, UI.GOLD)
	prog.name = "Progress"
	prog.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(prog)
	_new_btn = UI.button(Loc.t("MENU_NEW"), Vector2(0, 90), UI.PANEL, 30)
	_new_btn.name = "NewButton"
	_new_btn.pressed.connect(_on_new)
	col.add_child(_new_btn)
	var foot := UI.label("v%s" % Game.VERSION, 20, UI.DIM.darkened(0.3))
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(foot)


func _on_play() -> void:
	if navigate:
		Game.go(Game.SHOP)


func _on_new() -> void:
	if not _new_armed:
		_new_armed = true
		_new_btn.text = Loc.t("MENU_NEW_SURE")
		UI.paint(_new_btn, UI.RED.darkened(0.2))
		return
	Game.new_game()
	_new_armed = false
	_new_btn.text = Loc.t("MENU_NEW")
	UI.paint(_new_btn, UI.PANEL)
	(find_child("Progress", true, false) as Label).text = Loc.t("MENU_PROGRESS") % [Game.day, Game.money]
