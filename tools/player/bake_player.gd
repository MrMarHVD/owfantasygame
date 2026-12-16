extends SceneTree
## Bakes the Sculta player GLB into a rigged, skinned Godot scene.
##
##   perl -e 'alarm 120; exec @ARGV' godot --headless --path . --script res://tools/player/bake_player.gd
##
## 1. Loads assets/models/player/player_male.glb (exported from Sculta).
## 2. Builds the humanoid Skeleton3D from PlayerRig.
## 3. Computes 4-influence skin weights per vertex: distance to each candidate
##    bone segment with an exponential falloff, restricted per body region and
##    gated at the shoulders/hips so joints bend without collapsing.
## 4. Merges the Sculta parts into one mesh per equipment region (see
##    scripts/player/README.md), generates LODs, assigns character materials.
## 5. Saves meshes/materials under assets/models/player/baked/ and the model
##    scene as scenes/player/player_model.tscn.

const SOURCE_GLB := "res://assets/models/player/player_male.glb"
const BAKED_DIR := "res://assets/models/player/baked/"
const MODEL_SCENE := "res://scenes/player/player_model.tscn"
const SHADER_PATH := "res://assets/shaders/character.gdshader"
const NOISE_PATH := "res://assets/textures/player/detail_noise.tres"
const MAX_INFLUENCES := 4

## Sculta part-name prefix -> merged region node name.
const REGION_NODES := {
	"head": "Head",
	"eyes": "Head",
	"hair": "Hair",
	"torso": "Torso",
	"hands": "Hands",
	"legs": "Legs",
	"feet": "Feet",
	"chest_cloth": "ChestCloth",
	"legs_cloth": "LegsCloth",
	"feet_cloth": "FeetCloth",
}

## Material name (from Sculta) -> shader parameters.
const MATERIALS := {
	"skin": {"albedo": Color(0.68, 0.47, 0.36), "roughness": 0.55, "specular": 0.4, "sss_strength": 0.35,
		"variation_strength": 0.08, "variation_scale": 6.0, "grain_scale": 60.0, "grain_bump": 0.25},
	"hair": {"albedo": Color(0.21, 0.13, 0.075), "roughness": 0.7, "specular": 0.35, "variation_strength": 0.15,
		"grain_scale": 40.0, "grain_bump": 0.6, "strand_bump": 2.0},
	"eye_white": {"albedo": Color(0.85, 0.83, 0.78), "roughness": 0.15, "specular": 0.6, "variation_strength": 0.0, "grain_bump": 0.0},
	"eye_iris": {"albedo": Color(0.20, 0.24, 0.28), "roughness": 0.1, "specular": 0.7, "variation_strength": 0.0, "grain_bump": 0.0},
	"underwear": {"albedo": Color(0.62, 0.57, 0.48), "roughness": 0.92, "variation_strength": 0.12,
		"weave_frequency": 500.0, "weave_bump": 0.5, "grain_bump": 0.4},
	"linen": {"albedo": Color(0.60, 0.54, 0.43), "roughness": 0.93, "specular": 0.3, "variation_strength": 0.06,
		"variation_scale": 5.0, "grain_scale": 25.0, "grain_bump": 0.6, "weave_frequency": 450.0, "weave_bump": 0.6,
		"ao_strength": 0.2},
	"wool": {"albedo": Color(0.27, 0.24, 0.20), "roughness": 0.97, "specular": 0.25, "variation_strength": 0.08,
		"variation_scale": 5.0, "grain_scale": 35.0, "grain_bump": 1.0, "weave_frequency": 250.0, "weave_bump": 0.7,
		"ao_strength": 0.25},
	"leather": {"albedo": Color(0.29, 0.18, 0.10), "roughness": 0.58, "specular": 0.45, "variation_strength": 0.25,
		"variation_scale": 4.0, "grain_scale": 45.0, "grain_bump": 0.8, "ao_strength": 0.3},
	"belt": {"albedo": Color(0.20, 0.12, 0.07), "roughness": 0.5, "specular": 0.45, "variation_strength": 0.2,
		"grain_scale": 45.0, "grain_bump": 0.6},
	"sole": {"albedo": Color(0.12, 0.09, 0.07), "roughness": 0.8, "variation_strength": 0.1, "grain_bump": 0.5},
	"iron": {"albedo": Color(0.45, 0.44, 0.42), "roughness": 0.4, "specular": 0.8, "variation_strength": 0.2, "grain_bump": 0.2},
}

