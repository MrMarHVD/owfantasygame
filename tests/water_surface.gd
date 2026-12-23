extends SceneTree
## Exercise the real world material, streaming nodes and camera transitions.
## godot --headless --path . --fixed-fps 60 -s res://tests/water_surface.gd

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failed = true


func _run() -> void:
	var scene := load("res://scenes/world/world.tscn").instantiate() as Node3D
	var water: WaterSurface = scene.get_node("Water")
	var camera := Camera3D.new()
	camera.environment = Environment.new()
	var original := camera.environment
	root.add_child(camera)
	camera.make_current()
	camera.position = Vector3.UP * 3
	root.add_child(scene)
	scene.set_process(false)
	water.set_process(false)
	var terrain := scene.get_node("Terrain") as TerrainStreamer
	terrain.update_focus(camera.position)
	camera.rotation.x = deg_to_rad(-70)
	water._process(0.0)
	_check(water._ocean.visible, "Ocean culled before the terrain loaded")
	_check(water._ocean.mesh == water._horizon, "Inland ocean should be flat")
	_check(not water._lakes.is_empty(), "No streamed lakes")
	if water._lakes.is_empty():
		scene.free()
		quit(1)
		return
	var lake: MeshInstance3D = water._lakes.values()[0]
	var center := lake.position
	_check(not lake.visible, "Floating lake before its terrain arrived")
	var deadline := Time.get_ticks_msec() + 20000
	var neighbourhood := Rect2(-64, -64, 192, 192)
	while (not lake.visible or not terrain.has_terrain_for(neighbourhood)) and Time.get_ticks_msec() < deadline:
		await process_frame
		terrain.update_focus(camera.position)
		water._process(0.0)
	_check(lake.visible, "Lake hidden after terrain arrived")
	_check_occlusion(water, camera, terrain)
	camera.position = center + Vector3.UP * 2.0
	water._process(0.0)
	_check(lake.mesh == water._lake_mesh[0], "Missing close lake mesh")
	_check(lake.material_override == water._ocean.material_override, "Water materials not shared")
	_check(lake.get_instance_shader_parameter("ocean") != 1.0, "Lake draws as ocean")
	_check(water._ocean.get_instance_shader_parameter("ocean") == 1.0, "Ocean draws as lake")
	_check(is_equal_approx(center.y, WorldGen.get_water_level(center.x, center.z)), "Wrong lake elevation")
	_check(not water._rippling, "Ripples without swimmer")
	var swimmer := CharacterBody3D.new()
	swimmer.add_to_group("player")
	root.add_child(swimmer)
	swimmer.position = center - Vector3.UP
	swimmer.velocity = Vector3.RIGHT * 2
	water._process(0.0)
	var wake: Vector4 = water._material.get_shader_parameter("swimmer")
	_check(wake.z > 0.3 and wake.w == center.y, "No wake at lake level")
	_check(water._material.get_shader_parameter("swim_direction") == Vector2.RIGHT, "Wake facing")
	swimmer.queue_free()
	await process_frame
	camera.position = center - Vector3.UP
	water._process(0.0)
	_check(water._material.get_shader_parameter("swimmer") == Vector4.ZERO, "Wake survived swimmer")
	_check(camera.environment != original and camera.environment.fog_enabled, "Missing underwater fog")
	_check(not original.fog_enabled, "Mutated normal environment")
	var second := Camera3D.new()
	root.add_child(second)
	second.position = center + Vector3.UP * 0.5
	second.make_current()
	water._process(0.0)
	_check(camera.environment == original and second.environment == null, "Wet camera failed to restore")
	second.position = center - Vector3.UP
	water._process(0.0)
	_check(second.environment != null, "Failed to use world environment underwater")
	second.position = center + Vector3.UP * 0.5
	water._process(0.0)
	_check(second.environment == null, "Surfacing left underwater fog")
	var sea := _deep_ocean(center)
	second.position = sea + Vector3.UP * 2.0
	second.rotation.x = deg_to_rad(-70)
	water._process(0.0)
	_check(water._ocean.visible, "Swell hidden at sea")
	_check(not water._lakes.has(Vector2(center.x, center.z)), "Distant lake retained")
	_check(water._ocean.position.y == WorldGen.SEA_LEVEL, "Wrong ocean elevation")
	_check(water._swell != null and water._ocean.mesh == water._swell, "No wave geometry at sea")
	if water._swell:
		_check_grid(water._swell, false)
	for disc in water._lake_mesh:
		_check_grid(disc, true)
	await process_frame
	_check(water.get_child_count() == water._lakes.size() + 1, "Leaked streaming patch")
	second.position = sea - Vector3.UP * 2.0
	water._process(0.0)
	scene.free()
	_check(second.environment == null, "World exit did not restore camera")
	print("Water surface ", "FAILED" if _failed else "passed")
	quit(1 if _failed else 0)


func _check_occlusion(water: WaterSurface, camera: Camera3D, terrain: TerrainStreamer) -> void:
	camera.position.y = WorldGen.get_height(0, 0) + 2.0
	water._process(0.0)
	_check(not water._ocean.visible, "Inland ocean still submitted under opaque ground")
	var fov := camera.fov
	camera.fov = 150.0
	water._process(0.0)
	_check(water._ocean.visible, "Culled at a wide field of view with horizon in frame")
	camera.fov = fov
	var leaf := terrain._ready_nodes.get(Vector3i.ZERO) as MeshInstance3D
	if leaf:
		leaf.hide()
		water._process(0.0)
		_check(water._ocean.visible, "Ocean culled through a hole")
		leaf.show()
	camera.position.y = WorldGen.get_height(0, 0) - 2.0
	water._process(0.0)
	_check(water._ocean.visible, "Culled from below terrain")
	camera.position.y = 150.0
	water._process(0.0)
	_check(water._ocean.visible, "Culled beyond the proven footprint in flight")
	camera.position.y = WorldGen.get_height(0, 0) + 2.0
	camera.rotation.x = 0.0
	water._process(0.0)
	_check(water._ocean.visible, "Distant coast lost when looking up")


func _deep_ocean(start: Vector3) -> Vector3:
	for z in range(-4000, 4000, 128):
		for x in range(-4000, 4000, 128):
			var p := Vector3(x, WorldGen.SEA_LEVEL, z)
			if p.distance_to(start) > 2400 and WorldGen.get_water_level(x, z) == p.y and WorldGen.get_water_depth(x, z) > 4:
				return p
	_check(false, "No deep water")
	return Vector3.ZERO


func _check_grid(mesh: ArrayMesh, disc: bool) -> void:
	var data := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
	var area := 0.0
	for i in range(0, indices.size(), 3):
		var a := vertices[indices[i]]
		var b := vertices[indices[i + 1]]
		var c := vertices[indices[i + 2]]
		var up := (c - a).cross(b - a).y
		if up <= 0:
			_check(false, "Inverted or degenerate water triangle")
			return
		area += up * 0.5
	if disc:
		_check(absf(area - PI) < 0.015, "Incomplete lake coverage")
		for v in vertices:
			if v.length_squared() > 1.00001:
				_check(false, "Lake exceeds generated rim")
				return
	else:
		_check(is_equal_approx(area, 4.0 * WaterSurface.HORIZON * WaterSurface.HORIZON), "Missing horizon")
		_check(indices.size() / 3 < 60000, "Excessive ocean cost")
	print("Disc " if disc else "Ocean ", indices.size() / 3, " triangles, area ", area)
