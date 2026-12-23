extends ForestBatch
## Tree batches span 64 m and can straddle the entire view. Cull each
## tree by its transformed mesh bounds before submitting wind and cutouts.

var centers := PackedVector3Array()
var extents := PackedVector3Array()
var origins := PackedVector3Array()


func bounds(buffer: PackedFloat32Array, band: Vector4) -> void:
	prepare(buffer, band)
	origins = _roots.duplicate()
	# Rebuild after 1 m or a 2 degree turn. Pad each bound for wind,
	# one metre of travel and rotation at its maximum sight distance.
	var box := multimesh.mesh.get_aabb()
	_inner_squared = maxf(0, band.x - 1.5) ** 2
	_outer_squared = (band.w + 1.5) ** 2
	for index in origins.size():
		var k := index * STRIDE
		var rotation := Basis(Vector3(buffer[k], buffer[k + 4], buffer[k + 8]),
				Vector3(buffer[k + 1], buffer[k + 5], buffer[k + 9]),
				Vector3(buffer[k + 2], buffer[k + 6], buffer[k + 10]))
		var world := Transform3D(rotation, global_position + origins[index]) * box
		var padding := 2.0 + (band.w + world.size.length()) * 0.036
		centers.append(world.get_center())
		extents.append(world.size * 0.5 + Vector3.ONE * padding)


func filter(view: View) -> void:
	var eye := view.eye
	var local := eye - global_position
	var dx := maxf(absf(local.x) - _half_size, 0.0)
	var dz := maxf(absf(local.z) - _half_size, 0.0)
	if dx * dx + dz * dz > _outer_squared:
		if not _selected.is_empty():
			update_focus(eye)
		return
	var planes := view.planes if cast_shadow == SHADOW_CASTING_SETTING_OFF else view.shadow_planes
	for i in origins.size():
		var distance := local.distance_squared_to(origins[i])
		if distance > _outer_squared or distance < _inner_squared:
			continue
		_roots[i] = origins[i]
		for plane in planes:
			if plane.distance_to(centers[i]) > plane.normal.abs().dot(extents[i]):
				_roots[i] = Vector3.INF
				break
	update_focus(eye)


## Camera state shared by all the batches in a forest. Keep colour
## geometry available in every direction for the initial probe captures.
class View:
	var eye := Vector3.INF
	var planes: Array[Plane] = []
	var shadow_planes: Array[Plane] = []
	var _basis := Basis.IDENTITY
	var _projection := Projection.IDENTITY
	var _rays: Vector3
	var _capture_frames: int

	func _init(rays: Vector3, capture_frames: int) -> void:
		_rays = rays.normalized()
		_capture_frames = capture_frames

	func refresh(camera: Camera3D) -> bool:
		var view := camera.get_camera_transform()
		if _capture_frames > 0:
			_capture_frames -= 1
			if _capture_frames == 0:
				eye = Vector3.INF
		if eye.distance_squared_to(view.origin) < 1.0 and _projection == camera.get_camera_projection() \
				and _basis.get_rotation_quaternion().angle_to(view.basis.get_rotation_quaternion()) < deg_to_rad(2.0):
			return false
		eye = view.origin
		_basis = view.basis
		_projection = camera.get_camera_projection()
		planes = camera.get_frustum()
		# Reject an offscreen caster only if sunlight takes its entire
		# shadow farther outside the same plane, even after a small turn.
		shadow_planes.clear()
		for plane in planes:
			if plane.normal.dot(_rays) >= 0.04:
				shadow_planes.append(plane)
		if _capture_frames > 0:
			planes.clear()
		return true
