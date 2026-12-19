extends SceneTree
## Bakes the Sculta player GLB into a rigged, skinned Godot scene.
##
##   perl -e 'alarm 300; exec @ARGV' godot --headless --path . --script res://tools/player/bake_player.gd
##
## 1. Loads assets/models/player/player_male.glb (exported from Sculta) and
##    player_male_detail.glb (parts with UVs written by tools/sculta/player/head_detail.py:
##    skin, eyes, brows, lashes, hair and beard cards).
## 2. Builds the humanoid Skeleton3D from PlayerRig (joint centres from the model).
## 3. Skin: the body is ONE continuous surface. Its weights come from distances
##    to the bone segments normalised by each limb's thickness (so the closest
##    limb *surface* wins and neighbouring bones blend smoothly over a joint).
##    It is then split into the equipment regions (Head, Torso, Hands, Legs,
##    Feet) by triangle; vertices on a region border are copied into both
##    regions with identical position, normal, weights and colour, so no seam
##    can show in any pose.
## 4. Clothing copies the weights of the nearest skin vertices, so it follows the
##    body exactly; the tunic skirt and belt use a smooth left/right thigh split so
##    they don't tear between the legs. Each hair/beard/brow/lash card moves rigidly
##    with the skin weights at its root.
## 5. The skin gets per-vertex colour from assets/models/player/player_skin_paint.txt
##    (lips, flush, hair roots, stubble), generated with the model.
## 6. Merges parts per region, generates LODs, assigns character materials and
##    saves meshes under assets/models/player/baked/ and scenes/player/player_model.tscn.

const SOURCE_GLB := "res://assets/models/player/player_male.glb"
const DETAIL_GLB := "res://assets/models/player/player_male_detail.glb"
const FEMALE_SOURCE := "res://assets/models/player/.build/"
const PAINT_PATH := "res://assets/models/player/player_skin_paint.txt"
const BAKED_DIR := "res://assets/models/player/baked/"
const MODEL_SCENE := "res://scenes/player/player_model.tscn"
const SHADER_PATH := "res://assets/shaders/character.gdshader"
const CLOTH_SHADER_PATH := "res://assets/shaders/character_cloth.gdshader"
const TEXTURE_DIR := "res://assets/textures/player/"
const NOISE_PATH := "res://assets/textures/player/detail_noise.tres"
const MAX_INFLUENCES := 4
const SKIN_PART := "skin__body"

## Sculta part-name prefix -> merged region node name (the skin is split separately).
const REGION_NODES := {
	"head": "Head",
	"eyes": "Head",
	"hair": "Hair",
	"legs": "Legs",
	"torso": "Torso",
	"chest_cloth": "ChestCloth",
	"legs_cloth": "LegsCloth",
	"feet_cloth": "FeetCloth",
}

## Approximate limb radius around each bone segment (metres). Torso bones are
## elliptical: [half width, half depth].
const BONE_RADIUS := {
	"Hips": [0.17, 0.12], "Spine": [0.16, 0.11], "Chest": [0.16, 0.12], "UpperChest": [0.17, 0.12],
	"Neck": 0.062, "Head": 0.095,
	"Shoulder": 0.05, "UpperArm": 0.052, "LowerArm": 0.042, "Hand": 0.036,
	"UpperLeg": 0.078, "LowerLeg": 0.056, "Foot": 0.045, "Toes": 0.035,
}
## How sharply weights fall off with normalised distance (larger = tighter joints).
const SHARPNESS := 9.0

## Materials rendered double-sided (single-surface cloth and hair shells).
const DOUBLE_SIDED := ["linen", "wool", "leather", "underwear", "hair", "sole", "belt"]

## Material name (from Sculta) -> shader parameters.
const MATERIALS := {
	"underwear": {"albedo": Color(0.62, 0.57, 0.48), "roughness": 0.92, "variation_strength": 0.12,
		"weave_frequency": 500.0, "weave_bump": 0.5, "grain_bump": 0.4},
	"linen": {"albedo": Color(0.53, 0.47, 0.37), "roughness": 0.93, "specular": 0.3, "variation_strength": 0.08,
		"variation_scale": 5.0, "grain_scale": 25.0, "grain_bump": 0.6, "weave_frequency": 450.0, "weave_bump": 0.6,
		"ao_strength": 0.25, "sss_strength": 0.15},
	"wool": {"albedo": Color(0.25, 0.22, 0.18), "roughness": 0.97, "specular": 0.25, "variation_strength": 0.1,
		"variation_scale": 5.0, "grain_scale": 35.0, "grain_bump": 0.8, "weave_frequency": 700.0, "weave_bump": 0.35,
		"ao_strength": 0.3},
	"leather": {"albedo": Color(0.27, 0.165, 0.09), "roughness": 0.55, "specular": 0.45, "variation_strength": 0.28,
		"variation_scale": 4.0, "grain_scale": 45.0, "grain_bump": 0.8, "ao_strength": 0.3},
	"belt": {"albedo": Color(0.19, 0.11, 0.06), "roughness": 0.5, "specular": 0.45, "variation_strength": 0.2,
		"grain_scale": 45.0, "grain_bump": 0.6},
	"sole": {"albedo": Color(0.11, 0.08, 0.06), "roughness": 0.8, "variation_strength": 0.1, "grain_bump": 0.5},
	"iron": {"albedo": Color(0.42, 0.41, 0.39), "roughness": 0.4, "specular": 0.8, "variation_strength": 0.2, "grain_bump": 0.2},
}

