extends SceneTree
## godot --headless -s res://tests/catacomb_seep.gd

func _initialize() -> void:
	var plan := CatacombPlan.new(HighroadPlan.SEED + 99)
	var wet := {}
	for info in plan.rooms.values():
		var room := Node3D.new()
		room.transform = Transform3D(Basis(Vector3.UP, PI * 0.5), info.center)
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
			_check_sources(room, water)
			var tris := slabs.mesh.get_faces()
			assert(_exposed(tris, pool) >= 5)
			var drip: Vector2 = water.material_override.get_shader_parameter(&"secondary_drip")
			assert(_depth(tris, pool, Vector2.ZERO) > .002 and _depth(tris, pool, drip) > .002)
		room.free()
	assert(wet.size() == 3)
	print("Nonblocking seep pools, matching damp margins and fire positions passed ", wet)
	quit()


## All fallback sources must be in the pool's coordinate frame even when
## the chamber is rotated. Reflected light follows the actual flame beats.
func _check_sources(room: Node3D, water: MeshInstance3D) -> void:
	var phases: Vector2 = water.get_instance_shader_parameter(&"flicker_phase")
	var count := 0
	for key in [&"hearth_a", &"hearth_b"]:
		var at: Vector3 = water.get_instance_shader_parameter(key)
		assert(at.y > 0.0 and absf(at.x) < 6 and absf(at.z) < 6)
		var found := false
		for item in room.get_children():
			if item is OmniLight3D and item.position == at:
				var flame := item.get_node("Flame") as MeshInstance3D
				assert(is_equal_approx(phases[count], flame.get_instance_shader_parameter(&"phase")))
				found = true
		assert(found)
		count += 1
	var slit := room.get_node_or_null("Fissure") as MeshInstance3D
	if slit:
		var source: Vector3 = water.get_instance_shader_parameter(&"skylight")
		assert((source + Vector3.UP * CatacombSeep.LEVEL).is_equal_approx(slit.transform * slit.get_aabb().get_center()))


## Trace the visible floor, since the collision floor is flat.
func _depth(tris: PackedVector3Array, pool: Vector4, offset: Vector2) -> float:
	var p := Vector3(pool.x + offset.x * pool.z, 1, pool.y + offset.y * pool.w)
	var height := -INF
	for j in range(0, tris.size(), 3):
		var hit: Variant = Geometry3D.ray_intersects_triangle(p, Vector3.DOWN, tris[j], tris[j + 1], tris[j + 2])
		if hit != null:
			height = maxf(height, hit.y)
	assert(is_finite(height))
	return CatacombSeep.LEVEL - height


func _exposed(tris: PackedVector3Array, pool: Vector4) -> int:
	var clear := 0
	for i in 16:
		var radial := Vector2.from_angle(i * TAU / 16.0)
		if _depth(tris, pool, radial * 0.42) > 0.003:
			clear += 1
	return clear
