extends SceneTree
## godot --headless --path . -s res://tools/player/bake_crown_crowd.gd
## Pose the simplified clothed player once, then project the same silhouettes for
## distant views. RGB channels weight tunic dye, skin and dark trim respectively.

const Rig := preload("res://scripts/player/player_rig.gd")
const TARGET := "res://assets/models/player/crowd/"
const CELL := Vector2i(64, 128)
const VIEWS := 8
const PARTS := {
	"chest_cloth": {"linen": 1350},
	"legs_cloth": {"belt": 80, "iron": 80, "wool": 600},
	"head": {"skin": 1120, "eye": 140},
	"hands": {"skin": 840},
	"feet_cloth": {"leather": 110, "sole": 80},
}


func _initialize() -> void:
	var atlas := Image.create(CELL.x * VIEWS, CELL.y * 3, false, Image.FORMAT_RGBA8)
	for pose in 3:
		var arrays := _pose_mesh(pose)
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		print(pose, " triangles ", mesh.surface_get_array_index_len(0) / 3, " bounds ", mesh.get_aabb())
		var path: String = TARGET + ["watching", "leaning", "cheering"][pose] + ".res"
		ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS)
		for view in VIEWS:
			_project(atlas, arrays, pose, view)
	atlas.generate_mipmaps()
	ResourceSaver.save(ImageTexture.create_from_image(atlas), TARGET + "stands.res", ResourceSaver.FLAG_COMPRESS)
	quit()


## Specify aim in model space but retain the chain of pivots from the original
## skeleton, including wrist and ankle orientation. +Z points into the arena.
func _pose(pose: int) -> Array[Transform3D]:
	var transforms: Array[Transform3D] = []
	for bone in Rig.BONE_ORDER:
		var pivot := Rig.bone_head(bone)
		var parent := Rig.BONE_ORDER.find(Rig.bone_parent(bone))
		var t := Transform3D.IDENTITY if parent < 0 else transforms[parent]
		var direction := Vector3.ZERO
		var side := 1.0 if bone.begins_with("Left") else -1.0
		if bone == "Hips" and pose != 2:
			t.origin = Vector3(0, -0.376, -0.115)
		elif bone == "Spine":
			var lean := [0.09, 0.34, 0.05][pose] as float
			t.basis = Basis(Vector3.RIGHT, lean)
			t.origin = transforms[parent] * pivot - t.basis * pivot
		elif bone.ends_with("UpperLeg") and pose != 2:
			direction = Vector3(0.11 * side, -0.116, 1)
		elif bone.ends_with("LowerLeg") and pose != 2:
			direction = Vector3(0.04 * side, -1, -0.06)
		elif bone.ends_with("Foot"):
			direction = Rig.bone_tail(bone) - pivot
		elif bone.ends_with("UpperArm"):
			direction = Vector3(0.10 * side, -1, 0.41)
			if pose == 1:
				direction = Vector3(0.06 * side, -1, 0.26)
			if pose == 2:
				direction = Vector3(0.15 * side, 0.84 if side > 0 else -0.42, 0.84)
		elif bone.ends_with("LowerArm"):
			direction = Vector3(-0.26 * side, -0.68, 1)
			if pose == 1:
				direction = Vector3(-0.60 * side, -0.91, 0.82)
			if pose == 2:
				direction = Vector3(-0.24 * side, 1, -0.15) if side > 0 else Vector3(0.18, 1, 0.50)
		if not direction.is_zero_approx():
			var rest := (Rig.bone_tail(bone) - pivot).normalized()
			t.basis = Basis(Quaternion(rest, direction.normalized()))
			if pose != 2 and bone.ends_with("LowerArm"):
				t.basis = Basis(direction.normalized(), side * 0.75) * t.basis
			t.origin = transforms[parent] * pivot - t.basis * pivot
		transforms.append(t)
	return transforms


