class_name HumanFeatures
extends Resource
## Reproducible proportions for characters built on PlayerRig. Morph controls
## use -1..1 around the baked human. Skin scales never change joint reach.

enum BodyType { MALE, FEMALE }
enum Beard { SHAVED, SHORT, FULL }

@export_group("Build")
@export var body_type := BodyType.MALE:
	set(value):
		body_type = value
		if value == BodyType.FEMALE:
			beard = Beard.SHAVED
@export_range(-1, 1, 0.01) var shoulders := 0.0
@export_range(-1, 1, 0.01) var chest := 0.0
@export_range(-1, 1, 0.01) var waist := 0.0
@export_range(-1, 1, 0.01) var arms := 0.0
@export_range(-1, 1, 0.01) var legs := 0.0

@export_group("Jaw and cheeks")
@export_range(-1, 1, 0.01) var jaw_width := 0.0
@export_range(-1, 1, 0.01) var chin_length := 0.0
@export_range(-1, 1, 0.01) var chin_width := 0.0
@export_range(-1, 1, 0.01) var chin_projection := 0.0
@export_range(-1, 1, 0.01) var cheekbones := 0.0
@export_range(-1, 1, 0.01) var cheek_fullness := 0.0

@export_group("Eyes and brows")
@export_range(-1, 1, 0.01) var eye_spacing := 0.0
@export_range(-1, 1, 0.01) var eye_height := 0.0
@export_range(-1, 1, 0.01) var brow := 0.0
@export_range(-1, 1, 0.01) var brow_arch := 0.0
@export var iris := Color("825532")

@export_group("Nose")
@export_range(-1, 1, 0.01) var nose_width := 0.0
@export_range(-1, 1, 0.01) var nose_profile := 0.0
@export_range(-1, 1, 0.01) var nose_length := 0.0
@export_range(-1, 1, 0.01) var nose_bridge := 0.0

@export_group("Mouth")
@export_range(-1, 1, 0.01) var mouth_width := 0.0
@export_range(-1, 1, 0.01) var mouth_height := 0.0
@export_range(-1, 1, 0.01) var lip_fullness := 0.0
@export_range(-1, 1, 0.01) var mouth_corners := 0.0

@export_group("Skin")
@export var complexion := Color(0.82, 0.75, 0.70)
@export_range(-1, 1, 0.01) var wrinkles := 0.0
@export_range(-1, 1, 0.01) var freckles := 0.0

@export_group("Hair")
@export var hair := Color(0.16, 0.105, 0.065)
@export var beard := Beard.FULL:
	set(value):
		beard = Beard.SHAVED if body_type == BodyType.FEMALE else value

const HEAD := preload("res://assets/models/player/baked/head.res")
const FEMALE_HEAD := preload("res://assets/models/player/baked/female/head.res")
const FEMALE_CLOTHES := {
	&"leather_tunic": preload("res://assets/models/player/baked/female/leather_tunic.res"),
	&"wool_cape": preload("res://assets/models/player/baked/female/wool_cape.res"),
}
const BODY_REGIONS := [
	{
		"Hair": preload("res://assets/models/player/baked/hair.res"),
		"Torso": preload("res://assets/models/player/baked/torso.res"),
		"Legs": preload("res://assets/models/player/baked/legs.res"),
		"FeetCloth": preload("res://assets/models/player/baked/feet_cloth.res"),
	},
	{
		"Hair": preload("res://assets/models/player/baked/female/hair.res"),
		"Torso": preload("res://assets/models/player/baked/female/torso.res"),
		"Legs": preload("res://assets/models/player/baked/female/legs.res"),
		"FeetCloth": preload("res://assets/models/player/baked/female/feet_cloth.res"),
	},
]
const SKIN := preload("res://assets/models/player/baked/mat_skin.tres")
const IRIS := [
	Color("593723"), Color("825532"), Color("966134"), Color("68633d"),
	Color("495a45"), Color("446482"), Color("788488"),
]
const HAIR := [
	Color("211b18"), Color("352117"), Color("563529"), Color("79402c"),
	Color("887054"), Color("b89d77"), Color("645e59"), Color("978f83"),
]

static var _controls: Dictionary = {}


