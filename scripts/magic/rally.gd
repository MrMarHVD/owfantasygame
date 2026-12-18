class_name RallySpell
extends RefCounted
## A single Heart pulse. Allies are opt-in so neither passive wildlife nor
## sparring opponents become friendly just by standing close to the player.

static func hand() -> Node3D:
	return RallyFX.hand()


static func launch(player: CharacterBody3D, spell: SpellDef, origin: Vector3, _aim_point: Vector3) -> void:
	var caster := CharacterSheet.find_on(player)
	if not caster or caster.get_stat(&"hp") <= 0.0:
		return
	var power := SpellCaster.get_spell_magnitude(caster, spell)
	if power <= 0.0:
		return
	_inspire(player, caster, caster, spell, power)
	for ally in player.get_tree().get_nodes_in_group("player_allies"):
		if ally == player or not ally is CharacterBody3D or ally.is_queued_for_deletion():
			continue
		if ally.get_world_3d() != player.get_world_3d() or ally.global_position.distance_to(player.global_position) > spell.cast_range:
			continue
		var recipient := CharacterSheet.find_on(ally)
		if not recipient or recipient.get_stat(&"hp") <= 0.0:
			continue
		var chest := Vector3.UP * 1.1
		var ray := PhysicsRayQueryParameters3D.create(player.global_position + chest, ally.global_position + chest, 1 | 2)
		ray.hit_from_inside = true
		if player.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			_inspire(ally, recipient, caster, spell, power)
	RallyFX.pulse(player, spell.cast_range)
	SpellAudio.impact(player.get_parent(), spell.id, origin)


static func _inspire(body: CharacterBody3D, target: CharacterSheet, caster: CharacterSheet,
		spell: SpellDef, power: float) -> void:
	for effect in spell.target_effects:
		if target.effects.apply_effect(effect, caster, power):
			RallyFX.wreath(body, target)
