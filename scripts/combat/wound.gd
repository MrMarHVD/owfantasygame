class_name Wound
extends MeshInstance3D
## A small patch of the victim's own skinned triangles with wound coordinates
## baked at impact. It follows blended joints without any per-frame CPU updates.

const SHADER := preload("res://assets/shaders/wound.gdshader")
const RADIUS_SQ := 0.18 * 0.18
static var _material: ShaderMaterial
var _task := -1
var _sources: Array[MeshInstance3D] = []
var _job := Imprint.new()


static func apply(model: Node3D, point: Vector3, sweep: Vector3, piercing: bool) -> void:
	var wound := Wound.new()
	wound.name = "Wound"
	wound.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for rig: Skeleton3D in model.find_children("*", "Skeleton3D", true, false):
		for child in rig.get_children():
			var source := child as MeshInstance3D
			if not source or not source.is_visible_in_tree() or not source.skin or not source.mesh:
				continue
			# Thin cutout hair cards are not the underlying body surface.
			if source is Wound or source.name == &"Groom" or source.is_in_group(&"ignore_wounds"):
				continue
			wound._job.capture(source, rig, point, sweep, wound._sources.size())
			wound._sources.append(source)
	if wound._sources.is_empty():
		wound.free()
		return
	wound._job.piercing = piercing
	model.add_child(wound)
	wound._task = WorkerThreadPool.add_task(wound._job.project, true, "Skin wound")


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)


func _process(_delta: float) -> void:
	if not WorkerThreadPool.is_task_completed(_task):
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	set_process(false)
	if _job.output.is_empty() or not is_instance_valid(_sources[_job.selected]):
		queue_free()
		return
	var source := _sources[_job.selected]
	var patch := ArrayMesh.new()
	patch.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _job.output, [], {}, _job.flags)
	if not _material:
		_material = ShaderMaterial.new()
		_material.shader = SHADER
	material_override = _material
	mesh = patch
	layers = source.layers
	skin = source.skin
	# Parent to the garment so unequipping it also hides its stain.
	skeleton = NodePath("../..")
	reparent(source, false)
	_job = null
	_sources.clear()


## Keep only the wound channels for as long as their mesh is alive. A copy
## of the mesh can inherit metadata, so check its identity before reuse.
class Geometry:
	extends RefCounted
	const KEY := &"_wound_geometry"
	var mesh_id: int
	var count: int
	var parts: Array[Part] = []

	static func read(mesh: Mesh) -> Geometry:
		if mesh.has_meta(KEY):
			var cached := mesh.get_meta(KEY) as Geometry
			if cached.mesh_id == mesh.get_instance_id() and cached.count == mesh.get_surface_count():
				return cached
		var data := Geometry.new()
		data.count = mesh.get_surface_count()
		var reusable := mesh is ArrayMesh
		for s in data.count:
			if reusable and (mesh as ArrayMesh).surface_get_format(s) & Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE:
				reusable = false
			var arrays := mesh.surface_get_arrays(s)
			if arrays[Mesh.ARRAY_WEIGHTS] == null or arrays[Mesh.ARRAY_INDEX] == null:
				continue
			var part := Part.new()
			part.vertices = arrays[Mesh.ARRAY_VERTEX]
			part.normals = arrays[Mesh.ARRAY_NORMAL]
			part.indices = arrays[Mesh.ARRAY_INDEX]
			part.bones = arrays[Mesh.ARRAY_BONES]
			part.weights = arrays[Mesh.ARRAY_WEIGHTS]
			data.parts.append(part)
		if reusable and data.count > 0:
			data.mesh_id = mesh.get_instance_id()
			mesh.set_meta(KEY, data)
			mesh.changed.connect(mesh.remove_meta.bind(KEY), CONNECT_ONE_SHOT)
		return data


class Part:
	extends RefCounted
	var vertices: PackedVector3Array
	var normals: PackedVector3Array
	var indices: PackedInt32Array
	var bones: PackedInt32Array
	var weights: PackedFloat32Array


class Imprint:
	extends RefCounted
	# Snapshot the pose once per skin and rig before the hit reaction.
	# A new hit always resolves the current bindings and bone transforms.
	var _rig_id := 0
	var _poses: Dictionary[int, Array] = {}
	var surfaces: Array[Surface] = []
	var piercing: bool
	var selected := -1
	var output: Array = []
	var flags := 0

	func capture(source: MeshInstance3D, rig: Skeleton3D, point: Vector3, sweep: Vector3, index: int) -> void:
		if _rig_id != rig.get_instance_id():
			_rig_id = rig.get_instance_id()
			_poses.clear()
		var skin := source.skin
		var key := skin.get_instance_id()
		if not _poses.has(key):
			var poses: Array[Transform3D] = []
			for i in skin.get_bind_count():
				var bone := skin.get_bind_bone(i)
				if bone < 0:
					bone = rig.find_bone(skin.get_bind_name(i))
				if bone < 0:
					return
				poses.append(rig.get_bone_global_pose(bone) * skin.get_bind_pose(i))
			_poses[key] = poses
		for data in Geometry.read(source.mesh).parts:
			# Packed arrays share read-only storage. Posed vertices, closest
			# point and projection state are private to this hit's worker.
			var part := Surface.new()
			part.owner_index = index
			part.vertices = data.vertices
			part.normals = data.normals
			part.indices = data.indices
			part.bones = data.bones
			part.weights = data.weights
			part.poses = _poses[key]
			part.point = rig.to_local(point)
			part.sweep = rig.global_basis.inverse() * sweep
			surfaces.append(part)

	func project() -> void:
		var best := INF
		var nearest: Surface
		for surface in surfaces:
			var distance := surface.pose()
			if distance < best:
				best = distance
				nearest = surface
		if not nearest:
			return
		selected = nearest.owner_index
		if nearest.influences == 8:
			flags = Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		output = nearest.patch(piercing)