## Textured head materials (parts from DETAIL_GLB): shader + parameters. Values that are
## strings ending in .png are texture paths below TEXTURE_DIR.
const DETAIL_MATERIALS := {
	"skin": {"shader": "res://assets/shaders/character_skin.gdshader", "albedo_texture": "skin_albedo.png",
		"face_texture": "face_albedo.png", "face_normal": "face_normal.png",
		"face_detail": "face_detail.png", "freckles": 0.0, "wrinkles": 0.0,
		"stubble_texture": "stubble.png", "stubble_strength": 1.0,
		"detail_normal": "skin_detail_normal.png", "tint": Color(0.82, 0.75, 0.70), "saturation": 0.75, "roughness": 0.5,
		"detail_strength": 1.2, "detail_scale": 45.0, "sss_strength": 0.3, "specular": 0.4},
	"eye": {"shader": "res://assets/shaders/character_eye.gdshader", "iris_texture": "eye_brownlight.png", "brightness": 0.93,
		"iris_contrast": 1.32},
	"cornea": {"shader": "res://assets/shaders/character_cornea.gdshader", "strength": 0.43},
	"hair": {"shader": "res://assets/shaders/character_hair.gdshader", "next_pass": "res://assets/shaders/character_hair_fringe.gdshader",
		 "strand_texture": "hair_strands.png", "root_fade": 0.3,
		"hair_color": Color(0.16, 0.105, 0.065), "tip_color": Color(0.24, 0.17, 0.11)},
	"beard": {"shader": "res://assets/shaders/character_hair.gdshader", "next_pass": "res://assets/shaders/character_hair_fringe.gdshader",
		 "strand_texture": "hair_strands.png", "root_fade": 0.24, "opacity": 0.72, "mip_alpha_boost": 0.025,
		"hair_color": Color(0.17, 0.11, 0.07), "tip_color": Color(0.31, 0.21, 0.13)},
	"beard_shell": {"shader": "res://assets/shaders/character_beard.gdshader",
		"hair_color": Color(0.15, 0.10, 0.06), "tip_color": Color(0.32, 0.22, 0.13)},
	"brow": {"shader": "res://assets/shaders/character_hair.gdshader", "next_pass": "res://assets/shaders/character_hair_fringe.gdshader",
		 "strand_texture": "eyebrow009.png", "root_fade": 0.0, "opacity": 0.82,
		"hair_color": Color(0.21, 0.14, 0.09), "tip_color": Color(0.21, 0.14, 0.09), "color_texture": true},
	"lash": {"shader": "res://assets/shaders/character_hair.gdshader", "next_pass": "res://assets/shaders/character_hair_fringe.gdshader",
		 "strand_texture": "eyelashes02.png", "root_fade": 0.0, "opacity": 0.57,
		"hair_color": Color(0.05, 0.035, 0.025), "tip_color": Color(0.05, 0.035, 0.025), "color_texture": true},
}
## Card materials: rigid per card (root weights), never decimated, hand-made LODs.
const CARD_MATERIALS := ["hair", "beard", "brow", "lash"]
## Materials whose surfaces are not decimated.
const KEEP_FULL_DETAIL := ["hair", "beard", "beard_shell", "brow", "lash", "eye", "cornea"]

var _bone_index := {}
var _bone_heads := {}
var _bone_tails := {}
## Skin reference for weight transfer: positions, weights ([[bone, w] x4]) and a spatial hash.
var _skin_positions := PackedVector3Array()
var _skin_influences := []
var _skin_grid := {}
const GRID_CELL := 0.03

var _female := "--female" in OS.get_cmdline_user_args()


func _initialize() -> void:
	var error := _bake()
	if error != OK:
		push_error("bake_player failed: %s" % error_string(error))
	quit(error)


