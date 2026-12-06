class_name BuildingSlice
extends Node3D
## V0.1 vertical slice: security room + ground-floor corridor of a late-1990s
## Turkish apartment block, with six apartment doors, a sealed lift, a locked
## electrical room (key on the guard desk) and a locked front door / stairwell.
##
## The geometry is a modular graybox generated from code with the Blockout kit
## (every dimension is a constant below), textured with PLACEHOLDER materials.
## Coordinates: +X east along the corridor, +Z south, floor top at y = 0.

const H := 2.8                     # ceiling height
const WT := 0.2                    # wall thickness
const C := Blockout.ZONE_CORRIDOR
const S := Blockout.ZONE_SECURITY
const E := Blockout.ZONE_ELECTRICAL
const A := Blockout.ZONE_APARTMENT

const CORRIDOR_LEN := 26.0
const HALF_W := 1.3                # half corridor width
const DOOR_W := 1.0
const DOOR_H := 2.1

const NORTH_APARTMENTS := [[2, 5.0], [4, 9.5], [6, 14.0]]    # [number, x]
const SOUTH_APARTMENTS := [[1, 9.0], [3, 13.5], [5, 18.0]]
const ELECTRICAL_X := 18.5
const SECURITY_DOOR_X := 2.2
const WINDOW_X := 4.9
const ELEVATOR_X := 23.5

var anchors: Array[AnomalyAnchor] = []
var doors: Array[Door] = []
var breaker: BreakerSwitch
var elevator: Elevator
var spawn_position := Vector3(3.6, 0.05, 3.3)
var spawn_yaw := 0.0

var _geo: Node3D
var _props: Node3D
var _lights: Node3D
var _doors_root: Node3D
var _anchor_root: Node3D


func _ready() -> void:
	_geo = _group("Geometry")
	_props = _group("Props")
	_lights = _group("Lights")
	_doors_root = _group("Doors")
	_anchor_root = _group("Anchors")
	_build_environment()
	_build_corridor()
	_build_security_room()
	_build_apartments()
	_build_electrical_room()
	_build_corridor_props()
	_build_lights()
	_build_audio()
	add_to_group("level")


func _group(group_name: String) -> Node3D:
	var n := Node3D.new()
	n.name = group_name
	add_child(n)
	return n


func get_door(id: StringName) -> Door:
	for d in doors:
		if d.door_id == id:
			return d
	return null


# ----------------------------------------------------------------- environment

func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.12, 0.15, 0.16)
	env.ambient_light_energy = 0.28
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR if CrashGuard.disabled("fog") else Environment.TONE_MAPPER_FILMIC
	if CrashGuard.disabled("lights"):
		env.ambient_light_energy = 1.2          # diagnosis: no lights, so brighten the ambient to keep it visible
	env.fog_enabled = not CrashGuard.disabled("fog")
	env.fog_light_color = Color(0.03, 0.04, 0.04)
	env.fog_density = 0.025
	env.adjustment_enabled = true
	env.adjustment_brightness = float(SettingsManager.get_value("graphics/brightness"))
	env.adjustment_contrast = 1.05
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)
	we.add_to_group("world_environment")
	Events.settings_changed.connect(func(key: String) -> void:
		if key == "graphics/brightness":
			env.adjustment_brightness = float(SettingsManager.get_value(key)))


# ----------------------------------------------------------------- corridor shell

