@abstract
extends Node3D
## Shared player, map, field stations and photo survey for isolated biome scenes.

const Scale := preload("res://scripts/world/biome_render_scale.gd")
const PLAYER := preload("res://scenes/player/player.tscn")

var player: CharacterBody3D
var camera: Camera3D
var _stations: Array
var _directory: String


func _rendering(sun: DirectionalLight3D, shadow_range: float, pixels := Scale.PIXELS) -> void:
	if get_viewport() != get_tree().root or RenderingServer.get_current_rendering_driver_name() != "metal":
		return
	var scale := Scale.new()
	scale.pixel_budget = pixels
	add_child(scale)
	scale.configure_sun(sun, shadow_range)


func _start(chart: Script, terrain: RefCounted, directory: String, stations: Array, far: float) -> void:
	_directory = directory
	_stations = stations
	if "--survey" in OS.get_cmdline_user_args():
		set_physics_process(false)
		set_process_unhandled_key_input(false)
		camera = Camera3D.new()
		camera.near = 0.055
		camera.far = far
		add_child(camera)
		_survey.call_deferred()
		return
	player = PLAYER.instantiate()
	player.creative_mode = true
	player._water.water_query = _water
	chart.new().install(player, terrain)
	var eyes: Camera3D = player.get_node("CameraRig/Pitch/Eyes")
	eyes.fov = 63
	eyes.far = far
	add_child(player)
	var spawner := FighterSpawner.for_player(player)
	spawner.height_query = terrain.height
	spawner.water_query = _water
	player.set_first_person(true)
	_visit(0)


func _layer(label: String, generator: Script, land: RefCounted) -> void:
	var layer := Node3D.new()
	layer.name = label
	add_child(layer)
	generator.new().build(layer, land)


@abstract func _visit(index: int) -> void
@abstract func _water(x: float, z: float) -> float


func _place(ground: Vector3, height: float, yaw: float, pitch: float, fov: float) -> void:
	if camera:
		camera.position = ground + Vector3.UP * height
		camera.rotation_degrees = Vector3(pitch, yaw, 0)
		camera.fov = fov
		camera.reset_physics_interpolation()
		return
	player.position = ground + Vector3.UP * .12
	player._stop_flight()
	player.velocity = Vector3.ZERO
	player.rotate_camera(angle_difference(player._camera_yaw, deg_to_rad(yaw)), deg_to_rad(pitch) - player._camera_pitch)
	player.camera_rig.global_position = player.position + Vector3.UP * 1.61
	player._update_camera(0.0)
	player.reset_physics_interpolation()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode >= KEY_F1 and event.keycode < KEY_F1 + _stations.size():
		_visit(event.keycode - KEY_F1)
	elif event.is_action_pressed("rematch"):
		if player.combatant.action == &"death":
			get_tree().reload_current_scene()
		else:
			_visit(0)
	elif event.keycode == KEY_H:
		var show_hud: bool = not player.get_node("Inventory/Display").visible
		for widget in ["Display", "Panel", "Map"]:
			player.get_node("Inventory/" + widget).visible = show_hud
	else:
		return
	get_viewport().set_input_as_handled()


func _survey() -> void:
	var output := ProjectSettings.globalize_path("res://screenshots/" + _directory)
	if DisplayServer.get_name() != "headless":
		DirAccess.make_dir_recursive_absolute(output)
	for i in _stations.size():
		_visit(i)
		if DisplayServer.get_name() == "headless":
			continue
		for frame in 14:
			await get_tree().process_frame
			RenderingServer.force_draw(false, 1.0 / 60.0)
		var path := output.path_join(_stations[i] + ".png")
		if get_viewport().get_texture().get_image().save_png(path) != OK:
			push_error("Could not save " + path)
			get_tree().quit(1)
			return
		print(path)
	get_tree().quit()