class Surface extends Part:
	var owner_index: int
	var poses: Array[Transform3D]
	var point: Vector3
	var sweep: Vector3
	var posed: PackedVector3Array
	var closest: int
	var influences: int
	var center: Vector3

	func pose() -> float:
		var best := INF
		influences = weights.size() / vertices.size()
		posed.resize(vertices.size())
		for i in vertices.size():
			var v := vertices[i]
			# Four binds are standard. Keep their weighted sum in source order
			# without setting up an inner loop for every vertex.
			var k := i * influences
			var p := Vector3.ZERO
			if weights[k] > 0.0:
				p += (poses[bones[k]] * v) * weights[k]
			if weights[k + 1] > 0.0:
				p += (poses[bones[k + 1]] * v) * weights[k + 1]
			if weights[k + 2] > 0.0:
				p += (poses[bones[k + 2]] * v) * weights[k + 2]
			if weights[k + 3] > 0.0:
				p += (poses[bones[k + 3]] * v) * weights[k + 3]
			if influences == 8:
				for j in range(k + 4, k + 8):
					if weights[j] > 0.0:
						p += (poses[bones[j]] * v) * weights[j]
			posed[i] = p
			var d := point.distance_squared_to(p)
			if d < best:
				best = d
				closest = i
		return best

	# Project the physics contact onto the posed triangles around the nearest
	# vertex. This avoids snapping cuts to mesh corners on broad, flat areas.
	func _project(a: Vector3, b: Vector3, c: Vector3) -> Vector3:
		var n := (b - a).cross(c - a)
		if n.length_squared() < 1e-14:
			return a
		var p := point - n * n.dot(point - a) / n.length_squared()
		var bary := Geometry3D.get_triangle_barycentric_coords(p, a, b, c)
		if bary.x >= 0 and bary.y >= 0 and bary.z >= 0:
			return p
		p = Geometry3D.get_closest_point_to_segment(point, a, b)
		var q := Geometry3D.get_closest_point_to_segment(point, b, c)
		if q.distance_squared_to(point) < p.distance_squared_to(point):
			p = q
		q = Geometry3D.get_closest_point_to_segment(point, c, a)
		return q if q.distance_squared_to(point) < p.distance_squared_to(point) else p

	func patch(piercing: bool) -> Array:
		var normal := Vector3.ZERO
		for b in influences:
			var k := closest * influences + b
			normal += (poses[bones[k]].basis * normals[closest]) * weights[k]
		normal = normal.normalized()
		var tangent := sweep.slide(normal)
		if tangent.length_squared() < .0001:
			tangent = normal.cross(Vector3.UP if absf(normal.y) < .9 else Vector3.RIGHT)
		tangent = tangent.normalized()
		var across := normal.cross(tangent)
		center = posed[closest]
		var nearby := PackedInt32Array()
		for t in range(0, indices.size(), 3):
			var a := posed[indices[t]]
			var b := posed[indices[t + 1]]
			var c := posed[indices[t + 2]]
			if minf(a.distance_squared_to(center), minf(b.distance_squared_to(center),
					c.distance_squared_to(center))) > RADIUS_SQ:
				continue
			nearby.append(t)
			if a == posed[closest] or b == posed[closest] or c == posed[closest]:
				var p := _project(a, b, c)
				if point.distance_squared_to(p) < point.distance_squared_to(center):
					center = p
		var positions := PackedVector3Array()
		var directions := PackedVector3Array()
		var uv := PackedVector2Array()
		var uv2 := PackedVector2Array()
		var binds := PackedInt32Array()
		var amounts := PackedFloat32Array()
		var triangles := PackedInt32Array()
		var remap := {}
		for t in nearby:
			for j in 3:
				var i := indices[t+j]
				if not remap.has(i):
					remap[i] = positions.size()
					var offset := posed[i] - center
					positions.append(vertices[i])
					directions.append(normals[i])
					uv.append(Vector2(tangent.dot(offset), across.dot(offset)))
					uv2.append(Vector2(normal.dot(offset), float(piercing)))
					for b in influences:
						binds.append(bones[i * influences + b])
						amounts.append(weights[i * influences + b])
				triangles.append(remap[i])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = positions
		arrays[Mesh.ARRAY_NORMAL] = directions
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_TEX_UV2] = uv2
		arrays[Mesh.ARRAY_BONES] = binds
		arrays[Mesh.ARRAY_WEIGHTS] = amounts
		arrays[Mesh.ARRAY_INDEX] = triangles
		return arrays
