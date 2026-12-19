extends Node3D
## A walkable pass with an authored route and deterministic roadside detail.

const Contact := preload("res://scripts/highroad/highroad_contact.gd")
const PLAYER := preload("res://scenes/player/player.tscn")
# Station along the road, target X and Z, camera elevation in degrees.
const VIEWS := [
	Vector4(HighroadPlan.START, -4, 270, 0),
	Vector4(214, 7.62, 212, 1.5),
	Vector4(146, 81, 144, 32),
	Vector4(104, 0.78, 53, -6),
	Vector4(65, 0.78, 53, 14),
	Vector4(31, 0, 12, 4)
]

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
	for part in [HighroadLight.new(), terrain, lane, walls]:
		_attach(part)
		part.build()
	var forest := HighroadForest.new()
	_attach(forest)
	forest.build()
	var rocks := HighroadRocks.new()
	_attach(rocks)
	rocks.build(forest.library.forest_plants)
	_attach(town)
	town.build(forest.library)
	var contact := Contact.new().bake(forest, rocks.stone_feet, walls, town.city.plan.houses)
	for material: ShaderMaterial in [terrain.surface, lane.soil, lane.paving, rocks.surface, town.finish]:
		material.set_shader_parameter(&"contact_map", contact)

	player = PLAYER.instantiate()
	player.creative_mode = true
	player.position = _position_at(HighroadPlan.START)
	player.get_node("Inventory/Map").configure(HighroadChart.new(town.city.plan),
			"The Highroad", HighroadChart.KEY, [0.15, 0.4, 0.8], 0.65)
	player.get_node("CameraRig/Pitch/Eyes").fov = 65
	add_child(player)
	player.set_first_person(true)
	_visit(0)


func _attach(part: Node3D) -> void:
	part.name = part.get_script().get_global_name().trim_prefix("Highroad")
	add_child(part)


func _exit_tree() -> void:
	get_viewport().use_occlusion_culling = _previous_culling


func _position_at(z: float) -> Vector3:
	var x := HighroadPlan.road_x(z)
	return Vector3(x, HighroadPlan.height(x, z) + 0.12, z)


func _visit(index: int) -> void:
	var view: Vector4 = VIEWS[index]
	if player.flying:
		player._stop_flight()
	player.velocity = Vector3.ZERO
	player.position = _position_at(view.x)
	var yaw := atan2(player.position.x - view.y, player.position.z - view.z)
	player.rotate_camera(angle_difference(player._camera_yaw, yaw), deg_to_rad(view.w) - player._camera_pitch)
	player.camera_rig.global_position = player.position + Vector3.UP * 1.61
	player._update_camera(0.0)
	player.reset_physics_interpolation()


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode >= KEY_F1 and event.keycode <= KEY_F6:
			_visit(event.keycode - KEY_F1)
		elif event.is_action_pressed("rematch"):
			_visit(0)
		else:
			return
		get_viewport().set_input_as_handled()


func _physics_process(_delta: float) -> void:
	var p := player.position
	if not player.flying and (p.y < -45 or absf(p.x) > 180 or p.z < -215 or p.z > 390):
		_visit(0)
