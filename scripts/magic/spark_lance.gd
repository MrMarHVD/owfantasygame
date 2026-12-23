class_name SparkLanceSpell
extends RefCounted
## Resolve the whole conductive path on release. The fading arcs are visual
## only, so a moving animal cannot be struck again by the afterimage.

const WORLD := 1 | 2
const CHARACTERS := 4 | 8


static func hand() -> Node3D:
	return SparkLanceFX.hand()


static func launch(player: CharacterBody3D, spell: SpellDef, origin: Vector3, aim_point: Vector3) -> void:
	var space := player.get_world_3d().direct_space_state
	var chest := player.global_position + Vector3.UP * 1.25
	var ray := PhysicsRayQueryParameters3D.create(chest, origin, WORLD)
	ray.hit_from_inside = true
	# If the reaching hand passes through a wall, discharge on our side.
	var solid := space.intersect_ray(ray) if not chest.is_equal_approx(origin) else {}
	var contacts := PackedVector3Array()
	var end := origin
	if solid.is_empty():
		var direction := origin.direction_to(aim_point)
		if direction.is_zero_approx():
			return
		end = origin + direction * spell.cast_range
		ray.from = origin
		ray.to = end
		solid = space.intersect_ray(ray)
		if not solid.is_empty():
			end = solid.position
		if not origin.is_equal_approx(end):
			contacts = _pierce(player, spell, origin, end)
	else:
		origin = chest
		end = solid.position
	var flash := SparkLanceFX.strike(origin, end, contacts, solid.get("normal", Vector3.ZERO))
	player.get_parent().add_child(flash)
	SpellAudio.impact(player.get_parent(), spell.id, contacts[0] if not contacts.is_empty() else end)


static func _pierce(player: CharacterBody3D, spell: SpellDef, origin: Vector3, end: Vector3) -> PackedVector3Array:
	var space := player.get_world_3d().direct_space_state
	var caster: CharacterSheet = player.get_node("CharacterSheet")
	var attacker := player.get_node_or_null("Combatant") as Combatant
	var contacts := PackedVector3Array()
	var seen: Array[RID] = [player.get_rid()]
	var ray := PhysicsRayQueryParameters3D.create(origin, end, CHARACTERS)
	ray.hit_from_inside = true
	# Exclude an entire body each pass, including all its head and limb shapes.
	# Restart at the hand to catch overlapping characters in contact order.
	for i in 64:
		ray.exclude = seen
		var hit := space.intersect_ray(ray)
		if hit.is_empty():
			break
		seen.append(hit.rid)
		var body := hit.collider as CharacterBody3D
		if not body or body.is_in_group("player_allies"):
			continue
		var fighter := body.get_node_or_null("Combatant") as Combatant
		if attacker and fighter and not attacker.can_harm(fighter):
			continue
		if SpellRules.hit(caster, fighter, spell):
			contacts.append(hit.position)
			if attacker and fighter.action != &"death":
				fighter.projectile_hit.emit(player, origin.direction_to(end))
	return contacts