func _build_corridor() -> void:
	var north: Array = []
	for apt in NORTH_APARTMENTS:
		north.append({"at": apt[1], "width": DOOR_W, "top": DOOR_H})
	north.append({"at": ELECTRICAL_X, "width": DOOR_W, "top": DOOR_H})
	north.append({"at": ELEVATOR_X, "width": Elevator.OPENING_W, "top": Elevator.DOOR_H})
	var south: Array = []
	for apt in SOUTH_APARTMENTS:
		south.append({"at": apt[1], "width": DOOR_W, "top": DOOR_H})
	south.append({"at": SECURITY_DOOR_X, "width": DOOR_W, "top": DOOR_H})
	south.append({"at": WINDOW_X, "width": 1.6, "top": 2.0, "sill": 1.0})

	Blockout.floor_slab(_geo, "CorridorFloor", Rect2(0, -HALF_W, CORRIDOR_LEN, HALF_W * 2), &"floor", C)
	Blockout.ceiling_slab(_geo, "CorridorCeiling", Rect2(0, -HALF_W, CORRIDOR_LEN, HALF_W * 2), H, &"ceiling", C)
	Blockout.wall(_geo, "CorridorNorth", Vector2(0, -HALF_W), Vector2(CORRIDOR_LEN, -HALF_W), WT, H, &"wall", C | A | E, north)
	Blockout.wall(_geo, "CorridorSouth", Vector2(0, HALF_W), Vector2(CORRIDOR_LEN, HALF_W), WT, H, &"wall", C | S | A, south)
	Blockout.wall(_geo, "CorridorWest", Vector2(0, -HALF_W), Vector2(0, HALF_W), WT, H, &"wall", C,
		[{"at": HALF_W, "width": 1.2, "top": DOOR_H}])
	Blockout.wall(_geo, "CorridorEast", Vector2(CORRIDOR_LEN, -HALF_W), Vector2(CORRIDOR_LEN, HALF_W), WT, H, &"wall", C,
		[{"at": HALF_W, "width": 1.2, "top": DOOR_H}])

	# Front door (west) and stairwell door (east): locked in this slice.
	var entrance := _door(&"entrance", Vector3(0, 0, 0.6), PI * 0.5, 1.2, C, true, &"", "MSG_ENTRANCE_LOCKED")
	var stairs := _door(&"stairs", Vector3(CORRIDOR_LEN, 0, -0.6), -PI * 0.5, 1.2, C, true, &"", "MSG_STAIRS_LOCKED")
	_door_trim(Vector2(0, 0), false, 1.2, C)
	_door_trim(Vector2(CORRIDOR_LEN, 0), false, 1.2, C)
	_door_label(entrance, tr("SIGN_EXIT"), 0.6, 34)
	_door_label(stairs, tr("SIGN_STAIRS"), 0.6, 34)


## Builds a Door node. `hinge` is world position of the hinge, `yaw` its rotation.
func _door(id: StringName, hinge: Vector3, yaw: float, width: float, zones: int,
		locked: bool, key_id: StringName, locked_msg: String) -> Door:
	var d := Door.new()
	d.name = "Door_%s" % id
	d.door_id = id
	d.width = width
	d.locked = locked
	d.key_id = key_id
	d.locked_message_key = locked_msg
	d.vis_layers = zones
	d.position = hinge
	d.rotation.y = yaw
	_doors_root.add_child(d)
	doors.append(d)
	return d


func _door_trim(center: Vector2, along_x: bool, width: float, zones: int) -> void:
	Blockout.door_frame(_geo, "Frame", center, along_x, width, DOOR_H, WT, zones)
	# Threshold: closes the 0.2 m gap in the floor slabs under the doorway.
	var size := Vector3(width, 0.2, WT) if along_x else Vector3(WT, 0.2, width)
	Blockout.box(_geo, "Threshold", Vector3(center.x, -0.1, center.y), size, &"floor", zones)


func _door_label(d: Door, text: String, y: float, font_px: int = 48) -> Label3D:
	var l := Label3D.new()
	l.name = "Label"
	l.text = text
	l.font_size = font_px
	l.pixel_size = 0.0035
	l.position = Vector3(d.width * 0.5, y + 1.05, 0.03)
	l.layers = d.vis_layers
	l.shaded = true
	l.modulate = Color(0.85, 0.82, 0.7)
	l.outline_size = 4
	l.outline_modulate = Color(0.05, 0.05, 0.05)
	d.get_leaf().add_child(l)
	return l


# ----------------------------------------------------------------- apartments

func _build_apartments() -> void:
	for apt in NORTH_APARTMENTS:
		_apartment(int(apt[0]), float(apt[1]), -1.0)
	for apt in SOUTH_APARTMENTS:
		_apartment(int(apt[0]), float(apt[1]), 1.0)


