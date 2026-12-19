extends SceneTree
## Walk from the actual Highroad surface across the rock lip, down to a
## level chamber landing and back. No flight or step-up assistance.
## godot --headless --fixed-fps 60 -s res://tests/catacomb_mouth.gd


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var terrain := HighroadTerrain.new()
	root.add_child(terrain)
	terrain.build()
	var mouth := Node3D.new()
	mouth.transform = CatacombMouth.frame()
	root.add_child(mouth)
	CatacombMouth.build(mouth, 32770)

	var floor_mesh := CityMesh.new()
	var center := Vector3(0, -CatacombMouth.DROP - .2, -CatacombMouth.LENGTH - 6)
	floor_mesh.box(center, Vector3(12, .4, 12), &"slate")
	floor_mesh.collider(center, Vector3(12, .4, 12))
	floor_mesh.instantiate(mouth, "Landing", CatacombVault.material(), 1)

	var walker := CharacterBody3D.new()
	walker.collision_layer = 4
	walker.collision_mask = 1 | 2
	walker.floor_snap_length = .4
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.height = 1.85
	capsule.radius = .38
	shape.shape = capsule
	shape.position.y = capsule.height * .5
	walker.add_child(shape)
	root.add_child(walker)
	await physics_frame
	# Every removed terrain cell must be covered from above by solid
	# rock. A character walking over the mound must not fall into the tomb.
	var space := mouth.get_world_3d().direct_space_state
	for x in range(-6, 6):
		for z in 16:
			var at := mouth.to_global(Vector3(.5 * x + .25, 14, -.5 * z - .25))
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 13.9, 2))
			if hit.is_empty():
				push_error("Uncovered catacomb roof below %s" % at)
				quit(1)
				return
	for offset: float in [-.65, 0.0, .65]:
		var z := mouth.position.z + offset
		var road := HighroadPlan.road_x(z)
		walker.position = Vector3(road, HighroadPlan.height(road, z) + .05, z)
		for direction: float in [1.0, -1.0]:
			var reached := false
			for i in 1200:
				await physics_frame
				walker.velocity = Vector3(3.85 * direction, -2.0, 0)
				walker.move_and_slide()
				var p := mouth.to_local(walker.position)
				if direction > 0 and p.z < -CatacombMouth.LENGTH - 1:
					reached = absf(p.y + CatacombMouth.DROP) < .08
					break
				if direction < 0 and walker.position.x < road:
					reached = absf(walker.position.y - HighroadPlan.grade(z)) < .2
					break
			if not reached:
				push_error("Stair blocked at %s (local %s)" % [walker.position, mouth.to_local(walker.position)])
				quit(1)
				return
	print("Catacomb stair walk passed in both directions across three lanes.")
	quit(0)
