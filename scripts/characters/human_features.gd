class_name HumanFeatures
extends Resource
## Reproducible proportions for characters built on PlayerRig. Morph controls
## use -1..1 around the baked human. Skin scales never change joint reach.

enum Beard { SHAVED, SHORT, FULL }

@export_group("Build")
@export_range(-1, 1) var shoulders := 0.0
@export_range(-1, 1) var chest := 0.0
@export_range(-1, 1) var waist := 0.0
@export_range(-1, 1) var arms := 0.0
@export_range(-1, 1) var legs := 0.0

@export_group("Face")
@export_range(-1, 1) var jaw_width := 0.0
@export_range(-1, 1) var chin_length := 0.0
@export_range(-1, 1) var cheekbones := 0.0
@export_range(-1, 1) var brow := 0.0
@export_range(-1, 1) var brow_arch := 0.0
@export_range(-1, 1) var nose_width := 0.0
@export_range(-1, 1) var nose_profile := 0.0
@export_range(-1, 1) var mouth_width := 0.0
@export var complexion := Color(0.88, 0.80, 0.75)
@export var hair := Color(0.16, 0.105, 0.065)
@export var iris := Color("825532")
@export var beard := Beard.FULL

const HEAD := preload("res://assets/models/player/baked/head.res")
const SKIN := preload("res://assets/models/player/baked/mat_skin.tres")
const IRIS := [
	Color("593723"), Color("825532"), Color("966134"), Color("68633d"),
	Color("495a45"), Color("446482"), Color("788488"),
]
const HAIR := [
	Color("211b18"), Color("352117"), Color("563529"), Color("79402c"),
	Color("887054"), Color("b89d77"), Color("645e59"), Color("978f83"),
]


static func apply(model: PlayerAppearance, seed_value: int) -> void:
	from_seed(seed_value).fit(model)


static func from_seed(seed_value: int) -> HumanFeatures:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var result := HumanFeatures.new()
	# Correlated muscle groups, with room for a lean waist on a broad frame.
	var build := rng.randf_range(-1, 1)
	result.shoulders = build * 0.65 + rng.randf_range(-0.35, 0.35)
	result.chest = build * 0.7 + rng.randf_range(-0.3, 0.3)
	result.arms = build * 0.75 + rng.randf_range(-0.25, 0.25)
	result.legs = build * 0.55 + rng.randf_range(-0.45, 0.45)
	result.waist = build * 0.3 + rng.randf_range(-0.7, 0.7)
	result.jaw_width = rng.randf_range(-1, 1)
	result.chin_length = rng.randf_range(-1, 1)
	result.cheekbones = rng.randf_range(-1, 1)
	result.brow = rng.randf_range(-1, 1)
	result.nose_width = rng.randf_range(-1, 1)
	result.nose_profile = rng.randf_range(-1, 1)
	result.mouth_width = rng.randf_range(-1, 1)
	result.complexion = Color("845640").lerp(Color("fceadf"), rng.randf())
	result.hair = HAIR[rng.randi_range(0, HAIR.size() - 1)]
	result.beard = rng.randi_range(Beard.SHAVED, Beard.FULL) as Beard
	result.iris = IRIS[rng.randi_range(0, IRIS.size() - 1)]
	result.brow_arch = rng.randf_range(-1, 1)
	return result


## All clothing follows the same bone skin scales, including later equipment.
## The head is unique. Material overrides keep all other meshes shared.
func fit(model: PlayerAppearance) -> void:
	var rig := model.skeleton
	_scale(rig, "UpperChest", shoulders * 0.13, chest * 0.14)
	_scale(rig, "Chest", chest * 0.13, chest * 0.15)
	_scale(rig, "Spine", waist * 0.14, waist * 0.16)
	_scale(rig, "Hips", waist * 0.07, waist * 0.08)
	_scale(rig, "Neck", arms * 0.08, arms * 0.08)
	for side in ["Left", "Right"]:
		_scale(rig, side + "Shoulder", arms * 0.12, shoulders * 0.17)
		_scale(rig, side + "UpperArm", arms * 0.18, arms * 0.18)
		_scale(rig, side + "LowerArm", arms * 0.10, arms * 0.10)
		_scale(rig, side + "UpperLeg", legs * 0.13, legs * 0.13)
		_scale(rig, side + "LowerLeg", legs * 0.09, legs * 0.09)

	var skin := SKIN.duplicate() as ShaderMaterial
	skin.set_shader_parameter("tint", complexion)
	var head := rig.get_node("Head") as MeshInstance3D
	# Changing beard style can renumber the eye and skin surfaces.
	for i in head.mesh.get_surface_count():
		head.set_surface_override_material(i, null)
	head.mesh = _portrait()
	for region in ["Head", "Hands", "Torso", "Legs", "Feet", "Hair"]:
		var part := rig.get_node(region) as MeshInstance3D
		for i in part.mesh.get_surface_count():
			var material := part.mesh.surface_get_material(i) as ShaderMaterial
			match material.resource_name:
				"skin":
					part.set_surface_override_material(i, skin)
				"eye":
					var eye := material.duplicate() as ShaderMaterial
					eye.set_shader_parameter("iris_pigment", iris)
					part.set_surface_override_material(i, eye)
				"hair", "beard", "beard_shell", "brow":
					part.set_surface_override_material(i, _dyed(material))


