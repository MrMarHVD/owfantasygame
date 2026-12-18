class_name MageArmor
extends RefCounted
## The four meshes share PlayerRig's body skin and a single embroidered material.
## Rebuild with godot --headless -s tools/clothing/bake_mage_armor.gd.

const PIECES := {
	PlayerAppearance.Slot.HELMET: preload("res://assets/models/clothing/mage/hood.res"),
	PlayerAppearance.Slot.CHEST: preload("res://assets/models/clothing/mage/robe.res"),
	PlayerAppearance.Slot.LEGS: preload("res://assets/models/clothing/mage/skirt.res"),
	PlayerAppearance.Slot.FEET: preload("res://assets/models/clothing/mage/boots.res"),
}


static func make_piece(slot: PlayerAppearance.Slot) -> MeshInstance3D:
	if not PIECES.has(slot):
		return null
	var piece := MeshInstance3D.new()
	piece.mesh = PIECES[slot]
	piece.name = "Mage" + piece.mesh.resource_name
	return piece
