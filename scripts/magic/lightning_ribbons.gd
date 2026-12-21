class_name LightningRibbons
extends Node3D
## All paths and flares from a discharge share a single transparent draw.
## Points are local. The shader expands each wire around its centreline in view space.

const ARC := preload("res://assets/shaders/magic/lightning_bolt.gdshader")

var _mesh := ArrayMesh.new()
var _points := PackedVector3Array()
var _tangents := PackedVector3Array()
var _uv := PackedVector2Array()
var _profile := PackedVector2Array()
var _indices := PackedInt32Array()


func _init() -> void:
	var glow := ShaderMaterial.new()
	glow.shader = ARC
	var arcs := MeshInstance3D.new()
	arcs.name = "Filaments"
	arcs.mesh = _mesh
	arcs.material_override = glow
	arcs.extra_cull_margin = 0.6
	arcs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(arcs)


func clear_arcs() -> void:
	_points.clear()
	_tangents.clear()
	_uv.clear()
	_profile.clear()
	_indices.clear()


## Width is the diameter of the white-hot core in metres. Taper the tips
## of leaders which terminate in the air instead of finding a conductor.
func add_arc(points: PackedVector3Array, width: float, strength: float, taper := false) -> void:
	var last := points.size() - 1
	if last <= 0:
		return
	# Fit the halo to the broader direction of travel. Following every
	# kink would fold the additive triangles back across one another.
	var span := clampi(ceili(5.0 * width * last / maxf(0.01, points[0].distance_to(points[last]))), 1, 10)
	for i in points.size():
		var t := float(i) / last
		var tangent := points[maxi(i - span, 0)].direction_to(points[mini(i + span, last)])
		var weight := 1.0 - t * t * 0.95 if taper else 1.0
		var profile := Vector2(width * weight, strength * weight)
		var n := _points.size()
		# Split down the centre so the white filament stays on the
		# actual path even if the outer halo folds across a sharp bend.
		for side in 3:
			_points.append(points[i])
			_tangents.append(tangent)
			_uv.append(Vector2(side - 1, t))
			_profile.append(profile)
		if i < last:
			_indices.append_array([n, n+1, n+3, n+3, n+1, n+4, n+1, n+2, n+4, n+4, n+2, n+5])


func add_flare(point: Vector3, radius: float, strength: float) -> void:
	var n := _points.size()
	for i in 4:
		_points.append(point)
		_tangents.append(Vector3.UP)
		_uv.append(Vector2(2 * (i % 2) - 1, 2 * (i >> 1) - 1))
		_profile.append(Vector2(-radius, strength))
	_indices.append_array([n, n+1, n+2, n+2, n+1, n+3])


func finish_arcs() -> void:
	_mesh.clear_surfaces()
	if _points.is_empty():
		return
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = _points
	data[Mesh.ARRAY_NORMAL] = _tangents
	data[Mesh.ARRAY_TEX_UV] = _uv
	data[Mesh.ARRAY_TEX_UV2] = _profile
	data[Mesh.ARRAY_INDEX] = _indices
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