func _bake() -> int:
	for index in PlayerRig.BONE_ORDER.size():
		var bone_name: String = PlayerRig.BONE_ORDER[index]
		_bone_index[bone_name] = index
		_bone_heads[bone_name] = PlayerRig.bone_head(bone_name)
		_bone_tails[bone_name] = PlayerRig.bone_tail(bone_name)

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(BAKED_DIR))
	var sources := [SOURCE_GLB, DETAIL_GLB]
	if _female:
		sources = [FEMALE_SOURCE + "female.glb", FEMALE_SOURCE + "female_detail.glb"]

	# Collect every part in model space: name -> [{material, vertices, normals, indices,
	# and for detail parts uv, uv2, colors, tangents}].
	var parts := {}
	for glb_path in sources:
		var error := _load_parts(glb_path, parts)
		if error != OK:
			return error
	if not parts.has(SKIN_PART):
		push_error("No %s part in the GLBs" % SKIN_PART)
		return ERR_INVALID_DATA

	# region -> material -> merged surface
	var regions := {}
	_add_skin(parts[SKIN_PART][0], regions)
	var part_names: Array = parts.keys()
	part_names.sort()
	for part_name in part_names:
		if part_name == SKIN_PART:
			continue
		var prefix: String = part_name.get_slice("__", 0)
		if not REGION_NODES.has(prefix):
			push_warning("Skipping part without a known region prefix: " + part_name)
			continue
		for surface in parts[part_name]:
			var influences := []
			if CARD_MATERIALS.has(surface["material"]):
				influences = _card_influences(surface)
			else:
				for v in surface["vertices"]:
					influences.append(_part_influences(part_name, v))
			_append(regions, REGION_NODES[prefix], surface["material"], surface, influences, surface.get("colors", []))

	if _female:
		return _save_female(regions)
	var materials := _build_materials()
	var skin := _build_skin()
	ResourceSaver.save(skin, BAKED_DIR + "player_skin.tres")
	skin = load(BAKED_DIR + "player_skin.tres")
	return _save_model(regions, materials, skin)


## Reads every mesh of a GLB into `parts` (model space).
func _load_parts(glb_path: String, parts: Dictionary) -> int:
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var error := document.append_from_file(ProjectSettings.globalize_path(glb_path), state)
	if error != OK:
		push_error("Cannot load " + glb_path)
		return error
	var gltf_root := document.generate_scene(state)
	for mesh_node in gltf_root.find_children("*", "MeshInstance3D", true, false):
		var instance := mesh_node as MeshInstance3D
		var to_model := _model_transform(instance, gltf_root)
		var normal_basis := to_model.basis.inverse().transposed()
		var surfaces := []
		for surface in instance.mesh.get_surface_count():
			var arrays := instance.mesh.surface_get_arrays(surface)
			var vertices := PackedVector3Array()
			var normals := PackedVector3Array()
			for v in arrays[Mesh.ARRAY_VERTEX]:
				vertices.append(to_model * v)
			for n in arrays[Mesh.ARRAY_NORMAL]:
				normals.append((normal_basis * n).normalized())
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			if indices.is_empty():
				indices = PackedInt32Array(range(vertices.size()))
			var entry := {"material": _material_name(instance.mesh.surface_get_material(surface)),
				"vertices": vertices, "normals": normals, "indices": indices}
			if arrays[Mesh.ARRAY_TEX_UV] != null:
				entry["uv"] = arrays[Mesh.ARRAY_TEX_UV]
			if arrays[Mesh.ARRAY_TEX_UV2] != null:
				entry["uv2"] = arrays[Mesh.ARRAY_TEX_UV2]
			if arrays[Mesh.ARRAY_COLOR] != null:
				entry["colors"] = Array(arrays[Mesh.ARRAY_COLOR])
			if arrays[Mesh.ARRAY_TANGENT] != null:
				var tangents := PackedFloat32Array()
				var raw: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
				for i in range(0, raw.size(), 4):
					var t := (to_model.basis * Vector3(raw[i], raw[i + 1], raw[i + 2])).normalized()
					tangents.append_array([t.x, t.y, t.z, raw[i + 3]])
				entry["tangents"] = tangents
			surfaces.append(entry)
		parts[String(instance.name)] = surfaces
	gltf_root.free()
	return OK


## Both versions use the same UV layout. Snap the duplicated border
## vertices to the shipped meshes after GLB import to avoid sub-mm cracks.
func _join_cuff(surface: Dictionary, limb: ArrayMesh) -> void:
	var arrays := limb.surface_get_arrays(limb.surface_find_by_name("skin"))
	var by_uv := {}
	for i in arrays[Mesh.ARRAY_VERTEX].size():
		by_uv[arrays[Mesh.ARRAY_TEX_UV][i]] = i
	for i in surface.uv.size():
		var match_index: int = by_uv.get(surface.uv[i], -1)
		if match_index < 0:
			continue
		surface.vertices[i] = arrays[Mesh.ARRAY_VERTEX][match_index]
		surface.normals[i] = arrays[Mesh.ARRAY_NORMAL][match_index]
		for j in 4:
			surface.bones[i * 4 + j] = arrays[Mesh.ARRAY_BONES][match_index * 4 + j]
			surface.weights[i * 4 + j] = arrays[Mesh.ARRAY_WEIGHTS][match_index * 4 + j]


func _save_female(regions: Dictionary) -> int:
	# Wrist and ankle borders are locked to the original rig. Share hands,
	# feet, materials, animations, equipment and the bind skin across bodies.
	_join_cuff(regions.Torso.skin, load(BAKED_DIR + "hands.res"))
	_join_cuff(regions.Legs.skin, load(BAKED_DIR + "feet.res"))
	var path := BAKED_DIR + "female/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))
	for region in ["Head", "Hair", "Torso", "Legs", "FeetCloth"]:
		var materials := {}
		for key in regions[region]:
			materials[key] = load(BAKED_DIR + "mat_" + key + ".tres")
		var mesh := _build_region_mesh(region, regions[region], materials)
		var error := ResourceSaver.save(mesh, path + region.to_snake_case() + ".res")
		if error != OK:
			return error
		print("Female ", region, ": ", _triangle_count(mesh), " triangles")
	return preload("res://tools/player/fit_female_garments.gd").bake(path)


