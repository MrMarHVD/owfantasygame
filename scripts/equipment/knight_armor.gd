class_name KnightArmor
extends RefCounted
## Individually removable Sunward plate. Meshes are shared by all wearers.
## Rebuild from the authored profiles in tools/clothing/bake_knight.gd.

const PIECES := {
	PlayerAppearance.Slot.HELMET: preload("res://assets/models/clothing/knight/sallet.res"),
	PlayerAppearance.Slot.CHEST: preload("res://assets/models/clothing/knight/harness.res"),
	PlayerAppearance.Slot.LEGS: preload("res://assets/models/clothing/knight/cuisses.res"),
	PlayerAppearance.Slot.FEET: preload("res://assets/models/clothing/knight/sabatons.res"),
}


static func make_piece(slot: PlayerAppearance.Slot) -> MeshInstance3D:
	if not PIECES.has(slot):
		return null
	var piece := MeshInstance3D.new()
	piece.mesh = PIECES[slot]
	piece.name = "Knight" + piece.mesh.surface_get_name(0).capitalize()
	return piece
