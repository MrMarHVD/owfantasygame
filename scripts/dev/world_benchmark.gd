extends Node
## Measure the real World and Vegetation updates on the same meadow-to-grove
## route. With no player, World uses the camera for content and collision too.
## Headless: 60 fixed samples per simulated second, no renderer measurements.
## Windowed: real time, uncapped, GPU / CPU render times and work counters.

const IDLE_TICKS := 600
const DELTA := 1.0 / 60.0

var _world := preload("res://scenes/world/world.tscn").instantiate()
var _vegetation := preload("res://scenes/world/vegetation.tscn").instantiate()
var _camera := Camera3D.new()
var _headless := DisplayServer.get_name() == "headless"
var _duration := 20.0
var _speed := 8.0
var _startup := 0
var _elapsed := 0.0
var _started := false
var _ticks: Array[float] = []
var _frames: Array[float] = []
var _gpu: Array[float] = []
var _cpu: Array[float] = []
var _calls: Array[float] = []
var _primitives: Array[float] = []


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--seconds="):
			_duration = maxf(1.0, argument.get_slice("=", 1).to_float())
		elif argument.begins_with("--speed="):
			_speed = argument.get_slice("=", 1).to_float()
	if not _headless:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
		print("window=", DisplayServer.window_get_size(), " viewport=", get_viewport().size,
			" scale_3d=", get_viewport().scaling_3d_scale)
	_startup = Time.get_ticks_usec()
	_camera.far = 2000.0
	_camera.fov = 70.0
	add_child(_camera)
	_camera.make_current()
	_move_camera()
	add_child(_world)
	_vegetation.world_path = NodePath("../World")
	add_child(_vegetation)
	_world.set_process(false)
	_vegetation.set_process(false)


func _move_camera() -> void:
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
		and distant._tiles.size() == 49 and distant._task == -1


func _process(delta: float) -> void:
	if not _started:
		_ticks.append(_tick())
		if not _settled():
			return
		print("startup_ms=", (Time.get_ticks_usec() - _startup) / 1000.0,
			" memory_MiB=", OS.get_static_memory_usage() / 1048576.0)
		_report("startup_tick_us", _ticks)
		_ticks.clear()
		if _headless:
			_measure_plants()
			for i in IDLE_TICKS:
				_ticks.append(_tick())
			_report("idle_tick_us", _ticks)
			_ticks.clear()
		_started = true
		return

	_elapsed += DELTA if _headless else delta
	_move_camera()
	_ticks.append(_tick())
	if _headless:
		if _ticks.size() == 480:
			_measure_plants()
	else:
		var rid := get_viewport().get_viewport_rid()
		_frames.append(delta * 1000.0)
		_gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		_cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
		_calls.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		_primitives.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	if _elapsed + 0.000001 < _duration:
		return
	_report("moving_tick_us", _ticks)
	if _headless:
		_measure_plants()
	else:
		_report("frame_ms", _frames)
		_report("render_gpu_ms", _gpu)
		_report("render_cpu_ms", _cpu)
		_report("draw_calls", _calls)
		_report("primitives", _primitives)
	get_tree().quit()


func _report(label: String, samples: Array[float]) -> void:
	samples.sort()
	var n := samples.size()
	print("%s n=%d mean=%.2f p50=%.2f p95=%.2f p99=%.2f max=%.2f" % [
		label, n, samples.reduce(func(a: float, b: float) -> float: return a + b) / n,
		samples[ceili(n * 0.5) - 1], samples[ceili(n * 0.95) - 1], samples[ceili(n * 0.99) - 1], samples.back()])


## Reconstruct Godot's distance test from the buffer. The headless backend
## has no MultiMesh AABB or draw counters. Counts precede frustum and shadows.
func _measure_plants() -> void:
	var batches := 0
	var triangles := 0
	var contributing := 0
	for chunk: Node3D in _world._chunk_roots.values():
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
			for i in range(0, buffer.size(), 12):
				var t := Transform3D(Vector3(buffer[i], buffer[i+4], buffer[i+8]),
					Vector3(buffer[i+1], buffer[i+5], buffer[i+9]),
					Vector3(buffer[i+2], buffer[i+6], buffer[i+10]),
					Vector3(buffer[i+3], buffer[i+7], buffer[i+11]))
				var box := t * mesh.get_aabb()
				bounds = box if i == 0 else bounds.merge(box)
				var d := _camera.position.distance_to(node.global_position + t.origin)
				if i < count * 12 and d > fade.x and d < fade.w:
					live += cost
			var distance := _camera.position.distance_to(node.global_position + bounds.get_center())
			if distance < node.visibility_range_begin or distance > node.visibility_range_end:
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
	for tile: MultiMeshInstance3D in grass._tiles.values():
		var mm := tile.multimesh
		var cost := (mm.mesh as ArrayMesh).surface_get_array_index_len(0) / 3
		var buffer := mm.buffer
		submitted += mm.visible_instance_count * cost
		for i in range(0, mm.visible_instance_count * 16, 16):
			var root := tile.position + Vector3(buffer[i+3], 0, buffer[i+11])
			var distance := Vector2(root.x - _camera.position.x, root.z - _camera.position.z).length()
			var fade_end := grass.radius - 2.0
			var t := clampf((distance - grass.density_falloff_start) / (fade_end - grass.density_falloff_start), 0.0, 1.0)
			if distance < fade_end and buffer[i+14] < lerpf(1.0, grass.far_density_fraction, sqrt(t)):
				live_clumps += cost
	print("grass triangles=", submitted, " in nonzero clumps=", live_clumps)