## Use the exported properties as the single list of designer controls.
## Keys double as saved Resource fields. Keep the artist's grouping and order.
static func controls() -> Dictionary:
	if _controls.is_empty():
		var defaults := HumanFeatures.new()
		var section := ""
		for field in defaults.get_property_list():
			if field.usage & PROPERTY_USAGE_GROUP:
				section = field.name
			if not (field.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and field.usage & PROPERTY_USAGE_EDITOR):
				continue
			var key := String(field.name)
			var control := {"label": key.capitalize(), "group": section,
					"type": field.type, "default": defaults.get(key)}
			if field.hint == PROPERTY_HINT_RANGE:
				var limits := String(field.hint_string).split_floats(",")
				control.merge({"min": limits[0], "max": limits[1], "step": limits[2]})
			elif field.hint == PROPERTY_HINT_ENUM:
				control["options"] = {}
				for pair in String(field.hint_string).split(","):
					control.options[pair.get_slice(":", 1).to_int()] = pair.get_slice(":", 0)
			_controls[key] = control
	return _controls.duplicate(true)


## Apply edits through the same bounds as the inspector. Leave the previous
## value intact for unknown keys, invalid colours or unavailable options.
func set_control(key: String, value: Variant) -> bool:
	if _controls.is_empty():
		controls()
	if not _controls.has(key):
		return false
	var control: Dictionary = _controls[key]
	match control.type:
		TYPE_FLOAT:
			if typeof(value) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(value):
				return false
			value = clampf(value, control.min, control.max)
		TYPE_COLOR:
			if not value is Color or not Vector3(value.r, value.g, value.b).is_finite():
				return false
			value = Color(value.r, value.g, value.b).clamp()
		TYPE_INT:
			if not value is int or not control.options.has(value):
				return false
			if key == "beard" and body_type == BodyType.FEMALE and value != Beard.SHAVED:
				return false
		_:
			return false
	set(key, value)
	return true


static func apply(model: PlayerAppearance, seed_value: int) -> void:
	from_seed(seed_value).fit(model)


## Separate roll, independent of facial features, role and kit.
static func for_npc(seed_value: int) -> HumanFeatures:
	var female := (hash([seed_value, &"body"]) & 1) != 0
	return from_seed(seed_value, BodyType.FEMALE if female else BodyType.MALE)


static func from_seed(seed_value: int, body: BodyType = BodyType.MALE) -> HumanFeatures:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var result := HumanFeatures.new()
	result.body_type = body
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
	# Preserve the original rolls above. Each additional trait has its own
	# random stream so adding or reordering controls cannot reroll a face.
	for key in ["chin_width", "chin_projection", "cheek_fullness", "eye_spacing",
			"eye_height", "nose_length", "nose_bridge", "mouth_height", "lip_fullness",
			"mouth_corners", "wrinkles", "freckles"]:
		rng.seed = hash([seed_value, key])
		result.set(key, rng.randf_range(-1.0, 1.0))
	return result


## All clothing follows the same bone skin scales, including later equipment.
## The head is unique. Material overrides keep all other meshes shared.
func fit(model: PlayerAppearance) -> void:
	# A preset can be shared by several actors. Edits stay local to this model.
	if model.features != self:
		model.features = duplicate() as HumanFeatures
	var rig := model.skeleton
	var skin := SKIN.duplicate() as ShaderMaterial
	skin.set_shader_parameter("tint", complexion)
	skin.set_shader_parameter("wrinkles", wrinkles)
	skin.set_shader_parameter("freckles", freckles)
	var stubble := 0.0 if beard == Beard.SHAVED else 1.0 - hair.get_luminance() * 0.75
	skin.set_shader_parameter("stubble_strength", stubble)
	fit_rig(rig, skin)
	# Shape the common wardrobe along with the body. Preserve joint reach.
	var female := body_type == BodyType.FEMALE
	var taper := 0.105 if female else 0.0
	_scale(rig, "UpperChest", shoulders * 0.13 - taper, chest * 0.14)
	_scale(rig, "Chest", chest * 0.13 - taper, chest * 0.15)
	_scale(rig, "Spine", waist * 0.14 - taper, waist * 0.16 - taper * 0.7)
	_scale(rig, "Hips", waist * 0.07 + taper * 0.65, waist * 0.08)
	_scale(rig, "Neck", arms * 0.08 - taper, arms * 0.08 - taper)
	for side in ["Left", "Right"]:
		var clavicle := rig.find_bone(side + "Shoulder")
		var span := rig.get_bone_rest(rig.find_bone(side + "UpperArm")).origin.length()
		var ratio := span / PlayerRig.rest_local(side + "UpperArm").origin.length() if female else 1.0
		rig.set_bone_skin_scale(clavicle, Vector3(1.0 + arms * 0.12 - taper, ratio,
				1.0 + shoulders * 0.17 - taper))
		_scale(rig, side + "UpperArm", arms * 0.18 - 1.45 * taper, arms * 0.18 - 1.45 * taper)
		_scale(rig, side + "LowerArm", arms * 0.10 - taper, arms * 0.10 - taper)
		rig.set_bone_skin_scale(rig.find_bone(side + "Hand"), Vector3.ONE * (1.0 - .65 * taper))
		_scale(rig, side + "UpperLeg", legs * 0.13, legs * 0.13)
		_scale(rig, side + "LowerLeg", legs * 0.09, legs * 0.09)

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


