extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/mend.gd

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failed = true


func _run() -> void:
	var body := CharacterBody3D.new()
	body.position = Vector3(17, 3, -21)
	body.rotation.y = 1.7
	var sheet := CharacterSheet.new()
	body.add_child(sheet)
	root.add_child(body)
	var spell := sheet.database.get_spell(&"mend")
	_check(spell.chakra_id == &"sacral" and spell.tier_index == 1, "Mend belongs in Sacral I")
	_check(spell.costs[&"mana"] == 22 and is_equal_approx(spell.cast_time, 1.35), "Mend channel cost and time")
	_check(spell.targeting == SpellDef.Targeting.SELF and spell.cast_range == 0, "Mend targets the caster")
	_check(not MendSpell.SILK.get_shader_uniform_list().is_empty(), "Silk shader must compile")
	var palm := MendSpell.hand() as MendSpell
	body.add_child(palm)
	palm.position = Vector3(0.17, 1.21, 0.43)
	palm.scale = Vector3.ONE * 2
	sheet.stats.set_base_value(&"hp", 125)
	await process_frame
	_check(sheet.get_stat(&"hp") == 125, "Hand glow cannot heal on its own")
	var mana := sheet.get_stat(&"mana")
	MendSpell.launch(body, spell, palm.global_position, Vector3.ZERO)
	_check(sheet.get_stat(&"hp") == 425, "Restore 300 HP on release")
	_check(sheet.get_stat(&"mana") == mana, "Release must not bill the caster twice")
	var release := body.get_node("Mending") as MendSpell
	_check(release._origin.is_equal_approx(palm.position), "Thread starts at the correct hand")
	_check(release._silk != palm._silk, "Separate grasp and release shader parameters")
	_check(release.get_node("Silk").multimesh.instance_count == 4, "Missing silk strands")
	_check(not release._light.shadow_enabled and release._light.light_energy > 0, "Warm local light")
	paused = true
	var age := release._age
	for i in 5:
		await process_frame
	_check(release._age == age, "Menu pause must freeze healing animation")
	paused = false
	await create_timer(1.55).timeout
	_check(not is_instance_valid(release) and is_instance_valid(palm), "Release must expire independently")
	_check(sheet.get_stat(&"hp") == 425, "No repeated heal")
	sheet.stats.set_base_value(&"sacral_spell_power", 1.5)
	MendSpell.launch(body, spell, palm.global_position, Vector3.ZERO)
	_check(sheet.get_stat(&"hp") == 875, "Sacral power scales the heal")
	await create_timer(1.55).timeout
	MendSpell.launch(body, spell, palm.global_position, Vector3.ZERO)
	_check(sheet.stats.get_fraction(&"hp") == 1.0, "Heal cannot exceed maximum HP")
	sheet.stats.set_base_value(&"hp", 0)
	for i in 3:
		await process_frame
	MendSpell.launch(body, spell, palm.global_position, Vector3.ZERO)
	_check(sheet.get_stat(&"hp") == 0 and not body.has_node("Mending"), "No revive or lingering burst on death")
	print("Mend ", "FAILED" if _failed else "passed")
	quit(1 if _failed else 0)
