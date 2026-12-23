extends SceneTree
## Benchmark a playable biome with the HUD, physics and stream active.
## godot --path . --resolution 1920x1080 --delta-smoothing disable -s res://scripts/dev/alpine_benchmark.gd -- --biome=magic_forest
## Defaults to Alpine. Use --vsync for normal frame pacing, --capture=DIR for
## screenshots, --views=1,3 for selected station numbers, --samples=120 for
## frames per station, and --walk to test movement from the first station.
## Add --explicit to submit every frame explicitly without presenting.
## This keeps the GPU busy even when macOS covers the benchmark window.

const BIOMES := ["alpine", "elderwood", "magic_forest", "frostfall", "highroad", "atlas", "main", "forest", "lake", "sea"]
const WARMUP := 45

var samples := 120
var biome := "alpine"
var actor: CharacterBody3D
var selected := PackedStringArray()
var _scene: Node3D
var _manual := false
var _capture := ""
var _rid: RID
var _last_draw := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("This benchmark requires a rendered viewport.")
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	_manual = args.has("--explicit")
	if _manual:
		RenderingServer.render_loop_enabled = false
	else:
		process_frame.connect(_check_drawing)
	for arg in args:
		if arg.begins_with("--biome="):
			biome = arg.trim_prefix("--biome=")
		if arg.begins_with("--views="):
			selected = arg.trim_prefix("--views=").split(",")
		if arg.begins_with("--samples="):
			samples = int(arg.trim_prefix("--samples="))
		if arg.begins_with("--capture="):
			_capture = arg.trim_prefix("--capture=")
	if biome not in BIOMES or samples < 1:
		push_error("Choose an available biome and a positive sample size.")
		quit(1)
		return
	if not args.has("--vsync"):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_rid = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_rid, true)
	var path := "res://scenes/main.tscn" if biome == "main" else "res://scenes/dev/%s.tscn" % biome
	_scene = load(path).instantiate()
	root.add_child(_scene)
	current_scene = _scene
	# Keep real physics and gameplay updates, but isolate this process from
	# input that could move a preset, switch views or open a menu.
	root.title = "Biome benchmark · automatic camera"
	for action in InputMap.get_actions():
		InputMap.action_erase_events(action)
	_scene.set_process_unhandled_key_input(false)
	actor = _scene.get_node("Player") if _scene.has_node("Player") else _scene.player
	actor.set_process_unhandled_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	print(biome, " on ", RenderingServer.get_video_adapter_name(), " output=", root.size,
			" scale=", root.scaling_3d_scale, " mode=", root.scaling_3d_mode, " vsync=",
			DisplayServer.window_get_vsync_mode(), " explicit_draw=", _manual)
	_last_draw = Time.get_ticks_msec()
	for i in WARMUP:
		await _frame()
	var total := 1
	if biome == "atlas":
		total = _scene.STATIONS.size()
	elif _scene.has_method("_visit"):
		total = _scene.VIEWS.size()
	for view in selected:
		if not view.is_valid_int() or int(view) < 1 or int(view) > total:
			push_error("Invalid station number " + view)
			quit(1)
			return
	for i in total:
		if not selected.is_empty() and str(i + 1) not in selected:
			continue
		if total > 1:
			_scene._visit(i)
		if _scene.has_node("World"):
			await _settle()
		var label := str(i + 1)
		if biome in ["magic_forest", "elderwood", "frostfall", "alpine"]:
			label = _scene.VIEWS[i]
		await _measure(label, samples)
	if biome == "alpine" and selected.is_empty():
		_scene._visit(3)
		await _measure("flight", 360, true)
	if args.has("--walk"):
		if total > 1:
			_scene._visit(0)
		if _scene.has_node("World"):
			await _settle()
		await _measure("walk", 300)
	quit()


func _settle() -> void:
	var world := current_scene.get_node("World")
	var terrain := world.get_node("Terrain") as TerrainStreamer
	var grass := world.get_node("Grass") as GrassField
	var vegetation := current_scene.get_node("Vegetation")
	var distant: DistantTrees = vegetation._distant
	var map := current_scene.get_node("Player/Inventory/Map")
	for i in 120:
		await _frame()
	while world._content_radius_loaded != world.content_radius or terrain._ready_nodes.size() != terrain._desired.size() or not terrain._building.is_empty() \
			or not grass._building.is_empty() or not grass._tiles_current or not world._collision_tasks.is_empty() \
			or map._atlas.has_pending() or not vegetation._chunks.is_empty() \
			or not distant.is_settled() or not vegetation._shrubs.is_settled():
		await _frame()
	for i in 10:
		await _frame()


## Stop if a covered window leaves the game running without drawing.
func _check_drawing() -> void:
	if _last_draw > 0 and Time.get_ticks_msec() - _last_draw > 5000:
		push_error("Rendering suspended. Keep the window visible or use -- --explicit.")
		quit(1)


func _frame() -> void:
	if _manual:
		await process_frame
		RenderingServer.force_draw(false, 1.0 / 60.0)
	else:
		# process_frame continues ticking even when the window is occluded.
		await RenderingServer.frame_post_draw
		_last_draw = Time.get_ticks_msec()


func _measure(label: String, count: int, flight := false) -> void:
	for i in WARMUP:
		await _frame()
	var times := PackedFloat64Array()
	var gpu := PackedFloat64Array()
	var late := 0
	if label == "walk":
		Input.action_press("move_forward")
	var start := Time.get_ticks_usec()
	var previous := start
	var player := actor
	var origin := player.position
	for i in count:
		if flight:
			# Hold the same flight path and camera turn across frame rates.
			var t := float(i + 1) / count
			player.position = origin + Vector3(-32 * t, 7 * sin(PI * t), 62 * t)
			player.rotate_camera(1.65 / count, 0.0)
		await _frame()
		var now := Time.get_ticks_usec()
		var elapsed := now - previous
		previous = now
		times.append(elapsed * .001)
		if elapsed > 20000:
			late += 1
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(_rid))
	if label == "walk":
		Input.action_release("move_forward")
		print("Travelled %.2f m" % origin.distance_to(player.position))
	times.sort()
	gpu.sort()
	print("%s n=%d fps=%.1f p50_ms=%.2f p95_ms=%.2f p99_ms=%.2f over_20ms=%d gpu_p50_ms=%.2f calls=%d primitives=%d" % [
			label, count, count * 1e6 / (previous - start), times[count / 2],
			times[ceili(.95 * count) - 1], times[ceili(.99 * count) - 1], late, gpu[count / 2],
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	if not _capture.is_empty():
		var path := _capture.path_join(label + ".png")
		if root.get_texture().get_image().save_png(path) != OK:
			push_error("Could not save " + path)
			quit(1)
