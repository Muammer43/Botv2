extends TestCase
## Budget and leak checks. These do NOT measure FPS: headless runs use a dummy
## renderer, so GPU cost is unknown. They guard what can be measured in CI:
## node/light counts, idle processing callbacks and object/memory growth.

const MAX_NODES := 1800
const MAX_LIGHTS := 12
const MAX_PROCESSING_NODES := 6


func _count(root: Node, pred: Callable) -> int:
	var n := 0
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if pred.call(node):
			n += 1
		stack.append_array(node.get_children())
	return n


func _new_game() -> GameRoot:
	var g := TestHelpers.GAME_SCENE.instantiate() as GameRoot
	g.capture_mouse = false
	add_child(g)
	return g


func test_scene_budget() -> void:
	var g := _new_game()
	await wait_frames(5)
	var nodes := _count(g, func(_n: Node) -> bool: return true)
	var meshes := _count(g, func(n: Node) -> bool: return n is MeshInstance3D)
	var lights := _count(g, func(n: Node) -> bool: return n is Light3D)
	var bodies := _count(g, func(n: Node) -> bool: return n is CollisionObject3D)
	var shadow_lights := _count(g, func(n: Node) -> bool: return n is Light3D and n.shadow_enabled and n.visible)
	print("    [metrics] nodes=%d meshes=%d lights=%d collision_objects=%d shadow_casting_lights=%d (default preset)" % [nodes, meshes, lights, bodies, shadow_lights])
	assert_true(nodes < MAX_NODES, "node budget exceeded: %d" % nodes)
	assert_true(lights <= MAX_LIGHTS, "too many lights: %d" % lights)
	assert_true(shadow_lights <= 3, "too many shadow-casting lights at the default preset: %d" % shadow_lights)
	g.queue_free()
	await wait_frames(2)


func test_no_unnecessary_per_frame_callbacks() -> void:
	var g := _new_game()
	await wait_frames(5)
	var names: PackedStringArray = []
	var stack: Array[Node] = [get_tree().root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node != self and node.get_script() != null and (node.is_processing() or node.is_physics_processing()):
			names.append(str(node.get_path()))
		stack.append_array(node.get_children())
	print("    [metrics] scripted nodes with per-frame callbacks: %s" % ", ".join(names))
	assert_true(names.size() <= MAX_PROCESSING_NODES, "too many always-on callbacks: %d" % names.size())
	g.queue_free()
	await wait_frames(2)


func test_no_growth_across_scene_reloads() -> void:
	var counts: Array[int] = []
	var mems: Array[float] = []
	for i in 4:
		var g := _new_game()
		await wait_frames(8)
		g.queue_free()
		await wait_frames(8)
		counts.append(int(Performance.get_monitor(Performance.OBJECT_COUNT)))
		mems.append(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0)
	print("    [metrics] object count after reloads: %s, static memory MB: %s" % [str(counts), str(mems.map(func(m: float) -> String: return "%.1f" % m))])
	assert_true(counts[3] - counts[1] < 60, "object count keeps growing across reloads: %s" % str(counts))
	assert_true(mems[3] - mems[1] < 3.0, "static memory keeps growing across reloads: %s" % str(mems))


func test_physics_tick_cost_is_not_runaway() -> void:
	var g := _new_game()
	await wait_frames(30)
	var samples := 0
	var phys := 0.0
	for i in 120:
		await get_tree().physics_frame
		phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
		samples += 1
	print("    [metrics] avg physics-process time %.3f ms/tick (headless; informational, NOT an FPS measurement)" % (phys / samples * 1000.0))
	assert_true(phys / samples < 0.012, "physics tick budget (12 ms) exceeded: %.4f s" % (phys / samples))
	g.queue_free()
	await wait_frames(2)
