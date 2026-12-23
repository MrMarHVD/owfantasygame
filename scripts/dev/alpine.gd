extends Node3D
## Explore a procedural alpine range. F1–F7 recall viewpoints.

const PLAYER := preload("res://scenes/player/player.tscn")
const Chart := preload("res://scripts/world/alpine/chart.gd")
const Collision := preload("res://scripts/world/alpine/collision.gd")
const Valley := preload("res://scripts/world/alpine/valley.gd")
const LAYERS := {
	"Daylight": preload("res://scripts/world/alpine/daylight.gd"),
	"Pine": preload("res://scripts/world/alpine/pine.gd"),
	"River": preload("res://scripts/world/alpine/river.gd"),
	"Stone": preload("res://scripts/world/alpine/stone.gd"),
	"Forest": preload("res://scripts/world/alpine/forest.gd"),
	"Flowers": preload("res://scripts/world/alpine/flowers.gd"),
	"Ground": preload("res://scripts/world/alpine/ground.gd"),
}
const VIEWS := ["overlook", "river", "wildflowers", "arch", "rapids", "pass", "grove"]

var land := Valley.new()
var stream := preload("res://scripts/world/alpine/stream.gd").new()
var camera: Camera3D
var player: CharacterBody3D
var _excursion := -1


func blast_water_level(point: Vector3) -> float:
	return land.water_level(point.x, point.z)


func _ready() -> void:
	add_to_group(&"blast_water")
	var generators := {}
	for key in LAYERS:
		var layer := Node3D.new()
		layer.name = key
		add_child(layer)
		var generator: RefCounted = LAYERS[key].new()
		generator.build(layer, land)
		generators[key] = generator
		if key == "Forest":
			stream.prepare(land, generator.library)
	stream.name = "Peaks"
	add_child(stream)
	stream.start(generators.Flowers)
	$RenderScale.configure(generators.Ground.home_material)

	var meadow := preload("res://scripts/world/alpine/sward.gd").new()
	meadow.name = "Meadow"
	meadow.plant(land)
	add_child(meadow)

	if "--survey" in OS.get_cmdline_user_args():
		camera = Camera3D.new()
		camera.near = 0.065
		camera.far = 3200
		add_child(camera)
		set_physics_process(false)
		set_process_unhandled_key_input(false)
		_survey.call_deferred()
		return

	Collision.new().build(self, land)
	var scars := preload("res://scripts/world/alpine/excavation.gd").new()
	add_child(scars)
	scars.setup(stream, meadow, generators.Flowers.pickup, land)
	player = PLAYER.instantiate()
	player.creative_mode = true
	player._water.water_query = land.water_level
	player.get_node("Inventory/Map").configure(Chart.new(land), "Alpine Valley", Chart.KEY, [0.18, 0.55, 1.0, 2.0, 4.0, 8.0], 0.65)
	player.get_node("CameraRig/Pitch/Eyes").fov = 65
	player.get_node("CameraRig/Pitch/Eyes").far = 3200
	player.get_node("CameraRig/Pitch/Shoulder/SpringArm3D/Camera3D").far = 3200
	add_child(player)
	var summons := FighterSpawner.for_player(player)
	summons.height_query = land.height
	summons.water_query = land.water_level
	player.set_first_person(true)
	_visit(0)

	var bears := Node3D.new()
	bears.name = "Bears"
	add_child(bears)
	preload("res://scripts/world/alpine/bears.gd").new().build(bears, land)


func _visit(index: int) -> void:
	var bank := land.river_x(0) - land.width(0) - 2.0
	match index:
		0: _view(-35, 66, 1.80, 11, 1, 56)
		1: _view(bank, 0, 1.35, 14, 0, 58)
		2: _view(-33, 61, 0.8, 0, -12, 54)
		3: _view(10, -32, 23, 29, 14, 57)
		4: _view(land.river_x(-63) - 3, -63, 4.55, 21, 9, 57)
		5: _view(-54, 87, 54, 17, -8, 55)
		6: _view(-34.4, -9.7, 1.6, 28.5, -10, 60)


func _view(x: float, z: float, elevation: float, yaw: float, pitch: float, fov: float) -> void:
	var ground := Vector3(x, land.height(x, z), z)
	if camera:
		camera.position = ground + Vector3.UP * elevation
		camera.rotation_degrees = Vector3(pitch, -yaw, 0)
		camera.fov = fov
		camera.reset_physics_interpolation()
		return

	var airborne := elevation > 2.0
	player.position = ground + Vector3.UP * (elevation - 1.61 if airborne else 0.12)
	if airborne:
		player.start_flight()
	else:
		player._stop_flight()
	player.velocity = Vector3.ZERO
	player.rotate_camera(angle_difference(player._camera_yaw, deg_to_rad(-yaw)), deg_to_rad(pitch) - player._camera_pitch)
	player.camera_rig.global_position = player.position + Vector3.UP * 1.61
	player._update_camera(0.0)
	player.reset_physics_interpolation()


## F9 follows a repeatable tour out from the first downstream reach.
## F10 drops to the same cascade. F8 remains the global resolution key.
func _explore(close: bool) -> void:
	_excursion = maxi(0, _excursion) if close else _excursion + 1
	var lane := -((_excursion + 1) / 2) if _excursion % 2 else _excursion / 2
	var row := 2 + 13 * _excursion
	var toe := land.chute(row, lane).y
	var z := toe + 23
	var x := land.river_x(z, lane)
	var aim := Vector3(land.river_x(toe, lane), land.water(toe, lane) + 1.4, toe)
	var eye := Vector3(x, land.water(z, lane) + 3.1, z)
	if not close:
		eye += Vector3(45, 84, 74)
		eye.y = maxf(eye.y, land.height(eye.x, eye.z) + 55)
		aim += Vector3(-63, 18, -85)
	var direction := eye.direction_to(aim)
	_view(eye.x, eye.z, eye.y - land.height(eye.x, eye.z),
			rad_to_deg(atan2(direction.x, -direction.z)), rad_to_deg(asin(direction.y)), 60)


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode >= KEY_F1 and event.keycode < KEY_F1 + VIEWS.size():
			_visit(event.keycode - KEY_F1)
		elif event.keycode in [KEY_F9, KEY_F10]:
			_explore(event.keycode == KEY_F10)
		elif event.keycode == KEY_H:
			var show_hud: bool = not player.get_node("Inventory/Display").visible
			for widget in ["Display", "Panel", "Map"]:
				player.get_node("Inventory/" + widget).visible = show_hud
		elif event.is_action_pressed("rematch"):
			if player.combatant.action == &"death":
				get_tree().reload_current_scene()
			else:
				_visit(0)
		else:
			return
		get_viewport().set_input_as_handled()


func _physics_process(_delta: float) -> void:
	var p := player.position
	stream.follow(p)
	if not player.flying and p.y < land.height(p.x, p.z) - 35:
		_visit(0)


func _survey() -> void:
	var output := ProjectSettings.globalize_path("res://screenshots/alpine/")
	if DisplayServer.get_name() != "headless":
		DirAccess.make_dir_recursive_absolute(output)
	for i in VIEWS.size():
		_visit(i)
		if DisplayServer.get_name() == "headless":
			continue
		for frame in 16:
			await get_tree().process_frame
			RenderingServer.force_draw(false, 1.0 / 60.0)
		var file := output.path_join(VIEWS[i] + ".png")
		if get_viewport().get_texture().get_image().save_png(file) != OK:
			push_error("Could not save " + file)
			get_tree().quit(1)
			return
		print(file)
	get_tree().quit()
