extends Node
## Measure the real World and Vegetation updates on the same meadow-to-grove
## route. With no player, World uses the camera for content and collision too.
## Headless: 60 fixed samples per simulated second. Measure the two callbacks
## and complete moving iterations separately. No renderer measurements.
## Add -- --forest to track +Z from the preview glade under the canopy.
## Windowed: real time, uncapped, GPU / CPU render times and work counters.

const IDLE_TICKS := 600
const DELTA := 1.0 / 60.0

var _world := preload("res://scenes/world/world.tscn").instantiate()
var _vegetation := preload("res://scenes/world/vegetation.tscn").instantiate()
var _camera := Camera3D.new()
var _headless := DisplayServer.get_name() == "headless"
var _forest := false
var _hold := false
var _idle_time := 0.0
var _duration := 20.0
var _speed := 8.0
var _startup := 0
var _elapsed := 0.0
var _started := false
var _ticks: Array[float] = []
var _loop_start := -1
var _loops: Array[float] = []
var _frames: Array[float] = []
var _gpu: Array[float] = []
var _cpu: Array[float] = []
var _calls: Array[float] = []
var _primitives: Array[float] = []


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument == "--forest":
			_forest = true
		elif argument.begins_with("--seconds="):
			_duration = maxf(1.0, argument.get_slice("=", 1).to_float())
		elif argument.begins_with("--speed="):
			_speed = argument.get_slice("=", 1).to_float()
	if not _headless:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	_startup = Time.get_ticks_usec()
	_camera.far = 2000.0
	_camera.fov = 65.0 if _forest else 70.0
	add_child(_camera)
	_camera.make_current()
	_move_camera()
	add_child(_world)
	if not _headless:
		print("window=", DisplayServer.window_get_size(), " viewport=", get_viewport().size,
			" scale_3d=", get_viewport().scaling_3d_scale)
	_vegetation.world_path = NodePath("../World")
	add_child(_vegetation)
	_world.set_process(false)
	_vegetation.set_process(false)


func _move_camera() -> void:
	if _forest:
		# Use the preview's shoulder offset and pitch. Follow a fixed rail so
		# neither tree collision nor input timing changes the comparison.
		var at := preload("res://scripts/dev/forest.gd").SPAWN + Vector2.DOWN * (_elapsed * _speed)
		_camera.rotation = Vector3(deg_to_rad(-9.0), PI, 0)
		_camera.position = Vector3(at.x, WorldGen.get_height(at.x, at.y) + 1.62, at.y) \
				+ _camera.basis * Vector3(0.45, 0, 3.4)
		return
	var x := _elapsed * _speed
	var z := x * 0.6
	var ground := WorldGen.get_height(x, z)
	_camera.position = Vector3(x, ground + 1.8, z)
	_camera.look_at(Vector3(x + 30.0, ground + 1.0, z + 18.0))


func _tick() -> float:
	var start := Time.get_ticks_usec()
	_world._process(DELTA)
	_vegetation._process(DELTA)
	return float(Time.get_ticks_usec() - start)


func _settled() -> bool:
	var terrain: TerrainStreamer = _world.get_node("Terrain")
	var grass: GrassField = _world.get_node("Grass")
	var distant: DistantTrees = _vegetation._distant
	return terrain._ready_nodes.size() == terrain._desired.size() and terrain._building.is_empty() \
		and grass._building.is_empty() and _vegetation._chunks.is_empty() \
		and distant.is_settled() and _vegetation._shrubs.is_settled() and grass._tiles_current


func _process(delta: float) -> void:
	# Close a movement sample on the following frame, after the
	# children and physics ran, before any checkpoint diagnostics or holds.
	if _loop_start >= 0:
		if _headless:
			_loops.append(float(Time.get_ticks_usec() - _loop_start))
		else:
			_sample_render()
			if _hold:
				_report_render("moving_")
		_loop_start = -1
		if not _forest:
			var done := _elapsed + 0.000001 >= _duration
			if _headless and (_ticks.size() == 480 or done):
				_measure_plants()
			if done:
				_finish()
				return

	if not _started:
		_ticks.append(_tick())
		if not _settled():
			return
		print("startup_ms=", (Time.get_ticks_usec() - _startup) / 1000.0,
			" memory_MiB=", OS.get_static_memory_usage() / 1048576.0)
		_report("startup_tick_us", _ticks)
		_ticks.clear()
		_started = true
		if _forest:
			_hold = true
		elif _headless:
			_measure_idle()
		return

	if _hold:
		_hold_camera(delta)
		return

	_loop_start = Time.get_ticks_usec()
	var previous := _elapsed
	_elapsed += DELTA if _headless else delta
	_move_camera()
	_ticks.append(_tick())
	var checkpoint := previous + 0.000001 < 8.0 and _elapsed + 0.000001 >= 8.0
	if _forest and (_elapsed + 0.000001 >= _duration or checkpoint):
		_hold = true


