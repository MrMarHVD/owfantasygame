class_name GarmentChain
extends Resource
## One spring-bone chain of a garment (e.g. a skirt tab or a column of a cape),
## simulated by SpringBoneSimulator3D. Units follow that class.

@export var root_bone: StringName
@export var end_bone: StringName
## Length of the virtual tip beyond end_bone (the hem), metres.
@export var end_length: float = 0.1
## Joint collision radius, metres.
@export var radius: float = 0.02
## How hard each joint returns to its rest pose.
@export var stiffness: float = 1.0
## Fraction of velocity lost per step (0 = floaty, 1 = no inertia).
@export var drag: float = 0.4
@export var gravity: float = 0.0
## Multiplier for wind/motion force on this chain (edges can flap more).
@export var wind_factor: float = 1.0
## GarmentCollider names this chain collides with.
@export var collider_names: PackedStringArray = PackedStringArray()
