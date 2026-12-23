extends SceneTree
## godot --headless --path . -s res://tests/armor_loadout.gd

const Slot := PlayerAppearance.Slot
const PACK := PlayerInventory.PACK
const PARTNER := preload("res://scenes/characters/sparring_partner.tscn")
const MODEL := preload("res://scenes/player/player_model.tscn")

var failed := false


class Fighter extends "res://scripts/combat/sparring_ai.gd":
	var faction: StringName
	var fighter_seed := 212
	var weapon_kind: StringName


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failed = true


func _run() -> void:
	for weapon: StringName in [&"longsword", &"shortsword", &"battleaxe", &"bow"]:
		_test_fighter(&"knight", "knight", weapon)
		_test_fighter(&"skeleton", "rust", weapon)
	_test_faces()
	_check(_test_player(), "Player finished")
	print("Armor loadout ", "FAILED" if failed else "passed")
	quit(1 if failed else 0)


func _test_fighter(faction: StringName, armor_set: String, weapon: StringName) -> void:
	var actor := PARTNER.instantiate()
	actor.set_script(Fighter)
	actor.faction = faction
	actor.weapon_kind = weapon
	root.add_child(actor)
	var model: PlayerAppearance = actor.model
	_check((model.features == null) == (faction == &"skeleton"), "Only humans get profiles")
	var bag := ArmorLoadout.outfit(actor)
	_check(bag == actor.get_meta("inventory") and bag.item(0) == weapon, "Fighter pack holds " + weapon)
	_check(actor.combatant.armored, "Chest armor filters surface wounds")
	var cloak := model.get_equipped(Slot.CLOAK)
	if armor_set == "knight":
		_check(cloak and cloak.get_meta("garment_def").garment_id == &"knight_cloak", "Knight mantle")
	else:
		_check(not cloak, "No cloak on skeleton")
	var nodes := model.skeleton.get_child_count()
	for i in 4:
		var slot: PlayerAppearance.Slot = ArmorLoadout.SLOTS[i]
		var id := bag.item(PACK + i)
		var piece := model.get_equipped(slot)
		_check(id == armor_set + ["_helm", "_cuirass", "_greaves", "_boots"][i], "Item in correct slot")
		_check(piece and piece.mesh and piece.visible and piece.skin, "Worn and skinned " + id)
		_check(piece and piece.layers & 1, "NPC gear visible to eye camera")
		_check(bag.toggle_armour(PACK + i), "Unequip " + id)
		_check(bag.item(1) == id and piece and not piece.visible, "Piece moved to pack")
		if faction == &"skeleton":
			var bones := model.skeleton.get_node("Bones") as MeshInstance3D
			_check(bones.visible and bones.get_instance_shader_parameter(&"violet_eyes") == true,
					"Oreum %s lost eye glow after removing %s" % [weapon, id])
			for part in ["Torso", "Hair", "Head", "Hands", "Legs", "Feet"]:
				_check(not model.skeleton.get_node(part).visible, "Hidden on skeleton " + part)
			_check(not model.get_equipped(slot), "No human clothing restored on skeleton")
		else:
			_check((model.skeleton.get_node("Head").layers & 1) != 0, "NPC head visible in eye camera")
			if slot == Slot.CHEST:
				_check(not actor.combatant.armored and model.get_equipped(Slot.CLOAK), "Cloak restored")
		_check(bag.toggle_armour(1) and piece and piece.visible, "Re-equip " + id)
	_check(nodes == model.skeleton.get_child_count(), "No duplicate equipment meshes")
	_check(bag.item(0) == weapon and bag.item(1).is_empty(), "Changing armour preserves " + weapon)
	actor.free()


