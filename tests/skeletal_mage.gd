extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/skeletal_mage.gd
## Exercise the spawned mage, real spell, faction safety and death as one unit.

const KIT := ["mage_hood", "mage_robes", "mage_skirt", "mage_boots"]

var _stage := Node3D.new()
var _player := preload("res://scenes/player/player.tscn").instantiate() as CharacterBody3D
var _camera := Camera3D.new()
var _projectile: SpellDelivery
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed = true
		push_error(message)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _spawn(id: StringName, point: Vector3) -> FactionFighter:
	_camera.look_at(point)
	var count := get_node_count_in_group(&"faction_fighters")
	var result := FighterSpawner.spawn(_player, id)
	var fighters := get_nodes_in_group(&"faction_fighters")
	if fighters.size() != count + 1:
		_check(false, "Spawn %s failed: %s" % [id, result])
		return null
	return fighters.back() as FactionFighter


func _kit(mage: FactionFighter) -> void:
	var bag: PlayerInventory = mage.get_meta("inventory")
	var model: PlayerAppearance = mage.model
	var bones := model.skeleton.get_node("Bones") as MeshInstance3D
	_check(mage.is_mage and mage.faction == &"skeleton" and not mage.combatant.has_blood, "Undead mage")
	var sheet := mage.combatant.sheet
	_check(sheet.get_stat(&"hp") == 600 and sheet.get_stat(&"max_hp") == 600, "Mage health pool")
	_check(bones.visible and bones.get_instance_shader_parameter(&"violet_eyes") == true, "Violet eyes")
	_check(bag.quantity("longsword") == 0 and bag.quantity("fireball") == 1, "Fireball replaces sword")
	_check(mage.spells.spell(true) == &"fireball", "Fireball equipped in left hand")
	_check(mage.animator.spell_socket(true).has_node("PalmFlame"), "Live fire in casting hand")
	for i in KIT.size():
		var piece := model.get_equipped(ArmorLoadout.SLOTS[i])
		_check(bag.item(PlayerInventory.PACK + i) == KIT[i] and piece and piece.mesh and piece.visible,
				"Wearing " + KIT[i])


func _wait_for_launch(mage: FactionFighter, knight: FactionFighter) -> bool:
	for frame in 240:
		await physics_frame
		if is_instance_valid(_projectile):
			_check(mage.target == knight and _projectile.has_node("Fireball"), "Fireball aimed at knight")
			return true
	_check(false, "Mage failed to launch a projectile")
	return false


func _battle() -> void:
	var mage := _spawn(&"mage", Vector3(0, 0, -12))
	var ally := _spawn(&"skeleton", Vector3(-5, 0, -5))
	if not mage or not ally:
		return
	_kit(mage)
	await _frames(65)
	_check(not mage.target and not ally.target and not _projectile, "Skeletons and observer are friendly")
	var knight := _spawn(&"knight", Vector3.ZERO)
	if not knight:
		return
	# Only the mage moves. No sword can account for damage in this test.
	knight.set_physics_process(false)
	ally.set_physics_process(false)
	if not await _wait_for_launch(mage, knight):
		return

	# Step into the blast radius after release, on either side of the target.
	ally.position = Vector3(-1.3, 0, 0)
	_player.position = Vector3(1.3, 0, 0)
	var victim := knight.combatant.sheet
	for frame in 90:
		await physics_frame
		if victim.tags.has_tag(&"burning"):
			break
	var hp := victim.get_stat(&"hp")
	_check(is_equal_approx(hp, 800) and victim.tags.has_tag(&"burning") and knight.has_node("Burning"), "Fireball hit")
	await _frames(32)
	_check(victim.get_stat(&"hp") < hp, "Periodic burn damage")
	for bystander in [_player, ally]:
		var sheet: CharacterSheet = bystander.combatant.sheet
		_check(sheet.get_stat(&"hp") == 1000 and not sheet.tags.has_tag(&"burning"), "No splash on " + bystander.name)

	# Death cancels a second projectile and hands the unarmed rig to Jolt.
	if not await _wait_for_launch(mage, knight):
		return
	mage.combatant.sheet.stats.set_base_value(&"hp", 0.0)
	await _frames(10)
	_check(mage.find_children("*", "RigidBody3D", true, false).size() >= 13, "Mage ragdoll")
	_check(not mage.find_child("Longsword", true, false), "No phantom sword drop")
	_check(not mage.find_child("PalmFlame", true, false), "No fire remaining in hand")
	_check(mage.get_node("Model/Skeleton3D/Bones").get_instance_shader_parameter(&"ember_strength") == 0.0,
			"Eye glow extinguished")
	_check(not is_instance_valid(_projectile), "No live projectile from a dead caster")

	# Clear a second mage while its spell is still travelling.
	var fresh := _spawn(&"mage", Vector3(0, 0, -12))
	if not fresh:
		return
	if not await _wait_for_launch(fresh, knight):
		return
	paused = true
	FighterSpawner.clear(_player)
	await process_frame
	_check(not is_instance_valid(_projectile) and get_node_count_in_group(&"faction_fighters") == 0,
			"Clear removes active fighters, bodies and projectiles while paused")
	paused = false


func _run() -> void:
	root.add_child(_stage)
	var ground := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(60, 1, 60)
	collider.shape = shape
	ground.position.y = -0.5
	ground.add_child(collider)
	_stage.add_child(ground)
	_player.creative_mode = true
	_player.position = Vector3.RIGHT * 5
	_stage.add_child(_player)
	_camera.position = Vector3(0, 10, 6)
	_stage.add_child(_camera)
	_camera.make_current()
	node_added.connect(func(node: Node):
		if node is SpellDelivery:
			_projectile = node)
	await _frames(3)
	await _battle()
	_stage.queue_free()
	await process_frame
	print("Skeletal mage ", "FAILED" if _failed else "passed")
	quit(int(_failed))