func _pose_mesh(pose: int) -> Array:
	var transforms := _pose(pose)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	for part: String in PARTS:
		var source: ArrayMesh = load("res://assets/models/player/baked/" + part + ".res")
		for i in source.get_surface_count():
			var material := source.surface_get_material(i).resource_name
			if not PARTS[part].has(material):
				continue
			var arrays := source.surface_get_arrays(i)
			var remap := {}
			for v in _lod(source, i, PARTS[part][material]):
				if not remap.has(v):
					var p: Vector3 = arrays[Mesh.ARRAY_VERTEX][v]
					var n: Vector3 = arrays[Mesh.ARRAY_NORMAL][v]
					var mask := _tint(material, p)
					# Grow a short crop from the painted hairline.
					if material == "skin":
						p += n * mask.b * 0.035
					var pos := Vector3.ZERO
					var normal := Vector3.ZERO
					for k in range(v * 4, v * 4 + 4):
						var weight: float = arrays[Mesh.ARRAY_WEIGHTS][k]
						var transform := transforms[arrays[Mesh.ARRAY_BONES][k]]
						pos += (transform * p) * weight
						normal += (transform.basis * n) * weight
					remap[v] = vertices.size()
					vertices.append(pos)
					normals.append(normal.normalized())
					colors.append(mask)
					if material == "linen":
						uvs.append(Vector2(p.x, p.y))
					else:
						uvs.append(arrays[Mesh.ARRAY_TEX_UV][v] if arrays[Mesh.ARRAY_TEX_UV] != null else Vector2.ZERO)
				indices.append(remap[v])
	var result := []
	result.resize(Mesh.ARRAY_MAX)
	result[Mesh.ARRAY_VERTEX] = vertices
	result[Mesh.ARRAY_NORMAL] = normals
	result[Mesh.ARRAY_COLOR] = colors
	result[Mesh.ARRAY_TEX_UV] = uvs
	result[Mesh.ARRAY_INDEX] = indices
	return result


## Player regions have < 65,536 vertices. Packed LODs interleave a distance
## with its uint16 index buffer in the Godot 4.8 ArrayMesh resource.
func _lod(mesh: ArrayMesh, surface: int, limit: int) -> PackedInt32Array:
	var lods: Array = mesh.get("_surfaces")[surface].get("lods", [])
	for i in range(1, lods.size(), 2):
		var bytes: PackedByteArray = lods[i]
		if bytes.size() <= limit * 6 or i == lods.size() - 1:
			var indices := PackedInt32Array()
			for offset in range(0, bytes.size(), 2):
				indices.append(bytes.decode_u16(offset))
			return indices
	return mesh.surface_get_arrays(surface)[Mesh.ARRAY_INDEX]


func _tint(material: String, p: Vector3) -> Color:
	match material:
		"linen":
			return Color(1, 0, 0)
		"skin":
			var hair := smoothstep(1.636, 1.669, p.y - clampf(p.z - 0.05, -0.08, 0.08) * 0.98)
			return Color(0, 1 - hair, hair)
		"eye":
			return Color(0, 0, 0, 0)
		"wool":
			return Color(0.17, 0, 0.55)
		"iron":
			return Color(0, 0, 1)
	return Color(0, 0, 0.52)


## Orthographic, depth-tested raster of each mask. Include soft overhead
## lighting so the distant crowd still reads as individuals at a few pixels.
func _project(atlas: Image, arrays: Array, pose: int, view: int) -> void:
	var depth := PackedFloat32Array()
	depth.resize(CELL.x * CELL.y)
	depth.fill(-INF)
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var rotation := Basis(Vector3.UP, -view * TAU / VIEWS)
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for i in arrays[Mesh.ARRAY_VERTEX].size():
		var p: Vector3 = rotation * arrays[Mesh.ARRAY_VERTEX][i]
		var n: Vector3 = rotation * arrays[Mesh.ARRAY_NORMAL][i]
		vertices.append(Vector3((p.x + 0.6) * CELL.x / 1.2, (2.30 - p.y) * CELL.y / 2.4, p.z))
		var tint: Color = arrays[Mesh.ARRAY_COLOR][i]
		colors.append(tint * clampf(0.61 + n.y * 0.40 + n.z * 0.21, 0.18, 1))
	for i in range(0, indices.size(), 3):
		var a := vertices[indices[i]]
		var b := vertices[indices[i + 1]]
		var c := vertices[indices[i + 2]]
		var u := Vector2(b.x - a.x, b.y - a.y)
		var v := Vector2(c.x - a.x, c.y - a.y)
		var area := u.cross(v)
		if absf(area) < 0.00001:
			continue
		var low := a.min(b).min(c)
		var high := a.max(b).max(c)
		for y in range(maxi(0, floori(low.y)), mini(CELL.y, ceili(high.y))):
			for x in range(maxi(0, floori(low.x)), mini(CELL.x, ceili(high.x))):
				var d := Vector2(x + 0.5 - a.x, y + 0.5 - a.y)
				var wb := d.cross(v) / area
				var wc := u.cross(d) / area
				var wa := 1.0 - wb - wc
				var z := a.z * wa + b.z * wb + c.z * wc
				var pixel := y * CELL.x + x
				if minf(wa, minf(wb, wc)) >= 0.0 and z > depth[pixel]:
					depth[pixel] = z
					var mask := colors[indices[i]] * wa + colors[indices[i + 1]] * wb + colors[indices[i + 2]] * wc
					mask.a = 1.0
					atlas.set_pixel(view * CELL.x + x, pose * CELL.y + y, mask)