func _scale(rig: Skeleton3D, bone: String, width: float, depth: float) -> void:
	rig.set_bone_skin_scale(rig.find_bone(bone), Vector3(1.0 + width, 1, 1.0 + depth))


func _dyed(material: ShaderMaterial) -> ShaderMaterial:
	var copy := material.duplicate() as ShaderMaterial
	var shade := hair.darkened(0.25) if material.resource_name == "brow" else hair
	if material.next_pass:
		copy.next_pass = material.next_pass.duplicate()
	var layer := copy
	while layer:
		layer.set_shader_parameter("hair_color", shade)
		layer.set_shader_parameter("tip_color", shade.lerp(Color("eed9b5"), 0.16))
		layer = layer.next_pass as ShaderMaterial
	return copy


## Displacement in millimetres around landmarks on the baked MakeHuman mesh.
## Smooth falloff to zero at the neck, temples, scalp, ears and eye sockets.
## The same displacement fits beard follicles, brows and skin together.
func _offset(p: Vector3) -> Vector3:
	var x := absf(p.x)
	var y := p.y
	var front := smoothstep(65, 115, p.z) * (1.0 - smoothstep(59, 77, x))
	if front == 0 or y <= 1555 or y >= 1735:
		return Vector3.ZERO
	var d := Vector3.ZERO
	if y < 1650:
		var lower := smoothstep(1555, 1580, y) * (1.0 - smoothstep(1600, 1650, y))
		d.x += jaw_width * 7.5 * lower * smoothstep(0, 46, x)
		d.y -= chin_length * 6.0 * lower * (1.0 - smoothstep(15, 55, x))
		d.z += chin_length * 3.0 * lower
		d.x += mouth_width * 4.0 * smoothstep(0, 28, x) * (1.0 - smoothstep(28, 50, x)) \
				* (1.0 - smoothstep(4, 20, absf(y - 1619)))
	if y > 1615 and y < 1680:
		var cheek := (1.0 - smoothstep(0, 32, absf(y - 1647))) * smoothstep(20, 49, x)
		d.x += cheekbones * 5.0 * cheek
		d.z += cheekbones * 4.0 * cheek
		var nose := smoothstep(1627, 1644, y) * (1.0 - smoothstep(1650, 1678, y)) \
				* (1.0 - smoothstep(17, 32, x)) * smoothstep(138, 158, p.z)
		d.x += nose_width * 3.5 * nose * smoothstep(0, 15, x)
		d.z += nose_profile * 6.0 * nose * (1.0 - smoothstep(0, 23, x))
	if y > 1695:
		var ridge := smoothstep(1695, 1706, y) * (1.0 - smoothstep(1706, 1735, y))
		d.y += brow_arch * 3.0 * ridge * (1.0 - smoothstep(4, 26, absf(x - 40)))
		d.z += brow * 3.0 * ridge
		d.y -= brow * 2.0 * ridge * (1.0 - smoothstep(9, 45, x))
	d.x *= signf(p.x)
	return d * front


# Read back the baked mesh only once. Each spawn copies the outer array,
# then duplicates only the packed channels it actually writes to.
static var _base_arrays := {}
static var _lod_cache := {}


func _portrait() -> ArrayMesh:
	var result := ArrayMesh.new()
	for i in HEAD.get_surface_count():
		var part := HEAD.surface_get_name(i)
		if (part == "beard" and beard != Beard.FULL) or (part == "beard_shell" and beard == Beard.SHAVED):
			continue
		if not _base_arrays.has(i):
			_base_arrays[i] = HEAD.surface_get_arrays(i)
		var arrays: Array = _base_arrays[i].duplicate()
		if part in ["skin", "beard", "beard_shell", "brow"]:
			_sculpt(arrays, part)
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], _lods(i))
		var index := result.get_surface_count() - 1
		result.surface_set_name(index, part)
		result.surface_set_material(index, HEAD.surface_get_material(i))
	return result


