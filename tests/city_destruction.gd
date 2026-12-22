extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/city_destruction.gd

const Destruction := preload("res://scripts/city/city_destruction.gd")
const Debris := preload("res://scripts/world/blast_debris.gd")

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, detail: String) -> void:
	if not ok:
		push_error(detail)
		_failed = true


func _run() -> void:
	var city := HighroadTown.MountainDistrict.new()
	root.add_child(city)
	city.transform = Transform3D(Basis(Vector3.UP, 1.3), Vector3(80, 12, -65))
	var plan := CityPlan.generate(City.DEFAULT_SEED)
	plan.houses.resize(2)
	plan.trees.clear()
	city.generate_plan(plan)
	var finish := HighroadTown.create_finish()
	for i in plan.houses.size():
		city.house(i).material_override = finish
		HighroadTown.Skyline.new().build(city, i, finish)
	HighroadTown.Facades.build(city, finish)
	HighroadTown.Gardens.build(city, city, null, finish)
	await physics_frame
	await physics_frame
	var lot: Dictionary = plan.houses[0]
	var frame: Transform3D = city.global_transform * lot.frame
	var point := frame * Vector3(0, 1.5, 0.01)
	var shell := city.house(0)
	var leaf := shell.find_child("Leaf", true, false) as MeshInstance3D
	var door := leaf.mesh
	var space := city.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(point + frame.basis.z, point - frame.basis.z, 2)
	_check(not space.intersect_ray(ray).is_empty(), "Initial facade collision missing")
	_check(shell.has_node("Frontage00") and shell.has_node("GuildMasonry"), "Missing Highroad attachments")
	_check(not Destruction.blast(city, point + 40 * Vector3.UP, 4.0), "Air burst hit a house")
	_check(not Destruction.blast(city, point + 3.8 * frame.basis.z, 4.0), "Street burst hit a house")
	var started := Time.get_ticks_usec()
	_check(Destruction.blast(city, point, 4.0), "Wall blast failed")
	print("House destruction took %d us" % (Time.get_ticks_usec() - started))
	_check(not Destruction.blast(city, point, 4.0), "Second blast destroyed the same lot")
	var pieces := get_nodes_in_group(Debris.HOUSE)
	_check(pieces.size() == 27, "Expected 27 house pieces, got %d" % pieces.size())
	var saw_door := false
	var above_eaves := 0
	var left := false
	var right := false
	for piece: RigidBody3D in pieces:
		var model := piece.get_child(1) as MeshInstance3D
		saw_door = saw_door or model.mesh == door
		var p := frame.affine_inverse() * piece.global_position
		_check(absf(p.x) < lot.width * 0.5 + 0.6 and p.z < 0.6 and p.z > -lot.depth - 0.6,
				"Detached piece originated outside house")
		if p.y > lot.floors * CityHouse.STOREY:
			above_eaves += 1
		var velocity := frame.basis.x.dot(piece.linear_velocity)
		left = left or velocity < -0.5
		right = right or velocity > 0.5
		_check(model.material_override == finish and piece.angular_velocity.length() > 0, "Inert or unpainted piece")
	_check(saw_door and above_eaves >= 6 and left and right, "Door, slates or radial impulses missing")
	await physics_frame
	await physics_frame
	_check(space.intersect_ray(ray).is_empty(), "Invisible wall blocks access")
	_check(not city.house(0) and not city.has_node("Rooms00") and not city.has_node("Skyline00"),
			"Destroyed lot still present")
	_check(city.has_node("Ruin00") and city.house(1).has_node("Guildfront01") and city.has_node("Skyline01"),
			"Missing foundation or destroyed neighbour")
	_check(city.find_children("Leaf", "MeshInstance3D", true, false).size() == 1 and
			city.find_children("*", "OmniLight3D", true, false).size() == plan.houses[1].floors,
			"Orphan door or light")
	await create_timer(6.2).timeout
	_check(get_node_count_in_group(Debris.HOUSE) == 0, "Debris did not retire")
	var second: Dictionary = plan.houses[1]
	var roof: Vector3 = second.frame * Vector3(0, second.floors * CityHouse.STOREY + 1, -second.depth * 0.5)
	_check(Destruction.blast(city, city.to_global(roof), 4.0), "Roof blast failed")
	await process_frame
	_check(not city.house(1) and city.has_node("Ruin01"), "Second house failed to collapse")
	if not _failed:
		print("Town house destruction passed")
	quit(int(_failed))
