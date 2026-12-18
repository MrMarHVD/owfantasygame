extends SceneTree
## Godot headless bake. Group independently weighted parts into one surface per slot.

const DIRECTORY := "res://assets/models/clothing/soldier/"
const FINISH := preload("res://assets/shaders/soldier.gdshader")
const Forge := preload("res://tools/clothing/soldier/forge.gd")
const Helm := preload("res://tools/clothing/soldier/helm.gd")
const Torso := preload("res://tools/clothing/soldier/torso.gd")
const Arm := preload("res://tools/clothing/soldier/arm.gd")
const Waist := preload("res://tools/clothing/soldier/waist.gd")
const Legs := preload("res://tools/clothing/soldier/legs.gd")
var failed := false


func _initialize() -> void:
	_bake("helm", [Helm.new()])
	_bake("cuirass", [Torso.new(), Arm.new()])
	_bake("greaves", [Legs.new(), Waist.new()])
	_bake("boots", [Legs.new()])
	quit(int(failed))


func _bake(id: String, parts: Array) -> void:
	var merged := Forge.new()
	for part in parts:
		if id == "boots":
			part.boots()
		else:
			part.build()
		var offset := merged.positions.size()
		for index in part.indices:
			merged.indices.append(offset + index)
		merged.positions.append_array(part.positions)
		merged.normals.append_array(part.normals)
		merged.bones.append_array(part.bones)
		merged.weights.append_array(part.weights)
		merged.colors.append_array(part.colors)
		merged.coords.append_array(part.coords)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = merged.positions
	arrays[Mesh.ARRAY_NORMAL] = merged.normals
	arrays[Mesh.ARRAY_BONES] = merged.bones
	arrays[Mesh.ARRAY_WEIGHTS] = merged.weights
	arrays[Mesh.ARRAY_COLOR] = merged.colors
	arrays[Mesh.ARRAY_TEX_UV] = merged.coords
	arrays[Mesh.ARRAY_INDEX] = merged.indices
	var material := ShaderMaterial.new()
	material.shader = FINISH
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, material, id)
	importer.generate_lods(25.0, 60.0, [])
	print(id, " ", merged.indices.size() / 3, " triangles, ", importer.get_surface_lod_count(0), " LODs")
	if ResourceSaver.save(importer.get_mesh(), DIRECTORY + id + ".res", ResourceSaver.FLAG_COMPRESS) != OK:
		push_error("Unable to save " + id)
		failed = true
