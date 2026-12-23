extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/aptyne_summon.gd
## A sunken arena exercises real physics floor checks independent of the terrain.

var _stage := Node3D.new()
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, detail: String) -> void:
	if not ok:
		_failed = true
		push_error(detail)


func _box(size: Vector3, point: Vector3, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.shape = box
	body.add_child(collider)
	body.position = point
	_stage.add_child(body)
	return body


func _idle_summon() -> void:
	var caster := AptyneCaster.new()
	_stage.add_child(caster)
	caster._summon._rng.seed = 9
	for i in 22 * Engine.physics_ticks_per_second:
		await physics_frame
		if not caster._summon._allies.is_empty():
			_check(i >= 20 * Engine.physics_ticks_per_second, "Idle caster respects missed roll")
			break
	_check(caster.target == null and caster._summon._allies.size() == 1, "Summon without an enemy")
	caster.queue_free()
	await process_frame


func _run() -> void:
	root.add_child(_stage)
	_stage.position.y = -17.5
	_box(Vector3(60, 1, 60), Vector3.DOWN * 0.5, 1)
	await _idle_summon()
	var caster := AptyneCaster.new()
	caster.appearance_seed = 1143
	caster.position.y = 0.05
	_stage.add_child(caster)
	caster._summon._rng.seed = 9  # Miss at 10 seconds, succeed at 20.
	var foe := FighterSpawner.PARTNER.instantiate() as CharacterBody3D
	foe.set_script(FactionFighter)
	foe.faction = &"knight"
	foe.position.z = 40.0
	_stage.add_child(foe)
	foe.set_physics_process(false)
	foe.combatant.sheet.stats.set_base_value(&"max_hp", 20000.0)
	foe.combatant.sheet.stats.set_base_value(&"hp", 20000.0)

	var spell := AptyneSummon.SPELL
	_check(AptyneSummonFX.SHADER.get_shader_uniform_list().size() >= 3, "Seal shader compiles")
	var sheet := caster.combatant.sheet
	_check(not SpellRules.pay(sheet, spell), "A normal spell slot must not grant summoning")
	var saw_seal := false
	var cost := 0.0
	var ally: FactionFighter
	for i in 25 * Engine.physics_ticks_per_second:
		if i == 15 * Engine.physics_ticks_per_second:
			# Enter combat halfway through the successful interval.
			foe.position.z = 10.0
		if i == 18 * Engine.physics_ticks_per_second:
			_check(caster.target == foe, "Acquire target before the second roll")
		var mana := sheet.get_stat(&"mana")
		await physics_frame
		if caster.cast_spell == spell.id:
			_check(i >= 20 * Engine.physics_ticks_per_second, "No opening summon or summon on a missed roll")
			if caster.cast_charge > 0.2:
				saw_seal = is_instance_valid(caster._summon._seal)
		ally = get_first_node_in_group(&"oreum_summons") as FactionFighter
		if ally:
			cost = mana - sheet.get_stat(&"mana")
			break
	_check(saw_seal and ally != null, "Entering combat preserves the summon timer and windup")
	if ally:
		_check(absf(cost - spell.costs[&"mana"]) < 1.0, "Pay once at release")
		_check(caster._cooldowns.get(spell.id, 0.0) == 0.0, "No additional summon cooldown")
		_check(ally.position.y < 0.1 and ally.position.y > 0.0, "Place on cave floor")
		_check(ally.model.position.y < -1.5 and not ally.is_physics_processing(), "Rise from below the seal")
		for i in 75:
			await physics_frame
		_check(ally.target == foe and ally.is_physics_processing(), "Fight for the caster")
		_check(absf(ally.model.position.y) < 0.1, "Finish rise at the floor")
	sheet.stats.set_base_value(&"hp", 0.0)
	await physics_frame
	await physics_frame
	_check(ally and ally.combatant.action == &"death", "Death of caster collapses summon")
	for i in 110:
		await physics_frame
	_check(not is_instance_valid(ally), "Free reinforcements with caster")

	caster = AptyneCaster.new()
	_stage.add_child(caster)
	caster.set_physics_process(false)
	sheet = caster.combatant.sheet
	var summon := caster._summon
	var forward := Vector3.BACK
	var roof := _box(Vector3(9, 0.4, 9), Vector3.UP * 1.83, 2)
	await physics_frame
	await physics_frame
	_check(not summon.begin(caster, forward, 1.0), "Reject low ceilings")
	roof.free()
	await physics_frame
	_check(summon.begin(caster, forward, 1.0), "Open floor")
	var seal := summon._seal
	summon.cancel()
	await process_frame
	_check(not is_instance_valid(seal), "Interrupt removes the seal")
	_check(summon.begin(caster, forward, 1.0), "Reserve free spot again")
	var prop := _box(Vector3.ONE, _stage.to_local(summon._point) + Vector3.UP * 0.5, 2)
	await physics_frame
	await physics_frame
	var rng := RandomNumberGenerator.new()
	rng.seed = 872
	_check(not summon.release(caster, foe, rng), "Recheck occupied seal")
	_check(sheet.get_stat(&"mana") == AptyneCaster.MANA, "No charge on fizzle")
	summon.cancel()
	prop.free()
	var seen := {}
	for i in 32:
		await physics_frame
		if not summon.begin(caster, forward, 1.0):
			_check(false, "Open seal")
			break
		sheet.stats.set_base_value(&"mana", 900.0)
		if not summon.release(caster, foe, rng):
			_check(false, "Raise on clear ground")
			break
		ally = summon._allies.back()
		_check(ally.faction == &"skeleton" and ally.model.get_meta("skeletal", false), "Oreum skeleton appearance")
		seen[&"mage" if ally.is_mage else ally.weapon_kind] = true
		if i % 2 == 1:
			_check(not summon.begin(caster, forward, 1.0), "No third active summon")
			ally.combatant.sheet.stats.set_base_value(&"hp", 0.0)
			_check(ally.combatant.action == &"death" and summon.begin(caster, forward, 1.0),
				"A dead summon frees its slot while the body remains")
			summon.cancel()
			for actor in get_nodes_in_group(&"oreum_summons"):
				actor.free()
			if seen.size() == AptyneSummon.KITS.size():
				break
	_check(seen.size() == 5, "All five configurations available")
	_stage.free()
	await process_frame
	print("Aptyne summons ", seen.keys(), " failed" if _failed else " passed")
	quit(int(_failed))
