extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/idle_patrol.gd

var _arena := Node3D.new()
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failed = true


func _box(at: Vector3, size: Vector3, layer: int) -> void:
	var body := StaticBody3D.new()
	body.position = at
	body.collision_layer = layer
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.shape = box
	body.add_child(collider)
	_arena.add_child(body)


func _spawn(kind: StringName, point: Vector3, number: int) -> CharacterBody3D:
	var actor: CharacterBody3D
	if kind == &"aptyne":
		var caster := AptyneCaster.new()
		caster.appearance_seed = number
		caster._summon._rng.seed = 9 # No summon at ten seconds.
		actor = caster
	else:
		actor = FighterSpawner.make_fighter(kind, number, 31)
		actor.faction = ItemCatalog.SPAWN_FACTIONS[kind]
	actor.position = point + Vector3.UP * 0.05
	_arena.add_child(actor)
	return actor


## A continuous physics floor extends beyond the bank. Patrols must still
## reject the submerged half of it.
func _bank() -> void:
	var lake: Dictionary = WorldGen.lakes_in_rect(Rect2(-2048, -2048, 4096, 4096))[0]
	var edge := Vector3(lake.center.x, 0, lake.center.y)
	while WorldGen.get_water_depth(edge.x, edge.z) > 0.0:
		edge.x += 0.1
	_box(edge + Vector3.DOWN, Vector3(12, 2, 12), 1)
	var guard := _spawn(&"soldier", edge + Vector3.RIGHT, 25) as FactionFighter
	for frame in 10:
		await physics_frame
	_check(guard._patrol._clear_steps(guard, Vector3.LEFT, 8) == 2, "Patrol crossed the bank")
	_check(guard._patrol._clear_steps(guard, Vector3.RIGHT, 8) == 8, "Dry path rejected")


func _run() -> void:
	root.add_child(_arena)
	_arena.position.y = -14.0 # Use the physics floor, independent of WorldGen height.
	_box(Vector3.DOWN, Vector3(22, 2, 14), 1)
	_box(Vector3(0, 1, 0), Vector3(1, 2, 14), 2)
	var actors := [
		_spawn(&"skeleton", Vector3(-2, 0, 0), 21),
		_spawn(&"skeleton_archer", Vector3(-8, 0, 0), 22),
		_spawn(&"mage", Vector3(8, 0, 0), 23),
		_spawn(&"aptyne", Vector3(2, 0, 0), 24),
	]
	var starts := {}
	var paused_at := {}
	var resumed := {}
	var scanned := {}
	var origins := {}
	for actor: CharacterBody3D in actors:
		origins[actor] = actor.position
	var hz := Engine.physics_ticks_per_second
	for frame in 18 * hz:
		await physics_frame
		if frame == 10:
			var guard: FactionFighter = actors[0]
			_check(guard._patrol._clear_steps(guard, Vector3.RIGHT, 10) < 4, "Route crossed a wall")
			_check(guard._patrol._clear_steps(guard, Vector3.BACK, 22) == 14, "Route crossed the cliff")
		for actor: CharacterBody3D in actors:
			var velocity := actor.get_real_velocity().slide(Vector3.UP)
			var origin: Vector3 = origins[actor]
			if actor.position.y < -0.1 or actor.position.x * origin.x <= 0 or actor.position.distance_to(origin) > 10.1:
				_check(false, "Patrol left its post, walked through a wall or fell")
				quit(1)
				return
			if velocity.length() > 0.7:
				starts.get_or_add(actor, frame)
				if paused_at.has(actor) and frame - paused_at[actor] > hz:
					resumed[actor] = true
			elif velocity.length() < 0.05 and actor.position.distance_to(origin) > 0.9:
				paused_at.get_or_add(actor, frame)
				var forward: Vector3 = actor.global_basis.z if actor is AptyneCaster else actor.model.global_basis.z
				if actor._patrol.facing.dot(forward) < 0.98:
					scanned[actor] = true
	_check(starts.size() == actors.size(), "All unassigned roles must patrol")
	_check(starts.values().max() - starts.values().min() > hz / 4, "Stagger departure")
	_check(paused_at.size() == actors.size() and resumed.size() == actors.size(), "Pause and resume")
	_check(scanned.size() >= 3, "Turn during a pause")
	var knight := _spawn(&"knight", actors[0].position + Vector3.BACK * 2.0, 32)
	knight.set_physics_process(false)
	for frame in hz / 2:
		await physics_frame
	_check(actors[0].target == knight and not actors[0]._patrol._goal.is_finite(), "Interrupt patrol on contact")
	print("Patrol departures ", starts.values(), ", scans ", scanned.size(), ", resumed ", resumed.size())
	await _bank()
	_arena.queue_free()
	await process_frame
	quit(int(_failed))
