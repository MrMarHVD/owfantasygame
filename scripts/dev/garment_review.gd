extends Node
## Dev tool: reviews garments on the playable character in scenes/dev/player_test.tscn
## (same sky, sun, SSAO and fog as the controller test) with simulated input.
##
## Motion/still captures (deterministic time, one physics step per frame):
##   perl -e 'alarm 600; exec @ARGV' godot --path . --position -20000,-20000 --fixed-fps 60 \
##       res://scenes/dev/garment_review.tscn -- --shots --out=$PWD/screenshots/player/review
## Performance (real time): average FPS, CPU process/physics and GPU frame time with
## the garments on and with the old default clothing, idle and running:
##   ... res://scenes/dev/garment_review.tscn -- --bench
## Options: --size=WxH (default 960x1080), --only=<shot prefix list> (comma separated),
## --wind=<strength> (GarmentWind.strength; 0 = still air), --unequip=cloak,chest,...,
## --nolod (disable mesh LODs), --nophysics (garment chains stay in their rest pose).

const TEST_SCENE := "res://scenes/dev/player_test.tscn"

## Camera placements relative to the character: [yaw degrees from its front, height, distance, look height].
const VIEWS := {
	"front": [0.0, 1.2, 2.9, 1.05],
	"three": [40.0, 1.25, 2.9, 1.05],
	"side": [90.0, 1.2, 2.9, 1.05],
	"backthree": [145.0, 1.3, 2.9, 1.05],
	"back": [180.0, 1.3, 3.0, 1.05],
	"chest_close": [12.0, 1.42, 0.85, 1.32],
	"belt_close": [-18.0, 1.08, 0.8, 1.0],
	"shoulder_close": [60.0, 1.55, 0.8, 1.42],
	"back_close": [165.0, 1.45, 0.95, 1.3],
	"skirt_close": [30.0, 0.85, 1.1, 0.85],
	"skirt_left": [-30.0, 0.9, 0.9, 0.85],
	"skirt_back": [180.0, 0.9, 1.1, 0.85],
}

var _options := {"out": "/tmp/fw_garment_review", "size": "960x1080"}
var _player: CharacterBody3D
var _model: Node3D
var _camera: Camera3D
var _frame_times: Array[float] = []
var _process_times: Array[float] = []
var _physics_times: Array[float] = []
var _gpu_times: Array[float] = []
var _measuring := false


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		_options[parts[0]] = parts[1] if parts.size() > 1 else "true"
	var size_parts: PackedStringArray = String(_options["size"]).split("x")
	get_window().size = Vector2i(int(size_parts[0]), int(size_parts[1]))
	if _options.has("nolod"):
		get_viewport().mesh_lod_threshold = 0.0
	if _options.has("wind"):
		GarmentWind.strength = float(_options["wind"])
	var test_scene: Node = load(TEST_SCENE).instantiate()
	add_child(test_scene)
	_player = test_scene.get_node("Player")
	_model = _player.get_node("Model")
	_camera = Camera3D.new()
	_camera.fov = 40.0
	_camera.near = 0.03
	add_child(_camera)
	if _options.has("bench"):
		_bench.call_deferred()
	else:
		_shots.call_deferred()
	if _options.has("nophysics"):
		await get_tree().process_frame
		for child in _model.get_node("Skeleton3D").get_children():
			if child is GarmentPhysics or child is GarmentDeflector:
				(child as SkeletonModifier3D).active = false
	if _options.has("unequip"):
		await get_tree().process_frame
		for slot_name in String(_options["unequip"]).split(","):
			_model.call("unequip", PlayerAppearance.Slot[slot_name.to_upper()])


func _process(delta: float) -> void:
	if _measuring:
		_frame_times.append(delta)
		_process_times.append(Performance.get_monitor(Performance.TIME_PROCESS))
		_physics_times.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS))
		_gpu_times.append(RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()))


# ------------------------------------------------------------------ shots

func _wanted(label: String) -> bool:
	if not _options.has("only"):
		return true
	for prefix in String(_options["only"]).split(","):
		if label.begins_with(prefix):
			return true
	return false


