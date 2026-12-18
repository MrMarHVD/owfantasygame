extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/mage_tactics.gd
## A stationary knight isolates targeting, hand timing and interruption.

const PARTNER := preload("res://scenes/characters/sparring_partner.tscn")
var _failed := false
var _stage := Node3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, detail: String) -> void:
	if not ok:
		push_error(detail)
		_failed = true


func _fighter(faction: StringName, position: Vector3, mage := false) -> FactionFighter:
	var actor := PARTNER.instantiate() as CharacterBody3D
	actor.set_script(FactionFighter)
	actor.faction = faction
	actor.is_mage = mage
	actor.position = position
	_stage.add_child(actor)
	actor.set_physics_process(mage)
	return actor as FactionFighter


func _wait_for_charge(mage: FactionFighter) -> void:
	for i in 240:
		await physics_frame
		if mage.spells.casting() and mage.spells.cooldown(&"fireball") == 0.0:
			return
	_check(false, "Mage did not begin a visible cast")


func _run() -> void:
	root.add_child(_stage)
	var ground := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60, 1, 60)
	collider.shape = box
	ground.add_child(collider)
	ground.position.y = -0.5
	_stage.add_child(ground)

	var mage := _fighter(&"skeleton", Vector3.UP * 0.04, true)
	var knight := _fighter(&"knight", Vector3(0, 0, 5))
	var hands := mage.spells
	var sheet := mage.combatant.sheet
	var mana := sheet.get_stat(&"mana")
	await _wait_for_charge(mage)
	_check(mage.position.z < -0.1, "Back away from a nearby swordsman")
	_check(mage.has_node("SpellCast"), "Attach spell audio to the caster")
	_check(mana == sheet.get_stat(&"mana"), "Charge is free until release")

	# The knight silences the mage in mid-throw.
	var hush := sheet.database.get_spell(&"hush")
	SpellRules.hit(knight.combatant.sheet, mage.combatant, hush)
	for i in 120:
		await physics_frame
		_check(not hands.casting(), "Silenced casts must stop and stay interrupted")
	_check(sheet.get_stat(&"mana") == mana, "Hush cancelled payment")
	await _wait_for_charge(mage)
	knight.queue_free()
	for i in 30:
		await physics_frame
	_check(not hands.casting() and sheet.get_stat(&"mana") == mana, "Lost target cancels the throw")

	knight = _fighter(&"knight", mage.position + Vector3.BACK * 12.0)
	await _wait_for_charge(mage)
	# Crossing the line of fire after windup must spoil the shot.
	var ally := _fighter(&"skeleton", mage.position.lerp(knight.position, 0.5))
	for i in 30:
		await physics_frame
	_check(sheet.get_stat(&"mana") == mana, "Do not fire through a skeleton")
	ally.queue_free()
	await _wait_for_charge(mage)
	for i in 35:
		await physics_frame
		if hands.cooldown(&"fireball") > 0.0:
			break
	var spell := sheet.database.get_spell(&"fireball")
	_check(hands.cooldown(&"fireball") == spell.cooldown, "Use the Fireball recovery clock")
	_check(absf(mana - sheet.get_stat(&"mana") - spell.costs[&"mana"]) < 0.2, "Pay once at release")
	for i in 48:
		await physics_frame
	_check(knight.combatant.sheet.get_stat(&"hp") < 1000.0, "Hit the exposed knight")
	_stage.queue_free()
	await process_frame
	print("Mage tactics ", "FAILED" if _failed else "passed")
	quit(int(_failed))