func _save_model(regions: Dictionary, materials: Dictionary, skin: Skin) -> int:
	var model_root := Node3D.new()
	model_root.name = "PlayerModel"
	model_root.set_script(load("res://scripts/player/player_appearance.gd"))
	var skeleton := PlayerRig.build_skeleton()
	model_root.add_child(skeleton)
	skeleton.owner = model_root

	var region_names: Array = regions.keys()
	region_names.sort()
	var total_triangles := 0
	for region in region_names:
		var mesh := _build_region_mesh(region, regions[region], materials)
		var mesh_path: String = BAKED_DIR + region.to_snake_case() + ".res"
		ResourceSaver.save(mesh, mesh_path)
		var mesh_instance := MeshInstance3D.new()
		mesh_instance.name = region
		mesh_instance.mesh = load(mesh_path)
		mesh_instance.skin = skin
		skeleton.add_child(mesh_instance)
		mesh_instance.owner = model_root
		mesh_instance.skeleton = NodePath("..")
		var triangles := _triangle_count(mesh)
		total_triangles += triangles
		print("region %s: %d surfaces, %d vertices, %d triangles" % [region, mesh.get_surface_count(), _vertex_count(mesh), triangles])
	print("total triangles (all regions, LOD0): %d" % total_triangles)

	var packed := PackedScene.new()
	var error := packed.pack(model_root)
	if error != OK:
		return error
	error = ResourceSaver.save(packed, MODEL_SCENE)
	model_root.free()
	print("saved ", MODEL_SCENE)
	return error


func _model_transform(node: Node3D, root: Node) -> Transform3D:
	var result := node.transform
	var parent := node.get_parent()
	while parent != null and parent != root:
		if parent is Node3D:
			result = (parent as Node3D).transform * result
		parent = parent.get_parent()
	if root is Node3D:
		result = (root as Node3D).transform * result
	return result


func _material_name(material: Material) -> String:
	if material == null:
		return "skin"
	var material_name := material.resource_name
	if MATERIALS.has(material_name) or DETAIL_MATERIALS.has(material_name):
		return material_name
	push_warning("Unknown material '%s', using skin" % material_name)
	return "skin"


# ------------------------------------------------------------------ skin

## Weights, paint and region split of the single continuous skin surface.
func _add_skin(surface: Dictionary, regions: Dictionary) -> void:
	var vertices: PackedVector3Array = surface["vertices"]
	var normals: PackedVector3Array = surface["normals"]
	var indices: PackedInt32Array = surface["indices"]
	_skin_positions = vertices
	_skin_influences = []
	for v in vertices:
		_skin_influences.append(_normalize_top(_skin_weights(v)))
	for i in vertices.size():
		var key := _grid_key(vertices[i])
		if not _skin_grid.has(key):
			_skin_grid[key] = PackedInt32Array()
		_skin_grid[key].append(i)
	var colors := _paint_colors(vertices)

	# Triangle -> region by centroid; each region gets its own compact vertex list.
	var region_triangles := {}
	for t in range(0, indices.size(), 3):
		var centroid := (vertices[indices[t]] + vertices[indices[t + 1]] + vertices[indices[t + 2]]) / 3.0
		# Cull only the interior of the permanent linen layers. Retain the
		# complete transfer grid above for the fitted cloth weights.
		if _female:
			var waist := absf(centroid.x) < 0.21 and centroid.y > 0.945 and centroid.y < 1.0
			var chest := absf(centroid.x) < 0.145 and centroid.y > 1.045 and centroid.y < 1.41
			if waist or chest:
				continue
		var region := _skin_region(centroid)
		if not region_triangles.has(region):
			region_triangles[region] = PackedInt32Array()
		region_triangles[region].append_array([indices[t], indices[t + 1], indices[t + 2]])
	for region in region_triangles:
		var order := PackedInt32Array()
		var remap := {}
		var sub_indices := PackedInt32Array()
		for index in region_triangles[region]:
			if not remap.has(index):
				remap[index] = order.size()
				order.append(index)
			sub_indices.append(remap[index])
		var sub := _subset(surface, order)
		sub["indices"] = sub_indices
		var sub_influences := []
		var sub_colors := []
		for index in order:
			sub_influences.append(_skin_influences[index])
			sub_colors.append(colors[index])
		_append(regions, region, "skin", sub, sub_influences, sub_colors)


## Copy of a part surface's per-vertex arrays restricted to `order` (indices not copied).
func _subset(surface: Dictionary, order: PackedInt32Array) -> Dictionary:
	var result := {"material": surface["material"]}
	for key in ["vertices", "normals", "uv", "uv2"]:
		if not surface.has(key):
			continue
		var source = surface[key]
		var packed = source.duplicate()
		packed.resize(order.size())
		for i in order.size():
			packed[i] = source[order[i]]
		result[key] = packed
	if surface.has("tangents"):
		var source: PackedFloat32Array = surface["tangents"]
		var packed := PackedFloat32Array()
		packed.resize(order.size() * 4)
		for i in order.size():
			for c in 4:
				packed[i * 4 + c] = source[order[i] * 4 + c]
		result["tangents"] = packed
	return result


