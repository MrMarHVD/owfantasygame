class_name RustArmor
extends RefCounted
## The four meshes share PlayerRig's body skin and a single weathered material.
## Rebuild with godot --headless -s tools/clothing/bake_rust_armor.gd.

const PIECES := {
	PlayerAppearance.Slot.HELMET: preload("res://assets/models/clothing/rust/helm.res"),
	PlayerAppearance.Slot.CHEST: preload("res://assets/models/clothing/rust/harness.res"),
	PlayerAppearance.Slot.LEGS: preload("res://assets/models/clothing/rust/tassets.res"),
	PlayerAppearance.Slot.FEET: preload("res://assets/models/clothing/rust/boots.res"),
}


## The original lamellar set remains the human fit. Skeletons use the same
## catalogue slots with one coordinated cut selected when the fighter spawns.
const DESIGNS := ["plate", "hide", "quilt"]


static func skeleton_mesh(slot: PlayerAppearance.Slot, design: int) -> ArrayMesh:
	var part: String = PIECES[slot].resource_name.to_lower()
	return load("res://assets/models/clothing/rust/%s/%s.res" % [DESIGNS[design], part])


static func make_piece(slot: PlayerAppearance.Slot, design := -1) -> MeshInstance3D:
	if not PIECES.has(slot):
		return null
	var piece := MeshInstance3D.new()
	piece.mesh = PIECES[slot] if design < 0 else skeleton_mesh(slot, design)
	piece.name = "Rust" + piece.mesh.resource_name
	if slot == PlayerAppearance.Slot.CHEST:
		piece.set_meta("open_armor", true)
	return piece
