class_name VegetationLibrary
extends RefCounted
## Shared vegetation resources: materials, generated tree/bush meshes (near
## and far LOD), flower clumps, forest ground cover and rock meshes.
##
## Plant meshes are grown on a worker thread (`start_generation()`); poll
## `is_ready()` before using them. Everything is deterministic.

const VARIANTS := TreeSpecies.TREE_VARIANTS + TreeSpecies.BUSH_VARIANTS
const TEXTURE_DIR := "res://assets/textures/vegetation/"
const RockStrata := preload("res://scripts/world/rock_strata.gd")
const MODEL_DIR := "res://assets/models/vegetation/"

const BARK_TEXTURES := {
	"oak": "Bark001_1K-JPG",
	"ash": "Bark012_1K-JPG",
	"birch": "Bark007_1K-JPG",
	"spruce": "Bark012_1K-JPG",
}
## Peak-to-valley relief in fractions of a bark tile. The birch depth is
## for its cracked base. The shader attenuates it above the root flare.
const BARK_DEPTH := {"oak": 0.016, "ash": 0.010, "birch": 0.009, "spruce": 0.013}
const BARK_TINTS := {
	"oak": Color(0.85, 0.82, 0.78),
	"ash": Color(0.65, 0.78, 0.93),
	"birch": Color(1.0, 1.0, 0.97),
	"spruce": Color(0.62, 0.5, 0.42),
}
## Multiplied onto the (pale, photographic) leaf textures to reach natural,
## fairly dark summer-foliage albedo per species.
const LEAF_TINTS := {
	"oak": Color(0.66, 0.7, 0.5),
	"ash": Color(0.72, 0.76, 0.56),
	"birch": Color(0.78, 0.82, 0.58),
	"shrub": Color(0.86, 0.9, 0.72),
	"hazel": Color(0.85, 0.89, 0.69),
	"conifer": Color(0.9, 0.95, 0.92),
}
const ROCK_MODELS := ["rock_boulder_a", "rock_boulder_b", "rock_slab", "rock_round", "rock_stone_a", "rock_stone_b"]

## name -> { "near": ArrayMesh, "far": ArrayMesh, "height", "trunk_radius", "crown_radius" }
var trees: Dictionary = {}
var bushes: Dictionary = {}
## name -> Mesh
var flowers: Dictionary = {}
var forest_plants: Dictionary = {}
## name -> { "mesh": Mesh, "radius": float (bounding radius at scale 1) }
var rocks: Dictionary = {}

var bark_materials: Dictionary = {}
var leaf_materials: Dictionary = {}
var _shadow_materials: Dictionary = {}
var flower_material: ShaderMaterial
var rock_material: ShaderMaterial

var near_trunk_segments := 0
var _task_id := -1
var _generated: Dictionary = {}
var _ready := false


func _init() -> void:
	_create_materials()
	_load_rocks()
	flowers = FloraGenerator.build_flower_clumps(flower_material)
	forest_plants = ForestFlora.new().build_clumps()


## Kicks off plant mesh generation on a worker thread.
func start_generation() -> void:
	_task_id = WorkerThreadPool.add_task(_generate_all_plants, false, "Vegetation plant generation")


## Finalise whole variants on the main thread. A negative budget drains
## all remaining meshes for tools. Streaming can yield between variants.
func is_ready(budget_usec := -1) -> bool:
	if _ready:
		return true
	if _task_id >= 0:
		if not WorkerThreadPool.is_task_completed(_task_id):
			return false
		wait_for_generation()
	if _generated.is_empty():
		return false
	var start := Time.get_ticks_usec()
	for i in range(VARIANTS.size() - _generated.size(), VARIANTS.size()):
		var variant: Dictionary = VARIANTS[i]
		var target := trees if i < TreeSpecies.TREE_VARIANTS.size() else bushes
		target[variant.name] = _finalize_plant(variant)
		_generated.erase(variant.name)
		if budget_usec >= 0 and Time.get_ticks_usec() - start >= budget_usec:
			break
	_ready = _generated.is_empty()
	return _ready


## Blocks until a running generation task has finished (used on exit).
func wait_for_generation() -> void:
	if _task_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_task_id)
		_task_id = -1


## Blocking variant for tools and tests.
func generate_now() -> void:
	wait_for_generation()
	if _generated.is_empty():
		_generate_all_plants()
	_ready = false
	is_ready()


func _generate_all_plants() -> void:
	for variant: Dictionary in VARIANTS:
		var generator := TreeGenerator.new()
		generator.near_trunk_segments = near_trunk_segments
		var near := generator.generate(variant["species"], variant["seed"], TreeGenerator.Lod.NEAR, true)
		var far := generator.generate(variant["species"], variant["seed"], TreeGenerator.Lod.FAR, true)
		_generated[variant["name"]] = {"near": near, "far": far}


func _finalize_plant(variant: Dictionary) -> Dictionary:
	var species: Dictionary = variant["species"]
	var data: Dictionary = _generated[variant["name"]]
	var bark_material: Material = bark_materials[species["bark"]]
	var leaf_material: Material = leaf_materials[species["leaf"]]
	var near_data: Dictionary = data["near"]
	var plant := {
		"near": TreeGenerator.build_mesh(near_data, bark_material, leaf_material),
		"far": TreeGenerator.build_mesh(data["far"], bark_material, leaf_material),
		"height": near_data["height"],
		"trunk_stride": near_data["trunk_stride"],
		"trunk_radius": near_data["trunk_radius"],
		"crown_radius": near_data["crown_radius"],
	}
	for lod: String in ["near", "far"]:
		plant["woods_" + lod] = TreeGenerator.build_mesh(data[lod].woods, bark_material, leaf_material) \
			if data[lod].has("woods") else plant[lod]
	plant["shadow"] = shadow_mesh(data.far.get("woods", data.far), _shadow_materials[species.leaf])
	return plant


