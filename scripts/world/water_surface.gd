class_name WaterSurface
extends Node3D
## Displace a continuous ocean grid in the water shader. Lakes share unit
## discs scaled to each basin. The actual shore is the intersection with
## the same terrain triangles that the player sees.

const MATERIAL := preload("res://assets/shaders/water_material.tres")
const HORIZON := 2304.0
const LAKE_DISTANCE := 1024.0
const WAVE_END := 120.0
const REFRESH := 64.0

## A finite value supplies a single ocean to standalone island maps.
var ocean_only_level := NAN
var ocean_radius := HORIZON
var _material: ShaderMaterial
var _ocean: MeshInstance3D
var _swell: ArrayMesh
var _horizon: PlaneMesh
var _lake_mesh: Array[ArrayMesh]
var _lakes: Dictionary[Vector2, MeshInstance3D] = {}
var _pending: Dictionary[Vector2, Rect2] = {}
var _region := Vector2i.MAX
var _wet_camera: Camera3D
var _wet_at_sea := false
var _original_environment: Environment
var _underwater: Environment
var _rippling := false
var _sample_cell := Vector2i.MAX
var _near_ceiling := INF
var _terrain_seed := WorldGen.world_seed

@onready var _terrain := get_node_or_null("../Terrain") as TerrainStreamer


func _ready() -> void:
	_material = MATERIAL.duplicate()
	# Build all four grids during loading, never on the first approach.
	_swell = _ocean_grid(ocean_radius)
	_horizon = PlaneMesh.new()
	_horizon.size = Vector2.ONE * (2.0 * HORIZON)
	_ocean = _surface("Ocean")
	_ocean.set_instance_shader_parameter("ocean", 1.0)
	_ocean.visible = false
	_lake_mesh = [_disc(128), _disc(48), _disc(12)]
	# Apply the waterline to the camera after the controller has moved it.
	process_priority = 20


func _exit_tree() -> void:
	_restore_camera()


func _surface(label: String) -> MeshInstance3D:
	var patch := MeshInstance3D.new()
	patch.name = label
	patch.material_override = _material
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	patch.extra_cull_margin = 0.4
	add_child(patch)
	return patch


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		_restore_camera()
		return
	var eye := camera.global_position
	var center := Vector2(eye.x, eye.z)
	var coord := Vector2i((center / REFRESH).floor())
	if coord != _region:
		_region = coord
		_refresh((Vector2(coord) + Vector2.ONE * 0.5) * REFRESH)
	# Show each lake only when terrain is there to mask its outer rim.
	if not _pending.is_empty():
		for point: Vector2 in _pending.keys():
			if _terrain.has_terrain_for(_pending[point]):
				_lakes[point].visible = true
				_pending.erase(point)
	# Half-metre snap keeps close vertices fixed in world space. The shader
	# samples world coordinates, independent of the camera's orientation.
	_ocean.position = Vector3(snappedf(eye.x, 0.5), _sea_level(), snappedf(eye.z, 0.5))
	_ocean.visible = _ocean.mesh == _swell or not _ground_blocks_ocean(camera)
	_camera_waterline(camera)
	_wake(get_tree().get_first_node_in_group("player") as CharacterBody3D)


func _sea_level() -> float:
	return WorldGen.SEA_LEVEL if is_nan(ocean_only_level) else ocean_only_level


func _level(point: Vector3) -> float:
	return WorldGen.get_water_level(point.x, point.z) if is_nan(ocean_only_level) else ocean_only_level