## Settle the stream at each forest checkpoint. Otherwise movement at
## fixed FPS outruns worker jobs by a hardware-dependent amount.
func _hold_camera(delta: float) -> void:
	_tick()
	if not _settled():
		return
	if _idle_time == 0:
		print("Camera ", _camera.position, " canopy ", WorldGen.get_canopy(_camera.position.x, _camera.position.z))
	if _headless:
		_measure_idle()
	else:
		_idle_time += delta
		# Discard the first few frames of pipeline and culling latency.
		if _idle_time > 0.5:
			_sample_render()
		if _idle_time < 3.0:
			return
		_report_render("idle_")
		_idle_time = 0.0
	_hold = false
	if _elapsed + 0.000001 >= _duration:
		_finish()


func _measure_idle() -> void:
	_measure_plants()
	var idle: Array[float] = []
	for i in IDLE_TICKS:
		idle.append(_tick())
	_report("idle_tick_us", idle)


func _finish() -> void:
	_report("moving_tick_us", _ticks)
	if _headless:
		_report("moving_headless_loop_us", _loops)
	elif not _forest:
		_report_render("")
	get_tree().quit()


func _sample_render() -> void:
	var rid := get_viewport().get_viewport_rid()
	_frames.append(get_process_delta_time() * 1000.0)
	_gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	_cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
	_calls.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	_primitives.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))


func _report_render(prefix: String) -> void:
	_report(prefix + "frame_ms", _frames)
	_report(prefix + "render_gpu_ms", _gpu)
	_report(prefix + "render_cpu_ms", _cpu)
	_report(prefix + "draw_calls", _calls)
	_report(prefix + "primitives", _primitives)
	for samples in [_frames, _gpu, _cpu, _calls, _primitives]:
		samples.clear()


func _report(label: String, samples: Array[float]) -> void:
	samples.sort()
	var n := samples.size()
	print("%s n=%d mean=%.2f p50=%.2f p95=%.2f p99=%.2f max=%.2f" % [
		label, n, samples.reduce(func(a: float, b: float) -> float: return a + b) / n,
		samples[ceili(n * 0.5) - 1], samples[ceili(n * 0.95) - 1], samples[ceili(n * 0.99) - 1], samples.back()])


## Reconstruct Godot's distance test from the buffer. The headless backend
## has no MultiMesh AABB or draw counters. Counts precede frustum and shadows.
func _measure_plants() -> void:
	if _forest:
		_forest_cost()
		return
	var batches := 0
	var triangles := 0
	var contributing := 0
	for chunk: Node3D in _world._chunk_roots.values() + _vegetation._shrubs._tiles.values():
		for node in chunk.get_children():
			if not node is MultiMeshInstance3D:
				continue
			var fade: Variant = node.get_instance_shader_parameter("lod_fade_range")
			if fade == null:
				continue
			var batch: MultiMesh = node.multimesh
			var buffer := batch.buffer
			var mesh := batch.mesh as ArrayMesh
			var cost := 0
			for i in mesh.get_surface_count():
				cost += mesh.surface_get_array_index_len(i) / 3
			var bounds := AABB()
			var live := 0
			var count := batch.visible_instance_count if batch.visible_instance_count >= 0 else batch.instance_count
			if count == 0:
				continue
			for i in range(0, buffer.size(), 12):
				var t := _transform_at(buffer, i)
				var box := t * mesh.get_aabb()
				bounds = box if i == 0 else bounds.merge(box)
				var d := _camera.position.distance_to(node.global_position + t.origin)
				if i < count * 12 and d > fade.x and d < fade.w:
					live += cost
			var distance := _camera.position.distance_to(node.global_position + bounds.get_center())
			if distance < node.visibility_range_begin or (node.visibility_range_end > 0 and distance > node.visibility_range_end):
				assert(live == 0, "Culled a contributing plant")
				continue
			batches += 1
			triangles += cost * count
			contributing += live
	print("trees+bushes x=", _camera.position.x, " batches=", batches,
		" triangles=", triangles, " contributing=", contributing)
	var grass: GrassField = _world.get_node("Grass")
	var submitted := 0
	var live_clumps := 0
	# Tiles at the edge of the woods can contain a second layer of sedges.
	for tile: MultiMeshInstance3D in grass.find_children("*", "MultiMeshInstance3D", true, false):
		var mm := tile.multimesh
		var cost := (mm.mesh as ArrayMesh).surface_get_array_index_len(0) / 3
		var buffer := mm.buffer
		submitted += mm.visible_instance_count * cost
		for i in range(0, mm.visible_instance_count * 16, 16):
			var root := tile.global_position + Vector3(buffer[i+3], 0, buffer[i+11])
			var distance := Vector2(root.x - _camera.position.x, root.z - _camera.position.z).length()
			if buffer[i+14] < grass.density_at(distance):
				live_clumps += cost
	print("grass triangles=", submitted, " in nonzero clumps=", live_clumps)


