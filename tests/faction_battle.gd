extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/faction_battle.gd
## Append -- --balance for the longer seeded 1v1, 2v2 and 4v4 sweep.
## Fight to completion with real perception, locomotion, blade sweeps and HP.

const PARTNER := preload("res://scenes/characters/sparring_partner.tscn")
const FIGHTER := preload("res://scripts/characters/faction_fighter.gd")

var _stage := Node3D.new()
var _failed := false
var _hits := 0
var _moves := {}
var _defences := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed = true
		push_error(message)


func _spawn(faction: StringName, fighter_seed: int, x: float, z: float) -> FactionFighter:
	var actor := PARTNER.instantiate() as CharacterBody3D
	actor.set_script(FIGHTER)
	actor.faction = faction
	actor.fighter_seed = fighter_seed
	actor.position = Vector3(x, 0.04, z)
	_stage.add_child(actor)
	actor.model.rotation.y = PI if z > 0.0 else 0.0
	# Armoured fighters have neither of the default cloth simulations.
	actor.model.unequip(PlayerAppearance.Slot.CHEST)
	actor.model.unequip(PlayerAppearance.Slot.CLOAK)
	actor.combatant.armored = true
	actor.combatant.struck.connect(_struck.bind(faction))
	actor.combatant.swing.connect(func(clip: StringName): _moves[clip] = _moves.get(clip, 0) + 1)
	actor.combatant.weapons_clashed.connect(_clashed)
	return actor as FactionFighter


func _clashed(_attacker: Combatant, kind: StringName) -> void:
	if kind in [&"block", &"parry"]:
		_defences += 1


func _struck(source: Combatant, _point: Vector3, _direction: Vector3,
		_kind: StringName, damage: float, faction: StringName) -> void:
	_check(source.get_parent().faction != faction, "Blade struck a friendly")
	_check(source.active_move() != null and damage > 0.0, "Expected damaging blade contact")
	_hits += 1


func _run() -> void:
	root.add_child(_stage)
	var ground := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80, 1, 80)
	collider.shape = box
	ground.add_child(collider)
	ground.position.y = -0.5
	_stage.add_child(ground)

	if "--balance" in OS.get_cmdline_user_args():
		await _balance(1, 96)
		await _balance(2, 48)
		await _balance(4, 12, 500)
	else:
		await _reinforcements()
		await _duels()
	_check(_moves.size() >= 2, "All battles used the same attack")
	_check(_defences > 0, "No blade was blocked or parried")
	print("Faction battles ", "FAILED" if _failed else "passed", ". Defences ", _defences, ", swings ", _moves)
	quit(1 if _failed else 0)


## A tuning aid. A particular winner is never required for a test to pass.
func _balance(side_size: int, count: int, first_seed := 0) -> void:
	var wins := {}
	var duration := 0.0
	var distances := [1.5, 2.4, 4.2, 7.5, 11.0, 16.0]
	for i in range(first_seed, first_seed + count):
		var first := &"knight" if i % 2 == 0 else &"skeleton"
		var second := &"skeleton" if i % 2 == 0 else &"knight"
		var offset: float = distances[(i >> 1) % distances.size()] * 0.5
		var fighters: Array[FactionFighter] = []
		for j in side_size:
			var x := (j - (side_size - 1) * 0.5) * 2.5
			var number := i * 100 + 240 + j * 2
			fighters.append(_spawn(first, number, x, -offset))
			fighters.append(_spawn(second, number + 1, x, offset))
		var result := await _resolve(fighters)
		wins[result.winner] = wins.get(result.winner, 0) + 1
		duration += result.seconds
	print(side_size, " per side, ", count, " battles. Wins ", wins, ", mean seconds ", duration / count)


func _duels() -> void:
	# Reverse the order of spawning and vary the starting distance.
	for i in 2:
		var first := &"knight" if i == 0 else &"skeleton"
		var second := &"skeleton" if i == 0 else &"knight"
		var offset := 0.75 + 3.0 * i
		var a := _spawn(first, 101 + i, 0, -offset)
		var b := _spawn(second, 201 + i, 0, offset)
		if i == 1:
			# The two spawn commands may face both fighters in the same direction.
			b.model.rotation.y = a.model.rotation.y
		await _resolve([a, b])


func _reinforcements() -> void:
	var a := _spawn(&"knight", 50, -0.6, -3.0)
	var b := _spawn(&"knight", 51, 0.6, -3.0)
	for i in 90:
		await physics_frame
	_check(not a.target and not b.target and _moves.is_empty(), "Allies must stay at peace")

	# Simulate an enemy being unloaded while both knights are pursuing it.
	var scout := _spawn(&"skeleton", 52, 0, 6.0)
	for i in 25:
		await physics_frame
	_check(a.target == scout and b.target == scout, "Both allies should notice the scout")
	scout.queue_free()
	for i in 30:
		await physics_frame
	_check(a.target == null and b.target == null, "Release the unloaded target")

	var c := _spawn(&"skeleton", 53, -1.2, 3.0)
	var d := _spawn(&"skeleton", 54, 1.2, 3.0)
	await _resolve([a, b, c, d])


func _resolve(fighters: Array[FactionFighter]) -> Dictionary:
	_hits = 0
	var living := {}
	var ticks := 0
	while ticks < Engine.physics_ticks_per_second * 45:
		await physics_frame
		ticks += 1
		living.clear()
		for actor in fighters:
			if actor.combatant.action != &"death":
				living[actor.faction] = true
		if living.size() < 2:
			break
	var seconds := float(ticks) / Engine.physics_ticks_per_second
	if not "--balance" in OS.get_cmdline_user_args():
		print(fighters.size(), " fighters, ", _hits, " hits, ", seconds, " s, survivors ", living.keys())
	_check(_hits > 0 and living.size() == 1, "Opposing factions failed to finish the fight")
	for i in 20:
		await physics_frame
	for actor in fighters:
		if actor.combatant.action == &"death":
			_check(actor.combatant.sheet.get_stat(&"hp") <= 0.0, "Fighter fell with HP remaining")
			_check(actor.get_node("CollisionShape3D").disabled, "Corpse still blocks combatants")
		else:
			_check(actor.target == null, "Survivor still targeting a corpse")
		actor.free()
	return {"winner": living.keys()[0] if living.size() == 1 else &"unresolved", "seconds": seconds}
