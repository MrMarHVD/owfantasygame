extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/study_crater.gd

const Ground := preload("res://scripts/world/study_ground.gd")
const RADIUS := 3.4
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_failed = true


func _floor(p: Vector3) -> float:
	var ray := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 2., p - Vector3.UP * 4., 1)
	var hit := root.world_3d.direct_space_state.intersect_ray(ray)
	return hit.position.y if hit else INF


func _run() -> void:
	for label in ["magic_forest", "elderwood", "frostfall"]:
		var scene := load("res://scenes/dev/%s.tscn" % label) as PackedScene
		var map := scene.instantiate()
		root.add_child(map)
		await physics_frame
		await physics_frame
		var ground := get_first_node_in_group(&"blast_terrain") as Ground
		var point := Vector3(1.82, 0, 42.9) if label == "frostfall" else Vector3(map.land.path_x(16), 0, 16)
		point.y = map.land.height(point.x, point.z)
		point.y = _floor(point)
		var far := point + Vector3.RIGHT * 5.
		var outside := _floor(far)
		_check(not ground.excavate(point + Vector3.UP * 3, RADIUS), "Off-surface blast changed terrain")
		var start := Time.get_ticks_usec()
		WorldImpact.explode(map, point, RADIUS)
		if label == "frostfall":
			_check(is_finite(map._water(point.x, point.z)), "Broken bank did not flood")
			var rocks := map.get_node("Moraine/Moraine")
			for rock: Vector3 in rocks._solids:
				_check(rock.distance_to(point) > 2., "Intact rock inside blast")
		print(label, " excavation ", (Time.get_ticks_usec() - start) * .001, " ms")
		var bottom := _floor(point)
		_check(absf(ground.height(point.x, point.z) - bottom) < .002, "Spawn height mismatch")
		_check(absf(point.y - bottom - RADIUS * .33) < .04, "Unexpected depth on " + label)
		_check(is_equal_approx(_floor(far), outside), "Displaced distant ground on " + label)
		_check(ground.excavate(Vector3(point.x, bottom, point.z), RADIUS), "Rejected overlapping crater")
		_check(is_equal_approx(_floor(point), bottom), "Identical hits should not cut twice")
		# Strike the common point of four patches. All four meshes and
		# their collider surfaces must agree down to the duplicated vertex.
		var seam := ground._vertices[256 * ground._width + 256]
		_check(ground.excavate(seam, RADIUS), "Rejected tile seam hit")
		await physics_frame
		var y := seam.y - RADIUS * .33
		for j in [192, 256]:
			for i in [192, 256]:
				var mesh := ground._tiles[Vector2i(i, j)].mesh
				var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
				var sample := vertices[(256 - j) * Ground.SIDE + 256 - i]
				_check(absf(sample.y - y) < .002, "Visual discontinuity across patch seam")
				# A ray through an exact vertex may miss all adjacent Jolt faces.
				var probe := seam + Vector3(.002 if i == 256 else -.002, 0, .002 if j == 256 else -.002)
				_check(absf(_floor(probe) - y) < .01, "Seam collision mismatch")
		for layer: MultiMeshInstance3D in map.get_node("Flora").find_children("*", "MultiMeshInstance3D", true, false):
			var batch := layer.multimesh
			var count := batch.visible_instance_count if batch.visible_instance_count >= 0 else batch.instance_count
			for i in count:
				var p := layer.to_global(batch.get_instance_transform(i).origin)
				if p.distance_to(point) < RADIUS - .1:
					_check(false, "Floating plant on " + label)
					break
		if label == "frostfall":
			var ice := map.get_node("Glacier/Glacier") as MeshInstance3D
			var mesh_before := ice.mesh
			var ray := PhysicsRayQueryParameters3D.create(Vector3(3.7, 121, -64.4), Vector3(3.7, 1, -64.4), 2)
			var space := root.world_3d.direct_space_state
			var hit := space.intersect_ray(ray)
			_check(not hit.is_empty() and hit.collider.get_parent() == ice, "Glacier target missing")
			if hit:
				WorldImpact.explode(map, hit.position, RADIUS)
				_check(ice.mesh != mesh_before, "Glacier remained intact")
				var after := space.intersect_ray(ray)
				_check(not after or hit.position.distance_to(after.position) > 3, "Glacier still blocks the breach")
		map.free()
		await process_frame
	print("Study craters ", "failed" if _failed else "passed")
	quit(1 if _failed else 0)
