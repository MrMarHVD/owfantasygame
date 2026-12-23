class_name PlayerAppearance
extends Node3D
## Root of the baked player model (scenes/player/player_model.tscn).
## Owns per-slot visibility of the body and equipment meshes; see README.md.

# The eye camera excludes this layer. The orbit camera and sunlight retain it.
const HEAD_LAYER := 1 << 19
const BODY_LAYER := 1 << 18
const HAND_LAYER := 1 << 17
const SLEEVE_LAYER := 1 << 16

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

## The current fitted profile. Null for the original baked player and skeletal actors.
var features: HumanFeatures

var _equipped := {}
var _local_player := false
var _reveal := -1.0
var _using_hands := false


func _ready() -> void:
	# The eye camera belongs to the player. Other actors keep their heads in view.
	if get_parent().is_in_group("player"):
		_local_player = true
		for part in [$Skeleton3D/Head, $Skeleton3D/Hair]:
			part.layers = HEAD_LAYER
		$Skeleton3D/Hands.layers = HAND_LAYER
		for region in [$Skeleton3D/Torso, $Skeleton3D/Legs, $Skeleton3D/Feet]:
			region.layers = BODY_LAYER
	for slot in DEFAULT_ITEMS:
		var item := skeleton.get_node_or_null(DEFAULT_ITEMS[slot]) as MeshInstance3D
		if item != null:
			_equipped[slot] = item
			if _local_player:
				item.layers = BODY_LAYER
	_refresh_visibility()
	for garment_path in _default_garments():
		if ResourceLoader.exists(garment_path):
			equip_garment(load(garment_path))


func _default_garments() -> Array[String]:
	return DEFAULT_GARMENTS


## Equips a baked garment (adds its bones and physics to this skeleton).
func equip_garment(garment: GarmentDef) -> MeshInstance3D:
	var item := GarmentEquipper.instantiate(skeleton, garment)
	if features:
		features.fit_garment(item, $Skeleton3D/Hands.get_surface_override_material(0))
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
	if _local_player:
		item.layers = HEAD_LAYER if slot in [Slot.HELMET, Slot.CLOAK] else BODY_LAYER
		item.transparency = 0.0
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
	_reveal = -1.0 # Refresh the eye camera after changing kit at a fixed pitch.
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


## Keep the normal skinned body for shadows and orbit. At ordinary eye angles
## only show the wrists and matching sleeves needed for an active grip or cast.
func update_eye_view(eyes: Camera3D, reveal: float, using_hands: bool) -> void:
	if reveal == _reveal and using_hands == _using_hands:
		return
	_reveal = reveal
	_using_hands = using_hands
	var sleeves := using_hands and reveal < 1.0
	var mask := eyes.cull_mask & ~(BODY_LAYER | HAND_LAYER | SLEEVE_LAYER)
	if reveal > 0.0:
		mask |= BODY_LAYER | HAND_LAYER
	if sleeves:
		mask |= SLEEVE_LAYER | HAND_LAYER
	eyes.cull_mask = mask
	# Cull the hidden body outright. Only the narrow transition needs blending.
	var fade := 1.0 - reveal if reveal > 0.0 else 0.0
	$Skeleton3D/Hands.transparency = 0.0 if using_hands else fade
	for part in [$Skeleton3D/Torso, $Skeleton3D/Legs, $Skeleton3D/Feet,
			get_equipped(Slot.CHEST), get_equipped(Slot.LEGS), get_equipped(Slot.FEET)]:
		if part and part.visible:
			part.transparency = fade
	if sleeves:
		_prepare_sleeves($Skeleton3D/Torso)
		_prepare_sleeves(get_equipped(Slot.CHEST))


## The bakes share a rest pose and combine sleeves with the chest. Filter the
## arm triangles once per worn mesh, keeping the original skin and materials.
static func _prepare_sleeves(part: MeshInstance3D) -> void:
	if not part or not part.visible or part.has_node("EyeSleeves"):
		return
	var sleeves := MeshInstance3D.new()
	sleeves.name = "EyeSleeves"
	sleeves.layers = SLEEVE_LAYER
	sleeves.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sleeves.skin = part.skin
	sleeves.skeleton = NodePath("../..")
	var mesh := ArrayMesh.new()
	var cutoff := PlayerRig.bone_head("LeftUpperArm").lerp(PlayerRig.bone_head("LeftLowerArm"), 0.5).x
	for i in part.mesh.get_surface_count():
		var arrays := part.mesh.surface_get_arrays(i)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var arms := PackedInt32Array()
		for j in range(0, indices.size(), 3):
			var center := (vertices[indices[j]] + vertices[indices[j + 1]] + vertices[indices[j + 2]]) / 3.0
			if absf(center.x) > cutoff and center.y > 0.88:
				arms.append(indices[j])
				arms.append(indices[j + 1])
				arms.append(indices[j + 2])
		if arms.is_empty():
			continue
		arrays[Mesh.ARRAY_INDEX] = arms
		var flags: int = (part.mesh as ArrayMesh).surface_get_format(i)
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
		mesh.surface_set_material(mesh.get_surface_count() - 1, part.get_active_material(i))
	sleeves.mesh = mesh
	part.add_child(sleeves)