## Equipment region of a skin point. Borders lie under the clothing that covers them.
func _skin_region(p: Vector3) -> String:
	for side in ["Left", "Right"]:
		var wrist: Vector3 = _bone_heads[side + "Hand"]
		var forearm: Vector3 = (wrist - _bone_heads[side + "LowerArm"]).normalized()
		var on_side := p.x > 0.0 if side == "Left" else p.x < 0.0
		if on_side and (p - wrist).dot(forearm) > -0.05 and p.distance_to(wrist) < 0.3:
			return "Hands"
	if absf(p.x) > 0.26 and p.y > 0.75:
		return "Torso"  # arms
	var neck: Vector3 = _bone_heads["Neck"]
	# Neck border follows the tunic's neckline (lower in front), a little below it.
	var front_amount := _smoothstep(neck.z - 0.07, neck.z + 0.09, p.z)
	var collar := lerpf(neck.y - 0.035, neck.y - 0.1, front_amount)
	# Keep the underside of the jaw on the head even when clothing hides the torso.
	var jaw := p.y > neck.y and absf(p.x) < 0.1
	if p.y > neck.y + 0.03 or jaw or (p.y > collar and Vector2(p.x / 1.15, p.z - neck.z).length() < 0.095):
		return "Head"
	if p.y < 0.28:
		return "Feet"
	if p.y < 1.0:
		return "Legs"
	return "Torso"


## Bone weights for a skin vertex from thickness-normalised segment distances.
func _skin_weights(p: Vector3) -> Dictionary:
	var distances := {}
	var closest := INF
	for bone_name in PlayerRig.BONE_ORDER:
		if bone_name.ends_with("Eye"):
			continue  # Never pull eyelids or nearby skin along with the globe.
		if bone_name.ends_with("Toes") and p.y > 0.06:
			continue
		var d := _normalised_distance(p, bone_name)
		distances[bone_name] = d
		closest = minf(closest, d)
	var weights := {}
	for bone_name in distances:
		var w := exp(-SHARPNESS * (distances[bone_name] - closest))
		if w > 0.002:
			weights[bone_name] = w
	# The face, jaw and skull move only with the head: everything above the line
	# from under the chin to the nape (with a short blend band).
	var head: Vector3 = _bone_heads["Head"]
	var chin := Vector2(head.y - 0.09, head.z + 0.07)
	var nape := Vector2(head.y - 0.02, head.z - 0.10)
	var along := (chin - nape).normalized()
	var up_normal := Vector2(-along.y, along.x)
	if up_normal.x < 0.0:
		up_normal = -up_normal
	var head_amount := _smoothstep(-0.006, 0.018, (Vector2(p.y, p.z) - nape).dot(up_normal))
	if head_amount > 0.0:
		for bone_name in weights:
			weights[bone_name] *= 1.0 - head_amount
		weights["Head"] = weights.get("Head", 0.0) + head_amount
	return weights


func _normalised_distance(p: Vector3, bone_name: String) -> float:
	var head: Vector3 = _bone_heads[bone_name]
	var tail: Vector3 = _bone_tails[bone_name]
	var segment := tail - head
	var t := clampf((p - head).dot(segment) / segment.length_squared(), 0.0, 1.0)
	var offset := p - (head + segment * t)
	var key := bone_name.trim_prefix("Left").trim_prefix("Right")
	var radius = BONE_RADIUS[key]
	if radius is Array:
		return Vector2(offset.x / radius[0], offset.z / radius[1]).length() + absf(offset.y) / radius[0]
	return offset.length() / float(radius)


## Influences of a non-skin part vertex.
func _part_influences(part_name: String, p: Vector3) -> Array:
	var prefix := part_name.get_slice("__", 0)
	var piece := part_name.get_slice("__", 1)
	if prefix == "eyes":
		var eye := "LeftEye" if p.x > 0.0 else "RightEye"
		return _normalize_top({eye: 1.0})
	if piece == "skirt" or piece == "belt" or piece == "buckle":
		return _normalize_top(_hanging_weights(p))
	return _transferred_influences(p)


## Cards (hair, beard, brows, lashes) move rigidly with the skin at their root: the
## vertices of each connected card get the weights at the card's root (the vertex with
## the smallest root-to-tip parameter UV2.y; brows/lashes without it use the centroid).
func _card_influences(surface: Dictionary) -> Array:
	var vertices: PackedVector3Array = surface["vertices"]
	var indices: PackedInt32Array = surface["indices"]
	var parent := PackedInt32Array(range(vertices.size()))
	var find_root := func(i: int) -> int:
		while parent[i] != i:
			parent[i] = parent[parent[i]]
			i = parent[i]
		return i
	for t in range(0, indices.size(), 3):
		var a: int = find_root.call(indices[t])
		for k in [1, 2]:
			var b: int = find_root.call(indices[t + k])
			if a != b:
				parent[b] = a
	var uv2: PackedVector2Array = surface.get("uv2", PackedVector2Array())
	var card_anchor := {}  # component -> vertex index of its root
	for i in vertices.size():
		var component: int = find_root.call(i)
		if not card_anchor.has(component) or (uv2.size() > 0 and uv2[i].y < uv2[card_anchor[component]].y):
			card_anchor[component] = i
	var influence_cache := {}
	var result := []
	for i in vertices.size():
		var anchor: int = card_anchor[find_root.call(i)]
		if not influence_cache.has(anchor):
			influence_cache[anchor] = _transferred_influences(vertices[anchor])
		result.append(influence_cache[anchor])
	return result


