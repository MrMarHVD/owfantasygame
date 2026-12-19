extends SceneTree
## godot --headless -s res://tests/catacomb_seep.gd

func _initialize() -> void:
	var plan := CatacombPlan.new(HighroadPlan.SEED + 99)
	var wet := {}
	for info in plan.rooms.values():
		var room := Node3D.new()
		root.add_child(room)
		var pool := CatacombSeep.basin(info.seed_value, info.kind, info.doors)
		if pool != Vector4.ZERO:
			assert(info.kind in [&"gallery", &"ossuary", &"crypt"])
			CatacombVault.build(room, info.seed_value, info.kind, info.doors)
			CatacombLamps.build(room, info.seed_value, info.kind, info.doors)
		CatacombSeep.build(room, info.seed_value, info.kind, info.doors)
		var water := room.get_node_or_null("Seep") as MeshInstance3D
		if pool == Vector4.ZERO:
			assert(not water and info.kind not in [&"gallery", &"ossuary"])
		else:
			wet[info.kind] = wet.get(info.kind, 0) + 1
			var slabs := room.get_node("Flagstones") as MeshInstance3D
			assert(water and water.get_child_count() == 0 and water.mesh.get_faces().size() == 6)
			assert(water.material_override.shader.get_shader_uniform_list().size() > 0)
			assert(water.get_instance_shader_parameter(&"seep") == pool)
			assert(slabs.get_instance_shader_parameter(&"seep") == pool)
			assert(water.get_instance_shader_parameter(&"hearth_a").y > 0.0)
			assert(water.get_instance_shader_parameter(&"hearth_b").y > 0.0)
			assert(_exposed(slabs.mesh.get_faces(), pool) >= 5)
		room.free()
	assert(wet.size() == 3)
	print("Nonblocking seep pools, matching damp margins and fire positions passed ", wet)
	quit()


## Trace the visible floor, since the collision floor is flat. Verify that
## at least part of the ripple area isn't buried by protruding stones.
func _exposed(tris: PackedVector3Array, pool: Vector4) -> int:
	var clear := 0
	for i in 16:
		var radial := Vector2.from_angle(i * TAU / 16.0)
		var p := Vector3(pool.x + radial.x * pool.z * 0.42, 1, pool.y + radial.y * pool.w * 0.42)
		var height := -INF
		for j in range(0, tris.size(), 3):
			var hit: Variant = Geometry3D.ray_intersects_triangle(p, Vector3.DOWN, tris[j], tris[j + 1], tris[j + 2])
			if hit != null:
				height = maxf(height, hit.y)
		assert(is_finite(height))
		if height < CatacombSeep.LEVEL - 0.003:
			clear += 1
	return clear
