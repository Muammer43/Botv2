class_name FluorescentLight
extends Node3D
## Ceiling fixture: emissive housing + omni light (+ optional hum and flicker).
## Reacts to Events.power_changed for its zone. Flicker is timer driven (no
## per-frame work) and is replaced by a steady dim light when the
## "reduce flashing" accessibility option is on.

@export var zone: StringName = &"corridor"
@export var light_mask := Blockout.ZONE_CORRIDOR
@export var energy := 1.1
@export var light_range := 6.5
@export var color := Color(0.85, 1.0, 0.92)
@export var flicker := false
@export var hum := true
@export var shadow_tier := 2          # 0 = never, 1/2 = see SettingsManager.apply_shadow_quality
@export var housing_size := Vector3(1.2, 0.06, 0.18)
@export var reportable := false       # adds a small collider so an anomaly on this light can be reported

var powered := true
var blackout := false                 # anomaly: this fixture is dead even though the zone has power
var _light: OmniLight3D
var _housing: MeshInstance3D
var _housing_mat: StandardMaterial3D
var _hum_player: AudioStreamPlayer3D
var _timer: Timer
var _tween: Tween


func _ready() -> void:
	_housing_mat = Blockout.material(&"emissive_white").duplicate() as StandardMaterial3D
	_housing = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = housing_size
	_housing.mesh = bm
	_housing.material_override = _housing_mat
	_housing.layers = light_mask
	add_child(_housing)

	if not CrashGuard.disabled("lights"):
		_light = OmniLight3D.new()
		_light.light_color = color
		_light.light_energy = energy
		_light.omni_range = light_range
		_light.omni_attenuation = 1.3
		_light.omni_shadow_mode = OmniLight3D.SHADOW_CUBE
		_light.light_cull_mask = light_mask
		_light.position = Vector3(0, -0.25, 0)
		add_child(_light)
	if _light != null and shadow_tier > 0:
		_light.add_to_group("shadow_tier_%d" % shadow_tier)
		_light.shadow_enabled = SettingsManager.shadows_enabled_for_tier(shadow_tier)

	if reportable:
		var body := StaticBody3D.new()
		body.name = "ReportBody"
		body.collision_layer = Layers.WORLD
		body.collision_mask = 0
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = housing_size + Vector3(0.0, 0.04, 0.0)
		cs.shape = shape
		body.add_child(cs)
		add_child(body)

	if hum and not CrashGuard.disabled("audio3d"):
		_hum_player = AudioManager.make_loop_3d(&"fluorescent_hum", -22.0, 9.0)
		_hum_player.position = Vector3(0, -0.2, 0)
		_hum_player.autoplay = false
		add_child(_hum_player)
		_hum_player.play(randf() * 3.0)

	_timer = Timer.new()
	_timer.one_shot = true
	_timer.timeout.connect(_on_flicker_timer)
	add_child(_timer)

	Events.power_changed.connect(_on_power_changed)
	Events.settings_changed.connect(_on_settings_changed)
	_apply_state()
	_schedule_flicker()


func set_powered(on: bool) -> void:
	powered = on
	_apply_state()
	_schedule_flicker()


func set_blackout(on: bool) -> void:
	blackout = on
	_apply_state()
	_schedule_flicker()


func is_lit() -> bool:
	return powered and not blackout


func _on_power_changed(changed_zone: StringName, on: bool) -> void:
	if changed_zone == zone:
		set_powered(on)


func _on_settings_changed(key: String) -> void:
	if key == "accessibility/reduce_flashing":
		_apply_state()
		_schedule_flicker()


func _steady_energy() -> float:
	# Reduced-flashing mode: a flickering fixture stays on at a constant, slightly dim level.
	return energy * 0.75 if (flicker and _reduce_flashing()) else energy


func _reduce_flashing() -> bool:
	return bool(SettingsManager.get_value("accessibility/reduce_flashing"))


func _apply_state() -> void:
	if _tween:
		_tween.kill()
	_set_level(1.0 if is_lit() else 0.0)
	if _hum_player:
		_hum_player.stream_paused = not is_lit()


## level 0..1 scales light + emissive housing.
func _set_level(level: float) -> void:
	if _light == null:
		return
	_light.light_energy = _steady_energy() * level
	_light.visible = level > 0.01
	_housing_mat.emission_energy_multiplier = 1.5 * level
	_housing_mat.albedo_color = Color(0.9, 0.95, 0.9).lerp(Color(0.12, 0.12, 0.12), 1.0 - level)


func _schedule_flicker() -> void:
	if _timer == null:
		return
	_timer.stop()
	if flicker and is_lit() and not _reduce_flashing():
		_timer.start(randf_range(0.8, 4.5))


func _on_flicker_timer() -> void:
	if not (flicker and is_lit()) or _reduce_flashing():
		return
	if _tween:
		_tween.kill()
	_tween = create_tween()
	var flashes := randi_range(2, 5)
	for i in flashes:
		_tween.tween_callback(_set_level.bind(randf_range(0.0, 0.35)))
		_tween.tween_interval(randf_range(0.03, 0.09))
		_tween.tween_callback(_set_level.bind(1.0))
		_tween.tween_interval(randf_range(0.04, 0.12))
	_tween.finished.connect(_schedule_flicker)
