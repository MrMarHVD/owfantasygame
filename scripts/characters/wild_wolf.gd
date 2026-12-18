extends HerdAnimal
## Non-hostile packs. The first living wolf scouts the territory while
## companions investigate nearby scents and drift back to the scout.

func _rest() -> void:
	state = &"sniff" if _rng.randf() < 0.6 else &"idle"
	_remaining = _rng.randf_range(1.5, 5.0)
	_speed = 0.0


func _pick_destination() -> void:
	for sibling in get_parent().get_children():
		if sibling == self:
			break
		if not sibling.is_in_group("wolves") or sibling.state == &"death":
			continue
		var scout: Vector3 = sibling.global_position
		if global_position.distance_squared_to(scout) > 25.0:
			# Approach on a flank rather than steering into another wolf.
			var flank := Vector3.BACK.rotated(Vector3.UP, _rng.randf() * TAU) * 2.0
			var goal := scout + flank
			if WorldGen.get_slope_degrees(goal.x, goal.z) < 14.0:
				_goal = goal
				_remaining = 9.0
				state = &"walk"
				return
		break
	super._pick_destination()
