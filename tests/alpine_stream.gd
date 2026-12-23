extends SceneTree
## godot --headless --fixed-fps 60 --path . -s tests/alpine_stream.gd

const Valley := preload("res://scripts/world/alpine/valley.gd")
const Scene := preload("res://scenes/dev/alpine.tscn")
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error(message)


func _run() -> void:
	var land := Valley.new()
	for lane in [-6, -1, 0, 1, 7]:
		for row in [-35, -4, -3, 1, 2, 29]:
			var z: float = Valley.bounds(Vector2i(0, row)).position.y
			for i in range(-1, 149):
				var at := z + i
				var x := land.river_x(at, lane)
				var level := land.water(at, lane)
				var r := land.width(at, lane)
				_check(level > land.water(at + 1, lane), "Reversed current")
				_check(land.water_level(x, at) == level and land.height(x, at) < level, "Dry channel")
				for side: float in [-1, 1]:
					_check(absf(land.height(x + side * r, at) - level) < .002, "Shore mismatch")
					_check(land.water_level(x + side * (r + .01), at) == -INF, "Wet bank")
			_check(absf(land.water(z - .01, lane) - land.water(z + .01, lane)) < .01, "Water seam")
			var divide: float = (lane + .5) * Valley.DIVIDE
			_check(absf(land.height(divide + .001, z) - land.height(divide - .001, z)) < .1, "Divided ridge")
	var scene := Scene.instantiate()
	root.add_child(scene)
	var player: CharacterBody3D = scene.player
	land = scene.land
	var saved := PackedVector4Array()
	for pos: Vector2 in [Vector2(-12, 241), Vector2(450, -102), Vector2(-451, 96),
			Vector2(65, -721), Vector2(-1080, 2276), Vector2(2160, -1890), Vector2(-12, 241)]:
		var key := Valley.tile_at(pos.x, pos.y)
		var h := land.height(pos.x, pos.y)
		player.start_flight()
		player.velocity = Vector3.ZERO
		player.position = Vector3(pos.x, h + 6, pos.y)
		for i in 8:
			await physics_frame
		_check(player.position.distance_to(Vector3(pos.x, h + 6, pos.y)) < 1, "Unexpected teleport")
		_check(land.neighbours.has(key), "Missing walking cell %s" % key)
		if not land.neighbours.has(key):
			continue
		var patch: Valley = land.neighbours[key]
		var space := player.get_world_3d().direct_space_state
		var ray := PhysicsRayQueryParameters3D.create(player.position + Vector3.UP * 10, player.position - Vector3.UP * 20, 1)
		var hit := space.intersect_ray(ray)
		_check(not hit.is_empty() and absf(hit.position.y - h) < .8, "Ground collision at %s" % pos)
		for tree in patch.tree_feet:
			_check(land.bank(tree.x, tree.z) > 0 and land.blocked(tree.x, tree.z), "Unregistered tree")
		_check(scene.stream.get_child_count() <= 315 and land.neighbours.size() <= 20, "Unbounded stream")
		if key == Vector2i(0, 2):
			if saved.is_empty():
				saved = patch.tree_feet.duplicate()
			else:
				_check(saved == patch.tree_feet, "Travel changed the forest")
			_check(not saved.is_empty() and not patch.rock_feet.is_empty(), "Empty valley")
		print(key, " trees ", patch.tree_feet.size(), " rocks ", patch.rock_feet.size(), " tiles ", scene.stream.get_child_count())
		if pos.x == -1080:
			var x := land.river_x(pos.y, -1)
			player._stop_flight()
			player.position = Vector3(x, land.water(pos.y, -1) - 1.3, pos.y)
			for i in 9:
				await physics_frame
			_check(player.is_swimming, "Unable to swim in remote river")
	# Let the adjacent worker-built cells finish and enter the scene.
	var deadline := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		OS.delay_msec(3)
		if land.neighbours.has(Vector2i(1, 2)) and land.neighbours.has(Vector2i(-1, 2)):
			break
	print("Adjacent ", land.neighbours.keys(), " time ", Time.get_ticks_msec() - deadline + 20000, " ms")
	_check(land.neighbours.has(Vector2i(1, 2)) and land.neighbours.has(Vector2i(-1, 2)), "Missing banks east or west of the river")
	for key in [KEY_F9, KEY_F10]:
		var event := InputEventKey.new()
		event.keycode = key
		event.pressed = true
		scene._unhandled_key_input(event)
		await physics_frame
		_check(player.flying and player.position.z > 240, "Excursion missed generated valley")
		if key == KEY_F10:
			_check(land.bank(player.position.x, player.position.z) < 0, "River view missed channel")
	scene._visit(0)
	for i in 16:
		await physics_frame
	_check(player.is_on_floor(), "Failed to return to original valley")
	print("Alpine stream ", "failed" if failed else "passed")
	quit(1 if failed else 0)
