extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/ocopton_combat.gd
## Exercise the live decision loop, including concentration through a retarget.

const PARTNER := preload("res://scenes/characters/sparring_partner.tscn")
var _stage := Node3D.new()
var _failed := false
var _casts: Array[StringName] = []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		_failed = true
		push_error(reason)


func _fighter(at: Vector3, faction := &"knight") -> FactionFighter:
	var body := PARTNER.instantiate() as CharacterBody3D
	body.set_script(FactionFighter)
	body.faction = faction
	body.position = at
	_stage.add_child(body)
	body.set_physics_process(false)
	body.combatant.sheet.stats.set_base_value(&"max_hp", 5000)
	body.combatant.sheet.stats.set_base_value(&"hp", 5000)
	return body


func _run() -> void:
	root.add_child(_stage)
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(80, 1, 80)
	shape.position.y = -.5
	ground.add_child(shape)
	_stage.add_child(ground)
	var boss := Ocopton.new()
	boss.appearance_seed = 52
	boss.position.y = .03
	boss.ability_started.connect(func(id): _casts.append(id))
	_stage.add_child(boss)
	var primary := _fighter(Vector3(0, 0, 11))
	var other := _fighter(Vector3(2, 0, 12))
	var ally := _fighter(Vector3(-2, 0, 11), &"skeleton")
	for i in 180:
		await physics_frame
		if boss._chain and boss._chain._links.size() == 1:
			break
	_check(boss.target == primary and boss._chain and boss._wither, "Acquire and channel both spells")
	_check(boss._left_spell == Ocopton.WITHER and boss.cast_spell == Ocopton.CHAIN
			and boss._left_charge == 1.0 and boss.cast_charge == 1.0, "Both hands committed")
	_check(other.position.y > 1.0 and OcoptonHold.held(other) and not OcoptonHold.held(ally),
			"Suspend both opponents and exempt allies")
	var field := boss._wither
	primary.queue_free()
	for i in 20:
		await physics_frame
	_check(not boss._chain and field and boss._wither == field and OcoptonHold.held(other),
			"Losing the primary breaks only the right-hand channel")
	boss.combatant.sheet.tags.add_tag(&"state.silenced")
	for i in 3:
		await physics_frame
	_check(not boss._wither and not OcoptonHold.held(other), "Silence releases the captive")
	boss.combatant.sheet.tags.remove_tag(&"state.silenced")
	other.position.y = 0
	for i in 460:
		await physics_frame
		if boss._summon._allies.size() == 4:
			break
	var allies := boss._summon._allies.duplicate()
	_check(allies.size() == 4 and _casts.has(AptyneSummon.SPELL.id), "Raise four skeletons during combat")
	other.position = boss.position + boss.global_basis.z * 4
	for i in 100:
		await physics_frame
		if _casts.has(&"cleave"):
			break
	_check(_casts.has(&"cleave"), "Use a tentacle strike against a close opponent")
	boss.combatant.sheet.stats.set_base_value(&"hp", 0)
	for i in 3:
		await physics_frame
	for skeleton in allies:
		_check(skeleton.combatant.action == &"death", "Death dismisses the whole guard")
	_check(not boss._tentacles.active and not boss._ward.active, "No active defenses after death")
	print("Ocopton combat ", "FAILED" if _failed else "passed", " ", _casts)
	_stage.queue_free()
	await process_frame
	await process_frame
	quit(int(_failed))