## Join the two far surfaces for a single shadow draw per cascade. The
## original colour, normals and UVs retain wind and leaf cutouts. The
## shadow shader needs neither bark UV repeat metadata nor tangents.
static func shadow_mesh(data: Dictionary, material: Material) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	for field in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
		arrays[field] = data.bark[field].duplicate()
		arrays[field].append_array(data.leaves[field])
	var offset: int = data.bark[Mesh.ARRAY_VERTEX].size()
	var indices: PackedInt32Array = data.bark[Mesh.ARRAY_INDEX].duplicate()
	for index in data.leaves[Mesh.ARRAY_INDEX]:
		indices.append(offset + index)
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	return mesh


## Trunks and terrain-fitted root shoulders share the same scan and depth.
static func bark_material(species: String, shader: Shader) -> ShaderMaterial:
	var prefix: String = TEXTURE_DIR + BARK_TEXTURES[species]
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("bark_albedo", load(prefix + "_Color.jpg"))
	material.set_shader_parameter("bark_normal", load(prefix + "_NormalGL.jpg"))
	material.set_shader_parameter("bark_relief", load(prefix + "_Relief.png"))
	material.set_shader_parameter("bark_depth", BARK_DEPTH[species])
	material.set_shader_parameter("tint", BARK_TINTS[species])
	return material


func _create_materials() -> void:
	var bark_shader: Shader = load("res://assets/shaders/bark.gdshader")
	# Use the coarse fissures from oak for the weathering mask. Ash has
	# much finer, flatter grain and benefits from additional broad contrast.
	var weathering: Texture2D = load(TEXTURE_DIR + BARK_TEXTURES.oak + "_Color.jpg")
	for bark_name: String in BARK_TEXTURES:
		var prefix: String = TEXTURE_DIR + BARK_TEXTURES[bark_name]
		var material := bark_material(bark_name, bark_shader)
		material.set_shader_parameter("bark_roughness", load(prefix + "_Roughness.jpg"))
		material.set_shader_parameter("weathering", weathering)
		if bark_name == "ash":
			material.set_shader_parameter("weather_contrast", 0.8)
		if bark_name == "birch":
			material.set_shader_parameter("moss_amount", 0.15)
			material.set_shader_parameter("birch_markings", 1.0)
		bark_materials[bark_name] = material

	var foliage_shader: Shader = load("res://assets/shaders/foliage.gdshader")
	for leaf_name: String in LEAF_TINTS:
		var material := ShaderMaterial.new()
		material.shader = foliage_shader
		material.set_shader_parameter("leaf_texture", load(TEXTURE_DIR + "leaf_cluster_" + leaf_name + ".png"))
		material.set_shader_parameter("leaf_normal", load(TEXTURE_DIR + "leaf_cluster_" + leaf_name + "_normal.png"))
		material.set_shader_parameter("tint", LEAF_TINTS[leaf_name])
		if leaf_name in ["shrub", "hazel"]:
			material.set_shader_parameter("diffuse_wrap", 0.72)
		leaf_materials[leaf_name] = material
		var shadow := ShaderMaterial.new()
		shadow.shader = preload("res://assets/shaders/forest_shadow.gdshader")
		shadow.set_shader_parameter("leaf_texture", material.get_shader_parameter("leaf_texture"))
		_shadow_materials[leaf_name] = shadow

	flower_material = ShaderMaterial.new()
	flower_material.shader = load("res://assets/shaders/foliage_flower.gdshader")

	rock_material = ShaderMaterial.new()
	rock_material.shader = load("res://assets/shaders/rock.gdshader")
	rock_material.set_shader_parameter("rock_albedo", load(TEXTURE_DIR + "mossy_rock_diff_2k.jpg"))
	rock_material.set_shader_parameter("rock_normal", load(TEXTURE_DIR + "mossy_rock_nor_gl_2k.jpg"))
	rock_material.set_shader_parameter("rock_roughness", load(TEXTURE_DIR + "mossy_rock_rough_2k.jpg"))


## Loads the Sculta-exported GLB rocks and swaps in the shared rock material.
func _load_rocks() -> void:
	for rock_name: String in ROCK_MODELS:
		var path: String = MODEL_DIR + rock_name + ".glb"
		if not ResourceLoader.exists(path):
			push_warning("Missing rock model " + path)
			continue
		var scene: PackedScene = load(path)
		var instance := scene.instantiate()
		var mesh_instance := _find_mesh_instance(instance)
		if mesh_instance == null:
			instance.free()
			continue
		var mesh: Mesh = mesh_instance.mesh.duplicate()
		# Keep scatter and clearance measurements tied to the source sculpt.
		var aabb := mesh.get_aabb()
		if rock_name == "rock_stone_b":
			mesh = RockStrata.build(mesh)
		for surface in mesh.get_surface_count():
			mesh.surface_set_material(surface, rock_material)
		rocks[rock_name] = {"mesh": mesh, "radius": maxf(aabb.size.x, aabb.size.z) * 0.5, "height": aabb.end.y}
		instance.free()


func _find_mesh_instance(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		return node
	for child in node.get_children():
		var found := _find_mesh_instance(child)
		if found:
			return found
	return null
