extends "res://scripts/core/main.gd"
## Enter the illustrated world on foot. The original infinite terrain remains
## available in the base scene, with no atlas installed.

const Chart := preload("res://scripts/world/atlas/map.gd")
const Itinerary := preload("res://scripts/world/atlas/itinerary.gd")
const Wayposts := preload("res://scripts/world/atlas/wayposts.gd")
const Hint := preload("res://scripts/world/atlas/crossing_hint.gd")
const Lair := preload("res://scripts/world/atlas/tiamat_lair.gd")
var route := Itinerary.new()
var _lair := Lair.new()
var _chart := Chart.new()
var posts := Wayposts.new()
var _hint := Hint.new()
var _arrival := preload("res://scripts/world/atlas/arrival.gd").new()
var _previous: WorldGen.AtlasLand


func _enter_tree() -> void:
	_previous = WorldGen.atlas
	WorldGen.atlas = WorldGen.AtlasLand.new()
	$Player.position = _landing(Itinerary.START)
	_chart.install($Player, route)
	$Player/Inventory/Map.visit_requested.connect(_visit)


func _ready() -> void:
	_bounce.light_cull_mask = PlayerAppearance.HEAD_LAYER | PlayerAppearance.BODY_LAYER | PlayerAppearance.HAND_LAYER
	posts.configure(route.stops, route.ferries, player)
	add_child(posts)
	_chart.posts = posts.positions
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$Player/Inventory/Display.add_child(_hint)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_arrival.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$Player/Inventory/Display.add_child(_arrival)
	_arrival.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lair.install($World, _arrival, route.stops[Lair.STOP], _direction(Lair.STOP))
	player.set_first_person(true)
	_arrive(Itinerary.START)


func _exit_tree() -> void:
	WorldGen.atlas = _previous


func _landing(stop: String) -> Vector3:
	var point := route.stops[stop]
	return Vector3(point.x, WorldGen.get_height(point.x, point.y) + .45, point.y)


func _visit(point: Vector2) -> void:
	if player.combatant.action == &"death":
		return
	_arrive(_chart.stop_at(point))
	$Player/Inventory/Map.close_requested.emit()


func _arrive(stop: String) -> void:
	var destination := _landing(stop)
	$World.prepare_landing(destination)
	if player.flying:
		player._stop_flight()
	_arrival.show_stop(stop, route.stops[stop], $World/Terrain, $Vegetation)
	player.global_position = destination
	player.velocity = Vector3.ZERO
	# Look down the trail into the biome. Keep arrival instructions in view at ports.
	var direction := _direction(stop)
	var heading := atan2(-direction.x, -direction.y)
	var pitch := 14.0 if stop == "Elderwood" else (1.0 if stop in Itinerary.DISTRICTS else -6.0)
	player.rotate_camera(angle_difference(player._camera_yaw, heading), deg_to_rad(pitch) - player._camera_pitch)
	player.camera_rig.global_position = destination + Vector3.UP * 1.61
	player._update_camera(0.0)
	player.reset_physics_interpolation()
	$Player/Inventory._tell.call_deferred(stop + "     ·     M   World map")


func _direction(stop: String) -> Vector2:
	var direction := posts.positions[stop] - route.stops[stop]
	if stop == Itinerary.START or stop in Itinerary.DISTRICTS:
		for path in WorldGen.atlas.roads.paths:
			var index := path.find(route.stops[stop])
			if index >= 0:
				var next := index + 1 if index + 1 < path.size() else index - 1
				direction = path[next] - route.stops[stop]
				break
	return direction


func _crossings() -> Array:
	if player.flying or player.combatant.action == &"death" or $Player/Inventory.opened:
		return []
	var pos: Vector3 = player.global_position
	for name: String in route.ferries:
		if route.stops[name].distance_squared_to(Vector2(pos.x, pos.z)) <= 64.0 and absf(pos.y - _landing(name).y) < 5.0:
			return route.ferries[name]
	return []


func _process(delta: float) -> void:
	super(delta)
	_hint.present(_crossings())


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var index := Hint.KEYS.find(event.keycode)
	if index == -1:
		return
	var options := _crossings()
	if index < options.size():
		get_viewport().set_input_as_handled()
		_arrive(options[index])
