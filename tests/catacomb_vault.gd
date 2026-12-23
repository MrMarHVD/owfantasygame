extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/catacomb_vault.gd
## Verify that each doorway mask builds the expected traversable passages.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var kinds := [&"sanctum", &"crypt", &"lab", &"treasury"]
	for mask in 16:
		var room := Node3D.new()
		stage.add_child(room)
		room.position = Vector3.RIGHT * 32 * mask
		CatacombVault.build(room, 72 * mask, kinds[mask % kinds.size()], mask)
		assert(room.get_node("Vault").material_override.shader.get_shader_uniform_list().size() >= 4)
	await physics_frame
	await physics_frame
	var space := stage.get_world_3d().direct_space_state
	for mask in 16:
		var at := Vector3.RIGHT * 32 * mask
		for side in 4:
			var open := mask & (1 << side) != 0
			var forward := Vector3.FORWARD.rotated(Vector3.UP, -PI * 0.5 * side)
			var right := forward.cross(Vector3.UP)
			for offset: float in [-1.66, 0.0, 1.66]:
				for h: float in [0.18, 1.62, 3.26]:
					var start := at + right * offset + Vector3.UP * h
					var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
							start, start + forward * 10.9, 2))
					assert(hit.is_empty() == open, "Unexpected wall at door %d/%d" % [mask, side])
			if open and side < 2:
				var middle := at + forward * 8.5
				for lateral: float in [0.0, 1.35, -1.35]:
					var foot := middle + right * lateral
					var roof := space.intersect_ray(PhysicsRayQueryParameters3D.create(
							foot, foot + Vector3.UP * 6.0, 2))
					assert(not roof.is_empty(), "Open tunnel roof")
					var crown: float = roof.position.y
					assert(crown > 4.25 if lateral == 0 else crown > 3.46 and crown < 4.15)
			for dist: float in [5.95, 6.05, 8.5, 10.95]:
				var p := at + forward * dist
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP,
						p + Vector3.DOWN, 1))
				var paved := dist < 6 or (open and side < 2)
				assert(hit.is_empty() != paved, "Incorrect tunnel ownership %d/%d" % [mask, side])
				if paved:
					assert(absf(hit.position.y) < 0.005)
	stage.free()
	print("All 16 chamber masks passed floor and doorway collision checks")
	quit()