func fit_garment(piece: MeshInstance3D, skin: Material) -> void:
	var garment := piece.get_meta("garment_def") as GarmentDef
	var fitted: ArrayMesh = FEMALE_CLOTHES.get(garment.garment_id, garment.female_mesh)
	piece.mesh = fitted if fitted and body_type == BodyType.FEMALE else garment.mesh
	var exposed := (piece.mesh as ArrayMesh).surface_find_by_name("skin")
	if exposed >= 0:
		piece.set_surface_override_material(exposed, skin)


## Also used by the inspector. Preserve the existing local rotations for
## gaze, locomotion and combat and offset sockets from the canonical rest.
func fit_rig(rig: Skeleton3D, skin: Material = null) -> void:
	for region in BODY_REGIONS[body_type]:
		var part := rig.get_node(region) as MeshInstance3D
		part.mesh = BODY_REGIONS[body_type][region]
	for piece in rig.get_children():
		if piece is MeshInstance3D and piece.has_meta("garment_def"):
			fit_garment(piece, skin)
	var to_head := PlayerRig.rest_global("Head").basis.inverse()
	for side in ["Left", "Right"]:
		var arm := rig.find_bone(side + "UpperArm")
		var socket := PlayerRig.rest_local(side + "UpperArm")
		if body_type == BodyType.FEMALE:
			var shift := Vector3(-.039 if side == "Left" else .039, -.011, 0.0)
			socket.origin += PlayerRig.rest_global(side + "Shoulder").basis.inverse() * shift
		rig.set_bone_rest(arm, socket)
		rig.set_bone_pose_position(arm, socket.origin)
		var bone := rig.find_bone(side + "Eye")
		var rest := PlayerRig.rest_local(side + "Eye")
		rest.origin += to_head * _eye_shift(1.0 if side == "Left" else -1.0) * 0.001
		rig.set_bone_rest(bone, rest)
		rig.set_bone_pose_position(bone, rest.origin)


func _eye_shift(side: float) -> Vector3:
	return Vector3(side * 2.5 * eye_spacing, 1.65 * eye_height, 0)


## Displacement in millimetres around landmarks on the baked MakeHuman mesh.
## Smooth falloff to zero at the neck, temples, scalp and ears.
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
		d.x += jaw_width * 6.0 * lower * smoothstep(9, 49, x)
		d.y -= chin_length * 6.0 * lower * (1.0 - smoothstep(15, 55, x))
		d.z += chin_length * 3.0 * lower
		var chin := lower * (1.0 - smoothstep(12, 39, x)) * (1.0 - smoothstep(1595, 1614, y))
		d.x += chin_width * 4.0 * chin * smoothstep(0, 16, x)
		d.z += chin_projection * 5.0 * chin
		var lip_y := y - 1618.0
		var lips := (1.0 - smoothstep(26, 46, x)) * (1.0 - smoothstep(5, 18, absf(lip_y)))
		var corner := smoothstep(5, 25, x)
		d.x += mouth_width * 4.0 * corner * lips
		d.y += (mouth_height * 2.4 + mouth_corners * 1.6 * corner) * lips
		var vermilion := lips * (1.0 - smoothstep(13, 29, x))
		d.y += lip_fullness * clampf(lip_y * 0.25, -1.3, 1.3) * vermilion
		d.z += lip_fullness * 1.8 * vermilion
	if y > 1596 and y < 1664:
		var cheek := (1.0 - smoothstep(0, 34, absf(y - 1630))) * smoothstep(19, 53, x)
		d.x += cheek_fullness * 3.4 * cheek
		d.z += cheek_fullness * 2.6 * cheek
	if y > 1615 and y < 1685:
		var cheek := (1.0 - smoothstep(0, 32, absf(y - 1647))) * smoothstep(20, 49, x)
		d.x += cheekbones * 4.3 * cheek
		d.z += cheekbones * 3.3 * cheek
		var nose := smoothstep(1627, 1644, y) * (1.0 - smoothstep(1650, 1678, y)) \
				* (1.0 - smoothstep(17, 32, x)) * smoothstep(138, 158, p.z)
		d.x += nose_width * 3.5 * nose * smoothstep(0, 15, x)
		d.z += nose_profile * 6.0 * nose * (1.0 - smoothstep(0, 23, x))
		d.y -= nose_length * 3.4 * nose
		var bridge := (1.0 - smoothstep(0, 20, absf(y - 1665))) * (1.0 - smoothstep(3, 14, x))
		d.z += nose_bridge * 3.5 * bridge
	if y > 1695:
		var ridge := smoothstep(1695, 1706, y) * (1.0 - smoothstep(1706, 1735, y))
		d.y += brow_arch * 3.0 * ridge * (1.0 - smoothstep(4, 26, absf(x - 40)))
		d.z += brow * 3.0 * ridge
		d.y -= brow * 2.0 * ridge * (1.0 - smoothstep(9, 45, x))
	d.x *= signf(p.x)
	d *= front
	# Keep eyelids and lashes rigid across the globe. Blend back to the
	# original nose bridge and temples beyond the corners of each eye.
	if y > 1658 and y < 1726:
		var socket := smoothstep(1658, 1677, y) * (1.0 - smoothstep(1696, 1726, y))
		socket *= smoothstep(5, 18, x) * (1.0 - smoothstep(62, 76, x)) * smoothstep(95, 130, p.z)
		d += _eye_shift(signf(p.x)) * socket
	return d