var _bone_index := {}
var _bone_heads := {}
var _bone_tails := {}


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

	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var error := document.append_from_file(ProjectSettings.globalize_path(SOURCE_GLB), state)
	if error != OK:
		return error
	var gltf_root := document.generate_scene(state)

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(BAKED_DIR))
	var materials := _build_materials()

	# region node name -> material name -> merged surface arrays
	var regions := {}
	var mesh_nodes: Array[Node] = gltf_root.find_children("*", "MeshInstance3D", true, false)
	for mesh_node in mesh_nodes:
		var instance := mesh_node as MeshInstance3D
		var part_name := String(instance.name)
		var prefix := part_name.get_slice("__", 0)
		if not REGION_NODES.has(prefix):
			push_warning("Skipping part without a known region prefix: " + part_name)
			continue
		var region: String = REGION_NODES[prefix]
		var to_model := _model_transform(instance, gltf_root)
		var mesh := instance.mesh
		for surface in mesh.get_surface_count():
			var material_name := _material_name(mesh.surface_get_material(surface))
			var arrays := mesh.surface_get_arrays(surface)
			if not regions.has(region):
				regions[region] = {}
			if not regions[region].has(material_name):
				regions[region][material_name] = _empty_surface()
			_append_part(regions[region][material_name], arrays, to_model, part_name)
	gltf_root.free()

	var skin := _build_skin()
	ResourceSaver.save(skin, BAKED_DIR + "player_skin.tres")
	skin = load(BAKED_DIR + "player_skin.tres")

	var model_root := Node3D.new()
	model_root.name = "PlayerModel"
	model_root.set_script(load("res://scripts/player/player_appearance.gd"))
	var skeleton := PlayerRig.build_skeleton()
	model_root.add_child(skeleton)
	skeleton.owner = model_root

	var region_names: Array = regions.keys()
	region_names.sort()
	for region in region_names:
		var mesh := _build_region_mesh(regions[region], materials)
		var mesh_path: String = BAKED_DIR + region.to_snake_case() + ".res"
		ResourceSaver.save(mesh, mesh_path)
		var mesh_instance := MeshInstance3D.new()
		mesh_instance.name = region
		mesh_instance.mesh = load(mesh_path)
		mesh_instance.skin = skin
		skeleton.add_child(mesh_instance)
		mesh_instance.owner = model_root
		mesh_instance.skeleton = NodePath("..")
		print("region %s: %d surfaces, %d vertices" % [region, mesh.get_surface_count(), _vertex_count(mesh)])

	var packed := PackedScene.new()
	error = packed.pack(model_root)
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
	if MATERIALS.has(material_name):
		return material_name
	push_warning("Unknown material '%s', using skin" % material_name)
	return "skin"


func _empty_surface() -> Dictionary:
	return {
		"vertices": PackedVector3Array(),
		"normals": PackedVector3Array(),
		"uv": PackedVector2Array(),
		"uv2": PackedVector2Array(),
		"bones": PackedInt32Array(),
		"weights": PackedFloat32Array(),
		"indices": PackedInt32Array(),
	}