## `side` -1 = north of the corridor, +1 = south. The room behind is a small
## unlit entry hall (placeholder interior; real flats come in a later version).
func _apartment(number: int, cx: float, side: float) -> void:
	var zw := side * HALF_W
	var depth := 3.0
	var z_back := zw + side * depth
	var zones := A
	Blockout.floor_slab(_geo, "Apt%d_Floor" % number, Rect2(cx - 1.5, minf(zw, z_back), 3.0, depth), &"floor", zones)
	Blockout.ceiling_slab(_geo, "Apt%d_Ceiling" % number, Rect2(cx - 1.5, minf(zw, z_back), 3.0, depth), H, &"ceiling", zones)
	Blockout.wall(_geo, "Apt%d_Left" % number, Vector2(cx - 1.5, zw), Vector2(cx - 1.5, z_back), WT, H, &"wall_dark", zones)
	Blockout.wall(_geo, "Apt%d_Right" % number, Vector2(cx + 1.5, zw), Vector2(cx + 1.5, z_back), WT, H, &"wall_dark", zones)
	Blockout.wall(_geo, "Apt%d_Back" % number, Vector2(cx - 1.5, z_back), Vector2(cx + 1.5, z_back), WT, H, &"wall_dark", zones)
	_door_trim(Vector2(cx, zw), true, DOOR_W, C | A)

	# Door: north doors have the corridor on +Z (yaw 0); south doors face it with yaw PI.
	var d: Door
	if side < 0.0:
		d = _door(StringName("apt_%d" % number), Vector3(cx - DOOR_W * 0.5, 0, zw), 0.0, DOOR_W, C | A, false, &"", "MSG_DOOR_LOCKED")
	else:
		d = _door(StringName("apt_%d" % number), Vector3(cx + DOOR_W * 0.5, 0, zw), PI, DOOR_W, C | A, false, &"", "MSG_DOOR_LOCKED")
	_door_label(d, tr("SIGN_APARTMENT") % number, 0.6, 40)
	_add_anchor(StringName("door_apt_%d" % number), ["apartment_door"], d)

	# A few dark props so the flashlight has something to find.
	Blockout.box(_props, "Apt%d_ShoeRack" % number, Vector3(cx - 1.1, 0.25, zw + side * 1.2), Vector3(0.35, 0.5, 0.9), &"wood", zones)
	Blockout.box(_props, "Apt%d_Mat" % number, Vector3(cx, 0.01, zw + side * 0.7), Vector3(0.9, 0.02, 0.6), &"fabric", zones, false)
	Blockout.box(_props, "Apt%d_Coats" % number, Vector3(cx + 1.2, 1.0, z_back - side * 0.3), Vector3(0.5, 1.5, 0.2), &"fabric", zones)


# ----------------------------------------------------------------- security room

