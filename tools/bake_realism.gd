extends SceneTree
## Run after the Blender build with godot --headless --path . -s tools/bake_realism.gd.
## Store the exact rendered triangles with their original texture dependencies.

const INPUT := "res://screenshots/realism/"
const OUTPUT := "res://assets/models/realism/grove.res"
const TEXTURES := "res://assets/textures/"


func _initialize() -> void:
	var records: Variant = JSON.parse_string(FileAccess.get_file_as_string(INPUT + "bake.json"))
	if not records is Array or records.is_empty():
		push_error("Missing grove geometry. Run the Blender build first.")
		quit(1)
		return
	var mesh := ArrayMesh.new()
	var triangles := 0
	for record: Dictionary in records:
		var material := _material(record)
		if not material or not _surface(mesh, record, material):
			push_error("Could not bake grove surface " + record.name)
			quit(1)
			return
		triangles += int(record.indices) / 3
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT.get_base_dir()))
	var error := ResourceSaver.save(mesh, OUTPUT, ResourceSaver.FLAG_COMPRESS)
	if error == OK:
		print("Grove baked: ", triangles, " triangles, ", mesh.get_surface_count(), " surfaces")
	else:
		push_error(error_string(error))
	quit(error)


func _surface(mesh: ArrayMesh, record: Dictionary, material: StandardMaterial3D) -> bool:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(material)
	if not _append(surface, record):
		return false
	if material.normal_enabled:
		surface.generate_tangents()
	var index := mesh.get_surface_count()
	surface.commit(mesh)
	if mesh.get_surface_count() != index + 1:
		return false
	mesh.surface_set_name(index, record.name)
	return true


func _append(surface: SurfaceTool, record: Dictionary, offset := 0) -> bool:
	var file := FileAccess.open(INPUT + record.file, FileAccess.READ)
	var count := int(record.count)
	var indices := int(record.indices)
	if not file or count <= 0 or indices <= 0 or indices % 3 != 0:
		return false
	# Contiguous, little-endian float32 blocks. Coordinates, UV origin and
	# winding have already been converted to Godot conventions by the exporter.
	if file.get_length() != count * 32 + indices * 4:
		return false
	var xyz := file.get_buffer(count * 12).to_float32_array()
	var normals := file.get_buffer(count * 12).to_float32_array()
	var uv := file.get_buffer(count * 8).to_float32_array()
	var faces := file.get_buffer(indices * 4).to_int32_array()
	for i in count:
		var j := i * 3
		surface.set_normal(Vector3(normals[j], normals[j + 1], normals[j + 2]))
		surface.set_uv(Vector2(uv[i * 2], uv[i * 2 + 1]))
		surface.add_vertex(Vector3(xyz[j], xyz[j + 1], xyz[j + 2]))
	for vertex in faces:
		if vertex < 0 or vertex >= count:
			return false
		surface.add_index(offset + vertex)
	return true


func _material(record: Dictionary) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.resource_name = record.name
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var rgb: Array = record.color
	mat.albedo_color = Color(rgb[0], rgb[1], rgb[2]).linear_to_srgb()
	mat.metallic = record.metal
	mat.roughness = record.roughness
	if record.texture:
		mat.albedo_texture = load(TEXTURES + record.texture)
		if not mat.albedo_texture:
			return null
	if record.normal:
		mat.normal_texture = load(TEXTURES + record.normal)
		if not mat.normal_texture:
			return null
		mat.normal_enabled = true
	if record.emit > 0.0:
		mat.emission_enabled = true
		mat.emission = mat.albedo_color
		mat.emission_energy_multiplier = record.emit
	if record.cutout:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		mat.alpha_scissor_threshold = 0.4
		mat.texture_repeat = false
	return mat
