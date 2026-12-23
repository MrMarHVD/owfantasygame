extends SceneTree
## An unregistered prop with shared resources and a mixed-material neighbour.
## godot --headless --path . --fixed-fps 60 -s res://tests/blast_props.gd

const Debris := preload("res://scripts/world/blast_debris.gd")
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, detail: String) -> void:
	if not ok:
		_failed = true
		push_error(detail)


func _ray(p: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(p + Vector3.BACK, p + Vector3.FORWARD, 2)
	return not root.world_3d.direct_space_state.intersect_ray(ray).is_empty()


func _run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var mesh := BoxMesh.new()
	mesh.size = Vector3(2, 4, .24)
	var box := BoxShape3D.new()
	box.size = mesh.size
	var pieces: Array[MeshInstance3D] = []
	for i in 3:
		var model := MeshInstance3D.new()
		model.mesh = mesh
		model.name = ["OakDoor", "Gate", "Post"][i]
		model.position = Vector3(i * 2 - 1, 0, 0)
		var finish := StandardMaterial3D.new()
		finish.albedo_color = Color.BLUE if i == 0 else Color.RED
		finish.metallic = 0 if i == 0 else 1
		model.set_surface_override_material(0, finish)
		stage.add_child(model)
		var body := StaticBody3D.new()
		body.collision_layer = 2
		model.add_child(body)
		var shape := CollisionShape3D.new()
		shape.shape = box
		body.add_child(shape)
		pieces.append(model)
	await physics_frame
	await physics_frame
	var point := Vector3(0, 0, .12)
	_check(_ray(Vector3.RIGHT * .3), "Fixture missing")
	WorldImpact.explode(stage, point, 1.3)
	_check(not _ray(Vector3.RIGHT * .3) and not _ray(Vector3.LEFT * .3), "Collision survived")
	_check(_ray(Vector3(1, 1.8, 0)) and _ray(Vector3.RIGHT * 3), "Unstruck area lost collision")
	_check(pieces[0].mesh != mesh and pieces[1].mesh != mesh and pieces[2].mesh == mesh,
			"Damage did not respect instance boundaries")
	var red := false
	var blue := false
	for body in get_nodes_in_group(Debris.SURFACE):
		var paint: Color = body.get_child(1).material_override.albedo_color
		red = red or paint.r > paint.b
		blue = blue or paint.b > paint.r
	_check(red and blue, "Mixed blast lost the finishes of the wood and metal")
	var before := get_node_count_in_group(Debris.SURFACE)
	WorldImpact.explode(stage, point, 1.3)
	_check(get_node_count_in_group(Debris.SURFACE) == before, "Re-ejected missing material")
	stage.free()
	print("Static prop blasts ", "FAILED" if _failed else "passed")
	quit(int(_failed))
