extends SceneTree
## Bakes a garment generated in tools/sculta/clothing/<id>/ into an equippable GarmentDef.
##
##   sh tools/clothing/build.sh <id>        (generator + Sculta + this bake)
##   perl -e 'alarm 300; exec @ARGV' godot --headless --path . \
##       --script res://tools/clothing/bake_garment.gd -- --garment=<id>
##
## Inputs (tools/sculta/clothing/<id>/):
##   garment.json            slot, hidden regions, wind response, materials (see docs/clothing-pipeline.md)
##   build/<id>.glb          geometry exported by Sculta (pieces named <group>__<piece>)
##   build/attributes.json   per-vertex edge/seam distances, shading and explicit bone weights
##   build/rig.json          extra bones, spring chains, body colliders
## Body reference: the baked player skin (assets/models/player/baked/*.res), whose
## weights are transferred to every garment vertex that isn't fully rigged explicitly.
##
## Outputs (assets/models/clothing/<id>/): <id>.tres (GarmentDef), <id>_mesh.res,
## <id>_skin.tres and mat_<material>.tres.

const Forearms := preload("res://tools/clothing/garment_forearms.gd")
const FemaleFit := preload("res://tools/player/fit_female_garments.gd")
const SOURCE_ROOT := "res://tools/sculta/clothing/"
const OUTPUT_ROOT := "res://assets/models/clothing/"
const BODY_DIR := "res://assets/models/player/baked/"
const BODY_SKIN := "res://assets/models/player/baked/player_skin.tres"
const BODY_REGIONS := ["head", "torso", "hands", "legs", "feet"]
const NOISE_PATH := "res://assets/textures/player/detail_noise.tres"
const TEXTURE_DIR := "res://assets/textures/clothing/"
const SHADERS := {
	"cloth": "res://assets/shaders/garment_cloth.gdshader",
	"woven": "res://assets/shaders/garment_woven.gdshader",
	"solid": "res://assets/shaders/garment_solid.gdshader",
}
const MAX_INFLUENCES := 4
const GRID_CELL := 0.03
## Body-weight transfer: nearest skin vertices blended by inverse distance.
const TRANSFER_NEIGHBOURS := 8
const FAR := 0.06

var _garment_id := ""
var _config := {}
## Body reference: positions, influences ({bone name: weight}) and a spatial hash.
var _body_positions := PackedVector3Array()
var _body_weights: Array[Dictionary] = []
var _body_grid := {}
var _bone_rests := {}  # bone name -> model-space rest Transform3D (body + garment bones)


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--garment="):
			_garment_id = argument.trim_prefix("--garment=")
	if _garment_id.is_empty():
		push_error("usage: -- --garment=<id>")
		quit(1)
		return
	var error := _bake()
	if error != OK:
		push_error("bake_garment failed: %s" % error_string(error))
	quit(error)


