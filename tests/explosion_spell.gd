extends "res://tests/spell_delivery.gd"
## godot --headless --path . --fixed-fps 60 -s res://tests/explosion_spell.gd

const EXPLOSION := preload("res://data/spells/explosion.tres")


func _pressure() -> void:
	_setup()
	_player.get_node("Combatant").faction = &"knight"
	var direct := _body(Vector3(0, 0, 7))
	var near := _body(Vector3(1.9, 0, 7))
	var covered := _body(Vector3(-1.9, 0, 7))
	var far := _body(Vector3(3.5, 0, 7))
	var ally := _body(Vector3(.9, 0, 5.9))
	for enemy in [direct, near, covered, far]:
		enemy.get_node("Combatant").faction = &"skeleton"
	ally.get_node("Combatant").faction = &"knight"
	_solid(Vector3(-1, 1, 7), Vector3(.12, 3, 3))
	await _frames(2)
	_cast(EXPLOSION, Vector3(0, 1.25, 7))
	await _frames(8)
	_expect_hp(direct, 1000, "Projectile must travel")
	var ball := _delivery()
	_check(ball and ball.threatens(direct) and ball.has_node("Concussion"), "Readable incoming charge")
	await _frames(34)
	_check(not _delivery(), "Projectile consumed on contact")
	_check(get_node_count_in_group(BurningGround.GROUP) == 0, "Pressure should not ignite the floor")
	_expect_hp(direct, 640, "Full direct damage once")
	_check(direct.get_node("Combatant").action == &"hit", "Blast interrupts")
	var near_hp: float = near.get_node("CharacterSheet").get_stat(&"hp")
	_check(near_hp > 640 and near_hp < 1000, "Damage decreases towards the rim")
	_check(direct.position.z > 9 and near.position.x > 2, "Radial push away from impact")
	_expect_hp(covered, 1000, "Cover at impact")
	_expect_hp(ally, 1000, "Allied combatant")
	_expect_hp(far, 1000, "Beyond radius")
	await _frames(120)
	_expect_hp(direct, 640, "No lingering burn")


func _miss() -> void:
	_setup()
	var distant := _body(Vector3(0, 0, 40))
	await _frames(2)
	_cast(EXPLOSION, Vector3(0, 1.25, 40))
	await _frames(105)
	_check(not _delivery(), "A miss expires at max range")
	_expect_hp(distant, 1000, "A miss cannot detonate near an out-of-range target")


func _duel() -> void:
	change_scene_to_file("res://scenes/dev/longsword_duel.tscn")
	await scene_changed
	_player = current_scene.get_node("Player")
	var partner := current_scene.get_node("Partner") as CharacterBody3D
	partner.set_physics_process(false)
	var sheet: CharacterSheet = _player.combatant.sheet
	await _frames(12)
	_check(_player.equip_spell(&"explosion", true), "Learned and equippable")
	Input.action_press("lock_target")
	await _frames(2)
	Input.action_release("lock_target")
	_player.spells.press(true)
	await _frames(8)
	_check(_player.spells.casting(), "Winding up")
	_check(_player.spells.threatens(partner), "A ward can see the cast during windup")
	_player.combatant.react_to_blast()
	await _frames(40)
	_check(sheet.get_stat(&"mana") == 100 and _player.spells.cooldown(&"explosion") == 0,
			"Interrupted before release costs nothing")
	_expect_hp(partner, 1000, "Interrupted cast")
	_player.spells.press(true)
	await _frames(48)
	_check(sheet.get_stat(&"mana") >= 68 and sheet.get_stat(&"mana") < 72
			and _player.spells.cooldown(&"explosion") > 0, "Pay once and start cooldown")
	_expect_hp(partner, 640, "Released cast")


func _run() -> void:
	await _pressure()
	await _miss()
	_world.free()
	await _duel()
	print("Explosion spell ", "FAILED" if _failed else "passed")
	quit(1 if _failed else 0)
