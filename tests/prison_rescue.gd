extends SceneTree
## godot --headless --fixed-fps 30 -s res://tests/prison_rescue.gd
## Rescue the Aptyne's victim during an actual drain in the streamed den.

var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failed = true


func _press_g() -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_G
		key.physical_keycode = KEY_G
		key.pressed = down
		Input.parse_input_event(key)
		Input.flush_buffered_events()


func _run() -> void:
	change_scene_to_file("res://scenes/dev/oreic_den.tscn")
	await scene_changed
	var player := current_scene.get_node("Player")
	var stream := current_scene.get_node("World/Caves")
	for i in 30:
		await physics_frame
	var origin := CavePlan.origin(current_scene.site)
	var den := stream.caves[WorldGen.chunk_coord_for(origin)] as OreicDen
	var cell := den.jail
	var visit := den.visit
	var captive := visit.prisoners[0]
	var bag: PlayerInventory = player.get_node("Inventory").bag
	player.global_position = cell.to_global(Vector3(-2.2, 0.04, 0.65))
	_press_g()
	_check(not cell.is_open(0), "Cell unlocked without its key")
	player.global_position = den.get_node("Interior/Lab").to_global(Vector3(3.19, 0.04, -1.68))
	_press_g()
	_check(bag.has_cell_keys(current_scene.site.seed), "No matching keys at the writing desk")
	# Force consecutive successful rolls during the walk to the jail.
	# A skeleton raised in the passage must not block its summoner.
	var caster := den.residents.get_node("Aptyne1") as AptyneCaster
	caster._summon._rng.seed = 261
	visit._due = 0.0
	var step := Engine.physics_ticks_per_second
	for i in 42 * step:
		await physics_frame
		if visit.phase == PrisonVisit.Phase.DRAIN and visit._elapsed >= 2.0:
			break
	_check(captive.sheet.get_stat(&"hp") < captive.sheet.get_stat(&"max_hp"), "No health drain")
	player.global_position = cell.to_global(Vector3(-2.2, 0.04, 0.65))
	_press_g()
	_check(cell.is_open(0) and not cell.is_open(1), "Wrong door opened")
	current_scene._view(KEY_F4)
	for i in 2 * step:
		await physics_frame
	_check(not captive.collapsed and visit._fx == null, "Opening the cell must interrupt the spell")
	var outside := false
	for i in 30 * step:
		await physics_frame
		if not is_instance_valid(captive):
			break
		if den.to_local(captive.global_position).z > 3.0:
			outside = true
			break
	if not outside and is_instance_valid(captive):
		print("Blocked at ", den.to_local(captive.global_position))
	_check(outside, "Released prisoner failed to make it outside")
	quit(int(failed))
