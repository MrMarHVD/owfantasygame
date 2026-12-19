class_name CatacombSeep
extends RefCounted
## One thin sheet above the joints. The taller flagstones protrude through
## it. The sheet has no collider and shares its footprint with the wet stone.

const LEVEL := .006
const SECONDARY_DRIP := Vector2(-.40, .22)
const NOISE := preload("res://assets/textures/player/detail_noise.tres")
static var _surface: ShaderMaterial


## XZ centre and XZ radii in chamber space, shared with the fern scatter.
static func basin(site_seed: int, kind: StringName, doors: int) -> Vector4:
	if kind not in [&"gallery", &"ossuary", &"crypt"]:
		return Vector4.ZERO
	var rng := RandomNumberGenerator.new()
	rng.seed = site_seed ^ 0xD41F
	if kind == &"crypt" and rng.randf() < .5:
		return Vector4.ZERO
	# Galleries catch the rain from the western fissure. Elsewhere, seepage
	# works in from an unexcavated wall and spreads along the approach.
	var side := 3
	if kind != &"gallery":
		side = rng.randi_range(0, 3)
		for i in 4:
			if not (doors & (1 << side)):
				break
			side = (side + 1) % 4
	var along := rng.randf_range(2.43, 3.16)
	var across := rng.randf_range(-.68, .68)
	var wide := rng.randf_range(.76, 1.26)
	var deep := rng.randf_range(1.18, 1.65)
	var axis: Vector2i = CatacombPlan.DIRECTIONS[side]
	var centre := Vector2(axis) * along + Vector2(axis.y, -axis.x) * across
	if axis.x:
		return Vector4(centre.x, centre.y, deep, wide)
	return Vector4(centre.x, centre.y, wide, deep)


static func build(room: Node3D, site_seed: int, kind: StringName, doors: int) -> void:
	var pool := basin(site_seed, kind, doors)
	if pool == Vector4.ZERO:
		return
	var floor_mesh := room.get_node("Flagstones") as MeshInstance3D
	floor_mesh.set_instance_shader_parameter(&"seep", pool)
	if not _surface:
		_surface = ShaderMaterial.new()
		_surface.shader = preload("res://assets/shaders/catacomb_seep.gdshader")
		_surface.set_shader_parameter(&"field", NOISE)
		_surface.set_shader_parameter(&"secondary_drip", SECONDARY_DRIP)
	var center := Vector2(pool.x, pool.y)
	var extent := Vector2(pool.z, pool.w) * 1.73
	var lo := (center - extent).max(Vector2(-5.93, -5.93))
	var hi := (center + extent).min(Vector2(5.93, 5.93))
	var mesh := CityMesh.new()
	mesh.quad(Vector3(lo.x, LEVEL, lo.y), Vector3(lo.x, LEVEL, hi.y),
			Vector3(hi.x, LEVEL, hi.y), Vector3(hi.x, LEVEL, lo.y), &"slate")
	var water := mesh.instantiate(room, "Seep", _surface, 0)
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.visibility_range_end = 38.0
	water.set_instance_shader_parameter(&"seep", pool)
	water.set_instance_shader_parameter(&"phase", (site_seed & 255) * .173)
	var slit := room.get_node_or_null("Fissure") as MeshInstance3D
	if slit:
		var roof := slit.transform * slit.get_aabb().get_center()
		water.set_instance_shader_parameter(&"skylight", roof - Vector3.UP * LEVEL)
	# Retain the two actual fire positions even when the source flame is
	# outside the camera. Exclude lights in the adjoining passages.
	var count := 0
	var phases := Vector2.ZERO
	for child in room.get_children():
		if child is OmniLight3D and child.has_node("Flame") and absf(child.position.x) < 6 and absf(child.position.z) < 6:
			water.set_instance_shader_parameter(&"hearth_a" if count == 0 else &"hearth_b", child.position)
			var flame := child.get_node("Flame") as MeshInstance3D
			phases[count] = flame.get_instance_shader_parameter(&"phase")
			count += 1
			if count == 2:
				break
	water.set_instance_shader_parameter(&"flicker_phase", phases)