func _append_part(surface: Dictionary, arrays: Array, to_model: Transform3D, part_name: String) -> void:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var base: int = surface["vertices"].size()
	var normal_basis := to_model.basis.inverse().transposed()
	for i in vertices.size():
		var position := to_model * vertices[i]
		var normal := (normal_basis * normals[i]).normalized()
		surface["vertices"].append(position)
		surface["normals"].append(normal)
		surface["uv"].append(Vector2(position.x, position.y))
		surface["uv2"].append(Vector2(position.z, 0.0))
		var influences := _compute_influences(part_name, position)
		for slot in MAX_INFLUENCES:
			surface["bones"].append(influences[slot][0])
			surface["weights"].append(influences[slot][1])
	if indices.is_empty():
		for i in vertices.size():
			surface["indices"].append(base + i)
	else:
		for index in indices:
			surface["indices"].append(base + index)


func _build_region_mesh(surfaces: Dictionary, materials: Dictionary) -> ArrayMesh:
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
		arrays[Mesh.ARRAY_BONES] = surface["bones"]
		arrays[Mesh.ARRAY_WEIGHTS] = surface["weights"]
		arrays[Mesh.ARRAY_INDEX] = surface["indices"]
		importer_mesh.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, materials[material_name], material_name)
	importer_mesh.generate_lods(25.0, 60.0, [])
	return importer_mesh.get_mesh()


func _vertex_count(mesh: ArrayMesh) -> int:
	var total := 0
	for surface in mesh.get_surface_count():
		total += mesh.surface_get_array_len(surface)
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
	var shader: Shader = load(SHADER_PATH)
	var noise_resource: Texture2D = load(NOISE_PATH)

	var result := {}
	for material_name in MATERIALS:
		var material := ShaderMaterial.new()
		material.resource_name = material_name
		material.shader = shader
		material.set_shader_parameter("detail_noise", noise_resource)
		var parameters: Dictionary = MATERIALS[material_name]
		for parameter in parameters:
			material.set_shader_parameter(parameter, parameters[parameter])
		var path: String = BAKED_DIR + "mat_" + material_name + ".tres"
		ResourceSaver.save(material, path)
		result[material_name] = load(path)
	return result


# ------------------------------------------------------------------ weights

## Returns MAX_INFLUENCES [bone_index, weight] pairs (weights sum to 1).
func _compute_influences(part_name: String, position: Vector3) -> Array:
	var prefix := part_name.get_slice("__", 0)
	var piece := part_name.get_slice("__", 1)
	var side := ""
	if piece.ends_with("_l"):
		side = "Left"
	elif piece.ends_with("_r"):
		side = "Right"

	var raw := {}
	if prefix == "head":
		raw = _head_weights(position)
	elif prefix == "hair" or prefix == "eyes":
		raw = {"Head": 1.0}
	elif piece.begins_with("arm") or piece.begins_with("sleeve"):
		raw = _segment_weights(position, [
			"UpperChest", side + "Shoulder", side + "UpperArm", side + "LowerArm", side + "Hand"], 0.022)
		raw = _gate(raw, "UpperChest", 0.3)
	elif prefix == "hands":
		raw = _segment_weights(position, [side + "LowerArm", side + "Hand"], 0.012)
	elif prefix == "torso" or piece == "shirt":
		raw = _torso_weights(position, piece == "shirt")
	elif piece == "underwear" or piece == "waist" or piece == "belt" or piece == "buckle":
		raw = _pelvis_weights(position)
	elif piece.begins_with("leg") or piece.begins_with("trouser"):
		raw = _segment_weights(position, ["Hips", side + "UpperLeg", side + "LowerLeg", side + "Foot"], 0.025)
		raw = _gate(raw, "Hips", _smoothstep(0.84, 0.97, position.y))
	elif piece.begins_with("shaft"):
		raw = _segment_weights(position, [side + "LowerLeg", side + "Foot"], 0.02)
	elif prefix == "feet" or prefix == "feet_cloth":
		raw = _segment_weights(position, [side + "LowerLeg", side + "Foot", side + "Toes"], 0.012)
		raw = _gate(raw, side + "LowerLeg", _smoothstep(0.07, 0.11, position.y))
	else:
		push_warning("No weighting rule for " + part_name)
		raw = {"Hips": 1.0}
	return _normalize_top(raw)


