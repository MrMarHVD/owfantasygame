class_name GarmentChain
extends Resource
## One chain of garment bones (e.g. a skirt tab or a column of a cape).
##
## SPRING chains are simulated by SpringBoneSimulator3D (GarmentPhysics); KINEMATIC chains
## are not simulated: they hang in their rest pose (leaning toward gravity by `gravity`)
## and GarmentDeflector rotates them out of the colliders every frame, so stiff leather is
## pushed aside by the thighs instead of being passed through. Either kind with
## `bone_samples` is also deflected by GarmentDeflector after the spring step, so the cloth
## between the joints stays outside the colliders, not just the joints.

enum Mode { SPRING, KINEMATIC }

@export var mode: Mode = Mode.SPRING
@export var root_bone: StringName
@export var end_bone: StringName
## Length of the virtual tip beyond end_bone (the hem), metres.
@export var end_length: float = 0.1
## Joint collision radius (SPRING) and the clearance GarmentDeflector keeps between the
## bone samples and the colliders, metres.
@export var radius: float = 0.02
## SPRING: how hard each joint returns to its rest pose. KINEMATIC: how fast (1/s) a pushed
## chain falls back to its rest pose.
@export var stiffness: float = 1.0
## Fraction of velocity lost per step (0 = floaty, 1 = no inertia). SPRING only.
@export var drag: float = 0.4
## SPRING: gravity strength. KINEMATIC: share (0..1) of the way from the rest pose (which
## follows the hips) to hanging as it would on an upright wearer.
@export var gravity: float = 0.0
## Multiplier for wind/motion force on this chain (edges can flap more). SPRING only.
@export var wind_factor: float = 1.0
## GarmentCollider names this chain collides with.
@export var collider_names: PackedStringArray = PackedStringArray()
## Per bone of the chain (root first): points in that bone's rest space that must stay
## outside the colliders (e.g. a tab's inner surface at its corners and middle).
@export var bone_samples: Array[PackedVector3Array] = []
## Direction away from the body in the root bone's rest space: GarmentDeflector swings the
## chain's bones this way (about the axis across the garment) to clear the colliders.
@export var outward: Vector3 = Vector3.ZERO
## KINEMATIC: a body bone whose rotation (relative to the chain root's parent) the chain
## partly follows before collisions are resolved, e.g. a front skirt tab following its
## thigh, so it lies on the raised leg instead of being levered out sideways.
@export var follow_bone: StringName
## Share (0..1) of `follow_bone`'s rotation the chain takes on.
@export var follow: float = 0.0