func _test_player() -> bool:
	var player := Node3D.new()
	player.add_to_group("player")
	var model := MODEL.instantiate() as PlayerAppearance
	player.add_child(model)
	root.add_child(player)
	_check(model.features == null, "Player keeps the original head")
	var bag := PlayerInventory.new()
	bag.add("knight_helm")
	bag.add("rust_cuirass")
	bag.add("knight_cuirass")
	bag.add("villager_tunic")
	var default_chest := model.get_equipped(Slot.CHEST)
	var default_cloak := model.get_equipped(Slot.CLOAK)
	ArmorLoadout.watch(model, bag)
	bag.move(0, PACK)
	var helm := model.get_equipped(Slot.HELMET)
	_check(helm and helm.layers == PlayerAppearance.HEAD_LAYER, "Player helm hidden in eye camera")
	bag.move(1, PACK + 1)
	var rust := model.get_equipped(Slot.CHEST)
	var torso := model.skeleton.get_node("Torso") as MeshInstance3D
	_check(rust != default_chest and torso.visible, "Open armor reveals skin on humans")
	_check(rust.mesh == RustArmor.PIECES[Slot.CHEST], "Player retains the original lamellar harness")
	_check(not default_chest.visible and not default_cloak.visible, "Underlying garments hidden")
	bag.move(2, PACK + 1)
	_check(not torso.visible and not rust.visible, "Closed armor replaces open armor")
	var mantle := model.get_equipped(Slot.CLOAK)
	var hands := model.skeleton.get_node("Hands") as MeshInstance3D
	_check(mantle and mantle != default_cloak and hands.material_override, "Cuirass carries cloak and gloves")
	bag.move(3, PACK + 1)
	var tunic := model.get_equipped(Slot.CHEST)
	_check(tunic.get_meta("garment_def").garment_id == &"villager_tunic" and not mantle.visible
			and not hands.material_override, "Tunic removes the knight cloak and gauntlets")
	var eyes := Camera3D.new()
	model.update_eye_view(eyes, 0.0, true)
	_check(tunic.has_node("EyeSleeves"), "Tunic has a first-person sleeve mesh")
	eyes.free()
	bag.move(3, PACK + 1)
	_check(mantle.visible and not tunic.visible and hands.material_override, "Re-equip the same knight kit")
	bag.remove(PACK + 1)
	_check(default_chest.visible and default_cloak.visible, "Original garments restored")
	player.free()
	return true


func _test_faces() -> void:
	var partner := PARTNER.instantiate()
	root.add_child(partner)
	_check(partner.get_node("Model").features != null, "Duel partner needs a face without a loadout")
	partner.free()

	var faces := {}
	var bodies := {}
	for kind: StringName in [&"knight", &"soldier", &"knight_archer"]:
		for identity in [0, 1, 8]:
			var actor := FighterSpawner.make_fighter(kind, identity, hash(kind)) as FactionFighter
			actor.faction = ItemCatalog.SPAWN_FACTIONS[kind]
			root.add_child(actor)
			var model := actor.model as PlayerAppearance
			var profile := model.features
			var head := model.skeleton.get_node("Head") as MeshInstance3D
			var mesh := head.mesh as ArrayMesh
			var fingerprint := hash(mesh.surface_get_arrays(mesh.surface_find_by_name("skin"))[Mesh.ARRAY_VERTEX])
			if faces.has(identity):
				_check(faces[identity] == fingerprint, "Role or kit changed face shape")
			faces[identity] = fingerprint
			var bag := ArmorLoadout.outfit(actor)
			_check(bag.toggle_armour(PACK) and bag.toggle_armour(1), "Toggle helmet " + kind)
			_check(model.features == profile and head.mesh == mesh, "Equipment rerolled face")
			var expected := HumanFeatures.for_npc(identity)
			bodies[profile.body_type] = true
			_check(profile.body_type == expected.body_type and profile.beard == expected.beard,
					"Role overrode appearance " + kind)
			actor.free()
	_check(bodies.size() == 2, "Missing NPC body variation")
	_check(faces[0] != faces[1], "Distinct fighters share the same face")