func _bake() -> int:
	var source_dir := SOURCE_ROOT + _garment_id + "/"
	var output_dir := OUTPUT_ROOT + _garment_id + "/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output_dir))
	_config = JSON.parse_string(FileAccess.get_file_as_string(source_dir + "garment.json"))
	var attributes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(source_dir + "build/attributes.json"))
	var rig: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(source_dir + "build/rig.json"))
	if _config == null or attributes == null or rig == null:
		push_error("Missing garment.json or build outputs; run tools/clothing/build.sh %s" % _garment_id)
		return ERR_FILE_NOT_FOUND

	for bone_name in PlayerRig.BONE_ORDER:
		_bone_rests[bone_name] = PlayerRig.rest_global(bone_name)
	var garment := GarmentDef.new()
	garment.garment_id = StringName(_garment_id)
	garment.slot = PlayerAppearance.Slot[String(_config.get("slot", "CHEST"))]
	garment.hidden_regions = PackedStringArray(_config.get("hidden_regions", []))
	garment.wind_response = float(_config.get("wind_response", 1.0))
	garment.layer = int(_config.get("layer", 1))
	_add_rig(garment, rig)
	_load_body()

	var parts := _load_glb(ProjectSettings.globalize_path(source_dir + "build/" + _garment_id + ".glb"))
	if parts.is_empty():
		return ERR_FILE_NOT_FOUND
	var materials := _build_materials(output_dir)

	# Pass 1: pieces with attributes (generated surfaces) get their weights; pass 2:
	# hardware copies the weights of the nearest generated surface (rigidly, per piece).
	var surfaces := {}  # material -> merged surface arrays
	var anchor_positions := PackedVector3Array()
	var anchor_influences := []
	var anchor_grid := {}
	var hardware := []
	var part_names: Array = parts.keys()
	part_names.sort()
	for part_name in part_names:
		if not attributes.has(part_name):
			hardware.append(part_name)
			continue
		var lookup := _attribute_lookup(attributes[part_name])
		var data: Dictionary = attributes[part_name]
		for surface in parts[part_name]:
			var vertex_data := []
			var missing := 0
			for i in surface["vertices"].size():
				var v: Vector3 = surface["vertices"][i]
				var index := _find_attribute(lookup, v)
				if index < 0:
					missing += 1
					vertex_data.append(_default_vertex(v, surface["normals"][i], _transferred(v, {})))
					continue
				var explicit: Variant = data["rig"][index]
				var influences := _transferred(v, explicit if explicit is Dictionary else {})
				vertex_data.append({
					"position": v, "normal": surface["normals"][i], "influences": influences,
					"edge": Vector2(data["edge"][index * 2], data["edge"][index * 2 + 1]),
					"seam": Vector2(data["seam"][index * 2], data["seam"][index * 2 + 1]),
					"color": Color(data["color"][index * 4], data["color"][index * 4 + 1], data["color"][index * 4 + 2], data["color"][index * 4 + 3]),
				})
				var key := _grid_key(v)
				if not anchor_grid.has(key):
					anchor_grid[key] = PackedInt32Array()
				anchor_grid[key].append(anchor_positions.size())
				anchor_positions.append(v)
				anchor_influences.append(influences)
			if missing > 0:
				push_warning("%s: %d vertices without attributes (body weights only)" % [part_name, missing])
			_append(surfaces, surface["material"], vertex_data, surface["indices"])
	for part_name in hardware:
		var centre := Vector3.ZERO
		var count := 0
		for surface in parts[part_name]:
			for v in surface["vertices"]:
				centre += v
				count += 1
		centre /= maxf(count, 1)
		var nearest := _nearest_in(anchor_grid, anchor_positions, centre)
		var influences: Array = anchor_influences[nearest] if nearest >= 0 else _transferred(centre, {})
		# garment.json "hardware_bones": part-name prefix -> bone, for hardware that hangs
		# from something rigid (a pouch on the belt) rather than the surface nearest to it.
		var hardware_bones: Dictionary = _config.get("hardware_bones", {})
		for prefix in hardware_bones:
			if String(part_name).begins_with(prefix):
				influences = [[hardware_bones[prefix], 1.0]]
		for surface in parts[part_name]:
			var vertex_data := []
			for i in surface["vertices"].size():
				vertex_data.append(_default_vertex(surface["vertices"][i], surface["normals"][i], influences))
			_append(surfaces, surface["material"], vertex_data, surface["indices"])

	garment.skin = _build_skin()
	ResourceSaver.save(garment.skin, output_dir + _garment_id + "_skin.tres")
	garment.skin = load(output_dir + _garment_id + "_skin.tres")
	var bind_index := {}
	for i in garment.skin.get_bind_count():
		bind_index[String(garment.skin.get_bind_name(i))] = i
	var mesh := _build_mesh(surfaces, materials, bind_index)
	ResourceSaver.save(mesh, output_dir + _garment_id + "_mesh.res")
	garment.mesh = load(output_dir + _garment_id + "_mesh.res")
	if _config.get("female_fit", false):
		var fitted := FemaleFit.recut(mesh, false)
		if _config.has("forearm_start"):
			Forearms.append_to(fitted, load(BODY_DIR + "female/torso.res"), load(BODY_SKIN),
					bind_index, _config.forearm_start)
		fitted.generate_lods(25.0, 60.0, [])
		var path := output_dir + _garment_id + "_female.res"
		var saved := ResourceSaver.save(fitted.get_mesh(), path)
		if saved != OK:
			return saved
		garment.female_mesh = load(path)
	var error := ResourceSaver.save(garment, output_dir + _garment_id + ".tres")
	print("saved %s%s.tres" % [output_dir, _garment_id])
	return error


