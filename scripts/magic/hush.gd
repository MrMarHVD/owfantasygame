class_name HushSpell
extends RefCounted
## One pressure front. The first body or solid absorbs it, even when locked on.


static func hand() -> Node3D:
	return HushFX.hand()


static func launch(player: CharacterBody3D, spell: SpellDef, origin: Vector3, aim_point: Vector3) -> void:
	var chest := player.global_position + Vector3.UP * 1.25
	var space := player.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(chest, origin, 1 | 2 | 4 | 8, [player.get_rid()])
	query.hit_from_inside = true
	# A forward hand can reach through a trunk, or past a wolf mid-lunge.
	var hit := space.intersect_ray(query) if not chest.is_equal_approx(origin) else {}
	if hit.is_empty():
		query.from = origin
		query.to = origin + origin.direction_to(aim_point) * spell.cast_range
		if not query.from.is_equal_approx(query.to):
			hit = space.intersect_ray(query)
	else:
		origin = chest
	var point: Vector3 = hit.get("position", query.to)
	var normal: Vector3 = hit.get("normal", Vector3.ZERO)
	HushFX.wave(player.get_parent(), origin, point, normal)
	if hit.is_empty():
		return
	SpellAudio.impact(player.get_parent(), spell.id, point)
	var body := hit.collider as CharacterBody3D
	if not body or body.is_in_group("player_allies"):
		return
	var fighter := body.get_node_or_null("Combatant") as Combatant
	if not fighter or not fighter.sheet or fighter.action == &"death":
		return
	var caster: CharacterSheet = player.get_node("CharacterSheet")
	if SpellRules.hit(caster, fighter, spell) and fighter.sheet.tags.has_tag(&"state.silenced"):
		# This clears buffered sword actions and stops a snap or a lunge.
		# Only spellcasting stays blocked after the short hit reaction.
		fighter.react_to_blast()
		HushFX.seal(fighter)
