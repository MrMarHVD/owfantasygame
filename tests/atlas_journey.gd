extends SceneTree
## Exercise the actual walking scene, GUI and crossing keys on a wide window.

const Itinerary := preload("res://scripts/world/atlas/itinerary.gd")
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)


func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)


func _visit(map: Control, point: Vector2) -> void:
	_key(KEY_M)
	_check(map.expanded and paused, "Open the world chart")
	var target: Vector2 = map._frame().get_center() + (point - map._center) / map._units()
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_RIGHT
		event.position = map._offset() + target * map._scale_factor()
		event.pressed = down
		root.push_input(event, true)
	_check(not paused and not map.expanded, "Travel closes the map")


func _check_landing(scene: Node, stop: String) -> void:
	var player: CharacterBody3D = scene.player
	var point: Vector2 = scene.route.stops[stop]
	var at := player.global_position
	_check(not player.flying and Vector2(at.x, at.z).distance_to(point) < .05, "Missed " + stop)
	var coord := WorldGen.chunk_coord_for(at)
	_check(scene.get_node("World")._collision_bodies.get(coord) != null, "No ground under " + stop)
	_check(WorldGen.atlas.roads.distance_to(point) < .01, "Stop not on a road at " + stop)
	_check(absf(at.y - WorldGen.get_height(point.x, point.y)) < 1.0, "Bad landing height at " + stop)


func _run() -> void:
	root.size = Vector2i(2560, 1080)
	var scene := preload("res://scenes/world/journey.tscn").instantiate()
	root.add_child(scene)
	var player: CharacterBody3D = scene.player
	var map: Control = player.get_node("Inventory/Map")
	_check_landing(scene, Itinerary.START)
	for i in 40:
		await physics_frame
	_check(player.is_on_floor(), "Player should settle on the starting path")
	var start: Vector2 = map._player_point()
	Input.action_press("move_forward")
	for i in 95:
		await physics_frame
	Input.action_release("move_forward")
	_check(start.distance_to(map._player_point()) > 2.0, "Player can walk out of Amenge")
	_check(WorldGen.atlas.roads.distance_to(map._player_point()) < 1.0, "Start faces the trail")
	_check(map._center.distance_to(map._player_point()) < .3, "Minimap follows walking player")
	_check(map._atlas.posts.size() == scene.route.stops.size(), "Missing signs")
	_check(map._atlas.SHEET.get_size() == Vector2(4096, 4096), "Sheet resolution")
	for stop: String in scene.route.stops:
		var pos: Vector2 = scene.route.stops[stop]
		_visit(map, pos)
		_check_landing(scene, stop)
		_check(map._player_point().distance_to(pos) < .01, "Incorrect player marker at " + stop)
		# Test both directions of every sea crossing, including all forks.
		for other: String in scene.route.ferries.get(stop, []):
			_check(other in scene._crossings(), "Missing crossing to " + other)
			_key(scene.Hint.KEYS[scene._crossings().find(other)])
			_check_landing(scene, other)
			_check(stop in scene._crossings(), "Missing crossing back to " + stop)
			_key(scene.Hint.KEYS[scene._crossings().find(stop)])
			_check_landing(scene, stop)
		await process_frame
	_visit(map, scene.route.stops["Synunros"])
	for i in 55:
		await physics_frame
	_check(player.is_on_floor(), "Player fell after a long trip")
	_check(map._center.distance_to(map._player_point()) < .3, "Minimap follows player")
	_key(KEY_M)
	_key(KEY_HOME)
	_check(map._center == map._player_point(), "Home centres on actual player")
	_key(KEY_0)
	_check(map._center == map._atlas.opening_center(map._player_point()), "Reset restores the whole sheet")
	_key(KEY_M)
	scene.free()
	_check(WorldGen.atlas == null, "Journey must release atlas")
	print("Journey ", "failed" if _failed else "passed")
	quit(int(_failed))
