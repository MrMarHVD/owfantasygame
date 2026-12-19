extends Node3D
## Free flight across a self-contained alpine valley. F1–F6 recall viewpoints.

const Valley := preload("res://scripts/world/alpine/valley.gd")
const LAYERS := {
	"Daylight": preload("res://scripts/world/alpine/daylight.gd"),
	"Ground": preload("res://scripts/world/alpine/ground.gd"),
	"Pine": preload("res://scripts/world/alpine/pine.gd"),
	"River": preload("res://scripts/world/alpine/river.gd"),
	"Peaks": preload("res://scripts/world/alpine/peaks.gd"),
	"Flowers": preload("res://scripts/world/alpine/flowers.gd"),
	"Stone": preload("res://scripts/world/alpine/stone.gd"),
	"Forest": preload("res://scripts/world/alpine/forest.gd"),
}
const VIEWS := ["overlook", "river", "wildflowers", "arch", "rapids", "pass"]

var land := Valley.new()
@onready var camera: Camera3D = $Survey


func _ready() -> void:
	for key in LAYERS:
		var layer := Node3D.new()
		layer.name = key
		add_child(layer)
		var start := Time.get_ticks_msec()
		LAYERS[key].new().build(layer, land)
		print(key, " ", Time.get_ticks_msec() - start, " ms")
	var meadow := preload("res://scripts/world/alpine/sward.gd").new()
	meadow.name = "Meadow"
	meadow.plant(land)
	add_child(meadow)
	_visit(0)
	if "--survey" in OS.get_cmdline_user_args():
		set_process(false)
		set_process_unhandled_input(false)
		_survey.call_deferred()


func _visit(index: int) -> void:
	var bank := land.river_x(0) - land.width(0) - 2.0
	match index:
		0: _view(-35, 66, 1.80, 11, 1, 56)
		1: _view(bank, 0, 1.35, 14, 0, 58)
		2: _view(-33, 61, 0.8, 0, -12, 54)
		3: _view(10, -32, 23, 29, 14, 57)
		4: _view(land.river_x(-63) - 3, -63, 4.55, 21, 9, 57)
		5: _view(-54, 87, 54, 17, -8, 55)


func _view(x: float, z: float, elevation: float, yaw: float, pitch: float, fov: float) -> void:
	camera.position = Vector3(x, land.height(x, z) + elevation, z)
	camera.rotation_degrees = Vector3(pitch, -yaw, 0)
	camera.fov = fov
	camera.reset_physics_interpolation()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode >= KEY_F1 and event.keycode < KEY_F1 + VIEWS.size():
			_visit(event.keycode - KEY_F1)
		elif event.keycode == KEY_R:
			_visit(0)
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		camera.rotation.y -= event.relative.x * 0.003
		camera.rotation.x = clampf(camera.rotation.x - event.relative.y * 0.003, -1.55, 1.55)


func _process(delta: float) -> void:
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := camera.basis * Vector3(input.x, 0, input.y)
	direction.y += float(Input.is_key_pressed(KEY_E)) - float(Input.is_key_pressed(KEY_Q))
	var speed := 32.0 if Input.is_key_pressed(KEY_SHIFT) else 5.0
	var p := camera.position + direction.limit_length() * speed * delta
	p.x = clampf(p.x, -320, 320)
	p.z = clampf(p.z, -395, 165)
	p.y = clampf(p.y, maxf(land.height(p.x, p.z), land.water(p.z)) + 0.22, 260.0)
	camera.position = p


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
