extends SceneTree
## godot --headless --path . -s res://tests/highroad_forest.gd
## Check live trees and offscreen casters in the three different sun directions.

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for scene: PackedScene in [preload("res://scenes/dev/magic_forest.tscn"),
			preload("res://scenes/dev/elderwood.tscn"), preload("res://scenes/dev/highroad.tscn")]:
		var world := scene.instantiate()
		root.add_child(world)
		var road := world.has_node("Forest")
		var forest := world.get_node("Forest" if road else "Woodland/MixedWoodland") as HighroadForest
		var sun := world.find_child("Sun", true, false) as DirectionalLight3D
		var camera := Camera3D.new()
		world.add_child(camera)
		camera.make_current()
		camera.position = world.player.position + Vector3.UP * 1.6
		forest._process(0)
		_check(forest._view.planes.is_empty() == road, "Unexpected probe capture")
		for frame in 30:
			forest._process(0)
		var totals := Vector2i.ZERO
		for i in world.VIEWS.size():
			world._visit(i)
			camera.position = world.player.position + Vector3.UP * 1.6
			camera.rotation_degrees = Vector3(45 if i % 2 else -10, i * 60, 0)
			camera.fov = 45 if i % 2 else 72
			forest._process(0)
			totals += _verify(forest, camera, -sun.global_basis.z)
			# Move and turn just below the view refresh thresholds.
			camera.position += camera.basis.x * .99
			camera.rotate_y(deg_to_rad(1.99))
			forest._process(0)
			totals += _verify(forest, camera, -sun.global_basis.z)
		print(world.name, " in-range trees and shadows ", totals.x, " selected ", totals.y)
		_check(totals.y > 0 and totals.y < totals.x, "Tree culling inactive")
		world.free()
	quit(1 if _failed else 0)


func _verify(forest: HighroadForest, camera: Camera3D, rays: Vector3) -> Vector2i:
	var planes := camera.get_frustum()
	var counts := Vector2i.ZERO
	for batch in forest._batches:
		var band: Vector4 = batch.get_instance_shader_parameter("lod_fade_range")
		var shadow := batch.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		var local := batch.multimesh.mesh.get_aabb()
		for slot in batch._order.size():
			var root_position: Vector3 = batch.origins[batch._order[slot]]
			var p := batch.global_position + root_position
			var distance := camera.position.distance_to(p)
			if distance < band.x or distance > band.w:
				continue
			counts.x += 1
			var i := slot * ForestBatch.STRIDE
			var buffer := batch._buffer
			_check(Vector3(buffer[i + 3], buffer[i + 7], buffer[i + 11]) == root_position, "Moved tree")
			if slot < batch.multimesh.visible_instance_count:
				counts.y += 1
				continue
			var basis := Basis(Vector3(buffer[i], buffer[i + 4], buffer[i + 8]),
					Vector3(buffer[i + 1], buffer[i + 5], buffer[i + 9]),
					Vector3(buffer[i + 2], buffer[i + 6], buffer[i + 10]))
			var box := (Transform3D(basis, p) * local).grow(.7)
			_check(_outside(box, planes, rays, shadow), "Missing tree or shadow at %s" % p)
	return counts


func _outside(box: AABB, planes: Array[Plane], rays: Vector3, shadow: bool) -> bool:
	for plane in planes:
		if shadow and plane.normal.dot(rays) < 0:
			continue
		var outside := true
		for corner in 8:
			if not plane.is_point_over(box.get_endpoint(corner)):
				outside = false
				break
		if outside:
			return true
	return false


func _check(ok: bool, reason: String) -> void:
	if not ok and not _failed:
		push_error(reason)
		_failed = true