## Inverse-distance blend of the nearest skin vertices' weights.
func _transferred_influences(p: Vector3) -> Array:
	var nearest := _nearest_skin(p, 6)
	var weights := {}
	for entry in nearest:
		var w: float = 1.0 / maxf(entry[0], 0.001)
		for pair in _skin_influences[entry[1]]:
			if pair[1] > 0.0:
				var bone_name: String = PlayerRig.BONE_ORDER[pair[0]]
				weights[bone_name] = weights.get(bone_name, 0.0) + w * pair[1]
	return _normalize_top(weights)


## Pelvis above the belt line, thighs below with a smooth left/right split.
func _hanging_weights(p: Vector3) -> Dictionary:
	var weights := {"Hips": 0.8, "Spine": 0.2 * _smoothstep(1.0, 1.08, p.y)}
	var leg_share := 0.8 * _smoothstep(1.0, 0.82, p.y)
	weights["Hips"] *= 1.0 - leg_share
	weights["Spine"] *= 1.0 - leg_share
	var left_fraction := _smoothstep(-0.07, 0.07, p.x)
	weights["LeftUpperLeg"] = leg_share * left_fraction
	weights["RightUpperLeg"] = leg_share * (1.0 - left_fraction)
	return weights


func _grid_key(p: Vector3) -> Vector3i:
	return Vector3i(floori(p.x / GRID_CELL), floori(p.y / GRID_CELL), floori(p.z / GRID_CELL))


## [[distance, skin index], ...] of the `count` nearest skin vertices.
func _nearest_skin(p: Vector3, count: int) -> Array:
	var centre := _grid_key(p)
	var found := []
	var reach := 1
	while found.size() < count and reach < 8:
		found.clear()
		for x in range(-reach, reach + 1):
			for y in range(-reach, reach + 1):
				for z in range(-reach, reach + 1):
					var key := centre + Vector3i(x, y, z)
					if _skin_grid.has(key):
						for index in _skin_grid[key]:
							found.append([p.distance_to(_skin_positions[index]), index])
		reach += 1
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return found.slice(0, count)


## Skin colour multipliers interpolated from the generator's paint points.
func _paint_colors(vertices: PackedVector3Array) -> Array:
	var points := PackedVector3Array()
	var paint := PackedColorArray()
	var grid := {}
	var path := FEMALE_SOURCE + "female_paint.txt" if _female else PAINT_PATH
	for line in FileAccess.get_file_as_string(path).split("\n"):
		if line.is_empty() or line.begins_with("#"):
			continue
		var values := line.split_floats(" ")
		var p := Vector3(values[0], values[1], values[2])
		var key := _grid_key(p)
		if not grid.has(key):
			grid[key] = PackedInt32Array()
		grid[key].append(points.size())
		points.append(p)
		paint.append(Color(values[3], values[4], values[5]))
	var colors := []
	for v in vertices:
		var centre := _grid_key(v)
		var total := 0.0
		var sum := Color(0, 0, 0)
		for x in range(-1, 2):
			for y in range(-1, 2):
				for z in range(-1, 2):
					var key := centre + Vector3i(x, y, z)
					if not grid.has(key):
						continue
					for index in grid[key]:
						var d := v.distance_to(points[index])
						if d < 0.012:
							var w := 1.0 / maxf(d * d, 1e-8)
							total += w
							sum += paint[index] * w
		colors.append(sum / total if total > 0.0 else Color(1, 1, 1))
	return colors


# ------------------------------------------------------------------ merging

