class_name PlayerAppearance
extends Node3D
## Root of the baked player model (scenes/player/player_model.tscn).
## Owns per-slot visibility of the body and equipment meshes; see README.md.

# The eye camera excludes this layer. The orbit camera and sunlight retain it.
const HEAD_LAYER := 1 << 19

enum Slot { HELMET, CHEST, LEGS, FEET, CLOAK }

## Body region meshes that an occupied slot hides (they would poke through).
const BODY_HIDDEN_BY_SLOT := {
	Slot.HELMET: ["Hair"],
	Slot.CHEST: ["Torso"],
	Slot.LEGS: ["Legs"],
	Slot.FEET: ["Feet"],
	Slot.CLOAK: [],
}

## Default clothing meshes baked into the model, equipped at start.
const DEFAULT_ITEMS := {
	Slot.CHEST: "ChestCloth",
	Slot.LEGS: "LegsCloth",
	Slot.FEET: "FeetCloth",
}

## Baked garments (GarmentDef, see docs/clothing-pipeline.md) equipped at start;
## they replace the default items above in their slots.
const DEFAULT_GARMENTS: Array[String] = [
	"res://assets/models/clothing/leather_tunic/leather_tunic.tres",
	"res://assets/models/clothing/wool_cape/wool_cape.tres",
]

@onready var skeleton: Skeleton3D = $Skeleton3D

var _equipped := {}
var _head_layer := 1


func _ready() -> void:
	# The eye camera belongs to the player. Other actors keep their heads in view.
	if get_parent().is_in_group("player"):
		_head_layer = HEAD_LAYER
		for part in [$Skeleton3D/Head, $Skeleton3D/Hair]:
			part.layers = _head_layer
	for slot in DEFAULT_ITEMS:
		var item := skeleton.get_node_or_null(DEFAULT_ITEMS[slot]) as MeshInstance3D
		if item != null:
			_equipped[slot] = item
	_refresh_visibility()
	for garment_path in DEFAULT_GARMENTS:
		if ResourceLoader.exists(garment_path):
			equip_garment(load(garment_path))


## Equips a baked garment (adds its bones and physics to this skeleton).
func equip_garment(garment: GarmentDef) -> MeshInstance3D:
	var item := GarmentEquipper.instantiate(skeleton, garment)
	equip(garment.slot, item)
	return item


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
	if slot == Slot.HELMET or slot == Slot.CLOAK:
		item.layers = _head_layer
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
	var hidden := {}
	for slot in _equipped:
		var piece: MeshInstance3D = _equipped[slot]
		if not piece.get_meta("open_armor", false):
			for region_name in BODY_HIDDEN_BY_SLOT.get(slot, []):
				hidden[region_name] = true
		for region_name in piece.get_meta("hidden_regions", PackedStringArray()):
			hidden[region_name] = true
	for slot in BODY_HIDDEN_BY_SLOT:
		for region_name in BODY_HIDDEN_BY_SLOT[slot]:
			var region := skeleton.get_node_or_null(region_name) as Node3D
			if region != null:
				region.visible = not get_meta("skeletal", false) and not hidden.has(region_name)
	for region_name in hidden:
		var extra := skeleton.get_node_or_null(region_name) as Node3D
		if extra != null:
			extra.visible = false
	GarmentEquipper.refresh_layer_colliders(skeleton)
