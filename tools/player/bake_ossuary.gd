extends SceneTree
## godot --headless -s res://tools/player/bake_ossuary.gd
## Keep the original carved sockets, teeth and baked cavity shading. Discard
## the eyes, rig and unreferenced vertices before repeating skulls on shelves.

const OUTPUT := "res://assets/models/characters/ossuary_skull.res"


func _initialize() -> void:
	var source := SkeletonBody.MESH.surface_get_arrays(0)
	var head := PlayerRig.BONE_ORDER.find("Head")
	var bones: PackedInt32Array = source[Mesh.ARRAY_BONES]
	var colors: PackedColorArray = source[Mesh.ARRAY_COLOR]
	var indices := PackedInt32Array()
	for i in source[Mesh.ARRAY_INDEX]:
		if bones[4 * i] == head and colors[i].b < .5:
			indices.append(i)
	var sculpt := _compact(source, indices)
	for i in sculpt[Mesh.ARRAY_VERTEX].size():
		sculpt[Mesh.ARRAY_VERTEX][i] -= Vector3(0, 1.582, .056)
		var occlusion: Color = sculpt[Mesh.ARRAY_COLOR][i]
		var dye := Color("e5ce9e").lerp(Color("fff1c5"), occlusion.g)
		sculpt[Mesh.ARRAY_COLOR][i] = dye * Color(occlusion.r, occlusion.r, occlusion.r)
	var reduced := ImporterMesh.new()
	reduced.add_surface(Mesh.PRIMITIVE_TRIANGLES, sculpt)
	reduced.generate_lods(30.0, 65.0, [])
	for j in reduced.get_surface_lod_count(0):
		var lod := reduced.get_surface_lod_indices(0, j)
		if lod.size() > 5200 and lod.size() < sculpt[Mesh.ARRAY_INDEX].size():
			sculpt[Mesh.ARRAY_INDEX] = lod
	var mesh := ImporterMesh.new()
	mesh.add_surface(Mesh.PRIMITIVE_TRIANGLES, _compact(sculpt, sculpt[Mesh.ARRAY_INDEX]))
	mesh.generate_lods(30.0, 65.0, [])
	print("Skull triangles ", sculpt[Mesh.ARRAY_INDEX].size() / 3, " LODs ", mesh.get_surface_lod_count(0))
	quit(ResourceSaver.save(mesh.get_mesh(), OUTPUT, ResourceSaver.FLAG_COMPRESS))


func _compact(source: Array, indices: PackedInt32Array) -> Array:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var out := PackedInt32Array()
	var remap := {}
	for i in indices:
		if not remap.has(i):
			remap[i] = points.size()
			points.append(source[Mesh.ARRAY_VERTEX][i])
			normals.append(source[Mesh.ARRAY_NORMAL][i])
			colors.append(source[Mesh.ARRAY_COLOR][i])
		out.append(remap[i])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = out
	return arrays