# ------------------------------------------------------------------ rig

func _add_rig(garment: GarmentDef, rig: Dictionary) -> void:
	var rests: Array[Transform3D] = []
	for bone in rig.get("bones", []):
		var head := _vector(bone["head"])
		var tail := _vector(bone["tail"])
		var rest := _rest_from_head_tail(head, tail)
		_bone_rests[bone["name"]] = rest
		garment.bone_names.append(bone["name"])
		garment.bone_parents.append(bone["parent"])
		rests.append(rest)
	garment.bone_rests = rests
	var chains: Array[GarmentChain] = []
	for chain_data in rig.get("chains", []):
		var chain := GarmentChain.new()
		chain.root_bone = chain_data["root"]
		chain.end_bone = chain_data["end"]
		chain.end_length = chain_data.get("end_length", 0.1)
		chain.radius = chain_data.get("radius", 0.02)
		chain.stiffness = chain_data.get("stiffness", 1.0)
		chain.drag = chain_data.get("drag", 0.4)
		chain.gravity = chain_data.get("gravity", 0.0)
		chain.wind_factor = chain_data.get("wind_factor", 1.0)
		chain.collider_names = PackedStringArray(chain_data.get("colliders", []))
		chain.mode = GarmentChain.Mode.KINEMATIC if chain_data.get("mode", "spring") == "kinematic" else GarmentChain.Mode.SPRING
		# Deflection samples: model-space points per chain bone -> that bone's rest space.
		var samples: Array[PackedVector3Array] = []
		var chain_bones: Array = chain_data.get("bones", [])
		var sample_lists: Array = chain_data.get("samples", [])
		for index in mini(chain_bones.size(), sample_lists.size()):
			var rest: Transform3D = _bone_rests[chain_bones[index]]
			var local := PackedVector3Array()
			for point in sample_lists[index]:
				local.append(rest.affine_inverse() * _vector(point))
			samples.append(local)
		chain.bone_samples = samples
		chain.follow_bone = chain_data.get("follow_bone", "")
		chain.follow = chain_data.get("follow", 0.0)
		if chain_data.has("outward"):
			var root_rest: Transform3D = _bone_rests[chain.root_bone]
			chain.outward = (root_rest.basis.inverse() * _vector(chain_data["outward"])).normalized()
		chains.append(chain)
	garment.chains = chains
	garment.colliders = _colliders(rig.get("colliders", []))
	garment.layer_colliders = _colliders(rig.get("layer_colliders", []))


func _colliders(entries: Array) -> Array[GarmentCollider]:
	var colliders: Array[GarmentCollider] = []
	for collider_data in entries:
		var collider := GarmentCollider.new()
		collider.collider_name = collider_data["name"]
		collider.bone = collider_data["bone"]
		collider.radius = collider_data.get("radius", 0.08)
		collider.height = collider_data.get("height", 0.0)
		# Model-space centre/axis -> the bone's rest space (capsules run along local +Y).
		var rest: Transform3D = _bone_rests[collider.bone]
		collider.position_offset = rest.affine_inverse() * _vector(collider_data["centre"])
		var local_axis := (rest.basis.inverse() * _vector(collider_data["axis"])).normalized()
		collider.rotation_offset = Quaternion(Vector3.UP, local_axis)
		colliders.append(collider)
	return colliders


