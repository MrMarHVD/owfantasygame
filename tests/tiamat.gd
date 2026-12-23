extends SceneTree
## Exercise actual AI, shared spell/weapon defences and air passes.
## godot --headless --path . --fixed-fps 60 -s res://tests/tiamat.gd

class Explorer extends CharacterBody3D:
	var creative_mode := false
	var combatant := Combatant.new()

var _stage := Node3D.new()
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failed = true


func _victim(at: Vector3, faction: StringName) -> Explorer:
	var actor := Explorer.new()
	actor.position = at
	actor.collision_layer = 4 if faction == &"" else 8
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	shape.position.y = 1
	actor.add_child(shape)
	var model := Node3D.new()
	model.name = "Model"
	actor.add_child(model)
	var sheet := CharacterSheet.new()
	actor.add_child(sheet)
	actor.combatant.faction = faction
	actor.combatant.name = "Combatant"
	actor.add_child(actor.combatant)
	_stage.add_child(actor)
	actor.combatant.setup(sheet)
	sheet.stats.set_base_value(&"max_hp", 20000.0)
	sheet.stats.set_base_value(&"hp", 20000.0)
	if faction == &"":
		actor.add_to_group("player")
	return actor


func _run() -> void:
	root.add_child(_stage)
	var ground := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	floor_shape.shape = BoxShape3D.new()
	floor_shape.shape.size = Vector3(400, 1, 400)
	floor_shape.position.y = -0.5
	ground.add_child(floor_shape)
	_stage.add_child(ground)
	var queen := Tiamat.new()
	_stage.add_child(queen)
	var player := _victim(Vector3(0, 0, 27), &"")
	var guard := queen.combatant as TiamatGuard
	var attacker := player.combatant
	_check(guard.sheet.get_stat(&"hp") == 6150, "Sheet hit points")
	_check(not guard.can_harm(guard) and guard.can_harm(attacker), "Exclude only self and observers")
	var point := queen.to_global(RedDragon.CHEST)
	guard.receive_arrow(attacker, point, Vector3.FORWARD, 260)
	guard.receive_strike(attacker, Combatant.HEAVY, player.position, point)
	_check(not SpellRules.hit(attacker.sheet, guard, preload("res://data/spells/fireball.tres")), "Fire immunity")
	_check(not SpellRules.hit(attacker.sheet, guard, preload("res://data/spells/hush.tres")), "Low spell immunity")
	_check(guard.resistances == 5 and guard.sheet.get_stat(&"hp") == 6150, "Innate immunities are free")
	attacker.sheet.apply_effect(preload("res://data/effects/rally.tres"))
	guard.receive_arrow(attacker, point, Vector3.FORWARD, 260)
	guard.receive_strike(attacker, Combatant.HEAVY, player.position, point)
	var wounded := guard.sheet.get_stat(&"hp")
	_check(is_equal_approx(wounded, 5890 - Combatant.HEAVY.damage), "Rally lets steel and arrows penetrate")
	await create_timer(.35).timeout
	_check(queen.target == player and queen.attack == &"presence", "Threaten a living player")
	var heads := {}
	for frame in 18 * 60:
		await physics_frame
		if queen.attack == &"breath":
			heads[queen.active_head] = true
		if frame == 360:
			_check(is_equal_approx(guard.sheet.get_stat(&"hp"), wounded + 300), "Regeneration once per round")
		_check(queen.legendary_actions >= 0 and queen.legendary_actions <= 5, "Legendary budget")
	_check(heads.size() == 5 and attacker.sheet.get_stat(&"hp") < 17500.0, "Five alternating ranged attacks")
	_check(not attacker.sheet.tags.has_tag(&"weapon.magical"), "Rally expires")
	player.free()
	var knight := _victim(Vector3(0, 0, 3), &"knight")
	var moves := {}
	for frame in 6 * 60:
		await physics_frame
		moves[queen.attack] = true
	_check(queen.target == knight and moves.has_all(Tiamat.COMBO), "Retarget and perform full multiattack")
	_check(knight.combatant.sheet.get_stat(&"hp") < 20000, "Contact with the knight")
	knight.free()
	queen.free()

	var rival := _victim(Vector3(0, 0, 38), &"skeleton")
	queen = Tiamat.new()
	queen.start_airborne = true
	queen.position.y = 34
	_stage.add_child(queen)
	await create_timer(9.5).timeout
	_check(queen.state == &"flight" and queen.target == rival, "Acquire enemy in flight")
	_check(rival.combatant.sheet.get_stat(&"hp") < 20000, "Strike during the dive")
	queen.combatant.sheet.stats.set_base_value(&"hp", 0.0)
	await create_timer(.15).timeout
	_check(queen.attack == &"death" and queen.collision_layer == 0 and queen.fire_strength == 0, "Death interrupts attacks")
	await create_timer(5.0).timeout
	_check(not is_instance_valid(queen), "Discorporation releases the body")
	_stage.free()
	await process_frame
	print("Tiamat encounter ", "failed" if _failed else "passed")
	quit(int(_failed))
