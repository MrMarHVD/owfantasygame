extends "res://scripts/core/main.gd"
## Survey the 10 km chart in the normal streamed world. Jump above a spot
## on the expanded map so both land and water are safe destinations.

const Chart := preload("res://scripts/world/atlas/map.gd")
const Regions := preload("res://scripts/world/atlas/regions.gd")
const STATIONS := [
	Vector2(924, 144), Vector2(204, 83), Vector2(283, 751), Vector2(612, 844),
	Vector2(1088, 814), Vector2(878, 1161), Vector2(769, 824),
]
var _previous: WorldGen.AtlasLand


func _enter_tree() -> void:
	_previous = WorldGen.atlas
	WorldGen.atlas = WorldGen.AtlasLand.new()
	$Player.creative_mode = true
	Chart.new().install($Player)
	$Player/Inventory/Map.flight_requested.connect(_travel)
	# The world creates its first collision grid before the parent's _ready.
	$Player.position = _above(Regions.world(STATIONS[0]))


func _ready() -> void:
	_bounce.light_cull_mask = PlayerAppearance.HEAD_LAYER | PlayerAppearance.BODY_LAYER | PlayerAppearance.HAND_LAYER
	player.set_first_person(true)
	_visit(0)
	$Player/Inventory._tell.call_deferred("M   World survey     •     Right-click the map to fly")


func _exit_tree() -> void:
	# Children have now joined their terrain, cartography and foliage workers.
	WorldGen.atlas = _previous


func _above(point: Vector2) -> Vector3:
	var level := maxf(WorldGen.SEA_LEVEL, WorldGen.get_height(point.x, point.y))
	return Vector3(point.x, level + 115.0, point.y)


func _visit(index: int) -> void:
	_travel(Regions.world(STATIONS[index]))


func _travel(point: Vector2) -> void:
	if player.combatant.action == &"death":
		return
	if $Player/Inventory/Map.expanded:
		$Player/Inventory/Map.close_requested.emit()
	player.position = _above(point.clamp(Chart.EXTENT.position, Chart.EXTENT.end))
	player.start_flight()
	player.velocity = Vector3.ZERO
	player.rotate_camera(angle_difference(player._camera_yaw, -PI * 0.5), deg_to_rad(-33) - player._camera_pitch)
	player.camera_rig.global_position = player.position + Vector3.UP * 1.61
	player._update_camera(0.0)
	player.reset_physics_interpolation()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode >= KEY_F1 and event.keycode < KEY_F1 + STATIONS.size():
		_visit(event.keycode - KEY_F1)
	elif event.is_action_pressed("rematch"):
		_visit(0)
	else:
		return
	get_viewport().set_input_as_handled()
