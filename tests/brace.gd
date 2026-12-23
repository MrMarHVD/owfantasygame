extends SceneTree
## Headless physical strikes on both sides of the ward timing boundary.

var _failed := false
var _damage := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _check(value: bool, message: String) -> void:
	if not value:
		push_error(message)
		_failed = true


func _actor() -> Combatant:
	var player := CharacterBody3D.new()
	var model := Node3D.new()
	model.name = "Model"
	player.add_child(model)
	var sheet := CharacterSheet.new()
	sheet.name = "CharacterSheet"
	sheet.process_ticks = false
	player.add_child(sheet)
	var fighter := Combatant.new()
	fighter.name = "Combatant"
	fighter.has_blood = false
	player.add_child(fighter)
	root.add_child(player)
	fighter.setup(sheet)
	return fighter


func _run() -> void:
	var caster := _actor()
	var body := caster.get_parent() as CharacterBody3D
	var attacker := _actor()
	var sheet := caster.sheet
	var spell := sheet.database.get_spell(&"brace")
	var cut := Combatant.MOVES[0]
	var point := Vector3(0, 1.35, .35)
	var palm := BraceSpell.hand()
	body.add_child(palm)
	_check(not BraceSpell.CRYSTAL.get_shader_uniform_list().is_empty(), "Brace shader failed to compile")
	_check(spell.chakra_id == &"root" and spell.tier_index == 1 and spell.costs[&"mana"] == 12.0, "Brace definition")
	caster.struck.connect(func(_a, _p, _d, _t, amount): _damage = amount)
	for age in [0.0, 0.25, 0.251, 0.89, 0.901]:
		caster.advance(1.0)
		attacker.advance(1.0)
		sheet.stats.refill_resource_pools()
		_damage = 0.0
		BraceSpell.launch(body, spell, point, point)
		_check(sheet.tags.has_tag(&"state.braced"), "Missing ward")
		_check(caster.request_attack(), "Defender attack setup")
		sheet.tick(age)
		caster.receive_strike(attacker, cut, Vector3.BACK, point)
		var expected := 0.0 if age <= 0.25 else (75.0 if age < 0.9 else 250.0)
		_check(is_equal_approx(sheet.get_stat(&"hp"), 1000.0 - expected), "Damage at %s" % age)
		_check(is_equal_approx(_damage, expected), "Strike reports mitigated damage")
		_check((caster.active_move() != null) == (age < .9), "Stagger at %s" % age)
		_check((attacker.action == &"recoil") == (age <= .25), "Recoil at %s" % age)
		_check(not sheet.tags.has_tag(&"state.braced"), "Ward survived hit or expiry")
		if age < .9:
			var chips := root.get_node_or_null("AmberSplinters") as CPUParticles3D
			_check(chips and chips.global_position.distance_to(point) < .001, "No crystal impact at the blade")
			caster.receive_strike(attacker, cut, Vector3.BACK, point)
			_check(caster.action == &"hit" and _damage == 250, "Ward protected a second strike")
		for frame in 52:
			await process_frame
		_check(not body.has_node("AmberWard") and not root.has_node("AmberSplinters"), "Ward effects leaked")
	caster.advance(1.0)
	sheet.stats.refill_resource_pools()
	BraceSpell.launch(body, spell, point, point)
	caster.set_guard(true)
	caster.receive_strike(attacker, cut, Vector3.BACK, point)
	_check(caster.action == &"block" and sheet.tags.has_tag(&"state.braced"), "Successful guard spent ward")
	caster.set_guard(false)
	caster.advance(1.0)
	sheet.tick(1.0)
	sheet.tags.add_tag(&"state.rallied")
	caster.request_attack()
	caster.receive_strike(attacker, cut, Vector3.BACK, point)
	_check(caster.active_move() != null and sheet.get_stat(&"hp") == 750.0, "Rally should protect action only")
	caster.receive_strike(attacker, Combatant.HEAVY, Vector3.BACK, point)
	_check(caster.action == &"hit", "Rally should allow heavy stagger")
	caster.advance(1.0)
	BraceSpell.launch(body, spell, point, point)
	sheet.stats.set_base_value(&"hp", 20)
	sheet.tick(.45)
	caster.receive_strike(attacker, cut, Vector3.BACK, point)
	_check(caster.action == &"death", "Neither Rally nor a late Brace can prevent death")
	for frame in 52:
		await process_frame
	print("Brace, impact and Rally poise ", "failed" if _failed else "passed")
	quit(1 if _failed else 0)
