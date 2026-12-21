extends SceneTree
## Exercise the three playable landscape studies, including the normal player menus.
## godot --headless --fixed-fps 60 --path . -s res://tests/groves.gd

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_failed = true


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var taa := root.use_taa
	var lod := root.mesh_lod_threshold
	for scene: PackedScene in [preload("res://scenes/dev/magic_forest.tscn"), preload("res://scenes/dev/elderwood.tscn"),
			preload("res://scenes/dev/frostfall.tscn")]:
		var grove := scene.instantiate()
		root.add_child(grove)
		if RenderingServer.get_current_rendering_driver_name() == "metal":
			_check_rendering(grove)
		var player: CharacterBody3D = grove.player
		var ui := player.get_node("Inventory")
		_check(player.creative_mode and player.first_person, "Missing exploration controls")
		var trailhead: Vector3 = player.position
		if grove.has_node("Glacier"):
			_check(grove.land.ice_sheet.size() > 300 and grove.land.erratics.size() > 200, "Missing glacial features")
			_check(grove._water(0, 46) == -INF and is_finite(grove._water(-7, -30)), "Meltwater query")
			_check_chart(ui.map._atlas, Vector2(0, 9), .25, [&"glacier", &"ice_cave", &"braid"])
			_check_chart(ui.map._atlas, Vector2(0, 40), .032, [&"flower", &"boulder"])
		else:
			_check(grove.land.tree_feet.size() > 500 and grove.land.rock_feet.size() > 20, "Missing woodland")
			_check(grove.has_node("Petalfall") if grove.magic else grove.has_node("Giants"), "Missing signature trees or fungi")
			for point in ui.map._atlas._features:
				var p: Vector2 = point.position
				_check(p.length() <= grove.land.STUDY_RADIUS, "Marker beyond forest boundary")
				if point.kind == &"pool":
					_check(grove.land.surface(p.x, p.y, p.x - grove.land.path_x(p.y)).y > 0, "Pool marker on dry land")
			_check_chart(ui.map._atlas, Vector2(0, 22), .22, [&"wisteria" if grove.magic else &"giant"])
		for i in grove.VIEWS.size():
			_key(KEY_F1 + i)
			for frame in 18:
				await physics_frame
			var p := player.global_position
			_check(player.is_on_floor() and absf(grove.land.height(p.x, p.z) - p.y) < .11,
					"%s F%d: player failed to land at %s" % [grove.name, i + 1, p])
		for key in [KEY_I, KEY_B, KEY_P, KEY_M]:
			_key(key)
			var opened := {KEY_I: ui.panel.visible, KEY_B: ui.book.visible, KEY_P: ui.creative.visible, KEY_M: ui.map.expanded}
			_check(paused and opened[key], "Menu failed to open " + OS.get_keycode_string(key))
			_key(KEY_ESCAPE)
			_check(not paused and ui.panel.visible, "Menu failed to close")
		_key(KEY_SPACE)
		_key(KEY_SPACE)
		_check(player.flying, "Creative flight unavailable")
		_key(KEY_R)
		_check(not player.flying and player.position.is_equal_approx(trailhead), "Trailhead reset")
		print(grove.name, "   ", grove.VIEWS.size(), " stations")
		grove.free()
		_check(root.use_taa == taa and root.mesh_lod_threshold == lod, "Viewport settings leaked")
		_check(root.scaling_3d_mode == Viewport.SCALING_3D_MODE_BILINEAR and root.scaling_3d_scale == 1.0,
				"Upscaling leaked between studies")
		await process_frame
	quit(1 if _failed else 0)


func _check_rendering(study: Node3D) -> void:
	var ice := study.has_node("Glacier")
	var sun: DirectionalLight3D = study.get_node("Weather/Afternoon" if ice else "GroveLight/Sun")
	var native := OS.get_cmdline_user_args().has("--native")
	for i in 3:
		var scale := 1.0 if native else (.75 if ice else .6)
		var distance := 265.0 if ice else (172.0 if native else 96.0)
		_check(is_equal_approx(root.scaling_3d_scale, scale), "Wrong study resolution")
		_check(sun.shadow_enabled and sun.directional_shadow_max_distance == distance, "Incorrect shadow range")
		_check(sun.get_world_3d().environment.ssr_enabled == native, "Reflection setting did not follow F8")
		if i < 2:
			_key(KEY_F8)
			native = not native


func _key(key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = pressed
		root.push_input(event, true)


func _check_chart(chart: Node, center: Vector2, units: float, required: Array) -> void:
	chart.request(center, Vector2(1280, 720) * units, units)
	var kinds: Array = chart.legend_kinds()
	for kind in required:
		_check(kind in kinds, "Missing map symbol " + str(kind))
	var sites: Array = chart.visible_sites()
	for i in sites.size():
		var point: Vector2 = sites[i].position
		_check(chart.view_bounds.has_point(point), "Marker outside requested chart")
		for j in i:
			_check(point.distance_to(sites[j].position) > 46 * units, "Overlapping map symbols")
