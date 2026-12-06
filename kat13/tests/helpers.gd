class_name TestHelpers
extends RefCounted
## Shared builders for tests (tiny worlds, player spawn, input release).

const PLAYER_SCENE := preload("res://src/player/player.tscn")
const GAME_SCENE := preload("res://src/game/game_root.tscn")


static func make_floor(parent: Node, size: Vector2 = Vector2(60, 60)) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(size.x, 0.2, size.y)
	cs.shape = shape
	body.add_child(cs)
	body.position = Vector3(0, -0.1, 0)
	parent.add_child(body)
	return body


static func make_box(parent: Node, center: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD | Layers.INTERACTABLE
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	body.position = center
	parent.add_child(body)
	return body


static func spawn_player(parent: Node, pos: Vector3 = Vector3(0, 0.05, 0), yaw_deg: float = 0.0) -> PlayerController:
	var p := PLAYER_SCENE.instantiate() as PlayerController
	parent.add_child(p)
	p.global_position = pos
	p.rotation.y = deg_to_rad(yaw_deg)
	return p


static func release_inputs() -> void:
	for a in InputDefaults.ALL_ACTIONS:
		Input.action_release(a)


## Aim the player's camera at a world point.
static func look_at_point(p: PlayerController, point: Vector3) -> void:
	var eye := p.get_eye_position()
	var d := point - eye
	p.rotation.y = atan2(-d.x, -d.z)
	p.pitch = clampf(atan2(d.y, Vector2(d.x, d.z).length()), deg_to_rad(-80), deg_to_rad(80))
	p.head.rotation.x = p.pitch
