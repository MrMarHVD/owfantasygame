extends Node3D
## A walkable pass with an authored route and deterministic roadside detail.

const Contact := preload("res://scripts/highroad/highroad_contact.gd")
const Clearance := preload("res://scripts/highroad/highroad_clearance.gd")
const Meadow := preload("res://scripts/highroad/highroad_meadow.gd")
const PLAYER := preload("res://scenes/player/player.tscn")
# Station along the road, target X and Z, camera elevation in degrees.
const VIEWS := [
	Vector4(HighroadPlan.START, -4, 270, 0),
	Vector4(214, 7.62, 212, 1.5),
	Vector4(146, 81, 144, 32),
	Vector4(104, 0.78, 53, -6),
	Vector4(65, 0.78, 53, 14),
	Vector4(31, 0, 12, 4),
	Vector4(184, 29, 176, 26),
	Vector4(283, 5.85, 282, -14),
	Vector4(232, -5.33, 228.5, -17),
	Vector4(61.43, -40.18, 72.46, 3.4),
	Vector4(230.34, -21.4, 220.34, 26.16)
]

# F8 remains the global render resolution control.
const KEYS := [KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_F5, KEY_F6, KEY_F7, KEY_F9, KEY_F10, KEY_F11, KEY_F12]

const BARROW_SEED := HighroadPlan.SEED + 99

var catacomb := Catacomb.new()
var light := HighroadLight.new()
var _chart: HighroadChart
var player: CharacterBody3D
var town := HighroadTown.new()
var _previous_culling: bool


func _ready() -> void:
	_previous_culling = get_viewport().use_occlusion_culling
	get_viewport().use_occlusion_culling = true
	# Sample the final terrain triangles before fitting the road, rocks and roots.
	var terrain := HighroadTerrain.new()
	var lane := HighroadLane.new()
	var walls := HighroadWalls.new()
	for part in [light, terrain, lane, walls]:
		_attach(part)
		part.build()
	$RenderScale.configure_sun(light.sun)
	var forest := HighroadForest.new()
	_attach(forest)
	forest.library.generate_now()
	var rocks := HighroadRocks.new()
	_attach(rocks)
	rocks.build(forest.library.forest_plants)
	_attach(town)
	town.build(forest.library)
	# Finish the stonework before placing vegetation. Release the planting
	# index once the two banks have been populated.
	var exclusion := Clearance.new()
	exclusion.index_cliffs(rocks, terrain)
	rocks.cliff_plants(exclusion)
	terrain.cliff_plants(forest.library, exclusion)
	var meadow := Meadow.new()
	_attach(meadow)
	meadow.build(forest.library, town.city.plan, exclusion)
	forest.build(exclusion)
	meadow.plant(forest.library)
	var flowers := HighroadWildflowers.new()
	_attach(flowers)
	flowers.build(forest, meadow, rocks, walls, exclusion)
	var contact := Contact.new().bake(forest, meadow, rocks.stone_feet, walls, town.city.plan.houses)
	for material: ShaderMaterial in [terrain.surface, lane.soil, lane.paving, rocks.surface, town.finish]:
		material.set_shader_parameter(&"contact_map", contact)

	var mouth := Node3D.new()
	mouth.name = "Barrow"
	mouth.transform = CatacombMouth.frame()
	add_child(mouth)
	CatacombMouth.build(mouth, BARROW_SEED)
	catacomb.name = "Catacomb"
	catacomb.transform = mouth.transform
	add_child(catacomb)
	catacomb.build(BARROW_SEED)

	player = PLAYER.instantiate()
	player.creative_mode = true
	player.position = _position_at(HighroadPlan.START)
	_chart = HighroadChart.new(town.city.plan)
	_chart.bind_depth(player.get_node("Inventory/Map"), catacomb.plan)
	player.get_node("CameraRig/Pitch/Eyes").fov = 65
	add_child(player)
	player.set_first_person(true)
	_visit(0)
	if "--survey" in OS.get_cmdline_user_args():
		_survey.call_deferred()


