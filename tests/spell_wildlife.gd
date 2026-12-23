extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/spell_wildlife.gd
## Verify real movement, clock activation and pack victory after a burn.

var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		failed = true
		push_error(message)


func _run() -> void:
	change_scene_to_file("res://scenes/dev/wolf_pack.tscn")
	await scene_changed
	var player := current_scene.get_node("Player")
	var caster := player.get_node("CharacterSheet") as CharacterSheet
	var wolf := current_scene.get_node("Herd/Wolf1") as HerdAnimal
	var second := current_scene.get_node("Herd/Wolf2") as HerdAnimal
	var fireball := caster.database.get_spell(&"fireball")
	var ice_storm := caster.database.get_spell(&"ice_storm")
	var sheet := wolf.combatant.sheet
	for i in 12:
		await physics_frame
	_check(not sheet.process_ticks, "Unaffected wildlife should stay off the stat clock")
	SpellRules.hit(caster, wolf.combatant, ice_storm)
	var start := wolf.position
	for i in 60:
		await physics_frame
	var travel := ((wolf.position - start) * Vector3(1, 0, 1)).length()
	_check(absf(travel - 0.5 * wolf.CHASE_SPEED) < 0.02, "Ice should halve wolf speed, got %f" % travel)
	for i in 92:
		await physics_frame
	_check(not sheet.process_ticks and not sheet.tags.has_tag(&"chilled"), "Chill should expire")
	player.target_locked = true
	player.opponent = wolf
	sheet.stats.set_base_value(&"hp", 235)
	SpellRules.hit(caster, wolf.combatant, fireball)
	for i in 32:
		await physics_frame
	_check(wolf.state == &"death" and wolf.collision_layer == 0, "Burn should kill and disable collisions")
	_check(player.opponent == second and not player.duel_over, "Lock should move to the remaining wolf")
	second.combatant.sheet.stats.set_base_value(&"hp", 235)
	SpellRules.hit(caster, second.combatant, fireball)
	for i in 32:
		await physics_frame
	_check(second.state == &"death" and player.duel_over, "A final burn should end the encounter")
	print("Wildlife spell checks ", "FAILED" if failed else "passed", ", chilled speed ", travel, " m/s")
	quit(1 if failed else 0)
