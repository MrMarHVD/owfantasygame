class_name PlayerAppearance
extends Node3D
## Root of the baked player model (scenes/player/player_model.tscn).
## Owns per-slot visibility of the body and equipment meshes; see README.md.

enum Slot { HELMET, CHEST, LEGS, FEET }

## Body region meshes that an occupied slot hides (they would poke through).
const BODY_HIDDEN_BY_SLOT := {
	Slot.HELMET: ["Hair"],
	Slot.CHEST: ["Torso"],
	Slot.LEGS: ["Legs"],
	Slot.FEET: ["Feet"],
}

## Default clothing meshes baked into the model, equipped at start.
const DEFAULT_ITEMS := {
	Slot.CHEST: "ChestCloth",
	Slot.LEGS: "LegsCloth",
	Slot.FEET: "FeetCloth",
}

@onready var skeleton: Skeleton3D = $Skeleton3D

var _equipped := {}


func _ready() -> void:
	for slot in DEFAULT_ITEMS:
		var item := skeleton.get_node_or_null(DEFAULT_ITEMS[slot]) as MeshInstance3D
		if item != null:
			_equipped[slot] = item
	_refresh_visibility()


## Puts a skinned mesh into a slot, replacing (and hiding) whatever was there.
## The mesh must be skinned with the PlayerRig bone names; it is parented to the
## skeleton and given the body's Skin so it deforms with the character.
func equip(slot: Slot, item: MeshInstance3D) -> void:
	var previous: MeshInstance3D = _equipped.get(slot)
	if previous != null and previous != item:
		previous.visible = false
	if item.get_parent() != skeleton:
		if item.get_parent() != null:
			item.get_parent().remove_child(item)
		skeleton.add_child(item)
	if item.skin == null:
		item.skin = (skeleton.get_node("Torso") as MeshInstance3D).skin
	item.skeleton = NodePath("..")
	item.visible = true
	_equipped[slot] = item
	_refresh_visibility()


## Empties a slot; the bare body region underneath becomes visible.
func unequip(slot: Slot) -> void:
	var previous: MeshInstance3D = _equipped.get(slot)
	if previous != null:
		previous.visible = false
	_equipped.erase(slot)
	_refresh_visibility()


func get_equipped(slot: Slot) -> MeshInstance3D:
	return _equipped.get(slot)


func _refresh_visibility() -> void:
	for slot in BODY_HIDDEN_BY_SLOT:
		var occupied := _equipped.has(slot)
		for region_name in BODY_HIDDEN_BY_SLOT[slot]:
			var region := skeleton.get_node_or_null(region_name) as Node3D
			if region != null:
				region.visible = not occupied