## Adds a part surface (vertices, normals, indices and optional uv, uv2, tangents) to the
## merged region surface of its material. Parts without UVs get their rest position in
## UV/UV2 for the triplanar detail in character.gdshaderinc.
func _append(regions: Dictionary, region: String, material_name: String, part: Dictionary, influences: Array,
		colors: Array) -> void:
	if not regions.has(region):
		regions[region] = {}
	if not regions[region].has(material_name):
		regions[region][material_name] = {
			"vertices": PackedVector3Array(), "normals": PackedVector3Array(), "uv": PackedVector2Array(),
			"uv2": PackedVector2Array(), "colors": PackedColorArray(), "tangents": PackedFloat32Array(),
			"bones": PackedInt32Array(), "weights": PackedFloat32Array(), "indices": PackedInt32Array(),
		}
	var surface: Dictionary = regions[region][material_name]
	var vertices: PackedVector3Array = part["vertices"]
	var normals: PackedVector3Array = part["normals"]
	var has_uv := part.has("uv")
	var base: int = surface["vertices"].size()
	for i in vertices.size():
		var position := vertices[i]
		surface["vertices"].append(position)
		surface["normals"].append(normals[i])
		if has_uv:
			surface["uv"].append(part["uv"][i])
			surface["uv2"].append(part["uv2"][i] if part.has("uv2") else Vector2.ZERO)
		else:
			surface["uv"].append(Vector2(position.x, position.y))
			surface["uv2"].append(Vector2(position.z, 0.0))
		surface["colors"].append(colors[i] if i < colors.size() else Color(1, 1, 1))
		if part.has("tangents"):
			for c in 4:
				surface["tangents"].append(part["tangents"][i * 4 + c])
		else:
			surface["tangents"].append_array([1.0, 0.0, 0.0, 1.0])
		for slot in MAX_INFLUENCES:
			surface["bones"].append(influences[i][slot][0])
			surface["weights"].append(influences[i][slot][1])
	for index in part["indices"]:
		surface["indices"].append(base + index)


## Cloth regions are generated densely (fine folds) and reduced here with Godot's
## attribute-aware simplifier: the LOD closest to this fraction becomes LOD0.
const DECIMATE := {"ChestCloth": 0.45, "LegsCloth": 0.5, "Head": 0.4, "Hands": 0.35, "Torso": 0.5, "Legs": 0.5, "Feet": 0.3}


func _build_region_mesh(region: String, surfaces: Dictionary, materials: Dictionary) -> ArrayMesh:
	if DECIMATE.has(region):
		_decimate(surfaces, DECIMATE[region])
	var importer_mesh := ImporterMesh.new()
	var material_names: Array = surfaces.keys()
	material_names.sort()
	for material_name in material_names:
		var surface: Dictionary = surfaces[material_name]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = surface["vertices"]
		arrays[Mesh.ARRAY_NORMAL] = surface["normals"]
		arrays[Mesh.ARRAY_TEX_UV] = surface["uv"]
		arrays[Mesh.ARRAY_TEX_UV2] = surface["uv2"]
		arrays[Mesh.ARRAY_COLOR] = surface["colors"]
		arrays[Mesh.ARRAY_TANGENT] = surface["tangents"]
		arrays[Mesh.ARRAY_BONES] = surface["bones"]
		arrays[Mesh.ARRAY_WEIGHTS] = surface["weights"]
		arrays[Mesh.ARRAY_INDEX] = surface["indices"]
		importer_mesh.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, materials[material_name], material_name)
	importer_mesh.generate_lods(25.0, 60.0, [])
	var has_cards := false
	for material_name in material_names:
		has_cards = has_cards or CARD_MATERIALS.has(material_name)
	if not has_cards:
		return importer_mesh.get_mesh()
	# Simplifying cards would shred them: card surfaces get LODs that drop whole cards instead.
	var final_mesh := ImporterMesh.new()
	for s in importer_mesh.get_surface_count():
		var material_name := importer_mesh.get_surface_name(s)
		var arrays := importer_mesh.get_surface_arrays(s)
		var lods := {}
		for lod in importer_mesh.get_surface_lod_count(s):
			var size := importer_mesh.get_surface_lod_size(s, lod)
			if CARD_MATERIALS.has(material_name):
				var card_indices := _card_lod_indices(arrays, lod)
				if card_indices.size() < (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size():
					lods[size] = card_indices
			else:
				lods[size] = importer_mesh.get_surface_lod_indices(s, lod)
		final_mesh.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods, importer_mesh.get_surface_material(s), material_name)
	return final_mesh.get_mesh()


## Fraction of cards kept per card layer (UV2.x integer part, see hair_cards.py) at each
## LOD level: the base layer always stays so the scalp never shows; strays go first.
const CARD_LOD_KEEP := [
	[1.0, 1.0, 1.0, 0.35, 0.6],
	[1.0, 0.6, 0.6, 0.0, 0.2],
	[1.0, 0.35, 0.4, 0.0, 0.0],
	[1.0, 0.15, 0.3, 0.0, 0.0],
]


func _card_lod_indices(arrays: Array, lod: int) -> PackedInt32Array:
	var keep: Array = CARD_LOD_KEEP[mini(lod, CARD_LOD_KEEP.size() - 1)]
	var uv2: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var result := PackedInt32Array()
	for t in range(0, indices.size(), 3):
		var card := uv2[indices[t]].x
		var layer := clampi(int(floor(card)), 0, keep.size() - 1)
		if card - floor(card) < keep[layer]:
			result.append_array([indices[t], indices[t + 1], indices[t + 2]])
	if result.is_empty():
		result.append_array(indices.slice(0, 3))
	return result