func _refresh(center: Vector2) -> void:
	if not is_nan(ocean_only_level):
		_ocean.mesh = _swell
		return
	# From inland the horizon needs just two triangles. Include one full
	# grid of margin for shoreline bends and motion until the next refresh.
	_ocean.mesh = _swell if _near_sea(center) else _horizon

	var area := Rect2(center - Vector2.ONE * LAKE_DISTANCE, Vector2.ONE * (LAKE_DISTANCE * 2))
	var keep := {}
	for lake in WorldGen.lakes_in_rect(area):
		var point: Vector2 = lake.center
		var radius: float = lake.radius
		keep[point] = true
		var patch: MeshInstance3D = _lakes.get(point)
		if not patch:
			patch = _surface("Lake")
			patch.position = Vector3(point.x, lake.level, point.y)
			patch.scale = Vector3(radius, 1.0, radius)
			_lakes[point] = patch
			if _terrain:
				_pending[point] = Rect2(point - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)
				patch.visible = false
		var shore := point.distance_to(center) - radius
		patch.mesh = _lake_mesh[0 if shore < 80.0 else (1 if shore < WAVE_END + REFRESH else 2)]
	for point: Vector2 in _lakes.keys():
		if not keep.has(point):
			_lakes[point].queue_free()
			_lakes.erase(point)
			_pending.erase(point)


## Only skip the screen-reading ocean when every view ray crosses opaque
## ground first. A dry patch alone cannot rule out a distant visible coast.
func _ground_blocks_ocean(camera: Camera3D) -> bool:
	if not _terrain or camera.global_basis.z.y < 0.35 or camera.projection != Camera3D.PROJECTION_PERSPECTIVE:
		return false
	if _terrain.leaf_size != WorldGen.CHUNK_SIZE or _terrain.cells_per_node != WorldGen.CHUNK_SIZE \
			or _terrain.global_transform != Transform3D.IDENTITY or WorldGen.world_seed != _terrain_seed \
			or camera.is_physics_interpolated_and_enabled() or get_viewport().use_xr:
		return false

	var ground := _terrain.material as ShaderMaterial
	if not ground or ground.shader != preload("res://assets/shaders/terrain.gdshader"):
		return false

	# Enclose the corners by at least one render pixel for jitter. Use the
	# least downward slope and longest ray to cover all intermediate pixels.
	var size := get_viewport().get_visible_rect().size * get_viewport().scaling_3d_scale
	if minf(size.x, size.y) < 40.0:
		return false
	var view := camera.get_camera_transform()
	var projection := camera.get_camera_projection()
	var half_width := 1.05 / projection.x.x
	var half_height := 1.05 / projection.y.y
	var ray_length := sqrt(1.0 + half_width * half_width + half_height * half_height)
	var down := view.basis.z.y - absf(view.basis.x.y) * half_width - absf(view.basis.y.y) * half_height
	if down <= 0.0 or camera.near * ray_length >= 1.0:
		return false

	# A 3x3 block of full-resolution leaves contains at least one chunk
	# in every direction. All rays must drop below the entire block within
	# that distance, or end on the ocean beneath it. Skirts only lower AABBs.
	var eye := view.origin
	var limit := maxf(WorldGen.SEA_LEVEL, eye.y - WorldGen.CHUNK_SIZE * down / ray_length) + 0.5
	var center := WorldGen.chunk_coord_for(eye)
	for z in range(center.y - 1, center.y + 2):
		for i in range(center.x - 1, center.x + 2):
			var leaf := _terrain._ready_nodes.get(Vector3i(i, z, 0)) as MeshInstance3D
			if not leaf or leaf is TerrainStreamer.CaveLeaf or not leaf.is_visible_in_tree() \
					or leaf.material_override != ground or (leaf.layers & camera.cull_mask) == 0 \
					or leaf.mesh.get_aabb().position.y <= limit:
				return false

	# The near plane lies within one metre of the eye. Bound every triangle
	# touching that neighbourhood by its highest corner, including at seams.
	var cell := Vector2i(floori(eye.x), floori(eye.z))
	if cell != _sample_cell:
		_sample_cell = cell
		_near_ceiling = -INF
		for z in range(cell.y - 1, cell.y + 3):
			for i in range(cell.x - 1, cell.x + 3):
				_near_ceiling = maxf(_near_ceiling, WorldGen.get_height(i, z))
	return eye.y - camera.near * ray_length > _near_ceiling + 0.1


