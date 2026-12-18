extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/wildlife.gd
## Exercise spawned animals, including actual blade contacts at two heights.

const HOMES := {
	&"sheep": Vector2i(1, 0),
	&"cattle": Vector2i(0, -1),
	&"wolves": Vector2i(-1, -1),
}
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_failed = true


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _press(player: Node, action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	player._unhandled_input(event)


func _run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	await _frames(24)
	var player := current_scene.get_node("Player")
	var world := current_scene.get_node("World")
	# Check all streamed groups, including the woodland beyond the starter pasture.
	for member: CharacterBody3D in world.find_children("*", "CharacterBody3D", true, false):
		if member is HerdAnimal:
			var point := member.global_position
			_check(WorldGen.get_biome(point.x, point.z) == WorldGen.Biome.GRASSLAND,
					"Herd spawned inside the forest at %s" % point)
	var animals := {}
	var moved := {}
	var rested := {}
	for group: StringName in HOMES:
		var chunk: Node = world.get_chunk_root(HOMES[group])
		var members := chunk.get_children().filter(func(node: Node) -> bool: return node.is_in_group(group))
		print(group, " count ", members.size())
		var minimum := 2 if group == &"wolves" else 3
		var maximum := 3 if group == &"wolves" else 5
		_check(members.size() >= minimum and members.size() <= maximum, "Bad group size for " + group)
		if members.is_empty():
			quit(1)
			return
		print("First ", group, " position ", members[0].global_position)
		for animal: HerdAnimal in members:
			animals[animal] = [animal.global_position, group]

	for frame in 1200:
		await physics_frame
		for animal: HerdAnimal in animals:
			var group: StringName = animals[animal][1]
			if animal.state == &"walk" and animal.global_position.distance_to(animals[animal][0]) > 0.25:
				moved[group] = true
			if group == &"wolves":
				_check(animal.state in [&"walk", &"idle", &"sniff"], "Unexpected wolf behaviour")
				if animal.state == &"sniff":
					rested[group] = true
			elif animal.state == &"graze":
				rested[group] = true
		if moved.size() == 3 and rested.size() == 3:
			break
	_check(moved.size() == 3 and rested.size() == 3, "All groups must wander and graze or sniff")

	# Present a broadside target at a known range. Leave its actual collider,
	# the player controller, attack clock and sword pose in the loop.
	_press(player, &"toggle_sword")
	var weapon := player.get_node("Model/Skeleton3D/SwordHand/Longsword")
	var blade := weapon.get_node("Steel/blade") as MeshInstance3D
	for group: StringName in HOMES:
		var animal: HerdAnimal = get_first_node_in_group(group)
		animal.set_physics_process(false)
		animal.rotation.y = PI / 2.0
		animal.global_position = Vector3(0, WorldGen.get_height(0, 1.35), 1.35)
		player.global_position = Vector3(0, WorldGen.get_height(0, 0) + 0.05, 0)
		await _frames(8)
		var decals := world.find_children("*", "Decal", true, false).size()
		_press(player, &"attack")
		await _frames(60)
		var hp := animal.combatant.sheet.get_stat(&"hp")
		print(group, " after strike ", hp)
		_check(hp == (700.0 if group == &"wolves" else 750.0), "Expected one damaging contact on " + group)
		_check(world.find_children("*", "Decal", true, false).size() == decals + 1, "Missing ground blood for " + group)
		_check(blade.material_overlay != null, "Missing blade blood for " + group)
		weapon._physics_process(600.0)
		_check(blade.material_overlay == null, "Blade should clean between test strikes")
		animal.queue_free()
		await _frames(2)
	_check(player.combatant.sheet.get_stat(&"hp") == 1000, "Wolves outside notice range must not damage the player")
	quit(1 if _failed else 0)
