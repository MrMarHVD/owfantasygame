extends SceneTree
## Verify mutable rig and mesh state stays isolated from queued wound workers.

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_eight_binds()
	var rig := Skeleton3D.new()
	rig.add_bone("Root")
	root.add_child(rig)
	var skin := Skin.new()
	skin.add_named_bind("Root", Transform3D.IDENTITY)
	var mesh := ArrayMesh.new()
	_triangle(mesh, 0.0)
	var source := MeshInstance3D.new()
	source.mesh = mesh
	source.skin = skin
	rig.add_child(source)
	var pending := Wound.Imprint.new()
	pending.capture(source, rig, Vector3.ZERO, Vector3.UP, 0)
	var first := Wound.Geometry.read(mesh)
	var next := Wound.Imprint.new()
	rig.set_bone_pose_position(0, Vector3.RIGHT)
	next.capture(source, rig, Vector3.RIGHT, Vector3.UP, 0)
	_check(first == Wound.Geometry.read(mesh), "Mesh geometry was rebuilt for a new pose")

	# Another skeleton may resolve a named bind to a different bone index.
	var other := Skeleton3D.new()
	other.add_bone("Spare")
	other.add_bone("Root")
	other.set_bone_pose_position(1, Vector3.UP)
	root.add_child(other)
	next.capture(source, other, Vector3.UP, Vector3.UP, 1)
	_check(next.surfaces[1].poses[0].origin == Vector3.UP, "Pose leaked across skeletons")
	skin.set_bind_pose(0, Transform3D(Basis.IDENTITY, Vector3.BACK))
	mesh.clear_surfaces()
	_check(Wound.Geometry.read(mesh).parts.is_empty(), "Cleared mesh retained stale vertices")
	_triangle(mesh, 2.0)
	var rebuilt := Wound.Imprint.new()
	rebuilt.capture(source, rig, Vector3.RIGHT * 3 + Vector3.BACK, Vector3.UP, 0)
	_check(first != Wound.Geometry.read(mesh), "Replacement surface retained cached geometry")
	pending.project()
	next.project()
	rebuilt.project()
	_check(pending.surfaces[0].center == Vector3.ZERO, "Pending wound saw later pose or vertex edits")
	_check(next.surfaces[0].center == Vector3.RIGHT, "Wound did not track the new pose")
	_check(rebuilt.surfaces[0].center == Vector3.RIGHT * 3 + Vector3.BACK, "Stale skin or surface")
	_check(pending.output == next.output, "Moving the bone and contact together changed the patch")
	var dynamic := ArrayMesh.new()
	_triangle(dynamic, 0.0, Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE)
	_check(Wound.Geometry.read(dynamic) != Wound.Geometry.read(dynamic), "Cached mutable vertex buffer")
	rig.free()
	other.free()
	quit(1 if _failed else 0)


## A mesh may skip early influences and still use the last slot.
func _check_eight_binds() -> void:
	var part := Wound.Surface.new()
	part.vertices = PackedVector3Array([Vector3.ZERO, Vector3.RIGHT])
	part.poses = [Transform3D.IDENTITY, Transform3D(Basis.IDENTITY, Vector3.UP)]
	part.bones = PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, 0, 0])
	part.weights = PackedFloat32Array([0, 0, 0, 0, 0, 0, 0, 1, .5, .5, 0, 0, 0, 0, 0, 0])
	part.point = Vector3(1, .5, 0)
	_check(part.pose() == 0.0 and part.closest == 1 and part.posed[0] == Vector3.UP,
			"Projection lost an influence on the eight-bind skin")


func _triangle(mesh: ArrayMesh, x: float, flags := 0) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var start := Vector3.RIGHT * x
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([start, start + Vector3.UP, start + Vector3.RIGHT])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arrays[Mesh.ARRAY_BONES] = PackedInt32Array([0,0,0,0, 0,0,0,0, 0,0,0,0])
	arrays[Mesh.ARRAY_WEIGHTS] = PackedFloat32Array([1,0,0,0, 1,0,0,0, 1,0,0,0])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2])
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)
