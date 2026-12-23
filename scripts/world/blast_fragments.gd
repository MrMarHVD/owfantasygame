extends RefCounted
## Geometry and finishes shared by blasts. Never mutate a prototype to tint a
## new blast. Fragments in flight may still be using the same prototype.

const VARIANTS := 12

## sRGB means of the diffuse tiles. Remove the base dye in linear space
## when applying a local paint sample. Preserve cracks, fibres and grain.
const MEANS := {
	&"stone": Color("6c6957"),
	&"earth": Color("6b5944"),
	&"sand": Color("886b53"),
	&"wood": Color("6b6158"),
	&"plaster": Color("857e74"),
	&"cloth": Color("92aace"),
	&"foliage": Color("98835a"),
}

static var _meshes: Dictionary[StringName, Array] = {}
static var _hulls: Dictionary[Mesh, ConvexPolygonShape3D] = {}


static func hull(mesh: Mesh) -> ConvexPolygonShape3D:
	return _hulls.get(mesh)


static func pieces(material: StringName) -> Array:
	if _meshes.has(material):
		return _meshes[material]
	var finish := _finish(material)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(material)
	var variants: Array[Mesh] = []
	for i in VARIANTS:
		var mesh: Mesh
		if material in [&"foliage", &"cloth"]:
			mesh = _scrap(rng, material == &"foliage", finish)
		else:
			mesh = _chip(rng, material, finish)
		variants.append(mesh)
		_hulls[mesh] = mesh.create_convex_shape()
	_meshes[material] = variants
	return variants


static func tinted(prototype: Mesh, tint: Color, material: StringName) -> Material:
	if tint.a <= 0:
		return null
	var finish := prototype.surface_get_material(0).duplicate() as StandardMaterial3D
	var mean: Color = MEANS.get(material, Color.WHITE)
	finish.albedo_color = (Color(tint, 1).srgb_to_linear() / mean.srgb_to_linear()).linear_to_srgb()
	return finish


static func _finish(material: StringName) -> StandardMaterial3D:
	var finish := StandardMaterial3D.new()
	finish.vertex_color_use_as_albedo = true
	finish.uv1_triplanar = true
	finish.uv1_scale = Vector3.ONE * .39
	finish.normal_enabled = true
	match material:
		&"wood":
			finish.albedo_texture = preload("res://assets/textures/highroad_village/rough_wood_diff_1k.jpg")
			finish.normal_texture = preload("res://assets/textures/highroad_village/rough_wood_nor_gl_1k.jpg")
			finish.roughness_texture = preload("res://assets/textures/highroad_village/rough_wood_rough_1k.jpg")
			finish.albedo_color = Color("ffcb92")
		&"stone":
			finish.albedo_texture = preload("res://assets/textures/terrain/mossy_rock_diff_2k.jpg")
			finish.normal_texture = preload("res://assets/textures/terrain/mossy_rock_nor_gl_2k.jpg")
			finish.roughness_texture = preload("res://assets/textures/terrain/mossy_rock_rough_2k.jpg")
		&"plaster":
			finish.albedo_texture = preload("res://assets/textures/highroad_village/worn_mossy_plasterwall_diff_1k.jpg")
			finish.normal_texture = preload("res://assets/textures/highroad_village/sandstone_cracks_nor_gl_1k.jpg")
			finish.normal_scale = .6
		&"sand":
			finish.albedo_texture = preload("res://assets/textures/highroad_lane/rocky_trail_02_diff_2k.jpg")
			finish.normal_texture = preload("res://assets/textures/highroad_lane/rocky_trail_02_nor_gl_2k.jpg")
			finish.roughness_texture = preload("res://assets/textures/highroad_lane/rocky_trail_02_arm_1k.jpg")
			finish.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
			finish.albedo_color = Color(1.5, 1.3, 1.08)
		&"metal":
			finish.albedo_color = Color("918c81")
			finish.normal_texture = preload("res://assets/textures/highroad_village/sandstone_cracks_nor_gl_1k.jpg")
			finish.normal_scale = .22
			finish.metallic = .86
			finish.roughness = .29
		&"ice", &"glass":
			finish.albedo_color = Color("b0e7fb") if material == &"ice" else Color("8ca6bb")
			finish.normal_texture = preload("res://assets/textures/highroad_village/sandstone_cracks_nor_gl_1k.jpg")
			finish.normal_scale = .13
			finish.roughness = .14
			finish.metallic_specular = .74
			finish.rim_enabled = true
			finish.rim = .62
		&"foliage":
			finish.albedo_texture = preload("res://assets/textures/terrain/leafy_grass_diff_2k.jpg")
			finish.normal_texture = preload("res://assets/textures/terrain/leafy_grass_nor_gl_2k.jpg")
			finish.uv1_scale = Vector3.ONE * .07
			finish.normal_scale = .38
			finish.cull_mode = BaseMaterial3D.CULL_DISABLED
			finish.albedo_color = Color(.85, 1.26, .75)
		&"cloth":
			finish.cull_mode = BaseMaterial3D.CULL_DISABLED
			finish.albedo_texture = preload("res://assets/textures/clothing/linen_albedo.jpg")
			finish.normal_texture = preload("res://assets/textures/clothing/linen_normal.png")
		_:
			finish.albedo_texture = preload("res://assets/textures/terrain/forest_ground_04_diff_2k.jpg")
			finish.normal_texture = preload("res://assets/textures/terrain/forest_ground_04_nor_gl_2k.jpg")
			finish.roughness_texture = preload("res://assets/textures/terrain/forest_ground_04_rough_2k.jpg")
	return finish