func _segment_distance(point: Vector3, bone_name: String) -> float:
	var head: Vector3 = _bone_heads[bone_name]
	var tail: Vector3 = _bone_tails[bone_name]
	var segment := tail - head
	var t := clampf((point - head).dot(segment) / segment.length_squared(), 0.0, 1.0)
	return point.distance_to(head + segment * t)


## Exponential falloff relative to the closest bone: weight = exp(-(d - d_min) / sigma).
func _segment_weights(point: Vector3, bones: Array, sigma: float) -> Dictionary:
	var distances := {}
	var closest := INF
	for bone_name in bones:
		var distance := _segment_distance(point, bone_name)
		distances[bone_name] = distance
		closest = minf(closest, distance)
	var result := {}
	for bone_name in bones:
		result[bone_name] = exp(-(distances[bone_name] - closest) / sigma)
	return result


func _gate(weights: Dictionary, bone_name: String, factor: float) -> Dictionary:
	if weights.has(bone_name):
		weights[bone_name] *= factor
	return weights


func _head_weights(point: Vector3) -> Dictionary:
	var head_amount := _smoothstep(1.50, 1.565, point.y)
	var chest_amount := _smoothstep(1.50, 1.46, point.y)
	var neck_amount := (1.0 - head_amount) * (1.0 - chest_amount)
	return {"Head": head_amount, "Neck": neck_amount, "UpperChest": chest_amount}


func _torso_weights(point: Vector3, is_shirt: bool) -> Dictionary:
	var side := "Left" if point.x > 0.0 else "Right"
	var bones := ["Hips", "Spine", "Chest", "UpperChest", "Neck", side + "Shoulder", side + "UpperArm"]
	var weights := _segment_weights(point, bones, 0.04)
	var abs_x := absf(point.x)
	weights = _gate(weights, "Neck", _smoothstep(1.45, 1.50, point.y))
	weights = _gate(weights, side + "Shoulder", _smoothstep(0.03, 0.10, abs_x) * _smoothstep(1.30, 1.40, point.y))
	weights = _gate(weights, side + "UpperArm", 0.6 * _smoothstep(0.13, 0.19, abs_x) * _smoothstep(1.33, 1.43, point.y))
	# Below the belt the cloth/skin follows the thigh on its side, so the hem and
	# hips move with the legs instead of letting them poke through.
	var leg_share := _smoothstep(1.0, 0.9, point.y) * (0.75 if is_shirt else 0.55)
	var total := 0.0
	for bone_name in weights:
		total += weights[bone_name]
	for bone_name in weights:
		weights[bone_name] = weights[bone_name] / total * (1.0 - leg_share)
	# Split smoothly between the thighs across the centre line so the front and
	# back of the hem don't tear when the legs move apart.
	var left_fraction := _smoothstep(-0.07, 0.07, point.x)
	weights["LeftUpperLeg"] = leg_share * left_fraction
	weights["RightUpperLeg"] = leg_share * (1.0 - left_fraction)
	return weights


func _pelvis_weights(point: Vector3) -> Dictionary:
	var weights := _segment_weights(point, ["Hips", "Spine"], 0.04)
	var leg_share := 0.75 * _smoothstep(1.0, 0.86, point.y)
	var total := 0.0
	for bone_name in weights:
		total += weights[bone_name]
	for bone_name in weights:
		weights[bone_name] = weights[bone_name] / total * (1.0 - leg_share)
	var left_fraction := _smoothstep(-0.07, 0.07, point.x)
	weights["LeftUpperLeg"] = leg_share * left_fraction
	weights["RightUpperLeg"] = leg_share * (1.0 - left_fraction)
	return weights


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