## Same convention as PlayerRig.rest_global: +Y along the bone, +Z toward the front (or up).
func _rest_from_head_tail(head: Vector3, tail: Vector3) -> Transform3D:
	var y_axis := (tail - head).normalized()
	var reference := Vector3.BACK
	if absf(y_axis.dot(reference)) > 0.8:
		reference = Vector3.UP
	var x_axis := y_axis.cross(reference).normalized()
	var z_axis := x_axis.cross(y_axis).normalized()
	return Transform3D(Basis(x_axis, y_axis, z_axis), head)


func _build_skin() -> Skin:
	var skin := Skin.new()
	for bone_name in _bone_rests:
		skin.add_named_bind(bone_name, (_bone_rests[bone_name] as Transform3D).affine_inverse())
	return skin


# ------------------------------------------------------------------ body reference

func _load_body() -> void:
	var body_skin: Skin = load(BODY_SKIN)
	for region in BODY_REGIONS:
		var mesh: ArrayMesh = load(BODY_DIR + region + ".res")
		for surface in mesh.get_surface_count():
			if mesh.surface_get_name(surface) != "skin":
				continue
			var arrays := mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			for i in vertices.size():
				var influence := {}
				for slot in MAX_INFLUENCES:
					var w := weights[i * MAX_INFLUENCES + slot]
					if w > 0.0:
						var bone_name := String(body_skin.get_bind_name(bones[i * MAX_INFLUENCES + slot]))
						influence[bone_name] = influence.get(bone_name, 0.0) + w
				var key := _grid_key(vertices[i])
				if not _body_grid.has(key):
					_body_grid[key] = PackedInt32Array()
				_body_grid[key].append(_body_positions.size())
				_body_positions.append(vertices[i])
				_body_weights.append(influence)
	print("body reference: %d skin vertices" % _body_positions.size())


## Explicit garment weights plus the remainder from the nearest body skin.
func _transferred(p: Vector3, explicit: Dictionary) -> Array:
	var weights := {}
	var explicit_total := 0.0
	for bone_name in explicit:
		weights[bone_name] = float(explicit[bone_name])
		explicit_total += float(explicit[bone_name])
	var remainder := 1.0 - explicit_total
	if remainder > 0.001:
		var nearest := _nearest_body(p, TRANSFER_NEIGHBOURS)
		var body := {}
		var total := 0.0
		for entry in nearest:
			var w: float = 1.0 / maxf(entry[0], 0.002)
			w *= w
			for bone_name in _body_weights[entry[1]]:
				body[bone_name] = body.get(bone_name, 0.0) + w * _body_weights[entry[1]][bone_name]
			total += w
		for bone_name in body:
			weights[bone_name] = weights.get(bone_name, 0.0) + remainder * body[bone_name] / total
	return _normalize_top(weights)


func _nearest_body(p: Vector3, count: int) -> Array:
	var centre := _grid_key(p)
	var found := []
	var reach := 1
	while found.size() < count and reach < 12:
		found.clear()
		for x in range(-reach, reach + 1):
			for y in range(-reach, reach + 1):
				for z in range(-reach, reach + 1):
					var key := centre + Vector3i(x, y, z)
					if _body_grid.has(key):
						for index in _body_grid[key]:
							found.append([p.distance_to(_body_positions[index]), index])
		reach += 1
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return found.slice(0, count)


func _nearest_in(grid: Dictionary, positions: PackedVector3Array, p: Vector3) -> int:
	var centre := _grid_key(p)
	var best := -1
	var best_distance := INF
	for reach in range(1, 10):
		for x in range(-reach, reach + 1):
			for y in range(-reach, reach + 1):
				for z in range(-reach, reach + 1):
					var key := centre + Vector3i(x, y, z)
					if grid.has(key):
						for index in grid[key]:
							var d := p.distance_to(positions[index])
							if d < best_distance:
								best_distance = d
								best = index
		if best >= 0:
			return best
	return best


