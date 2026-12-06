extends Node
## Developer tool: measures whether corridor light leaks into closed rooms
## (light zones via light_cull_mask) under the renderer this is run with.
##   xvfb-run -a godot --rendering-method <forward_plus|mobile|gl_compatibility> \
##       --path . res://tools/light_zone_probe.tscn
## Prints mean luminance (0..1) of a view inside a room whose own light is off,
## with only the corridor lights on. ~0.0x = no leak, clearly higher = leak.


func _ready() -> void:
	SettingsManager.config_path = "user://probe_settings.cfg"
	SettingsManager.set_value("graphics/preset", 2, false)
	GameManager.reset_session(1, 1)
	var game := (load("res://src/game/game_root.tscn") as PackedScene).instantiate() as GameRoot
	game.capture_mouse = false
	game.anomaly_options = {"count": 0}
	add_child(game)
	await get_tree().process_frame
	var p := game.player
	Events.power_changed.emit(&"security", false)
	Events.power_changed.emit(&"electrical", false)
	p.set_flashlight(false)
	var results := {}
	# security room: stand at the corridor-side wall looking at it (shared wall z=1.3)
	results["security_room_wall_facing_corridor"] = await _measure(p, Vector3(3.2, 0.05, 3.0), 180.0)
	results["security_room_far_wall"] = await _measure(p, Vector3(3.2, 0.05, 2.0), 0.0)
	# electrical room (door closed): look at the wall shared with the corridor
	results["electrical_room_wall_facing_corridor"] = await _measure(p, Vector3(18.0, 0.05, -4.4), 180.0)
	# control: corridor itself (lit) for scale
	results["control_corridor_lit"] = await _measure(p, Vector3(11.0, 0.05, 0.0), -90.0)
	print("PROBE renderer=%s method=%s" % [RenderingServer.get_video_adapter_name(),
		RenderingServer.get_current_rendering_method()])
	for k in results:
		print("PROBE %-42s mean_luma=%.4f" % [k, results[k]])
	get_tree().quit()


func _measure(p: PlayerController, pos: Vector3, yaw_deg: float) -> float:
	p.global_position = pos
	p.rotation.y = deg_to_rad(yaw_deg)
	p.pitch = 0.0
	p.head.rotation.x = 0.0
	p.velocity = Vector3.ZERO
	for i in 10:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.resize(160, 90)
	var sum := 0.0
	for y in 90:
		for x in 160:
			var c := img.get_pixel(x, y)
			sum += c.get_luminance()
	return sum / (160.0 * 90.0)
