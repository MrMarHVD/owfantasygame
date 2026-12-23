extends RefCounted
## Fallback for static scene geometry. Jolt supplies the local candidate set.
## Shared mesh and shape resources are never edited in place. Specialised
## batches register their own damage handlers and opt out with blast_managed.
const Debris := preload("res://scripts/world/blast_debris.gd")
const Cut := preload("res://scripts/world/blast_cut.gd")
const Collision := preload("res://scripts/world/blast_collision.gd")

var material := &""
var tint := Color.TRANSPARENT
var _models := {}


func strike(host: Node3D, point: Vector3, radius: float) -> void:
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	var area := PhysicsShapeQueryParameters3D.new()
	area.shape = sphere
	area.transform.origin = point
	area.collision_mask = 3
	var seen := {}
	for hit in host.get_world_3d().direct_space_state.intersect_shape(area, 512):
		var body := hit.collider as StaticBody3D
		if not body or seen.has(body):
			continue
		seen[body] = true
		if _managed(body):
			continue
		# Ground is excavated to a walkable bed by its surface provider.
		# A blind boolean through a thin landscape would open the void.
		if body.collision_layer == 1 and not _has_model(body):
			continue
		_collect(body)
		Collision.cut(body, point, radius)
	var impacts := {}
	for model: MeshInstance3D in _models:
		if not model.mesh or model.is_in_group(&"blast_ground_mesh") or _managed(model):
			continue
		var samples := []
		var original := model.mesh
		var paints: Array[Material] = []
		for i in original.get_surface_count():
			paints.append(model.get_active_material(i))
		if not Cut.cut(model, point, radius, samples):
			continue
		for sample in samples:
			var distance := point.distance_squared_to(sample.point)
			var key := [model, sample.surface]
			if impacts.has(key) and distance >= impacts[key].distance:
				continue
			sample.distance = distance
			sample.paint = paints[sample.surface]
			sample.model = model
			sample.mesh = original
			impacts[key] = sample

	# Give mixed surfaces their own fragments, within a single blast budget.
	var sorted := impacts.values()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.distance < b.distance)
	var count := mini(sorted.size(), 4)
	for i in count:
		var hit: Dictionary = sorted[i]
		var kind := _finish(hit.model, hit.mesh, hit.paint)
		var dye := _swatch(hit.paint, hit.color)
		if i == 0:
			material = kind
			tint = dye
		var outward: Vector3 = hit.normal
		if outward.dot(point - hit.point) < 0.0:
			outward = -outward
		var force := maxf(radius * .18, radius - sqrt(hit.distance))
		Debris.erupt(host, hit.point, outward, force, kind, dye, ceili(20.0 / count))


static func _swatch(paint: Material, vertex: Color) -> Color:
	if paint is BaseMaterial3D:
		if paint.vertex_color_use_as_albedo:
			return Color(paint.albedo_color * vertex, 1)
		if not paint.albedo_texture or paint.albedo_color != Color.WHITE:
			return Color(paint.albedo_color, 1)
	elif paint is ShaderMaterial:
		var dye: Variant = paint.get_shader_parameter(&"tint")
		if dye is Color:
			return Color(dye, 1)
	return Color(vertex, 1) if vertex != Color.WHITE else Color.TRANSPARENT


static func _managed(node: Node) -> bool:
	while node:
		if node.is_in_group(&"blast_managed") or node.is_in_group(&"blast_forest") \
				or node.is_in_group(&"blast_tree") or node.is_in_group(&"blast_timber") \
				or node is FellingTree or node is CharacterBody3D or node.name == &"VegetationCollision":
			return true
		if node.is_in_group(&"blast_terrain"):
			# Streamed landmarks live alongside the heightfield under World.
			return not node.has_signal(&"chunk_loaded")
		node = node.get_parent()
	return false


static func _has_model(body: StaticBody3D) -> bool:
	if body.get_parent() is MeshInstance3D:
		return true
	for child in body.get_children():
		if child is MeshInstance3D:
			return true
	return false


func _collect(body: StaticBody3D) -> void:
	var parent := body.get_parent()
	if parent is MeshInstance3D:
		_models[parent] = true
	var attached := false
	for child in body.get_children():
		if child is MeshInstance3D:
			_models[child] = true
			attached = true
	if not attached and not parent is MeshInstance3D and parent is Node3D:
		# Imported props may put geometry and collision on sibling nodes.
		for sibling in parent.get_children():
			if sibling is MeshInstance3D and sibling.get_child_count() == 0:
				_models[sibling] = true


static func _finish(node: MeshInstance3D, mesh: Mesh, material: Material) -> StringName:
	var label := str(node.name, " ", node.get_parent().name, " ", mesh.resource_name).to_lower()
	if material:
		label += " " + material.resource_path.to_lower()
		if material is ShaderMaterial and material.shader:
			label += " " + material.shader.resource_path.to_lower()
	if node.has_meta(&"blast_material"):
		return node.get_meta(&"blast_material")
	for term in ["oak", "timber", "bark", "wood", "redwood", "trunk", "plank", "door", "palisade", "barrel"]:
		if term in label:
			return &"wood"
	for kind in ["metal", "cloth", "glass", "plaster", "ice", "sand", "foliage"]:
		if kind in label:
			return StringName(kind)
	if material is BaseMaterial3D and material.metallic > .6:
		return &"metal"
	return &"stone"
