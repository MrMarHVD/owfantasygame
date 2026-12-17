class_name GarmentCollider
extends Resource
## A body collision shape that garment chains are pushed out of, attached to a
## skeleton bone. height == 0 makes a sphere, otherwise a capsule along the bone's +Y
## (height includes both caps).

@export var collider_name: StringName
@export var bone: StringName
@export var radius: float = 0.08
@export var height: float = 0.0
## Offset from the bone's origin in bone space, metres.
@export var position_offset: Vector3 = Vector3.ZERO
## Rotation in bone space (a capsule's axis is its local +Y).
@export var rotation_offset: Quaternion = Quaternion.IDENTITY