func _normalize_top(raw: Dictionary) -> Array:
	var pairs := []
	for bone_name in raw:
		if raw[bone_name] > 0.0:
			pairs.append([bone_name, float(raw[bone_name])])
	pairs.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	pairs = pairs.slice(0, MAX_INFLUENCES)
	var total := 0.0
	for pair in pairs:
		total += pair[1]
	if total <= 0.0:
		return [["Hips", 1.0]]
	for pair in pairs:
		pair[1] /= total
	return pairs


# ------------------------------------------------------------------ geometry

func _load_glb(path: String) -> Dictionary:
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(path, state) != OK:
		push_error("Cannot read " + path)
		return {}
	var root := document.generate_scene(state)
	var parts := {}
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		var to_model := _model_transform(instance, root)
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
			var material := instance.mesh.surface_get_material(surface)
			surfaces.append({"material": material.resource_name if material != null else "leather",
				"vertices": vertices, "normals": normals, "indices": indices})
		parts[String(instance.name)] = surfaces
	root.free()
	return parts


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


func _attribute_lookup(data: Dictionary) -> Dictionary:
	var lookup := {}
	var positions: Array = data["position"]
	for index in positions.size() / 3:
		var p := Vector3(positions[index * 3], positions[index * 3 + 1], positions[index * 3 + 2])
		lookup[_fine_key(p)] = index
	return lookup


func _find_attribute(lookup: Dictionary, p: Vector3) -> int:
	var key := _fine_key(p)
	if lookup.has(key):
		return lookup[key]
	for x in range(-1, 2):
		for y in range(-1, 2):
			for z in range(-1, 2):
				var near := key + Vector3i(x, y, z)
				if lookup.has(near):
					return lookup[near]
	return -1


func _fine_key(p: Vector3) -> Vector3i:
	return Vector3i(roundi(p.x * 5000.0), roundi(p.y * 5000.0), roundi(p.z * 5000.0))


func _grid_key(p: Vector3) -> Vector3i:
	return Vector3i(floori(p.x / GRID_CELL), floori(p.y / GRID_CELL), floori(p.z / GRID_CELL))


func _default_vertex(p: Vector3, normal: Vector3, influences: Array) -> Dictionary:
	return {"position": p, "normal": normal, "influences": influences, "edge": Vector2(FAR, 0.0),
		"seam": Vector2(FAR, 0.0), "color": Color(1.0, 0.35, 0.5, 0.0)}


func _vector(values: Array) -> Vector3:
	return Vector3(values[0], values[1], values[2])


func _append(surfaces: Dictionary, material_name: String, vertex_data: Array, indices: PackedInt32Array) -> void:
	if not surfaces.has(material_name):
		surfaces[material_name] = {"vertices": [], "indices": PackedInt32Array()}
	var surface: Dictionary = surfaces[material_name]
	var base: int = surface["vertices"].size()
	surface["vertices"].append_array(vertex_data)
	for index in indices:
		surface["indices"].append(base + index)


