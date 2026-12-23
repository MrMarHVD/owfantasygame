extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/crown_destruction.gd

const Damage := preload("res://scripts/world/crown_destruction.gd")
const Crowd := preload("res://scripts/world/crown_crowd.gd")
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failed = true


func _hit(start: Vector3, end: Vector3, layer := 2) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(start, end, layer)
	return root.world_3d.direct_space_state.intersect_ray(query).get("position", Vector3.INF)


func _run() -> void:
	change_scene_to_file("res://scenes/dev/crown_isle.tscn")
	await scene_changed
	var damage := current_scene.get_node("CrownDestruction") as Damage
	_check(damage.is_in_group(&"blast_structure"), "Island must receive structural blasts")
	_check(not damage.blast(Vector3(0, 25, 0), 3), "Empty air damaged the arena")
	await physics_frame
	var wall := _hit(Vector3(24, 22, 180), Vector3(24, 22, 202))
	var adjacent := _hit(Vector3(34, 22, 180), Vector3(34, 22, 202))
	_check(wall.is_finite() and adjacent.is_finite(), "Expected intact inner wall")
	_check(damage.blast(wall, 3.6, Vector3.FORWARD), "Podium did not break")
	_check(damage.last_blast_material == &"stone", "Expected limestone fragments")
	await physics_frame
	var hollow := _hit(Vector3(24, 22, 180), Vector3(24, 22, 202))
	_check(hollow.z > wall.z + 2.5 and hollow.z < wall.z + 4, "Cavity did not match blast radius")
	_check(_hit(Vector3(34, 22, 180), Vector3(34, 22, 202)).is_equal_approx(adjacent),
			"Neighbouring masonry was removed")

	var vault: MeshInstance3D = current_scene.get_node("Tunnels/Gate2/Vault/Masonry")
	var opposite: MeshInstance3D = current_scene.get_node("Tunnels/Gate6/Vault/Masonry")
	var original := opposite.mesh
	_check(damage.blast(Vector3(5, 22, 220), 3.2), "Tunnel side wall did not break")
	_check(vault.mesh != original and opposite.mesh == original, "Shared gate geometry was changed")
	_check(damage.blast(Vector3(0, 20, 220), 4), "Vault paving did not break")
	await physics_frame
	var floor_hit := _hit(Vector3(0, 21, 220), Vector3(0, 16, 220), 1)
	_check(floor_hit.y < 19, "Protected foundation persisted after the tunnel was hit")
	_check(_hit(Vector3(0, 21, 215), Vector3(0, 21, 225)) == Vector3.INF,
			"Rebuilt masonry obstructed the open passage")

	var arches: MultiMeshInstance3D = current_scene.get_node("Arcades/Gallery0/GreatArches")
	var count := arches.multimesh.instance_count
	_check(damage.blast(Vector3(384, 26, 8.4), 3.6), "Column survived")
	_check(arches.multimesh.visible_instance_count in [count - 1, count - 2] and arches.get_child_count() > 0,
			"Damaged arches must be isolated without affecting the rest of the batch")
	var crowd := current_scene.get_node("Stands/Spectators") as Crowd
	var seats := crowd._sectors[0]
	var other := crowd._sectors[72].size()
	var foot := Vector3(seats[3], seats[7], seats[11])
	var stands: StaticBody3D = current_scene.get_node("Stands/Stands0")
	var mirror: StaticBody3D = current_scene.get_node("Stands/Stands24")
	var far_shape: Shape3D = mirror.get_child(2).shape
	_check(damage.blast(foot, 3.6), "Seating survived")
	_check(stands.get_child(2).shape != far_shape and mirror.get_child(2).shape == far_shape,
			"Seating collision change leaked into the opposite sector")
	_check(crowd._sectors[0].size() < seats.size() and crowd._sectors[72].size() == other,
			"Spectator removal did not respect the blast area")
	_check(crowd._cards[0].instance_count * 16 == crowd._sectors[0].size() + crowd._sectors[1].size()
			+ crowd._sectors[2].size(), "Distant and close spectator batches disagree")
	_check(damage.blast(Vector3(0, 2, 677), 3), "Landing survived")
	_check(damage.last_blast_material == &"wood", "Expected timber fragments")
	await physics_frame
	_check(_hit(Vector3(0, 4, 677), Vector3(0, 1, 677)) == Vector3.INF, "Wharf collider survived")
	_check(_hit(Vector3(7, 4, 677), Vector3(7, 1, 677)).is_finite(), "Adjacent wharf was destroyed")
	if not _failed:
		print("Crown structural damage passed")
	quit(int(_failed))