## Whole-batch geometry before frustum culling or shader discard. Shadow
## casters are counted once, independent of how many cascades they touch.
func _forest_cost() -> void:
	var layers := {}
	var library: VegetationLibrary = _vegetation._library
	var meshes := {}
	for group: String in ["trees", "bushes"]:
		for variant: Dictionary in library.get(group).values():
			for key in variant:
				if variant[key] is Mesh:
					meshes[variant[key]] = group + "_" + key
	for name: String in library.forest_plants:
		meshes[library.forest_plants[name]] = name
	for mesh: Mesh in library.flowers.values():
		meshes[mesh] = "flowers"
	for chunk: Node3D in _world._chunk_roots.values() + _vegetation._shrubs._tiles.values():
		for node in chunk.find_children("*", "MultiMeshInstance3D", true, false):
			var layer: String = meshes.get(node.multimesh.mesh, "rocks")
			_count_batch(node, layers, layer)
	var grass: GrassField = _world.get_node("Grass")
	for tile in grass.find_children("*", "MultiMeshInstance3D", true, false):
		_count_batch(tile, layers, "grass")
	for tile in _vegetation._distant._tiles.values():
		_count_batch(tile, layers, "billboards")
	# Imported rock meshes and flower clumps may use renderer-selected
	# index LODs. Keep their full-resolution bounds out of the main sum.
	print("Vegetation budgets before frustum and cascades. Excludes rocks and flowers from total.")
	layers.sort()
	for layer in layers:
		var budget: Vector4i = layers[layer]
		print("%s surfaces=%d instances=%d triangles=%d shadow_triangles=%d" % [layer, budget.x, budget.y, budget.z, budget.w])


func _count_batch(node: MultiMeshInstance3D, layers: Dictionary, layer: String) -> void:
	var batch := node.multimesh
	var count := batch.visible_instance_count if batch.visible_instance_count >= 0 else batch.instance_count
	if count <= 0 or not node.is_visible_in_tree() or node.is_queued_for_deletion():
		return
	var mesh := batch.mesh
	var cost := 2  # Billboard quad
	if mesh is ArrayMesh:
		cost = 0
		for i in mesh.get_surface_count():
			var n: int = mesh.surface_get_array_index_len(i)
			cost += (n if n else mesh.surface_get_array_len(i)) / 3
	if node.visibility_range_end > 0.0 or node.visibility_range_begin > 0.0:
		var buffer := batch.buffer
		var bounds := AABB()
		for i in range(0, buffer.size(), buffer.size() / batch.instance_count):
			var box := _transform_at(buffer, i) * mesh.get_aabb()
			bounds = box if i == 0 else bounds.merge(box)
		var d := _camera.position.distance_to(node.to_global(bounds.get_center()))
		if d < node.visibility_range_begin or (node.visibility_range_end > 0 and d > node.visibility_range_end):
			return
	var shadow := 0 if node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF else count * cost
	var triangles := count * cost
	if node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
		layer = "shadow_proxy"
		triangles = 0
	var value := Vector4i(mesh.get_surface_count(), count, triangles, shadow)
	layers[layer] = layers.get(layer, Vector4i.ZERO) + value
	if layer != "rocks" and layer != "flowers":
		layers["total"] = layers.get("total", Vector4i.ZERO) + value


func _transform_at(buffer: PackedFloat32Array, i: int) -> Transform3D:
	return Transform3D(Vector3(buffer[i], buffer[i+4], buffer[i+8]),
		Vector3(buffer[i+1], buffer[i+5], buffer[i+9]),
		Vector3(buffer[i+2], buffer[i+6], buffer[i+10]),
		Vector3(buffer[i+3], buffer[i+7], buffer[i+11]))