func _build_security_room() -> void:
	var x0 := 1.0
	var x1 := 6.2
	var z0 := HALF_W
	var z1 := 5.3
	var rect := Rect2(x0, z0, x1 - x0, z1 - z0)
	Blockout.floor_slab(_geo, "Security_Floor", rect, &"floor", S)
	Blockout.ceiling_slab(_geo, "Security_Ceiling", rect, H, &"ceiling", S)
	Blockout.wall(_geo, "Security_West", Vector2(x0, z0), Vector2(x0, z1), WT, H, &"wall", S)
	Blockout.wall(_geo, "Security_East", Vector2(x1, z0), Vector2(x1, z1), WT, H, &"wall", S)
	Blockout.wall(_geo, "Security_South", Vector2(x0, z1), Vector2(x1, z1), WT, H, &"wall", S)

	# Door to the corridor + reception window with glass.
	_door_trim(Vector2(SECURITY_DOOR_X, HALF_W), true, DOOR_W, C | S)
	var sd := _door(&"security", Vector3(SECURITY_DOOR_X + DOOR_W * 0.5, 0, HALF_W), PI, DOOR_W, C | S, false, &"", "MSG_DOOR_LOCKED")
	_door_label(sd, tr("SIGN_SECURITY"), 0.6, 26)
	Blockout.box(_geo, "WindowGlass", Vector3(WINDOW_X, 1.5, HALF_W), Vector3(1.6, 1.0, 0.03), &"glass", C | S)
	Blockout.box(_geo, "WindowCounter", Vector3(WINDOW_X, 1.0, HALF_W + 0.18), Vector3(1.8, 0.05, 0.4), &"wood", S)

	# Guard desk along the east wall, monitors (PLACEHOLDER screens) facing west.
	Blockout.box(_props, "Desk", Vector3(5.55, 0.375, 3.4), Vector3(1.0, 0.75, 2.4), &"wood", S)
	for i in 4:
		var mz := 2.75 + float(i % 2) * 0.62 + (0.0 if i < 2 else 0.0)
		var my := 0.98 + float(i / 2) * 0.32
		Blockout.box(_props, "Monitor%d" % (i + 1), Vector3(5.95, my, mz), Vector3(0.04, 0.26, 0.42), &"screen", S, false)
		var l := Label3D.new()
		l.text = "CAM 0%d\n[PLACEHOLDER]" % (i + 1)
		l.font_size = 28
		l.pixel_size = 0.0025
		l.shaded = false
		l.layers = S
		l.modulate = Color(0.7, 1.0, 0.85)
		l.position = Vector3(5.925, my, mz)
		l.rotation_degrees.y = -90
		_props.add_child(l)
	Blockout.box(_props, "MonitorBase", Vector3(5.95, 0.8, 3.15), Vector3(0.3, 0.1, 1.5), &"plastic_dark", S, false)
	Blockout.box(_props, "Chair", Vector3(4.65, 0.28, 3.4), Vector3(0.5, 0.56, 0.5), &"fabric", S)
	Blockout.box(_props, "ChairBack", Vector3(4.42, 0.8, 3.4), Vector3(0.08, 0.5, 0.5), &"fabric", S)
	Blockout.box(_props, "Keyboard", Vector3(5.5, 0.77, 3.4), Vector3(0.18, 0.025, 0.5), &"plastic_dark", S, false)
	Blockout.box(_props, "Cabinet", Vector3(1.45, 0.95, 4.7), Vector3(0.6, 1.9, 1.0), &"metal", S)
	Blockout.box(_props, "KeyBoard", Vector3(1.13, 1.55, 2.5), Vector3(0.04, 0.35, 0.5), &"wood", S, false)
	for i in 3:
		Blockout.box(_props, "Hook%d" % i, Vector3(1.17, 1.6, 2.35 + 0.15 * i), Vector3(0.04, 0.03, 0.03), &"metal", S, false)

	# Building directory on the wall: only twelve floors are listed.
	var dir_board := Blockout.box(_props, "DirectoryBoard", Vector3(3.6, 1.7, 5.17), Vector3(0.7, 0.9, 0.03), &"sign_board", S, false)
	var dl := Label3D.new()
	dl.text = tr("SIGN_DIRECTORY")
	dl.font_size = 26
	dl.pixel_size = 0.0028
	dl.layers = S
	dl.shaded = true
	dl.rotation_degrees.y = 180
	dl.position = Vector3(0, 0, -0.02)
	dl.modulate = Color(0.85, 0.9, 0.8)
	dir_board.add_child(dl)

	# The electrical-room key lies on the desk.
	var key := KeyPickup.new()
	key.name = "ElectricalKey"
	key.key_id = &"electrical_room"
	key.position = Vector3(5.45, 0.8, 2.45)
	key.rotation_degrees.y = 25
	_props.add_child(key)

	# Desk lamp: a warm, small, shadowless key light for the room.
	var lamp := OmniLight3D.new()
	lamp.name = "DeskLamp"
	lamp.light_color = Color(1.0, 0.78, 0.5)
	lamp.light_energy = 0.7
	lamp.omni_range = 3.2
	lamp.light_cull_mask = S
	lamp.position = Vector3(5.35, 1.15, 2.7)
	if CrashGuard.disabled("lights"):
		lamp.free()
	else:
		_lights.add_child(lamp)
	Blockout.box(_props, "LampBody", Vector3(5.35, 0.9, 2.7), Vector3(0.1, 0.28, 0.1), &"plastic_dark", S, false)


