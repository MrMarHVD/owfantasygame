extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/blast_collision.gd

const Blast := preload("res://scripts/world/blast_collision.gd")
var _errors := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_errors += 1


func _part(body: StaticBody3D, shape: Shape3D, offset := Vector3.ZERO) -> CollisionShape3D:
	var part := CollisionShape3D.new()
	part.shape = shape
	part.position = offset
	body.add_child(part)
	return part


func _hit(frame: Transform3D, a: Vector3, b: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(frame * a, frame * b, 2)
	return not root.world_3d.direct_space_state.intersect_ray(ray).is_empty()


func _run() -> void:
	var body := StaticBody3D.new()
	root.add_child(body)
	body.collision_layer = 2
	body.position = Vector3(5631.3, 83.6, -5906.7)
	body.rotation = Vector3(.03, .9, .06)
	var frame := body.global_transform
	var wall := BoxShape3D.new()
	wall.size = Vector3(24, 8, .4)
	var box := _part(body, wall)
	var far := _part(body, wall, Vector3.BACK * 12)
	var mesh := BoxMesh.new()
	mesh.size = wall.size
	var shell := _part(body, mesh.create_trimesh_shape(), Vector3.FORWARD * 12)
	await physics_frame
	_check(_hit(frame, Vector3.BACK, Vector3.FORWARD), "Wall missing before blast")
	var center := frame.origin
	_check(Blast.cut(body, center, 1.5), "First impact failed")
	_check(not _hit(frame, Vector3.BACK, Vector3.FORWARD), "Wall obstructs the new opening")
	_check(_hit(frame, Vector3(0, 0, 13), Vector3(0, 0, 11)) and far.shape == wall,
			"Damage leaked to shared shape")
	_check(_hit(frame, Vector3(2, 0, 1), Vector3(2, 0, -1)), "Wall outside the blast was removed")
	_check(_hit(frame, Vector3.ZERO, Vector3(2, 0, 0)), "No solid inside edge at the breach")
	_check(not Blast.cut(body, center, 1.5), "Repeat cut altered an identical crater")
	_check(Blast.cut(body, frame * Vector3(2, 0, 0), 1.5), "Second impact failed")
	_check(not _hit(frame, Vector3.ZERO, Vector3(2, 0, 0)), "A wall remains between overlapping cuts")
	for i in range(-9, 30):
		var x := i * .1
		_check(not _hit(frame, Vector3(x, .1, 1), Vector3(x, .1, -1)), "Blocked seam at x = %f" % x)
	_check(Blast.cut(body, frame * shell.position, 1.5), "Trimesh strike failed")
	_check(not _hit(frame, Vector3(0, 0, -11), Vector3(0, 0, -13)), "Large triangle blocks opening")
	_check(_hit(frame, Vector3(2, 0, -11), Vector3(2, 0, -13)), "Lost unbroken part of large triangle")
	await physics_frame
	_check(not _hit(frame, Vector3.BACK, Vector3.FORWARD), "Opening closed on following tick")
	_check(Blast.cut(body, center, 17.0) and box.disabled and not box.shape, "Enclosed wall still blocks movement")
	var convex := ConvexPolygonShape3D.new()
	mesh.size = Vector3.ONE * 2
	convex.points = mesh.get_faces()
	for shape in [convex, CylinderShape3D.new(), CapsuleShape3D.new(), SphereShape3D.new()]:
		var solid := _part(body, shape)
		await physics_frame
		_check(Blast.cut(body, frame * (Vector3.UP * .54), .72), "Primitive ignored blast")
		_check(not _hit(frame, Vector3.UP * 1.1, Vector3.UP * .1), "Primitive still blocks opening")
		_check(_hit(frame, Vector3.UP * .1, Vector3.DOWN * 1.2), "Primitive missing cavity floor")
		solid.free()
	body.free()
	print("Blast collision failures: ", _errors)
	quit(int(_errors > 0))