func _shots() -> void:
	await _wait(1.0)
	# Idle in the wind: turntable stills and close-ups, then a wind sequence from behind.
	if _wanted("idle"):
		for view in ["front", "three", "side", "backthree", "back"]:
			await _shot("idle_" + view, view)
		for view in ["chest_close", "belt_close", "shoulder_close", "back_close", "skirt_close", "skirt_left", "skirt_back"]:
			await _shot("idle_" + view, view)
		for i in 4:
			await _wait(0.5)
			await _shot("idle_wind_%d" % i, "backthree")

	# Locomotion: hold a gait, then capture a few frames from the side and back three-quarter.
	for gait in ["walk", "run", "sprint", "sneak"]:
		if not _wanted(gait):
			continue
		_set_gait(gait, true)
		Input.action_press("move_forward")
		await _wait(1.6)
		for i in 4:
			await _shot("%s_%d_side" % [gait, i], "side")
			await _wait(0.13)
			await _shot("%s_%d_backthree" % [gait, i], "backthree")
			await _wait(0.13)
		Input.action_release("move_forward")
		_set_gait(gait, false)
		await _wait(1.2)

	# Sudden stop from a sprint.
	if _wanted("stop"):
		Input.action_press("sprint")
		Input.action_press("move_forward")
		await _wait(1.5)
		Input.action_release("move_forward")
		Input.action_release("sprint")
		for i in 6:
			await _shot("stop_%d" % i, "side")
			await _wait(0.12)
		await _wait(1.0)

	# Jump while running.
	if _wanted("jump"):
		Input.action_press("move_forward")
		await _wait(1.2)
		_tap("jump")
		for i in 6:
			await _wait(0.1)
			await _shot("jump_%d" % i, "side")
		Input.action_release("move_forward")
		await _wait(1.2)

	# Sharp 180 degree turn while running.
	if _wanted("turn"):
		Input.action_press("move_forward")
		await _wait(1.2)
		Input.action_release("move_forward")
		Input.action_press("move_back")
		for i in 6:
			await _wait(0.08)
			await _shot("turn_%d" % i, "three", true)
		Input.action_release("move_back")
		await _wait(1.0)

	# Gameplay view through the player's own camera.
	if _wanted("gameplay"):
		_player.get_node("CameraRig/Pitch/Shoulder/SpringArm3D/Camera3D").make_current()
		Input.action_press("move_forward")
		await _wait(1.0)
		await _capture("gameplay_run")
		Input.action_release("move_forward")
		await _wait(1.5)
		await _capture("gameplay_idle")
	get_tree().quit()


func _set_gait(gait: String, pressed: bool) -> void:
	match gait:
		"walk":
			_tap("walk_toggle")
		"sprint":
			if pressed:
				Input.action_press("sprint")
			else:
				Input.action_release("sprint")
		"sneak":
			_tap("sneak")


func _place_camera(view: String, world_fixed := false) -> void:
	var placement: Array = VIEWS[view]
	var yaw: float = 0.0 if world_fixed else _model.global_rotation.y
	yaw += deg_to_rad(placement[0])
	var origin := _player.global_position
	var offset := Vector3(sin(yaw), 0.0, cos(yaw)) * float(placement[2])
	_camera.global_position = origin + offset + Vector3.UP * float(placement[1])
	_camera.look_at(origin + Vector3.UP * float(placement[3]))
	_camera.make_current()


func _shot(label: String, view: String, world_fixed := false) -> void:
	_place_camera(view, world_fixed)
	await _capture(label)


func _capture(label: String) -> void:
	await RenderingServer.frame_post_draw
	var path := "%s_%s.png" % [_options["out"], label]
	get_viewport().get_texture().get_image().save_png(path)
	print("saved ", path, "  player at ", _player.global_position.snapped(Vector3.ONE * 0.01))


# ------------------------------------------------------------------ bench

func _bench() -> void:
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	_player.get_node("CameraRig/Pitch/Shoulder/SpringArm3D/Camera3D").make_current()
	await _wait(1.0)
	var results := {}
	for outfit in ["garments", "previous"]:
		if outfit == "previous":
			_use_previous_outfit()
		await _wait(0.5)
		results[outfit + " idle"] = await _measure(240)
		Input.action_press("move_left")
		_player.call("rotate_camera", 0.4, 0.0)
		await _wait(0.5)
		results[outfit + " running"] = await _measure(240)
		Input.action_release("move_left")
	for label in results:
		print("BENCH %-18s %s" % [label, results[label]])
	get_tree().quit()


## The outfit before this garment pass: the baked linen tunic, no cape.
func _use_previous_outfit() -> void:
	var skeleton: Skeleton3D = _model.get_node("Skeleton3D")
	_model.call("equip", PlayerAppearance.Slot.CHEST, skeleton.get_node("ChestCloth"))
	_model.call("unequip", PlayerAppearance.Slot.CLOAK)


func _measure(frames: int) -> String:
	_frame_times.clear()
	_process_times.clear()
	_physics_times.clear()
	_gpu_times.clear()
	_measuring = true
	for i in frames:
		await get_tree().process_frame
	_measuring = false
	var fps := _frame_times.size() / _sum(_frame_times)
	return "fps %.1f  process %.2f ms  physics %.2f ms  gpu %.2f ms" % [fps,
		_sum(_process_times) / _process_times.size() * 1000.0,
		_sum(_physics_times) / _physics_times.size() * 1000.0,
		_sum(_gpu_times) / _gpu_times.size()]


func _sum(values: Array[float]) -> float:
	var total := 0.0
	for value in values:
		total += value
	return total


# ------------------------------------------------------------------ input

func _tap(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	Input.action_press(action)
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release(action)
	var release := InputEventAction.new()
	release.action = action
	release.pressed = false
	Input.parse_input_event(release)


func _wait(seconds: float) -> void:
	var ticks := int(round(seconds * Engine.physics_ticks_per_second))
	for i in ticks:
		await get_tree().physics_frame
