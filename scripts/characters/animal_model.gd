class_name AnimalModel
extends Node3D
## Shared handoff from gait animation to an articulated fall. Leave the rig
## in place so the original coat, fur, wounds and attachments follow it.

var _rig: Skeleton3D
var _bones := {}
var _seed := 0
var _fall: AnimalFall


func begin_fall(velocity: Vector3) -> void:
	_fall = AnimalFall.new(_rig, _seed, global_basis.inverse() * velocity, get_parent() is HerdAnimal)


func strike(point: Vector3, direction: Vector3) -> void:
	if _fall:
		_fall.strike(to_local(point), global_basis.inverse() * direction)


func _collapse(delta: float) -> void:
	if not _fall:
		begin_fall(Vector3.ZERO)
	_fall.advance(delta)
