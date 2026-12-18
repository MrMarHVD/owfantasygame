extends Node3D
## The hand supplies a point in bow space. The string follows that point
## and the limbs flex independently of every other instance of the scene.

# Distances in the absolute Y, Z plane correspond to the Sculta loft.
const SHOULDER := Vector2(0.29, 0.012)
const GROOVE := Vector2(0.747, -0.16)
const LIMB := GROOVE - SHOULDER

var _nock := Vector3.INF


func _ready() -> void:
	if _nock == Vector3.INF:
		set_draw(Vector3(0, 0, GROOVE.y))


func set_draw(nock: Vector3) -> void:
	if _nock == nock:
		return
	_nock = nock
	# Intersect the string-length circle with the arc traced by a tip.
	# A slightly elevated arrow divides the string into unequal halves.
	# Use the centreline for the bend so the two limbs flex together.
	var pull := Vector2(0, minf(nock.z, GROOVE.y)) - SHOULDER
	var cosine := (LIMB.length_squared() + pull.length_squared() + nock.x * nock.x
			- GROOVE.x * GROOVE.x) / (2.0 * LIMB.length() * pull.length())
	var bend := clampf(LIMB.angle() - pull.angle() - acos(clampf(cosine, -1, 1)), 0, 0.5)
	$Stave/limbs.set_instance_shader_parameter(&"bend", bend)
	var tip := SHOULDER + LIMB.rotated(-bend)
	_string($UpperCord, nock, Vector3(0, tip.x, tip.y))
	_string($LowerCord, nock, Vector3(0, -tip.x, tip.y))


func _string(cord: MeshInstance3D, nock: Vector3, tip: Vector3) -> void:
	var span := tip - nock
	var axis := span.normalized()
	var side := axis.cross(Vector3.BACK).normalized()
	cord.transform = Transform3D(Basis(side, span, side.cross(axis)), (nock + tip) * 0.5)
