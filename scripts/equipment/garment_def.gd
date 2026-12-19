class_name GarmentDef
extends Resource
## A baked, equippable garment for the humanoid PlayerRig skeleton.
##
## Written by tools/clothing/bake_garment.gd (never edited by hand); equipped with
## PlayerAppearance.equip_garment(). Any character using the PlayerRig bone names
## can wear it: extra bones (skirt tabs, cape chains) are added to the wearer's
## skeleton on equip and simulated by GarmentPhysics. See docs/clothing-pipeline.md.

@export var garment_id: StringName
## PlayerAppearance.Slot the garment occupies.
@export var slot: int = 0
## Skinned mesh (bone indices refer to `skin`'s named binds).
@export var mesh: ArrayMesh
## Optional alternate cut sharing the same named binds and cloth chains.
@export var female_mesh: ArrayMesh
@export var skin: Skin
## Body region nodes to hide while worn, in addition to the slot's defaults.
@export var hidden_regions: PackedStringArray = PackedStringArray()
## Layering order (0 underwear, 1 shirt/tunic, 2 armour, 3 cloak...). Chains of a
## garment collide with the layer_colliders of every worn garment with a lower layer.
@export var layer: int = 1

@export_group("Extra bones")
## Bones the garment adds to the skeleton, parents before children.
@export var bone_names: PackedStringArray = PackedStringArray()
@export var bone_parents: PackedStringArray = PackedStringArray()
## Model-space rest transform of each extra bone (+Y along the bone).
@export var bone_rests: Array[Transform3D] = []

@export_group("Physics")
@export var chains: Array[GarmentChain] = []
@export var colliders: Array[GarmentCollider] = []
## Shapes of this garment that garments worn over it must not pass through (e.g.
## spheres on skirt-tab bones, so a cape drapes over the tabs).
@export var layer_colliders: Array[GarmentCollider] = []
## Scales how strongly world wind and the wearer's own motion push the chains.
@export var wind_response: float = 1.0