# ----------------------------------------------------------------- electrical room

func _build_electrical_room() -> void:
	var x0 := ELECTRICAL_X - 2.1
	var x1 := ELECTRICAL_X + 2.1
	var z0 := -HALF_W
	var z1 := -5.3
	var rect := Rect2(x0, z1, x1 - x0, z0 - z1)
	Blockout.floor_slab(_geo, "Elec_Floor", rect, &"floor", E)
	Blockout.ceiling_slab(_geo, "Elec_Ceiling", rect, H, &"ceiling", E)
	Blockout.wall(_geo, "Elec_West", Vector2(x0, z0), Vector2(x0, z1), WT, H, &"wall_dark", E)
	Blockout.wall(_geo, "Elec_East", Vector2(x1, z0), Vector2(x1, z1), WT, H, &"wall_dark", E)
	Blockout.wall(_geo, "Elec_Back", Vector2(x0, z1), Vector2(x1, z1), WT, H, &"wall_dark", E)
	_door_trim(Vector2(ELECTRICAL_X, -HALF_W), true, DOOR_W, C | E)
	var d := _door(&"electrical", Vector3(ELECTRICAL_X - DOOR_W * 0.5, 0, -HALF_W), 0.0, DOOR_W, C | E, true, &"electrical_room", "MSG_NEED_KEY")
	_door_label(d, tr("SIGN_ELECTRICAL"), 0.6, 26)

	# Breaker panel with the corridor lever.
	Blockout.box(_props, "BreakerPanel", Vector3(ELECTRICAL_X, 1.5, z1 + 0.2), Vector3(1.0, 1.3, 0.14), &"metal", E)
	breaker = BreakerSwitch.new()
	breaker.name = "CorridorBreaker"
	breaker.zone = &"corridor"
	breaker.position = Vector3(ELECTRICAL_X, 1.5, z1 + 0.34)
	var bshape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.3, 0.5, 0.15)
	bshape.shape = bs
	breaker.add_child(bshape)
	var lever := MeshInstance3D.new()
	lever.name = "Lever"
	var lm := BoxMesh.new()
	lm.size = Vector3(0.05, 0.3, 0.05)
	lever.mesh = lm
	lever.material_override = Blockout.material(&"plastic_dark")
	lever.layers = E
	breaker.add_child(lever)
	_props.add_child(breaker)
	var lbl := Label3D.new()
	lbl.text = tr("SIGN_BREAKER")
	lbl.font_size = 26
	lbl.pixel_size = 0.0028
	lbl.layers = E
	lbl.shaded = true
	lbl.position = Vector3(ELECTRICAL_X, 1.95, z1 + 0.28)
	lbl.modulate = Color(0.9, 0.85, 0.5)
	_props.add_child(lbl)
	# Pipes and crates (placeholder clutter).
	for i in 2:
		var pipe := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.05
		cm.bottom_radius = 0.05
		cm.height = 3.6
		pipe.mesh = cm
		pipe.material_override = Blockout.material(&"metal")
		pipe.layers = E
		pipe.position = Vector3(x0 + 0.35 + i * 0.2, 2.45, (z0 + z1) * 0.5)
		pipe.rotation_degrees.x = 90
		_props.add_child(pipe)
	Blockout.box(_props, "Crate1", Vector3(x1 - 0.6, 0.3, z1 + 1.0), Vector3(0.8, 0.6, 0.8), &"wood", E)
	Blockout.box(_props, "Crate2", Vector3(x1 - 0.6, 0.85, z1 + 1.0), Vector3(0.6, 0.5, 0.6), &"wood", E)


# ----------------------------------------------------------------- corridor dressing

