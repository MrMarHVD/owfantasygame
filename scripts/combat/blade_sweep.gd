class_name BladeSweep
extends RefCounted
## Sweep intermediate sword poses, including the first and last active poses.
## The tip can travel much farther around an arc than along its chord.

const STEP := 0.035
const WORLD := 1 | 2
const CHARACTERS := 4 | 8


## Wide attacks can cross several fighters between physics ticks. Keep
## contacts in sweep order so a successful defence arrests the remaining arc.
static func trace(wielder: CharacterBody3D, previous: PackedVector3Array,
		current: PackedVector3Array, start: float, end: float, include_props := false,
		multiple := false) -> Array[Dictionary]:
	var contacts: Array[Dictionary] = []
	var last_hit: Object
	var space := wielder.get_world_3d().direct_space_state
	var base_delta := current[0] - previous[0]
	var old_blade := previous[1] - previous[0]
	var blade := current[1] - current[0]
	var arc := old_blade.angle_to(blade) * maxf(old_blade.length(), blade.length())
	var steps := maxi(1, ceili((base_delta.length() + arc) * (end - start) / STEP))
	var ray := PhysicsRayQueryParameters3D.new()
	ray.exclude = [wielder.get_rid()]
	ray.hit_from_inside = true
	for i in range(steps + 1):
		var weight := lerpf(start, end, float(i) / steps)
		ray.from = previous[0] + base_delta * weight
		ray.to = ray.from + old_blade.slerp(blade, weight)
		ray.collision_mask = WORLD | CHARACTERS
		var contact := space.intersect_ray(ray)
		if contact.is_empty() or contact.collider == last_hit:
			continue
		if not contact.collider is CharacterBody3D:
			if include_props:
				contacts.append(contact)
			break
		# A hilt can end up beyond a thin wall. Also check the line from
		# the wielder's chest to the contact point.
		ray.collision_mask = WORLD
		ray.from = wielder.global_position + Vector3.UP * 1.25
		ray.to = contact.position
		if space.intersect_ray(ray).is_empty():
			contacts.append(contact)
			if not multiple:
				break
			last_hit = contact.collider
	return contacts