## Creased fabric or a folded leaf. A curved centre vein keeps the silhouette
## readable when the fragment tumbles through the player's line of sight.
static func _scrap(rng: RandomNumberGenerator, leaf: bool, finish: Material) -> Mesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(finish)
	var width := rng.randf_range(.16, .32)
	var curl := rng.randf_range(-.24, .28)
	var shade := rng.randf_range(.6, 1.0)
	var last: Array[Vector3] = []
	for i in 7:
		var t := i / 6.0
		var span := width * (maxf(.018, sin(t * PI)) if leaf else rng.randf_range(.61, 1.15))
		var middle := Vector3(curl * t * t, t - .5, .12 * sin(5 * t))
		var row: Array[Vector3] = [middle + Vector3(-span, -.03, curl * t), middle,
				middle + Vector3(span, rng.randf_range(-.07, .06), .12 - curl * t)]
		if i > 0:
			for side in 2:
				for k in [side, side + 1, side + 3, side + 3, side + 1, side + 4]:
					var j: int = k % 3
					var value := shade * (1.18 if j == 1 else .74) * (.71 + .37 * t)
					surface.set_color(Color(value, value, value))
					surface.add_vertex(last[j] if k < 3 else row[j])
		last = row
	surface.generate_normals()
	return surface.commit()


static func _chip(rng: RandomNumberGenerator, material: StringName, finish: Material) -> Mesh:
	var wood := material == &"wood"
	var sides := rng.randi_range(6, 10)
	var size := Vector3(.5, rng.randf_range(.25, .51), rng.randf_range(.23, .48))
	match material:
		&"wood":
			size = Vector3(rng.randf_range(.04, .13), .82, rng.randf_range(.03, .08))
		&"metal", &"plaster", &"glass":
			size = Vector3(.5, rng.randf_range(.024, .089), rng.randf_range(.16, .42))
			sides = rng.randi_range(4, 7)
		&"ice":
			size = Vector3(.17, rng.randf_range(.42, .82), .14)
			sides = rng.randi_range(4, 6)
	var points := PackedVector3Array()
	# Two broken ends around a wider waist. Long splits tear at different
	# heights along the grain, while rock fractures in shallower planes.
	for row in 3:
		for i in sides:
			var angle := TAU * (i + rng.randf_range(-.16, .16)) / sides
			var width := rng.randf_range(.77, 1.12)
			var height := rng.randf_range(-.18, .18)
			if row != 1:
				width *= .83 if wood else .68
				height = (row - 1) * rng.randf_range(.36 if wood else .58, 1.13)
			if material == &"ice" and row == 2:
				width *= .26
			var p := size * Vector3(cos(angle) * width, height, sin(angle) * width)
			if material == &"metal":
				p.y += .45 * p.x * p.x
			points.append(p)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(finish)
	surface.set_smooth_group(0 if material in [&"sand", &"earth"] else -1)
	var value := rng.randf_range(.64, .95)
	for i in sides:
		var j := (i + 1) % sides
		for row in 2:
			var k := row * sides
			var tint := value * rng.randf_range(.77, 1.04)
			surface.set_color(Color(tint, tint, tint))
			for idx in [i, j, i + sides, i + sides, j, j + sides]:
				surface.add_vertex(points[k + idx])
		surface.set_color(Color.WHITE)
		for p in [Vector3.DOWN * size.y * .86, points[j], points[i],
				Vector3.UP * size.y * .92, points[2 * sides + i], points[2 * sides + j]]:
			surface.add_vertex(p)
	surface.generate_normals()
	return surface.commit()


## Aggregate left embedded in the torn face. Batch the short, irregular
## projections so a later strike can cut them off like the parent surface.
static func broken_stone(parent: Node3D, point: Vector3, radius: float, edges: Array, tint: Color) -> void:
	if edges.is_empty():
		return
	var parts := pieces(&"stone")
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(point)
	var output := SurfaceTool.new()
	output.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cells := {}
	var inverse := parent.global_transform.affine_inverse()
	var pitch := minf(.25, radius * .16)
	for edge in edges:
		var span: Vector3 = edge.b - edge.a
		var count := ceili(span.length() / pitch)
		for i in count:
			var p: Vector3 = edge.a + span * ((i + .5) / count)
			var cell := Vector3i(((p - point) / pitch).floor())
			if cells.has(cell):
				continue
			cells[cell] = true
			var size := pitch * rng.randf_range(.73, 2.05)
			var axis := span.normalized()
			var pose := Transform3D(Basis(axis, rng.randf() * TAU).scaled(Vector3.ONE * size), p)
			output.append_from(parts[rng.randi() % parts.size()], 0, inverse * pose)
		if cells.size() >= 150:
			break
	if cells.is_empty():
		return
	var ledge := MeshInstance3D.new()
	ledge.name = "BrokenStone"
	ledge.mesh = output.commit()
	ledge.material_override = tinted(parts[0], tint, &"stone")
	ledge.visibility_range_end = 65
	ledge.set_meta(&"broken_edge", true)
	parent.add_child(ledge)
