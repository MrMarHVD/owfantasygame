extends Node3D
## Standalone walkable district. Use ./run --city -- --city-seed 42 to change the plan.

const PLAYER := preload("res://scenes/player/player.tscn")
const CityMap := preload("res://scripts/dev/city_map.gd")
const DEFAULT_SEED := City.DEFAULT_SEED
const WALK_RADIUS := 65.0

var city := City.new()
var player: CharacterBody3D
var _previous_culling: bool


func _ready() -> void:
	_previous_culling = get_viewport().use_occlusion_culling
	get_viewport().use_occlusion_culling = true
	city.name = "City"
	add_child(city)
	city.generate(_read_seed())
	# Establish the spawn and heading before Player sets up its orbit rig.
	player = PLAYER.instantiate()
	player.creative_mode = true
	player.position = city.plan.spawn + Vector3.UP * 0.08
	var forward: Vector3 = city.plan.look - city.plan.spawn
	player.get_node("Model").rotation.y = atan2(forward.x, forward.z)
	player.get_node("Inventory/Map").configure(CityMap.new(city.plan), "City map", CityMap.KEY,
			[0.11, 0.22, 0.44], 0.4)
	add_child(player)
	player.rotate_camera(0.0, deg_to_rad(18.0))
	player.set_first_person(true)


func _exit_tree() -> void:
	get_viewport().use_occlusion_culling = _previous_culling


func _read_seed() -> int:
	var args := OS.get_cmdline_user_args()
	var index := args.find("--city-seed")
	if index < 0:
		return DEFAULT_SEED
	if index + 1 < args.size() and args[index + 1].is_valid_int():
		return args[index + 1].to_int()
	push_warning("Expected an integer after --city-seed. Using %d." % DEFAULT_SEED)
	return DEFAULT_SEED


func _physics_process(_delta: float) -> void:
	if Input.is_action_just_pressed("rematch"):
		get_tree().reload_current_scene()
		return
	# The hills are scenery. Let flyers inspect the skyline from beyond the streets.
	if not player.flying and (Vector2(player.position.x, player.position.z).length_squared() > WALK_RADIUS ** 2
			or player.position.y < -2.0):
		player.velocity = Vector3.ZERO
		player.position = city.plan.spawn + Vector3.UP * 0.08
		player.reset_physics_interpolation()
