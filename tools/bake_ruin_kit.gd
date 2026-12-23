extends "res://tools/bake_realism.gd"
## Run after tools/blender/realism/kit.py. Each section is a shared static prop.

const DIRECTORY := "res://assets/models/realism/kit/"
# The atlas shares a cutout and the three stone finishes share texture maps.
# Tint vertices within a group to avoid a draw for each colour variation.
const GROUP := {"rock": "stone", "slate": "stone", "fern": "bramble",
		"bark": "bark_dark", "leaf_dark": "cream"}


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIRECTORY))
	for kind in ["gate", "wall", "pillar", "relic"]:
		if not _bake(kind):
			push_error("Failed to bake " + kind)
			quit(1)
			return
	quit()


func _bake(kind: String) -> bool:
	var prefix := "kit/" + kind + "/"
	var records: Variant = JSON.parse_string(FileAccess.get_file_as_string(INPUT + prefix + "bake.json"))
	if not records is Array or records.is_empty():
		return false
	var batches := {}
	for record: Dictionary in records:
		record.file = prefix + record.file
		batches.get_or_add(GROUP.get(record.name, record.name), []).append(record)
	var importer := ImporterMesh.new()
	var count := 0
	for group: String in batches:
		var batch: Array = batches[group]
		var material := _material(batch[0])
		if not material:
			return false
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		var offset := 0
		for record: Dictionary in batch:
			if batch.size() > 1:
				var tint: Array = record.color
				surface.set_color(Color(tint[0], tint[1], tint[2]))
			if not _append(surface, record, offset):
				return false
			offset += int(record.count)
			count += int(record.indices) / 3
		if batch.size() > 1:
			material.vertex_color_use_as_albedo = true
			material.albedo_color = Color.WHITE
		if material.normal_enabled:
			surface.generate_tangents()
		importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, surface.commit_to_arrays(), [], {}, material, group)
	importer.generate_lods(25.0, 60.0, [])
	var mesh := importer.get_mesh()
	print(kind, ": ", count, " triangles, ", mesh.get_surface_count(), " surfaces, ",
			importer.get_surface_lod_count(0), " stone LODs, bounds ", mesh.get_aabb())
	var body := StaticBody3D.new()
	body.name = kind.capitalize()
	body.collision_layer = 2
	var model := MeshInstance3D.new()
	model.name = "Masonry"
	model.mesh = mesh
	model.visibility_range_end = 180.0
	model.visibility_range_end_margin = 8.0
	body.add_child(model)
	model.owner = body
	var collision: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(INPUT + prefix + "collision.json"))
	for box: Array in collision.boxes:
		var shape := BoxShape3D.new()
		shape.size = Vector3(box[3], box[4], box[5])
		var collider := CollisionShape3D.new()
		collider.shape = shape
		collider.position = Vector3(box[0], box[1], box[2])
		collider.rotation.y = box[6]
		body.add_child(collider, true)
		collider.owner = body
	# Give the inlaid suns and the crystal a local pool of light when the
	# player is close. A gate has two light sources, a relic only one.
	if kind == "gate":
		for x in [-2.93, 2.93]:
			_glow(body, Vector3(x, 2.16, 1.27), Color(1, 0.47, 0.12), 2.1, 2.65)
	elif kind == "relic":
		_glow(body, Vector3(0, 2.12, 0.37), Color(0.12, 0.64, 1), 2.7, 3.15)
	var scene := PackedScene.new()
	var result := scene.pack(body)
	body.free()
	if result != OK:
		return false
	return ResourceSaver.save(scene, DIRECTORY + kind + ".scn", ResourceSaver.FLAG_COMPRESS) == OK


func _glow(body: StaticBody3D, point: Vector3, color: Color, energy: float, radius: float) -> void:
	var light := OmniLight3D.new()
	light.position = point
	light.light_color = color
	light.light_energy = energy
	light.omni_range = radius
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = 18.0
	light.distance_fade_length = 12.0
	body.add_child(light, true)
	light.owner = body