# Read back the baked mesh only once. Each spawn copies the outer array,
# then duplicates only the packed channels it actually writes to.
static var _base_arrays := [{}, {}]
static var _lod_cache := [{}, {}]


func _portrait() -> ArrayMesh:
	var result := ArrayMesh.new()
	var source := FEMALE_HEAD if body_type == BodyType.FEMALE else HEAD
	var base: Dictionary = _base_arrays[body_type]
	for i in source.get_surface_count():
		var part := source.surface_get_name(i)
		if (part == "beard" and beard != Beard.FULL) or (part == "beard_shell" and beard == Beard.SHAVED):
			continue
		if not base.has(i):
			base[i] = source.surface_get_arrays(i)
		var arrays: Array = base[i].duplicate()
		if part in ["skin", "beard", "beard_shell", "brow"]:
			_sculpt(arrays, part)
		elif part == "lash" and (eye_spacing != 0.0 or eye_height != 0.0):
			var lashes: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX].duplicate()
			for j in lashes.size():
				lashes[j] += _eye_shift(signf(lashes[j].x)) * 0.001
			arrays[Mesh.ARRAY_VERTEX] = lashes
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], _lods(source, i))
		var index := result.get_surface_count() - 1
		result.surface_set_name(index, part)
		result.surface_set_material(index, source.surface_get_material(i))
	return result


func _sculpt(arrays: Array, part: String) -> void:
	var skin := part == "skin"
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
		if skin and body_type == BodyType.MALE and p.y > 1550 and p.y < 1685 and p.z > 35:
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


## The baked roots already follow the lip opening. Lighten just the root
## pigment when shaving or dyeing, preserving the underlying lip and cheek paint.
func _stubble(p: Vector3, paint: Color) -> Color:
	var zone := smoothstep(42, 70, p.z) * (1.0 - smoothstep(1662, 1684, p.y))
	var mouth := Vector2(p.x / 26.0, (p.y - 1616.5) / 10.0).length()
	zone *= smoothstep(0.75, 1.04, mouth)
	var amount := clampf((1.0 - paint.r) / 0.61, 0.0, 1.0)
	var strength: float = [0.06, 0.33, 0.61][beard]
	var roots := Color(1.0, 0.97, 0.94).lerp(hair, strength * amount)
	roots.a = paint.a
	return paint.lerp(roots, zone * smoothstep(0.0, 0.2, amount))


## Reuse the decimated index buffers, including hand-picked beard card LODs.
## RenderingServer exposes their indices as unsigned 16-bit for small meshes.
func _lods(head: ArrayMesh, surface: int) -> Dictionary:
	var cache: Dictionary = _lod_cache[body_type]
	if not cache.has(surface):
		var lods := {}
		var source := RenderingServer.mesh_get_surface(head.get_rid(), surface)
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
		cache[surface] = lods
	return cache[surface]