func _build_corridor_props() -> void:
	# Passenger lift in the north wall (doors, cabin, buttons: see Elevator).
	elevator = Elevator.new()
	elevator.name = "Elevator"
	elevator.position = Vector3(ELEVATOR_X, 0.0, -HALF_W)
	add_child(elevator)
	_add_anchor(&"lift_doors", ["elevator"], elevator)

	# Lift floor indicator: normally "0"; anomaly changes it to "13".
	var ind := _sign("LiftIndicator", Vector3(ELEVATOR_X, 2.5, -HALF_W + 0.11), 0.0, Vector2(0.34, 0.16),
		&"plastic_dark", "0", 90, Color(1.0, 0.7, 0.2), false)
	_add_anchor(&"sign_lift", ["floor_sign"], ind, {"anomaly_text_key": "ANOMALY_INDICATOR_13"})

	# Wall sign between apartments 4 and 6.
	var sign_node := _sign("FloorSign", Vector3(11.75, 1.95, -HALF_W + 0.11), 0.0, Vector2(0.9, 0.36),
		&"sign_board", tr("SIGN_GROUND_FLOOR"), 52, Color(0.88, 0.9, 0.82), true)
	_add_anchor(&"sign_wall", ["floor_sign"], sign_node)

	# Fire extinguisher, notice board, mailbox row.
	Blockout.box(_props, "ExtinguisherMount", Vector3(7.2, 1.0, -HALF_W + 0.07), Vector3(0.1, 0.3, 0.05), &"trim", C, false)
	var extinguisher := Blockout.box(_props, "Extinguisher", Vector3(7.2, 0.95, -HALF_W + 0.17), Vector3(0.13, 0.42, 0.13), &"extinguisher", C)
	_add_anchor(&"extinguisher", ["wall_prop"], extinguisher)
	var board := Blockout.box(_props, "NoticeBoard", Vector3(22.0, 1.6, HALF_W - 0.14), Vector3(1.2, 0.8, 0.04), &"wood", C, false)
	Blockout.box(board, "Paper1", Vector3(-0.3, 0.05, -0.03), Vector3(0.3, 0.4, 0.01), &"paper", C, false)
	Blockout.box(board, "Paper2", Vector3(0.2, -0.05, -0.03), Vector3(0.4, 0.3, 0.01), &"paper", C, false)
	var nl := Label3D.new()
	nl.text = tr("SIGN_NOTICE")
	nl.font_size = 22
	nl.pixel_size = 0.0022
	nl.layers = C
	nl.shaded = true
	nl.rotation_degrees.y = 180
	nl.position = Vector3(0.2, -0.05, -0.04)
	nl.modulate = Color(0.1, 0.1, 0.1)
	board.add_child(nl)
	# V0.3 anchors: spots on the floor (anomaly props are spawned there) and a wall clock.
	for spot in [[&"shoes_a", Vector3(5.0, 0.0, -0.95)], [&"shoes_b", Vector3(13.5, 0.0, 0.95)], [&"shoes_c", Vector3(18.0, 0.0, 0.95)]]:
		var n := Node3D.new()
		n.name = "Spot_%s" % spot[0]
		n.position = spot[1]
		_props.add_child(n)
		_add_anchor(spot[0], ["floor_spot"], n)
	for spot in [[&"figure_a", Vector3(16.5, 0.0, 0.0)], [&"figure_b", Vector3(21.0, 0.0, 0.0)]]:
		var n := Node3D.new()
		n.name = "Spot_%s" % spot[0]
		n.position = spot[1]
		n.rotation.y = PI * 0.5
		_props.add_child(n)
		_add_anchor(spot[0], ["figure_spot"], n)
	var clock := WallClock.new()
	clock.name = "WallClock"
	clock.position = Vector3(11.2, 2.3, HALF_W - 0.14)   # wall inner face is at HALF_W - WT/2
	_props.add_child(clock)
	Blockout.box(clock, "Board", Vector3.ZERO, Vector3(0.7, 0.26, 0.05), &"plastic_dark", C, true, Layers.INTERACTABLE)
	var cl := Label3D.new()
	cl.name = "Text"
	cl.font_size = 64
	cl.pixel_size = 0.0014
	cl.shaded = false
	cl.layers = C
	cl.modulate = Color(1.0, 0.25, 0.15)
	cl.rotation_degrees.y = 180
	cl.position = Vector3(0, 0, -0.03)
	clock.add_child(cl)
	_add_anchor(&"wall_clock", ["clock"], clock)
	Blockout.box(_props, "Mailboxes", Vector3(25.55, 1.3, 0.0), Vector3(0.12, 0.8, 1.6), &"metal", C)
	Blockout.box(_props, "Skirting_N", Vector3(CORRIDOR_LEN * 0.5, 0.06, -HALF_W + 0.04), Vector3(CORRIDOR_LEN - 0.4, 0.12, 0.03), &"trim", C, false)
	Blockout.box(_props, "Skirting_S", Vector3(CORRIDOR_LEN * 0.5, 0.06, HALF_W - 0.04), Vector3(CORRIDOR_LEN - 0.4, 0.12, 0.03), &"trim", C, false)


