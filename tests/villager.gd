extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/villager.gd

const VILLAGER := preload("res://scenes/characters/villager.tscn")
const Slot := PlayerAppearance.Slot
const CHEST := PlayerInventory.PACK + 1

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failed = true


func _check_outfit(actor: Villager) -> void:
	var model := actor.model
	var profile := model.features
	var expected := HumanFeatures.for_npc(actor.appearance_seed)
	_check(profile.body_type == expected.body_type and profile.jaw_width == expected.jaw_width,
			"Villager appearance should follow the shared human seed")
	_check(actor.is_in_group(FighterGrid.GROUP) and actor.faction == &"knight"
			and actor.combatant.faction == actor.faction
			and actor.combatant.weapon_kind == &"",
			"Expected an unarmed ally of the knights")
	_check(not model.get_equipped(Slot.CLOAK) and not model.get_equipped(Slot.HELMET),
			"Villager should have neither cape nor helmet")
	var bag: PlayerInventory = actor.get_meta(&"inventory")
	_check(bag.item(CHEST) == "villager_tunic" and bag.item(0).is_empty(), "Invalid villager inventory")
	var tunic := model.get_equipped(Slot.CHEST)
	var garment := tunic.get_meta(&"garment_def", null) as GarmentDef
	_check(garment and garment.garment_id == &"villager_tunic" and tunic.visible and tunic.skin,
			"Missing skinned villager tunic")
	var female := profile.body_type == HumanFeatures.BodyType.FEMALE
	_check(tunic.mesh == (garment.female_mesh if female else garment.mesh), "Incorrect tunic cut")
	var arms := (tunic.mesh as ArrayMesh).surface_find_by_name("skin")
	_check(arms >= 0 and tunic.get_active_material(arms) == model.skeleton.get_node("Hands").get_active_material(0),
			"Rolled sleeves need forearms matching the wearer's hands")
	var nodes := model.skeleton.get_child_count()
	_check(bag.toggle_armour(CHEST) and bag.item(0) == "villager_tunic", "Cannot remove tunic")
	_check(not tunic.visible and model.get_equipped(Slot.CHEST) == model.skeleton.get_node("ChestCloth"),
			"Removing the tunic should restore the base shirt")
	_check(bag.toggle_armour(0) and model.get_equipped(Slot.CHEST) == tunic and tunic.visible,
			"Cannot put the same tunic back on")
	_check(nodes == model.skeleton.get_child_count() and model.features == profile,
			"Changing clothes duplicated a mesh or replaced the villager's identity")


func _run() -> void:
	var arena := Node3D.new()
	root.add_child(arena)
	var ground := StaticBody3D.new()
	ground.position = Vector3.DOWN
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(12, 2, 12)
	collider.shape = box
	ground.add_child(collider)
	arena.add_child(ground)

	var actors: Array[Villager] = []
	for i in 2:
		var actor := VILLAGER.instantiate() as Villager
		actor.appearance_seed = i
		actor.position = Vector3(-2 + 4 * i, 0.05, 0)
		arena.add_child(actor)
		actors.append(actor)
		_check_outfit(actor)
	_check(actors[0].model.features.body_type != actors[1].model.features.body_type,
			"Exercise both human body types")

	var guard := FighterSpawner.make_fighter(&"knight", 42, 0) as FactionFighter
	guard.faction = ItemCatalog.SPAWN_FACTIONS[&"knight"]
	guard.position = Vector3(0, 0.05, -2)
	arena.add_child(guard)
	var walked := {}
	var grounded := true
	for frame in 8 * Engine.physics_ticks_per_second:
		await physics_frame
		if frame == Engine.physics_ticks_per_second:
			_check(not guard.target and not guard._senses.searching, "Guard aggroed on civilians")
			guard.free()
		if frame < 10:
			continue
		for actor in actors:
			grounded = grounded and actor.is_on_floor() and absf(actor.position.y) < 0.02
			if actor.get_real_velocity().length() > 0.9 and actor.animator.get("parameters/stand/blend_amount") > 0.5:
				walked[actor] = true
	_check(grounded, "Villager walked off the platform")
	_check(walked.size() == actors.size(), "Both villagers should leave idle and walk")
	arena.free()
	print("Villager ", "FAILED" if _failed else "passed")
	quit(int(_failed))
