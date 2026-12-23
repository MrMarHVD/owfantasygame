extends StaticBody3D
## Loose gravel, litter and solid boulders share instance batches. A damaged
## boulder leaves its batch with its own shape, so later hits can cut it again.

const Cut := preload("res://scripts/world/blast_cut.gd")
const Collision := preload("res://scripts/world/blast_collision.gd")
const Debris := preload("res://scripts/world/blast_debris.gd")

var last_blast_material: StringName
var _solids: Dictionary[Vector3, CollisionShape3D] = {}


func _ready() -> void:
	add_to_group(&"blast_structure")
	add_to_group(&"blast_managed")


func add_rock(shape: CollisionShape3D) -> void:
	_solids[shape.position] = shape
	add_child(shape)


func blast(point: Vector3, radius: float, normal: Vector3) -> bool:
	var local := to_local(point)
	last_blast_material = &""
	var nearest := INF
	for layer in get_children():
		# A preceding mesh can have removed a later shape in this snapshot.
		if not is_instance_valid(layer):
			continue
		if layer is MeshInstance3D:
			if Cut.cut(layer, point, radius):
				last_blast_material = &"wood"
			continue
		if not layer is MultiMeshInstance3D:
			continue
		var batch: MultiMesh = layer.multimesh
		if not batch.get_aabb().grow(radius).has_point(local):
			continue
		var count := batch.visible_instance_count if batch.visible_instance_count >= 0 else batch.instance_count
		var remaining := count
		for i in range(count - 1, -1, -1):
			var pose := batch.get_instance_transform(i)
			var distance := pose.origin.distance_squared_to(local)
			if _solids.has(pose.origin):
				var bounds := pose * batch.mesh.get_aabb()
				if not bounds.grow(radius).has_point(local):
					continue
				var kind := &"ice" if layer.name.begins_with("CalvedIce") else &"stone"
				if not _break_rock(layer, i, pose, kind, point, radius):
					continue
				if distance < nearest:
					nearest = distance
					last_blast_material = kind
			elif distance > radius * radius:
				continue
			remaining -= 1
			if i != remaining:
				batch.set_instance_transform(i, batch.get_instance_transform(remaining))
				if batch.use_custom_data:
					batch.set_instance_custom_data(i, batch.get_instance_custom_data(remaining))
		if remaining < count:
			batch.visible_instance_count = remaining
	if last_blast_material == &"":
		return false
	Debris.erupt(get_parent(), point, Vector3.UP if normal.is_zero_approx() else normal,
			radius, last_blast_material, Color.TRANSPARENT, 6)
	return true


func _break_rock(layer: MultiMeshInstance3D, index: int, pose: Transform3D,
		kind: StringName, point: Vector3, radius: float) -> bool:
	var model := MeshInstance3D.new()
	model.mesh = layer.multimesh.mesh
	model.material_override = layer.material_override
	if layer.multimesh.use_custom_data:
		model.set_instance_shader_parameter(&"stone_detail", layer.multimesh.get_instance_custom_data(index))
	model.transform = pose
	add_child(model)
	if not Cut.cut(model, point, radius):
		model.free()
		return false
	var shape := _solids[pose.origin]
	_solids.erase(pose.origin)
	if not model.mesh:
		model.free()
		shape.free()
		return true
	var fragment := StaticBody3D.new()
	fragment.collision_layer = collision_layer
	fragment.collision_mask = collision_mask
	get_parent().add_child(fragment)
	model.set_meta(&"blast_material", kind)
	model.reparent(fragment)
	shape.reparent(fragment)
	Collision.cut(fragment, point, radius)
	return true
