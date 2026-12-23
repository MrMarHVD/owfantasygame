extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/hush.gd
## Live Jolt bodies, timed combat actions and a hostile pack.

const SPELL := preload("res://data/spells/hush.tres")
const FIRE := preload("res://data/spells/fireball.tres")
const SILENCE := &"state.silenced"

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_failed = true


func _actor(parent: Node, z: float) -> CharacterBody3D:
	var body := CharacterBody3D.new()
	body.position.z = z
	body.collision_layer = 4 if z == 0.0 else 8
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	shape.position.y = 1.0
	body.add_child(shape)
	var sheet := CharacterSheet.new()
	sheet.name = "CharacterSheet"
	body.add_child(sheet)
	var fighter := Combatant.new()
	fighter.name = "Combatant"
	body.add_child(fighter)
	parent.add_child(body)
	fighter.setup(sheet)
	return body


func _run() -> void:
	_check(HushFX.GLYPH.get_shader_uniform_list().size() >= 4, "Soundwave shader compilation")
	var world := Node3D.new()
	world.position = Vector3(8, 4, -6)
	root.add_child(world)
	var caster := _actor(world, 0.0)
	var victim := _actor(world, 8.0)
	var rear := _actor(world, 18.0)
	var palm := HushSpell.hand()
	caster.add_child(palm)
	var fighter: Combatant = victim.get_node("Combatant")
	var sheet := fighter.sheet
	var hp := sheet.get_stat(&"hp")
	var origin := caster.global_position + Vector3(0, 1.25, 0.55)
	var aim := rear.global_position + Vector3.UP
	await physics_frame
	await physics_frame
	_check(fighter.request_attack(), "Initial attack")
	HushSpell.launch(caster, SPELL, origin, aim)
	_check(fighter.action == &"hit" and not fighter.active_move(), "Interrupt the active blade")
	_check(sheet.get_stat(&"hp") == hp and sheet.tags.has_tag(SILENCE), "Silence without damage")
	_check(not rear.get_node("CharacterSheet").tags.has_tag(SILENCE), "Single target")
	_check(victim.has_node("HushSeal") and world.has_node("HushWave"), "Attached seal and wave")
	_check(not SpellRules.pay(sheet, FIRE) and sheet.get_stat(&"mana") == 100.0, "Blocked spell costs nothing")
	_check(not caster.get_node("CharacterSheet").tags.has_tag(SILENCE), "Caster unaffected")
	for i in 120:
		await physics_frame
	_check(not world.has_node("HushWave"), "Wave expired")
	HushSpell.launch(caster, SPELL, origin, aim)
	_check(sheet.effects.get_active_effects().size() == 1, "Refresh without stacking")
	for i in 233:
		await physics_frame
	_check(sheet.tags.has_tag(SILENCE), "Refreshed duration")
	for i in 12:
		await physics_frame
	_check(not sheet.tags.has_tag(SILENCE) and not victim.has_node("HushSeal"), "Silence and seal expire")
	_check(SpellRules.pay(sheet, FIRE), "Casting restored")
	victim.add_to_group("player_allies")
	HushSpell.launch(caster, SPELL, origin, aim)
	_check(not sheet.tags.has_tag(SILENCE), "Protect allies")
	victim.remove_from_group("player_allies")
	var wall := StaticBody3D.new()
	var part := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2, 3, 0.08)
	part.shape = box
	wall.add_child(part)
	wall.position = Vector3(0, 1, 3)
	world.add_child(wall)
	await physics_frame
	await physics_frame
	HushSpell.launch(caster, SPELL, origin, aim)
	_check(not sheet.tags.has_tag(SILENCE), "Solid cover")
	HushSpell.launch(caster, SPELL, origin + Vector3.BACK * 3, aim)
	_check(not sheet.tags.has_tag(SILENCE), "Hand beyond cover")
	wall.free()
	victim.free()
	await physics_frame
	HushSpell.launch(caster, SPELL, origin, aim)
	_check(not rear.get_node("CharacterSheet").tags.has_tag(SILENCE), "Limited to 16 metres")
	world.free()
	await _wolf()
	print("Hush ", "failed" if _failed else "passed")
	quit(1 if _failed else 0)


func _wolf() -> void:
	change_scene_to_file("res://scenes/dev/wolf_pack.tscn")
	await scene_changed
	var wolf := current_scene.get_node("Herd/Wolf1") as HerdAnimal
	var player := current_scene.get_node("Player") as CharacterBody3D
	for i in 420:
		await physics_frame
		if wolf.state in [&"snap", &"lunge"]:
			var aim := wolf.global_position + Vector3.UP * wolf.strike_height
			HushSpell.launch(player, SPELL, player.global_position + Vector3.UP * 1.35, aim)
			_check(wolf.state == &"hit" and wolf.combatant.sheet.tags.has_tag(SILENCE), "Interrupt hostile bite")
			return
	_check(false, "Wolf never attacked")
