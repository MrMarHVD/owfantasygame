class_name SoldierArmor
extends RefCounted
## Individually removable soldier armour. Meshes are shared by all wearers.
## Rebuild from the authored profiles in tools/clothing/bake_soldier.gd.

const PIECES := {
	PlayerAppearance.Slot.HELMET: preload("res://assets/models/clothing/soldier/helm.res"),
	PlayerAppearance.Slot.CHEST: preload("res://assets/models/clothing/soldier/cuirass.res"),
	PlayerAppearance.Slot.LEGS: preload("res://assets/models/clothing/soldier/greaves.res"),
	PlayerAppearance.Slot.FEET: preload("res://assets/models/clothing/soldier/boots.res"),
}


static func make_piece(slot: PlayerAppearance.Slot) -> MeshInstance3D:
	if not PIECES.has(slot):
		return null
	var piece := MeshInstance3D.new()
	piece.mesh = PIECES[slot]
	piece.name = "Soldier" + piece.mesh.surface_get_name(0).capitalize()
	return piece
