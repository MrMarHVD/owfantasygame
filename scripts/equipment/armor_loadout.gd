class_name ArmorLoadout
extends Node
## Mirrors equipment slots on a character. The inventory remains authoritative,
## including when a drag exchanges pieces or a shortcut moves one into the pack.

const Slot := PlayerAppearance.Slot
const SLOTS := [Slot.HELMET, Slot.CHEST, Slot.LEGS, Slot.FEET]

var _model: PlayerAppearance
var _bag: PlayerInventory
var _clothes := {}
var _pieces := {}
var _worn := {}
var _bare_hands: Material
var _knight_cloak: MeshInstance3D


## Called after the fighter has equipped its weapon or spell. Load the relevant visual
## assets on demand so normal exploration doesn't pay for both armies at startup.
static func outfit(fighter: CharacterBody3D, kit_salt := 0) -> PlayerInventory:
	var model: PlayerAppearance = fighter.get_node("Model")
	var armor_set := "knight"
	if fighter.faction == &"skeleton":
		var mage: bool = fighter.get("is_mage") == true
		load("res://scripts/characters/skeleton_body.gd").apply(model, mage)
		armor_set = "mage" if mage else "rust"
	elif fighter.get("is_soldier") == true:
		armor_set = "soldier"

	# The caster already owns the pack its spell hands check at release.
	var bag: PlayerInventory
	if armor_set == "mage":
		bag = fighter.get_meta("inventory")
	else:
		bag = PlayerInventory.new()
		bag.add(fighter.weapon_kind)
		fighter.set_meta("inventory", bag)
	if armor_set == "rust":
		# The inspection rig watches this same bag. Roll once, independently
		# of the weapon, so changing slots never changes the design.
		var roll := hash([fighter.fighter_seed, kit_salt, &"rust"])
		bag.set_meta(&"rust_design", roll % RustArmor.DESIGNS.size())
	for id: String in ItemCatalog.ITEMS:
		if ItemCatalog.ITEMS[id].get("armor_set") == armor_set:
			bag.add(id)
			# The weapon or spell stays in slot zero. Each piece frees the next slot.
			bag.toggle_armour(1)
	watch(model, bag)
	return bag


static func watch(model: PlayerAppearance, bag: PlayerInventory) -> void:
	var loadout := ArmorLoadout.new()
	loadout.name = "ArmorLoadout"
	loadout._model = model
	loadout._bag = bag
	model.add_child(loadout)


func _ready() -> void:
	if not _model.get_meta("skeletal", false):
		for slot in Slot.values():
			_clothes[slot] = _model.get_equipped(slot)
	_bare_hands = _model.skeleton.get_node("Hands").material_override
	_bag.changed.connect(_sync)
	_sync()


func _sync() -> void:
	for i in SLOTS.size():
		var slot: PlayerAppearance.Slot = SLOTS[i]
		var id := _bag.item(PlayerInventory.PACK + i)
		var definition: Dictionary = ItemCatalog.ITEMS.get(id, {})
		var armor_set: String = definition.get("armor_set", "")
		var garment: String = definition.get("garment", "")
		var use_default := armor_set.is_empty() and garment.is_empty()
		if _worn.get(slot, "") == id:
			continue
		_worn[slot] = id
		if use_default:
			_restore(slot)
		elif _pieces.has(id):
			_model.equip(slot, _pieces[id])
		elif not garment.is_empty():
			_pieces[id] = _model.equip_garment(load(garment))
		else:
			var factory := load("res://scripts/equipment/%s_armor.gd" % armor_set)
			if armor_set == "rust":
				_pieces[id] = factory.make_piece(slot, _bag.get_meta(&"rust_design", -1))
			else:
				_pieces[id] = factory.make_piece(slot)
			_model.equip(slot, _pieces[id])
		if slot == Slot.CHEST:
			_dress_chest(armor_set, use_default)


func _dress_chest(armor_set: String, use_default: bool) -> void:
	var hands := _model.skeleton.get_node("Hands") as MeshInstance3D
	match armor_set:
		"knight":
			hands.material_override = load("res://assets/models/clothing/knight/gauntlets.tres")
		"soldier":
			hands.material_override = load("res://assets/models/clothing/soldier/gloves.tres")
		_:
			hands.material_override = _bare_hands
	if use_default:
		_restore(Slot.CLOAK)
	elif armor_set == "knight":
		if _knight_cloak:
			_model.equip(Slot.CLOAK, _knight_cloak)
		else:
			_knight_cloak = _model.equip_garment(load("res://assets/models/clothing/knight_cloak/knight_cloak.tres"))
	else:
		_model.unequip(Slot.CLOAK)
	var combatant := _model.get_parent().get_node_or_null("Combatant") as Combatant
	if combatant:
		combatant.armored = not armor_set.is_empty()


func _restore(slot: PlayerAppearance.Slot) -> void:
	var garment: MeshInstance3D = _clothes.get(slot)
	if garment:
		_model.equip(slot, garment)
	else:
		_model.unequip(slot)