## Capture the actual game renderer for comparisons across revisions. A
## headless run exercises the route without producing blank images.
func _survey() -> void:
	var capture := DisplayServer.get_name() != "headless"
	var directory := ProjectSettings.globalize_path("res://screenshots/highroad/") + \
			Time.get_datetime_string_from_system().replace(":", "-")
	if capture and DirAccess.make_dir_recursive_absolute(directory) != OK:
		push_error("Cannot create survey folder " + directory)
		get_tree().quit(1)
		return
	var report: FileAccess
	if capture:
		report = FileAccess.open(directory.path_join("frames.csv"), FileAccess.WRITE)
		if not report:
			push_error("Cannot create survey log in " + directory)
			get_tree().quit(1)
			return
		report.store_line("station,width,height,scale,mean_frame_ms,p95_frame_ms,draw_calls,primitives")
	player.get_node("Inventory").hide()
	player.get_node("Inventory").set_process_input(false)
	set_process_unhandled_key_input(false)
	player.set_process_unhandled_input(false)
	for index in VIEWS.size():
		_visit(index)
		# Allow exposure, temporal history, camera and near foliage to settle.
		for frame in 45:
			await get_tree().process_frame
		if capture:
			# Time wall-clock frames before pixel readback or PNG encoding.
			var samples := PackedFloat64Array()
			var start := Time.get_ticks_usec()
			var previous := start
			for i in 60:
				await get_tree().process_frame
				var now := Time.get_ticks_usec()
				samples.append(float(now - previous) / 1000.0)
				previous = now
			samples.sort()
			var screen := get_viewport()
			var size := screen.get_visible_rect().size
			report.store_line("%d,%d,%d,%.3f,%.3f,%.3f,%d,%d" % [
					VIEWS[index].x, size.x, size.y, screen.scaling_3d_scale,
					(previous - start) / 60000.0, samples[56],
					Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
					Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
			await RenderingServer.frame_post_draw
			var photo := get_viewport().get_texture().get_image()
			var path := directory.path_join("station-%03d.png" % int(VIEWS[index].x))
			if not photo or photo.save_png(path) != OK:
				push_error("Cannot save " + path)
				get_tree().quit(1)
				return
			print(path)
	print("Surveyed %d Highroad views. Image capture enabled = %s" % [VIEWS.size(), capture])
	get_tree().quit()


func _attach(part: Node3D) -> void:
	part.name = part.get_script().get_global_name().trim_prefix("Highroad")
	add_child(part)


func _exit_tree() -> void:
	get_viewport().use_occlusion_culling = _previous_culling


func _position_at(z: float) -> Vector3:
	var x := HighroadPlan.road_x(z)
	return Vector3(x, HighroadPlan.height(x, z) + 0.12, z)


func _visit(index: int, entrance := false) -> void:
	var view: Vector4 = VIEWS[index]
	if entrance:
		var lip := catacomb.position
		view = Vector4(lip.z, lip.x, lip.z, -7)
	if player.flying:
		player._stop_flight()
	player.velocity = Vector3.ZERO
	# The final two views inspect the town verge and the cut from off the road.
	if KEYS[index] in [KEY_F11, KEY_F12]:
		var x := -0.18 if KEYS[index] == KEY_F11 else -17.4
		player.position = Vector3(x, HighroadTerrain.visual_height(x, view.x) + 0.15, view.x)
	else:
		player.position = _position_at(view.x)
	var yaw := atan2(player.position.x - view.y, player.position.z - view.z)
	player.rotate_camera(angle_difference(player._camera_yaw, yaw), deg_to_rad(view.w) - player._camera_pitch)
	player.camera_rig.global_position = player.position + Vector3.UP * 1.61
	player._update_camera(0.0)
	player.reset_physics_interpolation()


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in KEYS:
			_visit(KEYS.find(event.keycode), event.keycode == KEY_F3 and event.shift_pressed)
		elif event.keycode == KEY_H:
			# The inventory restores these widgets when a menu closes.
			var hud := player.get_node("Inventory/Display") as Control
			var show_hud := not hud.visible
			for widget in ["Display", "Panel", "Map"]:
				player.get_node("Inventory/" + widget).visible = show_hud
		elif event.is_action_pressed("rematch"):
			_visit(0)
		else:
			return
		get_viewport().set_input_as_handled()


func _physics_process(_delta: float) -> void:
	var p := player.position
	var depth := catacomb.visit(p)
	light.shelter(depth)
	_chart.underground(depth > .45)
	if not player.flying and (p.y < -45 or absf(p.x) > 180 or p.z < -215 or p.z > 390):
		_visit(0)
