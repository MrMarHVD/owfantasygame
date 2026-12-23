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
	var point := frame * Vector3(1.35, 1.5, 0.01)
	var shell := city.house(0)
	var rooms := city.get_node("Rooms00") as MeshInstance3D
	var skyline := city.get_node("Skyline00") as MeshInstance3D
	var original := shell.mesh
	var original_sky := skyline.mesh
	var leaf := shell.find_child("Leaf", true, false) as MeshInstance3D
	var door := leaf.mesh
	var second := city.house(1)
	var second_mesh := second.mesh
	var space := city.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(point + frame.basis.z, point - frame.basis.z * .45, 2)
	var post := frame * Vector3(-1, 2.75, .01)
	var ray_post := PhysicsRayQueryParameters3D.create(post + frame.basis.z, post - frame.basis.z * .45, 2)
	_check(not space.intersect_ray(ray).is_empty(), "Initial facade collision missing")
	_check(not space.intersect_ray(ray_post).is_empty(), "Initial post missing")
	_check(shell.has_node("Frontage00") and shell.has_node("GuildMasonry"), "Missing Highroad attachments")
	_check(not Destruction.blast(city, point + 40 * Vector3.UP, 3.4), "Air burst hit a house")
	_check(not Destruction.blast(city, point + 4.5 * frame.basis.z, 1.5), "Street burst hit a house")
	var started := Time.get_ticks_usec()
	var contact := {}
	_check(Destruction.blast(city, point, 1.65, contact), "Wall blast failed")
	_check(contact.has("material") and contact.has("tint"), "Lost impact finish")
	print("Local breach took %d us" % (Time.get_ticks_usec() - started))
	var pieces := get_nodes_in_group(Debris.HOUSE)
	_check(not pieces.is_empty(), "Missing local fragments")
	var wall_tint := false
	for piece: RigidBody3D in pieces:
		var model := piece.get_child(1) as MeshInstance3D
		var paint: PackedColorArray = model.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		wall_tint = wall_tint or (model.material_override == finish and paint[0].a > 0)
		_check(piece.global_position.distance_to(point) < 1.74, "Piece came from beyond breach")
		_check(piece.angular_velocity.length() > 0, "Inert shard")
	_check(wall_tint, "House palette and shader lost")
	_check(shell.mesh != original and skyline.mesh != original_sky and rooms.visible, "Missing breach or interior")
	_check(leaf.mesh == door and second.mesh == second_mesh, "Stray damage")
	_check(not shell.has_meta("collapsing"), "Single breach collapsed house")
	_check(space.intersect_ray(ray).is_empty(), "Invisible wall blocks access")
	_check(not space.intersect_ray(ray_post).is_empty(), "Untouched wall lost collision")
	var lost: int = shell.get_meta("lost_support").size()
	Destruction.blast(city, point, 1.65)
	_check(lost == shell.get_meta("lost_support").size(), "Repeat weakened the same foundation twice")
	# A full spell to the door still leaves the upper floors and sides.
	var jamb := frame * Vector3(-2.72, 1.2, 0)
	_check(Destruction.blast(city, jamb, 3.4), "Threshold did not break")
	await physics_frame
	await physics_frame
	_check(not shell.find_child("Leaf", true, false) and rooms.visible, "Orphan door or hidden interior")
	_check(not shell.has_meta("collapsing"), "Foundation still has three walls")
	# Hit between lots. Both must lose their adjacent masonry.
	var middle := frame * Vector3(4.88, 1.2, -2)
	var before := shell.mesh
	_check(Destruction.blast(city, middle, 2.1), "Shared lane strike failed")
	_check(second.mesh != second_mesh and shell.mesh != before, "Only one of two walls was affected")
	# Opposite ground-floor walls are gone. The last hit should initiate a fall.
	for edge: Vector3 in [Vector3(0, 1.45, -lot.depth), Vector3(-lot.width * .5, 1.45, -3.2),
			Vector3(lot.width * .5, 1.45, -3.2)]:
		if not shell.has_meta("collapsing"):
			Destruction.blast(city, frame * edge, 3.4)
	_check(shell.has_meta("collapsing") and shell.position.y == 0.0, "No delayed collapse")
	var count := get_node_count_in_group(Debris.HOUSE)
	await create_timer(.6).timeout
	_check(is_instance_valid(shell) and shell.position.y < -.2, "Shell should fall under gravity")
	_check(get_node_count_in_group(Debris.HOUSE) <= count + 6, "Collapse emitted another explosive wave")
	await create_timer(1.7).timeout
	_check(not city.house(0) and not city.has_node("Rooms00") and not city.has_node("Skyline00"),
			"Collapsed lot still present")
	_check(city.has_node("Ruin00") and city.house(1).has_node("Guildfront01") and city.has_node("Skyline01"),
			"Missing foundation or collapsed neighbour")
	_check(city.find_children("*", "OmniLight3D", true, false).size() == plan.houses[1].floors,
			"Orphan light")
	await create_timer(4.0).timeout
	_check(get_node_count_in_group(Debris.HOUSE) == 0, "Debris did not retire")
	var deck := frame * Vector3(-2.72, 0, -.5)
	var floor_ray := PhysicsRayQueryParameters3D.create(deck + Vector3.UP, deck - Vector3.UP, 2)
	_check(space.intersect_ray(floor_ray).is_empty(), "Ruin restored a destroyed floor")
	var other: Dictionary = plan.houses[1]
	var roof: Vector3 = other.frame * Vector3(0, other.floors * CityHouse.STOREY + 1, -other.depth * 0.5)
	var lower: int = second.get_meta("lost_support").size()
	_check(Destruction.blast(city, city.to_global(roof), 3.4), "Roof blast failed")
	_check(lower == second.get_meta("lost_support").size(), "Roof damage weakened lower foundation")
	if not _failed:
		print("Town house destruction passed")
	quit(int(_failed))