## Wall sign: board with collider on the INTERACTABLE layer (so it can be reported)
## plus a text label. `yaw` 0 faces +Z (towards the corridor from the north wall).
func _sign(node_name: String, pos: Vector3, yaw: float, size: Vector2, board_mat: StringName,
		text: String, font_px: int, color: Color, lit_by_lights: bool) -> Node3D:
	var root := Node3D.new()
	root.name = node_name
	root.position = pos
	root.rotation.y = yaw
	_props.add_child(root)
	Blockout.box(root, "Board", Vector3.ZERO, Vector3(size.x, size.y, 0.04), board_mat, C, true, Layers.INTERACTABLE)
	var l := Label3D.new()
	l.name = "Text"
	l.text = text
	l.font_size = font_px
	l.pixel_size = 0.0028 if lit_by_lights else 0.0014
	l.shaded = lit_by_lights
	l.layers = C
	l.modulate = color
	l.outline_size = 3
	l.position = Vector3(0, 0, 0.026)
	root.add_child(l)
	return root


func _add_anchor(id: StringName, tags: Array, target: Node, data: Dictionary = {}) -> void:
	var a := AnomalyAnchor.new()
	a.name = "Anchor_%s" % id
	a.anchor_id = id
	a.tags = PackedStringArray(tags)
	a.target = target
	a.data = data
	_anchor_root.add_child(a)
	anchors.append(a)


# ----------------------------------------------------------------- lights & audio

func _build_lights() -> void:
	for i in 5:
		var f := FluorescentLight.new()
		f.name = "CorridorLight%d" % i
		f.zone = &"corridor"
		f.light_mask = C
		f.position = Vector3(3.0 + 5.0 * i, H - 0.04, 0)
		f.flicker = (i == 2)
		f.shadow_tier = 2
		f.reportable = true
		_lights.add_child(f)
		_add_anchor(StringName("light_%d" % i), ["ceiling_light"], f)
	var sec := FluorescentLight.new()
	sec.name = "SecurityLight"
	sec.zone = &"security"
	sec.light_mask = S
	sec.energy = 0.85
	sec.light_range = 6.0
	sec.position = Vector3(3.7, H - 0.04, 3.3)
	sec.shadow_tier = 1
	_lights.add_child(sec)
	var el := FluorescentLight.new()
	el.name = "ElectricalBulb"
	el.zone = &"electrical"
	el.light_mask = E
	el.energy = 0.75
	el.light_range = 5.0
	el.color = Color(1.0, 0.85, 0.6)
	el.housing_size = Vector3(0.18, 0.08, 0.18)
	el.flicker = true
	el.position = Vector3(ELECTRICAL_X, H - 0.05, -3.4)
	el.shadow_tier = 2
	_lights.add_child(el)


func _build_audio() -> void:
	if CrashGuard.disabled("audio3d"):
		return
	var motor := AudioManager.make_loop_3d(&"elevator_motor", -10.0, 18.0)
	motor.name = "LiftMotor"
	motor.position = Vector3(ELEVATOR_X, 2.0, -3.5)
	add_child(motor)
