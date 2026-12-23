extends SceneTree
## Vertical probes across a real rotated vault seam, buried stairs and both
## den shell layers. Ensure repeated pressure cannot dig through the floor.

const ROOMS: Array[Rect2] = [Rect2(-2.5, -30, 5, 6), Rect2(-6, -42, 12, 12)]
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		push_error(reason)
		_failed = true


func _run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	stage.transform = Transform3D(Basis(Vector3.UP, PI / 2), Vector3(14, -16, 27))
	CaveRock.build(stage, 132, ROOMS, true)
	CaveMouth.build(stage, 132, true)
	var room := Node3D.new()
	stage.add_child(room)
	room.position.x = 26
	CatacombVault.build(room, 72, &"crypt", 1)
	var other := Node3D.new()
	stage.add_child(other)
	other.position = room.position + 17 * Vector3.FORWARD
	CatacombVault.build(other, 93, &"lab", 4)
	var entrance := Node3D.new()
	stage.add_child(entrance)
	entrance.position = Vector3(64, 0, 0)
	CatacombMouth.build(entrance, 649)
	await physics_frame
	await physics_frame
	var stair := entrance.to_global(Vector3(0, -2, -4.5))
	var seam := room.to_global(11 * Vector3.FORWARD)
	var probe := stage.to_global(Vector3(0, -10, -36))
	var ramp := stage.to_global(Vector3(0, -5, -12))
	var wall := _ray(probe + Vector3.UP * 1.7, stage.global_basis.x * 9, 2)
	_check(not wall.is_empty(), "Missing cave wall")
	var old_masonry := _ray(room.global_position + Vector3.UP * 1.6, room.global_basis.x * 9, 2)
	for p in [seam, probe, ramp, stair]:
		WorldImpact.explode(stage, p, 3.4)
	for hit in [wall, old_masonry]:
		WorldImpact.explode(stage, hit.position, 3.4, false, null, hit.normal, hit.collider)
	_check(not get_nodes_in_group(&"blast_debris").is_empty(), "No stone debris")
	await physics_frame
	await physics_frame
	_check_surface(stage.get_node("CaveRock"), probe)
	_check_surface(stage.get_node("Descent"), ramp)
	_check_surface(entrance.get_node("WornStair"), stair)
	_check_surface(room.get_node("Flagstones"), seam + Vector3.RIGHT * .45)
	for p: Vector3 in [probe, seam, ramp, stair, seam + Vector3.RIGHT * 0.45, seam - Vector3.RIGHT * 0.45]:
		var hit := _ray(p + Vector3.UP, Vector3.DOWN * 3, 1)
		_check(hit and hit.position.y < p.y - .36 and hit.position.y > p.y - .6, "Crater missing at " + str(p))
		if hit:
			for provider in get_nodes_in_group(&"blast_terrain"):
				provider.excavate(hit.position, 3.4)
	for old in [wall, old_masonry]:
		var hit := _ray(old.position + Vector3.BACK * 2, Vector3.FORWARD * 4, 2)
		_check(hit and hit.position.z < old.position.z - .28, "Wall not recessed at " + str(old.position))
	await physics_frame
	await physics_frame
	for p: Vector3 in [probe, seam, ramp, stair]:
		var hit := _ray(p + Vector3.UP, Vector3.DOWN * 3, 1)
		_check(hit and hit.position.y > p.y - .6, "Unbounded excavation " + str(p))
	var outside := _ray(probe + Vector3.UP + Vector3.RIGHT * 4.0, Vector3.DOWN * 2, 1)
	_check(outside and is_equal_approx(outside.position.y, probe.y), "Distant floor moved")
	stage.free()
	print("Underground terrain and wall checks complete")
	quit(int(_failed))


func _check_surface(view: MeshInstance3D, point: Vector3) -> void:
	var origin := view.to_local(point + Vector3.UP)
	var highest := -INF
	var faces := view.mesh.get_faces()
	for i in range(0, faces.size(), 3):
		var cut: Variant = Geometry3D.ray_intersects_triangle(origin, Vector3.DOWN, faces[i], faces[i + 1], faces[i + 2])
		if cut != null:
			highest = maxf(highest, cut.y)
	var surface := _ray(point + Vector3.UP, Vector3.DOWN * 3, 1)
	_check(surface and absf(view.to_local(surface.position).y - highest) < .14, "Mismatched mesh on " + view.name)


func _ray(p: Vector3, delta: Vector3, layer: int) -> Dictionary:
	return root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p, p + delta, layer))