## Replaces each surface's indices with the generated LOD nearest to `fraction` of its triangles.
func _decimate(surfaces: Dictionary, fraction: float) -> void:
	for material_name in surfaces:
		if KEEP_FULL_DETAIL.has(material_name):
			continue
		var surface: Dictionary = surfaces[material_name]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = surface["vertices"]
		arrays[Mesh.ARRAY_NORMAL] = surface["normals"]
		# UVs must be present so the simplifier keeps texture seams (split vertices) apart.
		arrays[Mesh.ARRAY_TEX_UV] = surface["uv"]
		arrays[Mesh.ARRAY_BONES] = surface["bones"]
		arrays[Mesh.ARRAY_WEIGHTS] = surface["weights"]
		arrays[Mesh.ARRAY_INDEX] = surface["indices"]
		var probe := ImporterMesh.new()
		probe.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
		probe.generate_lods(25.0, 60.0, [])
		var target := int(surface["indices"].size() * fraction)
		var best: PackedInt32Array = surface["indices"]
		for lod in probe.get_surface_lod_count(0):
			var lod_indices := probe.get_surface_lod_indices(0, lod)
			if absi(lod_indices.size() - target) < absi(best.size() - target):
				best = lod_indices
		_compact(surface, best)


## Keeps only the vertices `indices` uses (all per-vertex arrays are remapped).
func _compact(surface: Dictionary, indices: PackedInt32Array) -> void:
	var remap := {}
	var order := PackedInt32Array()
	var new_indices := PackedInt32Array()
	for index in indices:
		if not remap.has(index):
			remap[index] = order.size()
			order.append(index)
		new_indices.append(remap[index])
	for key in ["vertices", "normals", "uv", "uv2", "colors"]:
		var source = surface[key]
		var packed = source.duplicate()
		packed.resize(order.size())
		for i in order.size():
			packed[i] = source[order[i]]
		surface[key] = packed
	for key in ["bones", "weights", "tangents"]:
		var width := 4 if key == "tangents" else MAX_INFLUENCES
		var source = surface[key]
		var packed = source.duplicate()
		packed.resize(order.size() * width)
		for i in order.size():
			for slot in width:
				packed[i * width + slot] = source[order[i] * width + slot]
		surface[key] = packed
	surface["indices"] = new_indices


func _vertex_count(mesh: ArrayMesh) -> int:
	var total := 0
	for surface in mesh.get_surface_count():
		total += mesh.surface_get_array_len(surface)
	return total


func _triangle_count(mesh: ArrayMesh) -> int:
	var total := 0
	for surface in mesh.get_surface_count():
		total += mesh.surface_get_array_index_len(surface) / 3
	return total


func _build_skin() -> Skin:
	var skin := Skin.new()
	for bone_name in PlayerRig.BONE_ORDER:
		skin.add_named_bind(bone_name, PlayerRig.rest_global(bone_name).affine_inverse())
	return skin


func _build_materials() -> Dictionary:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/textures/player/"))
	var noise_texture := NoiseTexture2D.new()
	noise_texture.width = 512
	noise_texture.height = 512
	noise_texture.seamless = true
	noise_texture.generate_mipmaps = true
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.02
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 5
	noise_texture.noise = noise
	ResourceSaver.save(noise_texture, NOISE_PATH)
	var noise_resource: Texture2D = load(NOISE_PATH)

	var result := {}
	for material_name in MATERIALS:
		var material := ShaderMaterial.new()
		material.resource_name = material_name
		material.shader = load(CLOTH_SHADER_PATH if material_name in DOUBLE_SIDED else SHADER_PATH)
		material.set_shader_parameter("detail_noise", noise_resource)
		var parameters: Dictionary = MATERIALS[material_name]
		for parameter in parameters:
			material.set_shader_parameter(parameter, parameters[parameter])
		var path: String = BAKED_DIR + "mat_" + material_name + ".tres"
		ResourceSaver.save(material, path)
		result[material_name] = load(path)
	for material_name in DETAIL_MATERIALS:
		var parameters: Dictionary = DETAIL_MATERIALS[material_name]
		var material := _detail_material(parameters, parameters["shader"])
		material.resource_name = material_name
		if parameters.has("next_pass"):
			material.next_pass = _detail_material(parameters, parameters["next_pass"])
		var path: String = BAKED_DIR + "mat_" + material_name + ".tres"
		ResourceSaver.save(material, path)
		result[material_name] = load(path)
	return result


func _detail_material(parameters: Dictionary, shader_path: String) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load(shader_path)
	for parameter in parameters:
		if parameter == "shader" or parameter == "next_pass":
			continue
		var value = parameters[parameter]
		if value is String and value.ends_with(".png"):
			value = load(TEXTURE_DIR + value)
		material.set_shader_parameter(parameter, value)
	return material


func _normalize_top(raw: Dictionary) -> Array:
	var pairs := []
	for bone_name in raw:
		pairs.append([_bone_index[bone_name], float(raw[bone_name])])
	pairs.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	pairs = pairs.slice(0, MAX_INFLUENCES)
	var total := 0.0
	for pair in pairs:
		total += pair[1]
	if total <= 0.0:
		pairs = [[_bone_index["Hips"], 1.0]]
		total = 1.0
	for pair in pairs:
		pair[1] /= total
	while pairs.size() < MAX_INFLUENCES:
		pairs.append([0, 0.0])
	return pairs


func _smoothstep(edge_from: float, edge_to: float, value: float) -> float:
	var t := clampf((value - edge_from) / (edge_to - edge_from), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)