func _near_sea(center: Vector2) -> bool:
	for z in range(-2, 3):
		for x in range(-2, 3):
			if WorldGen.get_height(center.x + x * 128.0, center.y + z * 128.0) < WorldGen.SEA_LEVEL + 14.0:
				return true
	return false


func _wake(body: CharacterBody3D) -> void:
	if body:
		var feet := body.global_position
		var level := _level(feet)
		if feet.y < level and feet.y > level - 2.0:
			var velocity := Vector2(body.velocity.x, body.velocity.z)
			var strength := lerpf(0.3, 1.0, smoothstep(0.0, 3.0, velocity.length()))
			_material.set_shader_parameter("swimmer", Vector4(feet.x, feet.z, strength, level))
			_material.set_shader_parameter("swim_direction", velocity.normalized())
			_rippling = true
			return
	if _rippling:
		_material.set_shader_parameter("swimmer", Vector4.ZERO)
		_material.set_shader_parameter("swim_direction", Vector2.ZERO)
		_rippling = false


## Override just the submerged camera. A little hysteresis avoids flashing
## between environments when a spring arm rests against the waterline.
func _camera_waterline(camera: Camera3D) -> void:
	var eye := camera.global_position
	var level := _level(eye)
	var at_sea := level == _sea_level()
	var depth := level - eye.y
	if _wet_camera and (_wet_camera != camera or _wet_at_sea != at_sea or depth < -0.03):
		_restore_camera()
	if depth > 0.03 and not _wet_camera:
		_original_environment = camera.environment
		var source := _original_environment if _original_environment else get_world_3d().environment
		if not source:
			return
		_underwater = source.duplicate()
		_underwater.fog_enabled = true
		_underwater.fog_mode = Environment.FOG_MODE_EXPONENTIAL
		# Match the surface tint and shorter sightline of silty inland water.
		_wet_at_sea = at_sea
		_underwater.fog_light_color = Color("257782") if at_sea else Color("437965")
		_underwater.fog_density = 0.105 if at_sea else 0.148
		_underwater.fog_height_density = 0.0
		_underwater.fog_aerial_perspective = 0.0
		_underwater.fog_sky_affect = 1.0
		_underwater.adjustment_enabled = true
		_underwater.adjustment_brightness = 0.84
		_wet_camera = camera
		camera.environment = _underwater


func _restore_camera() -> void:
	if is_instance_valid(_wet_camera) and _wet_camera.environment == _underwater:
		_wet_camera.environment = _original_environment
	_wet_camera = null
	_original_environment = null
	_underwater = null


## Expand a single grid towards the horizon. No overlapping transparent
## rings or T-junctions. Outside the last band wave displacement is zero.
static func _ocean_grid(horizon := HORIZON) -> ArrayMesh:
	var axis := PackedFloat32Array([0.0])
	for band in 4:
		var step := 0.5 * (1 << band)
		for i in (32 if band == 0 else 16):
			axis.append(axis[-1] + step)
	axis.append(horizon)
	var negative := PackedFloat32Array()
	for i in range(axis.size() - 1, 0, -1):
		negative.append(-axis[i])
	negative.append_array(axis)
	return _grid(negative, false)


static func _disc(cells: int) -> ArrayMesh:
	var axis := PackedFloat32Array()
	for i in cells + 1:
		axis.append(2.0 * i / cells - 1.0)
	return _grid(axis, true)


static func _grid(axis: PackedFloat32Array, circular: bool) -> ArrayMesh:
	var row := axis.size()
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	normals.resize(row * row)
	normals.fill(Vector3.UP)
	for z in row:
		for x in row:
			var u := axis[x]
			var v := axis[z]
			# Square-to-disc mapping puts the entire border on the basin rim.
			if circular:
				vertices.append(Vector3(u * sqrt(1.0 - v * v * 0.5), 0, v * sqrt(1.0 - u * u * 0.5)))
			else:
				vertices.append(Vector3(u, 0, v))
			if x + 1 < row and z + 1 < row:
				var i := z * row + x
				indices.append_array([i, i + 1, i + row, i + 1, i + row + 1, i + row])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