func _sculpt(arrays: Array, part: String) -> void:
	var skin := part == "skin"
	var facial_hair := part == "beard_shell" or part == "beard"
	var trim := part == "beard_shell" and beard == Beard.SHORT
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var uv2: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2] if trim else PackedVector2Array()
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR].duplicate()
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX].duplicate()
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL].duplicate()
	var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT].duplicate()
	for i in positions.size():
		if trim:
			# Shell UVs store the undeformed follicle position.
			var root := Vector3(uv[i].x, uv[i].y, uv2[i].x)
			positions[i] = root.lerp(positions[i], 0.38)
		var p := positions[i] * 1000.0
		if facial_hair and p.z > 120 and absf(p.x) < 45:
			p = _fit_moustache(p)
			positions[i] = p * 0.001
		if skin and p.y > 1550 and p.y < 1726 and p.z > 20:
			colors[i] = _stubble(p, colors[i])
		var offset := _offset(p)
		if offset == Vector3.ZERO:
			continue
		positions[i] += offset * 0.001
		if skin:
			# Follow the deformation along the surface, preserving smooth
			# shading across UV seams and the orientation of the pore map.
			var k := i * 4
			var t := Vector3(tangents[k], tangents[k + 1], tangents[k + 2])
			var b := normals[i].cross(t)
			b += _offset(p + b) - offset
			t = (t + _offset(p + t) - offset).normalized()
			normals[i] = t.cross(b).normalized()
			tangents[k] = t.x
			tangents[k + 1] = t.y
			tangents[k + 2] = t.z
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents


## The baked beard follows the jaw marker. Lift its opening to the actual
## lip line and follow the convex profile from the chin to the philtrum.
func _fit_moustache(p: Vector3) -> Vector3:
	var centre := (1.0 - smoothstep(16, 45, absf(p.x))) * smoothstep(120, 144, p.z)
	var lift := smoothstep(1570, 1597, p.y) * (1.0 - smoothstep(1609, 1638, p.y))
	var upper := smoothstep(1599, 1613, p.y)
	return p + centre * lift * Vector3(0, 15, lerpf(0.0, 5.0, upper))


## The base model has dark beard roots baked into the skin. Repaint the
## mouth at its actual position and grade the shadow by cut and hair colour.
func _stubble(p: Vector3, paint: Color) -> Color:
	var side := smoothstep(48, 60, absf(p.x))
	var zone := smoothstep(25, 55, p.z) * (1.0 - smoothstep(1655, 1680, p.y - 20 * side))
	if p.y > 1695:
		# Clear the old brow paint above the textured brow cards.
		var brow_zone := smoothstep(1692, 1704, p.y) * (1.0 - smoothstep(1715, 1726, p.y))
		return paint.lerp(Color(1.0, 0.95, 0.91, paint.a), 0.88 * brow_zone * smoothstep(120, 145, p.z))
	if zone <= 0.0:
		return paint
	var lips := Vector2(p.x / 27.0, (p.y - 1618.0) / 10.5).length()
	var lip := (1.0 - smoothstep(0.48, 1.05, lips)) * smoothstep(130, 149, p.z)
	var bare := Color(0.99, 0.94, 0.92, paint.a).lerp(Color(0.91, 0.64, 0.64, paint.a), lip)
	var slit := 1.0 - smoothstep(0.6, 2.3, absf(p.y - 1618))
	bare = bare.darkened(0.58 * slit * lip)
	var amount := 1.0 - smoothstep(0.21, 0.99, paint.r)
	var chin := smoothstep(1572, 1587, p.y) * (1.0 - smoothstep(1599, 1614, p.y))
	amount = maxf(amount, chin * (1.0 - smoothstep(20, 39, absf(p.x))))
	var shadow := 0.065 if beard == Beard.SHAVED else (0.32 if beard == Beard.SHORT else 0.59)
	var shaded := bare.lerp(hair, amount * shadow * (1.0 - lip))
	shaded.a = paint.a
	return paint.lerp(shaded, zone)


## Reuse the decimated index buffers, including hand-picked beard card LODs.
## RenderingServer exposes their indices as unsigned 16-bit for small meshes.
static func _lods(surface: int) -> Dictionary:
	if not _lod_cache.has(surface):
		var lods := {}
		var source := RenderingServer.mesh_get_surface(HEAD.get_rid(), surface)
		for level in source.get("lods", []):
			var bytes: PackedByteArray = level.index_data
			var indices := PackedInt32Array()
			if source.vertex_count < 65536:
				indices.resize(bytes.size() / 2)
				for i in indices.size():
					indices[i] = bytes.decode_u16(i * 2)
			else:
				indices = bytes.to_int32_array()
			lods[level.edge_length] = indices
		_lod_cache[surface] = lods
	return _lod_cache[surface]
