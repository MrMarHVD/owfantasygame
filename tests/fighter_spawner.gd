extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/fighter_spawner.gd

class Observer extends CharacterBody3D:
	var creative_mode := false

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_failed = true


func _box(parent: Node3D, at: Vector3, size: Vector3, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.position = at
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	parent.add_child(body)
	return body


func _run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var player := Observer.new()
	stage.add_child(player)
	var camera := Camera3D.new()
	player.add_child(camera)
	camera.position = Vector3(0, 1.6, 0)
	var ground := _box(stage, Vector3.DOWN, Vector3(130, 2, 130), 1)
	await physics_frame
	await physics_frame
	FighterSpawner.spawn(player, &"knight")
	player.creative_mode = true
	FighterSpawner.spawn(player, &"wolf")
	_check(not stage.has_node("CreativeFighters"), "Only creative mode and known commands can spawn")

	paused = true
	var result := FighterSpawner.spawn(player, &"knight")
	var host := stage.get_node("CreativeFighters") as FighterSpawner
	_check(host.get_child_count() == 1, "Level aim in paused inventory should still spawn: " + result)
	if not host.get_child_count():
		quit(1)
		return
	var knight: CharacterBody3D = host.get_child(0)
	_check(knight.position.distance_to(Vector3(0, 0, -7)) < 0.15, "Level aim projects ahead")
	_check(knight.faction == &"knight" and knight.get_meta("inventory").item(0) == knight.weapon_kind,
			"Knight was created with equipment")
	FighterSpawner.spawn(player, &"skeleton")
	_check(host.get_child_count() == 2, "Consecutive commands on one spot should form a group")
	if host.get_child_count() == 2:
		var other: CharacterBody3D = host.get_child(1)
		_check(other.position.distance_to(knight.position) > 1.5, "Commands cannot overlap")
		_check(other.faction == &"skeleton" and knight.fighter_seed != other.fighter_seed,
				"Consecutive summons use distinct seeds")
	FighterSpawner.clear(player)
	await process_frame
	_check(host.get_child_count() == 0, "Clear removes both factions while paused")
	# Keep the group paused and aim at distinct points on a 7 m ring.
	host._kit_salt = 12345
	const GROUP_SIZE := 32
	for i in GROUP_SIZE:
		camera.rotation.y = TAU * i / (GROUP_SIZE + 1)
		FighterSpawner.spawn(player, &"skeleton" if i % 2 else &"knight")
	await process_frame
	_check(host.get_child_count() == GROUP_SIZE, "All 32 living fighters should coexist")
	var seen := {&"knight": {}, &"skeleton": {}}
	var designs := {}
	for fighter: FactionFighter in host.get_children():
		seen[fighter.faction][fighter.weapon_kind] = true
		var bag: PlayerInventory = fighter.get_meta("inventory")
		_check(bag.item(0) == fighter.weapon_kind, "Pack matches melee kit")
		if fighter.faction == &"skeleton":
			var design: int = bag.get_meta(&"rust_design", -1)
			if design < 0 or design >= RustArmor.DESIGNS.size():
				_check(false, "Missing skeleton armour design")
				continue
			designs[design] = true
			for slot in ArmorLoadout.SLOTS:
				var part: MeshInstance3D = fighter.model.get_equipped(slot)
				_check(part and part.mesh == RustArmor.skeleton_mesh(slot, design)
						and part.mesh != RustArmor.PIECES[slot], "All four pieces match the rolled design")
	_check(designs.size() == 3, "Seeded summons should include all three skeleton designs")
	for faction: StringName in seen:
		_check(seen[faction].has_all([&"longsword", &"shortsword", &"battleaxe"]),
				"Seeded summons should include all three melee kits for " + faction)
	var fallen: CharacterBody3D = host.get_child(0)
	fallen.combatant.action = &"death"
	camera.rotation.y = -TAU / (GROUP_SIZE + 1)
	FighterSpawner.spawn(player, &"knight")
	await process_frame
	_check(is_instance_valid(fallen) and host.get_child_count() == GROUP_SIZE + 1,
			"Spawning another fighter should preserve fallen warriors")
	FighterSpawner.clear(player)
	camera.rotation.y = 0.0
	await process_frame
	_check(host.get_child_count() == 0, "Clear removes the entire group including fallen warriors")
	for side: StringName in [&"knight", &"skeleton"]:
		var command: Dictionary = ItemCatalog.ITEMS["spawn_" + side + "_archer"]
		result = FighterSpawner.spawn(player, command.spawn)
		_check(host.get_child_count() == 1, "Archer placement: " + result)
		if host.get_child_count():
			var archer := host.get_child(0) as FactionFighter
			var pack: PlayerInventory = archer.get_meta("inventory")
			_check(archer.faction == side and not archer.is_mage, "Archer joins " + side)
			_check(archer.weapon_kind == &"bow" and pack.item(0) == "bow", "Archer carries bow")
			_check(pack.has_meta(&"rust_design") == (side == &"skeleton"), "Only skeleton archers roll rust designs")
			_check(pack.item(PlayerInventory.PACK) == ("knight_helm" if side == &"knight" else "rust_helm"),
					"Archer wears faction armour")
		FighterSpawner.clear(player)
		await process_frame
	result = FighterSpawner.spawn(player, ItemCatalog.ITEMS.spawn_soldier.spawn)
	_check(host.get_child_count() == 1, "Soldier placement " + result)
	if host.get_child_count():
		var soldier := host.get_child(0) as FactionFighter
		_check(soldier.is_soldier and soldier.faction == &"knight", "Soldier belongs to knights")
		_check(soldier.weapon_kind == &"shortsword" and soldier.combatant.weapon_kind == &"shortsword",
				"Soldier always fights with shortsword and shield")
		var rig := soldier.model.get_node("Skeleton3D")
		_check(rig.get_node("ShieldHand/Shield").is_visible_in_tree(), "Soldier has shield")
		var inventory: PlayerInventory = soldier.get_meta("inventory")
		var gloves: Material = rig.get_node("Hands").material_override
		_check(gloves != null and inventory.item(0) == "shortsword", "Gloved sword hand")
		for slot in ArmorLoadout.SLOTS.size():
			var index := PlayerInventory.PACK + slot
			var id := inventory.item(index)
			var item: MeshInstance3D = soldier.model.get_equipped(ArmorLoadout.SLOTS[slot])
			_check(id.begins_with("soldier_") and item and item.visible, "Soldier gear " + id)
			var mat := item.mesh.surface_get_material(0) as ShaderMaterial
			_check(not mat.shader.get_shader_uniform_list().is_empty(), "Soldier finish compiles")
			_check(inventory.toggle_armour(index) and not item.visible, "Remove " + id)
			if slot == 1:
				_check(rig.get_node("Hands").material_override == null, "Remove gloves with cuirass")
			_check(inventory.toggle_armour(1) and item.visible, "Replace " + id)
		_check(rig.get_node("Hands").material_override == gloves, "Restore gloves")
	FighterSpawner.clear(player)
	await process_frame
	result = FighterSpawner.spawn(player, ItemCatalog.ITEMS.spawn_villager.spawn)
	_check(result == "Villager spawned" and host.get_child_count() == 1, "Villager placement " + result)
	if host.get_child_count():
		var villager := host.get_child(0) as Villager
		_check(villager and villager.combatant.weapon_kind == &"" and villager.combatant.faction == &"knight",
				"Villager is an unarmed ally of the knights")
		var bag: PlayerInventory = villager.get_meta("inventory")
		_check(bag.item(PlayerInventory.PACK + 1) == "villager_tunic", "Villager wears the tunic")
	FighterSpawner.clear(player)
	await process_frame
	_check(host.get_child_count() == 0, "Clear removes villagers")
	for i in 2:
		result = FighterSpawner.spawn(player, ItemCatalog.ITEMS.spawn_aptyne.spawn)
		_check(result == "Aptyne spawned", "Aptyne placement " + result)
	_check(host.get_child_count() == 2, "Two Aptynes can share a scene")
	if host.get_child_count() == 2:
		var first := host.get_child(0) as AptyneCaster
		var second := host.get_child(1) as AptyneCaster
		_check(first and second and first.appearance_seed != second.appearance_seed,
				"Repeated Aptyne summons receive distinct appearance seeds")
		for actor: AptyneCaster in host.get_children():
			_check(actor.is_in_group(&"faction_fighters") and actor.faction == &"skeleton",
					"Aptynes join the skeletons in Oreum")
			var toward_player := (player.position - actor.position).slide(Vector3.UP).normalized()
			_check(actor.basis.z.dot(toward_player) > 0.999, "Aptyne faces the summoner")
		_check(first.position.distance_to(second.position) > 1.5, "Aptynes do not overlap")
	FighterSpawner.clear(player)
	await process_frame
	_check(host.get_child_count() == 0, "Clear removes Aptynes while paused")
	result = FighterSpawner.spawn(player, ItemCatalog.ITEMS.spawn_ocopton.spawn)
	_check(result == "Ocopton spawned" and host.get_child_count() == 1, "Ocopton placement " + result)
	if host.get_child_count() == 1:
		var boss := host.get_child(0) as Ocopton
		_check(boss and boss.faction == &"skeleton" and boss.combatant.faction == boss.faction
				and boss.is_in_group(FighterGrid.GROUP), "Ocopton joins Oreum")
		_check(boss and boss.basis.z.dot((player.position - boss.position).slide(Vector3.UP).normalized()) > .999,
				"Ocopton faces the summoner")
	FighterSpawner.clear(player)
	await process_frame
	_check(host.get_child_count() == 0, "Clear removes the Ocopton while paused")
	paused = false

	FighterSpawner.spawn(player, &"tiamat")
	var queen := host.get_child(0) as Tiamat
	_check(queen and queen.combatant.faction == &"tiamat" and queen.state == &"idle", "Tiamat joins her own faction")
	FighterSpawner.clear(player)
	await process_frame
	_check(not is_instance_valid(queen), "Clear removes Tiamat")
	FighterSpawner.spawn(player, &"dragon")
	var dragon := host.get_child(0) as RedDragon
	_check(dragon and not dragon.start_airborne and dragon.state == &"idle", "Dragon in an open field")
	FighterSpawner.clear(player)
	await process_frame
	var wall := _box(stage, Vector3(0, 1.5, -3), Vector3(8, 3, 1), 2)
	await physics_frame
	await physics_frame
	FighterSpawner.spawn(player, &"knight")
	_check(host.get_child_count() == 0, "Aiming into a wall cannot spawn behind it")
	FighterSpawner.spawn(player, &"dragon")
	dragon = host.get_child(0) as RedDragon
	_check(dragon and dragon.start_airborne and dragon.position.y > 30, "Flight over obstructed ground")
	FighterSpawner.clear(player)
	await process_frame
	wall.queue_free()
	camera.rotation.x = deg_to_rad(40)
	await physics_frame
	FighterSpawner.spawn(player, &"knight")
	_check(host.get_child_count() == 0, "Aiming at sky should give feedback only for ground fighters")
	FighterSpawner.spawn(player, &"dragon")
	dragon = host.get_child(0) as RedDragon
	_check(dragon and dragon.start_airborne and dragon.state == &"flight", "Sky aim starts flight")
	FighterSpawner.clear(player)
	await process_frame

	player.position.y = 75.0
	camera.position = Vector3(0.45, 2.4, 3.4)
	var target := Vector3(-5.0, 0, -15.0)
	camera.look_at(target)
	result = FighterSpawner.spawn(player, &"knight")
	_check(host.get_child_count() == 1, "Can place from above: " + result)
	if host.get_child_count():
		_check(host.get_child(0).position.distance_to(target) < 0.15, "Uses actual shoulder crosshair")
	for i in 22:
		await physics_frame
	_check(host.get_child_count() == 1, "Flying vertically should preserve combat")
	player.position.x += 80.0
	for i in 22:
		await physics_frame
	_check(host.get_child_count() == 0, "Distant actors should leave with terrain collision")

	var lake: Vector2 = WorldGen.lakes_in_rect(Rect2(-1000, -1000, 2000, 2000))[0].center
	ground.position = Vector3(lake.x, -1, lake.y)
	player.position = Vector3(lake.x, 0, lake.y)
	camera.position = Vector3(0, 1.6, 0)
	camera.rotation = Vector3(-0.8, 0, 0)
	await physics_frame
	await physics_frame
	result = FighterSpawner.spawn(player, &"knight")
	_check(host.get_child_count() == 0 and result.contains("dry"), "Lake bed should reject placement")
	print("Creative fighter placement ", "FAILED" if _failed else "passed")
	quit(1 if _failed else 0)
