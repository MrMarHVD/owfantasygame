extends RefCounted
## Recut the fitted wool and leather at bake time. Keep the original UVs,
## bindings and cloth chains so the embroidery and spring tabs follow the cut.

static func bake(path: String) -> int:
	for id in ["leather_tunic", "wool_cape"]:
		var base := load("res://assets/models/clothing/%s/%s_mesh.res" % [id, id]) as ArrayMesh
		var fitted := recut(base, id == "wool_cape")
		fitted.generate_lods(25.0, 60.0, [])
		var error := ResourceSaver.save(fitted.get_mesh(), path + id + ".res")
		if error != OK:
			return error
	return OK


static func recut(base: ArrayMesh, cape: bool) -> ImporterMesh:
	var fitted := ImporterMesh.new()
	var flags := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) \
			| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	for i in base.get_surface_count():
		var arrays := base.surface_get_arrays(i)
		var part := base.surface_get_name(i)
		if part == "skin":
			continue # Exposed skin is copied from the fitted body separately.
		_tailor(arrays, cape, part in ["belt", "brass", "iron", "cord"])
		fitted.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
				base.surface_get_material(i), part, flags)
	return fitted


static func _tailor(arrays: Array, cape: bool, belt: bool) -> void:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
	for i in points.size():
		var p := points[i]
		var origin := _cut(p, cape, belt)
		var t := Vector3(tangents[4*i], tangents[4*i+1], tangents[4*i+2])
		var b := normals[i].cross(t)
		t = (_cut(p + t * .0005, cape, belt) - origin).normalized()
		b = _cut(p + b * .0005, cape, belt) - origin
		points[i] = origin
		normals[i] = t.cross(b).normalized()
		for j in 3:
			tangents[4*i+j] = t[j]
			arrays[Mesh.ARRAY_CUSTOM0][4*i+j] = origin[j]
			arrays[Mesh.ARRAY_CUSTOM1][4*i+j] = normals[i][j]
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents


static func _cut(p: Vector3, cape: bool, belt: bool) -> Vector3:
	var x := absf(p.x)
	var y := p.y
	if cape:
		var mantle := smoothstep(1.20, 1.46, y) * smoothstep(.07, .21, x)
		p.x *= 1.0 - .10 * mantle
		p.y -= .018 * mantle
		return p
	# The clasp, bag and free belt end hang together from the raised belt.
	if belt:
		p.y += .034
		p.x *= .85
		p.z *= .87
		p.z -= .018 * smoothstep(.048, .09, x) * smoothstep(.11, .225, p.z) * (1.0 - smoothstep(1.075, 1.155, y))
		return p
	var trunk := 1.0 - smoothstep(.225, .31, x)
	var belt_line := 1.0 - smoothstep(.025, .18, absf(y - 1.11))
	var waist := 1.0 - smoothstep(.03, .208, absf(y - 1.14))
	var rib := 1.0 - smoothstep(.035, .19, absf(y - 1.31))
	var hip := 1.0 - smoothstep(.025, .16, absf(y - .91))
	var shoulder := smoothstep(1.39, 1.52, y) * smoothstep(.085, .225, x)
	var front := smoothstep(.04, .125, p.z) * (1.0 - smoothstep(.11, .19, x))
	# Wool spans the bust as one panel and falls back into the high waist.
	var bust := 1.0 - smoothstep(.019, .158, absf(y - 1.328))
	var drape := 1.0 - smoothstep(.0, .115, absf(x - .071))
	p.x *= 1.0 + trunk * (.045 * hip - .145 * waist - .089 * rib)
	p.y += trunk * .034 * belt_line - .013 * shoulder
	p.z *= 1.0 - trunk * (.13 * waist + .05 * rib)
	p.z += front * bust * (.029 + .014 * drape)
	return p