func _build_mesh(surfaces: Dictionary, materials: Dictionary, bind_index: Dictionary) -> ArrayMesh:
	var importer_mesh := ImporterMesh.new()
	var material_names: Array = surfaces.keys()
	material_names.sort()
	var total_triangles := 0
	var flags := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) \
		| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	for material_name in material_names:
		var vertex_data: Array = surfaces[material_name]["vertices"]
		var vertices := PackedVector3Array()
		var normals := PackedVector3Array()
		var uv := PackedVector2Array()
		var uv2 := PackedVector2Array()
		var colors := PackedColorArray()
		var custom0 := PackedFloat32Array()
		var custom1 := PackedFloat32Array()
		var bones := PackedInt32Array()
		var weights := PackedFloat32Array()
		for vertex in vertex_data:
			var p: Vector3 = vertex["position"]
			var n: Vector3 = vertex["normal"]
			vertices.append(p)
			normals.append(n)
			uv.append(vertex["edge"])
			uv2.append(vertex["seam"])
			colors.append(vertex["color"])
			custom0.append_array([p.x, p.y, p.z, 0.0])
			custom1.append_array([n.x, n.y, n.z, 0.0])
			var influences: Array = vertex["influences"]
			for slot in MAX_INFLUENCES:
				if slot < influences.size():
					bones.append(bind_index[influences[slot][0]])
					weights.append(influences[slot][1])
				else:
					bones.append(0)
					weights.append(0.0)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_TEX_UV2] = uv2
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_CUSTOM0] = custom0
		arrays[Mesh.ARRAY_CUSTOM1] = custom1
		arrays[Mesh.ARRAY_BONES] = bones
		arrays[Mesh.ARRAY_WEIGHTS] = weights
		arrays[Mesh.ARRAY_INDEX] = surfaces[material_name]["indices"]
		var material: Material = materials.get(material_name)
		if material == null:
			push_warning("No material '%s' in garment.json" % material_name)
		importer_mesh.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, material, material_name, flags)
		var triangles: int = surfaces[material_name]["indices"].size() / 3
		total_triangles += triangles
		print("  %s: %d vertices, %d triangles" % [material_name, vertices.size(), triangles])
	if _config.has("forearm_start"):
		total_triangles += Forearms.append_to(importer_mesh, load(BODY_DIR + "torso.res"),
				load(BODY_SKIN), bind_index, _config.forearm_start)
	importer_mesh.generate_lods(25.0, 60.0, [])
	print("%s: %d triangles (LOD0), %d LODs on the first surface" % [_garment_id, total_triangles, importer_mesh.get_surface_lod_count(0)])
	return importer_mesh.get_mesh()


# ------------------------------------------------------------------ materials

func _build_materials(output_dir: String) -> Dictionary:
	var noise: Texture2D = load(NOISE_PATH)
	var result := {}
	var definitions: Dictionary = _config.get("materials", {})
	for material_name in definitions:
		var definition: Dictionary = definitions[material_name]
		var material := ShaderMaterial.new()
		material.resource_name = material_name
		material.shader = load(SHADERS[definition.get("shader", "cloth")])
		material.set_shader_parameter("detail_noise", noise)
		if definition.has("weave"):
			material.set_shader_parameter("weave", load(TEXTURE_DIR + String(definition["weave"])))
		if definition.has("textures"):
			var prefix: String = TEXTURE_DIR + String(definition["textures"])
			var albedo: Texture2D = load(prefix + "_albedo.jpg")
			material.set_shader_parameter("albedo_texture", albedo)
			material.set_shader_parameter("normal_texture", load(prefix + "_normal.png"))
			material.set_shader_parameter("roughness_texture", load(prefix + "_roughness.jpg"))
			material.set_shader_parameter("texture_mean_luminance", _mean_luminance(albedo))
		else:
			material.set_shader_parameter("texture_mean_luminance", 1.0)
			material.set_shader_parameter("roughness_texture_amount", 0.0)
			material.set_shader_parameter("normal_strength", 0.0)
		var parameters: Dictionary = definition.get("params", {})
		for parameter in parameters:
			var value: Variant = parameters[parameter]
			if value is Array and value.size() == 3:
				value = Color(value[0], value[1], value[2])
			material.set_shader_parameter(parameter, value)
		var path: String = output_dir + "mat_" + material_name + ".tres"
		ResourceSaver.save(material, path)
		result[material_name] = load(path)
	return result


func _mean_luminance(texture: Texture2D) -> float:
	var image := texture.get_image()
	if image == null:
		return 0.3
	if image.is_compressed():
		image.decompress()
	image.resize(32, 32)
	var total := 0.0
	for y in 32:
		for x in 32:
			var c := image.get_pixel(x, y).srgb_to_linear()
			total += c.r * 0.299 + c.g * 0.587 + c.b * 0.114
	return total / 1024.0
