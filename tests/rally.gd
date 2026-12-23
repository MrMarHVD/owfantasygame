extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/rally.gd

const SPELL := preload("res://data/spells/rally.tres")
var _world := Node3D.new()
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failed = true


func _body(at: Vector3, ally := false) -> CharacterBody3D:
	var body := CharacterBody3D.new()
	body.position = at
	var model := Node3D.new()
	model.name = "Model"
	body.add_child(model)
	var sheet := CharacterSheet.new()
	sheet.name = "CharacterSheet"
	sheet.process_ticks = false
	body.add_child(sheet)
	var fighter := Combatant.new()
	fighter.name = "Combatant"
	fighter.has_blood = false
	body.add_child(fighter)
	_world.add_child(body)
	fighter.setup(sheet)
	sheet.stats.add_to_base_value(&"stamina", -500)
	if ally:
		body.add_to_group("player_allies")
	return body


func _run() -> void:
	_world.position = Vector3(16, 1, -6)
	root.add_child(_world)
	var player := _body(Vector3.ZERO, true)
	var ally := _body(Vector3(8, 0, 0), true)
	var enemy := _body(Vector3(1, 0, 1))
	var distant := _body(Vector3(8, 0.5, 0), true)
	var fallen := _body(Vector3(0, 0, 3), true)
	CharacterSheet.find_on(fallen).stats.add_to_base_value(&"hp", -1000)
	var blocked := _body(Vector3(-4, 0, 0), true)
	var rock := StaticBody3D.new()
	rock.collision_layer = 2
	rock.position = Vector3(-2, 1.1, 0)
	var collision := CollisionShape3D.new()
	collision.shape = BoxShape3D.new()
	rock.add_child(collision)
	_world.add_child(rock)
	var palm := RallySpell.hand()
	player.add_child(palm)
	await physics_frame
	await physics_frame
	_check(palm.get_child_count() == 2 and RallyFX.LAUREL.get_shader_uniform_list().size() >= 3, "Held laurel shader")
	var origin := player.global_position + Vector3.UP
	RallySpell.launch(player, SPELL, origin, Vector3.ZERO)
	for body in [player, ally, enemy, distant, fallen, blocked]:
		var intended: bool = body in [player, ally]
		var sheet := CharacterSheet.find_on(body)
		_check(sheet.tags.has_tag(&"state.rallied") == intended, "Ally filter, reach and line of sight")
		_check(body.has_node("RallyWreath") == intended, "Only affected characters carry the wreath")
		_check(sheet.get_stat(&"stamina") == (680 if intended else 500), "Immediate surge")
		_check(sheet.get_stat(&"stamina_regen") == (300 if intended else (0 if body == fallen else 200)), "Timed regeneration")
	var ring := _world.get_node("RallyPulse") as Node3D
	_check(ring.global_position.is_equal_approx(player.global_position), "Ground seal misplaced")
	player.position.z += 0.8
	var receiver := player.get_node("Combatant") as Combatant
	var attacker := enemy.get_node("Combatant") as Combatant
	receiver.request_attack()
	var previous := receiver.action
	var hp := receiver.sheet.get_stat(&"hp")
	receiver.receive_strike(attacker, Combatant.MOVES[0], Vector3.RIGHT, origin)
	_check(receiver.sheet.get_stat(&"hp") < hp and receiver.action == previous, "Light hit damages without interrupting")
	receiver.receive_strike(attacker, Combatant.HEAVY, Vector3.RIGHT, origin)
	_check(receiver.action == &"hit", "Heavy blow must interrupt")
	receiver.sheet.stats.add_to_base_value(&"hp", -1000)
	var ally_sheet := CharacterSheet.find_on(ally)
	ally_sheet.effects.tick(5.99)
	_check(ally_sheet.tags.has_tag(&"state.rallied"), "Rally ended early")
	ally_sheet.effects.tick(0.02)
	_check(not ally_sheet.tags.has_tag(&"state.rallied") and ally_sheet.get_stat(&"stamina_regen") == 200, "Buff didn't expire")
	for frame in 78:
		await process_frame
	_check(not player.has_node("RallyWreath") and not ally.has_node("RallyWreath"), "Death and expiry cleanup")
	_check(not is_instance_valid(ring), "Ground seal didn't disperse")
	print("Rally ", "failed" if _failed else "passed")
	quit(1 if _failed else 0)
