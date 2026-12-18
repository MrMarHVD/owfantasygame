extends SceneTree
## godot --headless -s res://tests/weapon_rules.gd

var _bodies: Array[CharacterBody3D] = []
var _failed := false


func _initialize() -> void:
	for kind in [&"battleaxe", &"shortsword"]:
		_check_chain(kind)
		for rate in [30, 60, 120]:
			_check_travel(kind, rate)
	_check_shield()
	_check_axe()
	_check_arrows()
	_check_blood()
	for body in _bodies:
		body.free()
	if not _failed:
		print("Melee profiles, counters, guard pressure and arrow defence passed")
	quit(int(_failed))


func _check(condition: bool, reason: String) -> void:
	if not condition:
		push_error(reason)
		_failed = true


func _fighter(kind: StringName) -> Combatant:
	var body := CharacterBody3D.new()
	_bodies.append(body)
	var model := Node3D.new()
	model.name = "Model"
	body.add_child(model)
	var sheet := CharacterSheet.new()
	body.add_child(sheet)
	sheet.initialize()
	var fighter := Combatant.new()
	body.add_child(fighter)
	fighter.weapon_kind = kind
	fighter.setup(sheet)
	return fighter


func _check_chain(kind: StringName) -> void:
	var fighter := _fighter(kind)
	_check(fighter.request_attack(&"light"), "Light opener")
	var stamina := fighter.sheet.get_stat(&"stamina")
	for clip: StringName in [&"cut_right", &"thrust", &"spin"]:
		var move := fighter.active_move()
		fighter.advance(move.wind_up)
		if clip == &"spin" and kind == &"battleaxe":
			# Three axe swings leave too little stamina for a fourth sweeping attack.
			_check(not fighter.request_attack(&"heavy"), "Cannot overdraw stamina")
			_check(fighter.request_attack(&"light"), "A lighter continuation still fits")
			clip = &"cut_left"
		else:
			_check(fighter.request_attack(&"heavy" if clip == &"spin" else &"light"), "Buffer " + clip)
		_check(fighter.sheet.get_stat(&"stamina") == stamina, "Buffer spent stamina")
		fighter.advance(move.active + move.recovery)
		var expected := Combatant.weapon_move(kind, clip)
		stamina -= expected.stamina_cost
		_check(fighter.active_move() == expected and fighter.elapsed == Combatant.LINK, "Link " + clip)
		_check(fighter.sheet.get_stat(&"stamina") == stamina, "Cost " + clip)


func _check_travel(kind: StringName, rate: int) -> void:
	for clip: StringName in [&"light", &"thrust", &"running_cut", &"heavy", &"plunge", &"spin"]:
		var fighter := _fighter(kind)
		if clip == &"spin":
			fighter.request_dodge(Vector3.LEFT)
			fighter.advance(0.3)
			fighter.request_attack(&"heavy")
			fighter.advance(0.15)
		else:
			fighter.request_attack(clip)
		var move := fighter.active_move()
		if clip == &"plunge":
			fighter.advance(0.5, false)
			_check(fighter.elapsed == Combatant.PLUNGE_HOLD, "Airborne plunge fired early")
		var distance := 0.0
		var delta := 1.0 / rate
		for tick in 2 * rate:
			fighter.advance(delta)
			distance += fighter.movement_velocity(Vector3.BACK).z * delta
		_check(is_equal_approx(distance, move.lunge), "%s %s travel at %d Hz" % [kind, clip, rate])
		_check(fighter.action == &"ready", "Recovery " + clip)


func _check_shield() -> void:
	var attacker := _fighter(&"longsword")
	var flank := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(70.0))
	for kind in [&"longsword", &"shortsword"]:
		var defender := _fighter(kind)
		defender.set_guard(true)
		defender.receive_strike(attacker, Combatant.MOVES[0], flank, Vector3.ZERO)
		if kind == &"longsword":
			_check(defender.action == &"hit", "Blade guard too wide")
			continue
		_check(defender.action == &"block" and defender.sheet.get_stat(&"stamina") == 870, "Shield")
		_check(defender.request_attack(&"light"), "Buffer a counter at shield contact")
		defender.advance(0.1)
		_check(defender.follow_up() == &"thrust", "Transition begins behind the shield")
		defender.advance(Combatant.DURATION[&"block"] - 0.1)
		_check(defender.elapsed == Combatant.LINK, "Counter linked from block")
		_check(defender.action == &"thrust" and attacker.action == &"deflected", "Shield counter")


func _check_axe() -> void:
	var shield := _fighter(&"shortsword")
	var heavy := Combatant.weapon_move(&"battleaxe", &"heavy")
	_check(shield.guard_cost(heavy) == 720.0, "Shield absorption must be capped")
	shield.set_guard(true)
	shield.receive_strike(_fighter(&"battleaxe"), heavy, Vector3.BACK, Vector3.ZERO)
	_check(shield.action == &"deflected" and not shield.request_attack(&"light"), "Shield forced aside")
	_check(shield.sheet.get_stat(&"hp") == 1000, "Shield absorbed first axe blow")
	shield.advance(Combatant.DURATION[&"deflected"])
	shield.receive_strike(_fighter(&"battleaxe"), heavy, Vector3.BACK, Vector3.ZERO)
	_check(shield.action == &"guard_break" and shield.sheet.get_stat(&"hp") == 440, "Exhausted shield")
	var move := Combatant.weapon_move(&"battleaxe", &"cut_left")
	var haft := move.haft_blow()
	_check(haft.damage_type == &"blunt" and haft.damage < move.damage, "Haft impact")
	_check(move.damage_type == &"slashing" and move.haft_blow() == haft, "Edge resource changed")
	for timing: float in [0.1, 0.3]:
		var light := _fighter(&"battleaxe")
		light.request_attack()
		light.advance(timing)
		light.receive_strike(_fighter(&"shortsword"), Combatant.MOVES[0], Vector3.BACK, Vector3.ZERO)
		_check((light.action == &"cut_left") == (timing == 0.3), "Interrupt before commitment")
	var axe := _fighter(&"battleaxe")
	var defender := _fighter(&"longsword")
	defender.sheet.stats.set_base_value(&"stamina", Combatant.HEAVY.block_cost)
	defender.set_guard(true)
	axe.request_attack(&"heavy")
	axe.advance(axe.active_move().wind_up)
	defender.receive_strike(axe, axe.active_move(), Vector3.BACK, Vector3.ZERO)
	_check(defender.action == &"guard_break" and defender.sheet.get_stat(&"stamina") == 0, "Guard break")
	axe.receive_strike(defender, Combatant.MOVES[0], Vector3.BACK, Vector3.ZERO)
	_check(axe.action == &"heavy" and axe.sheet.get_stat(&"hp") == 750, "Committed trade")
	axe.receive_strike(defender, Combatant.HEAVY, Vector3.BACK, Vector3.ZERO)
	_check(axe.action == &"hit", "Heavy interruption")


func _check_arrows() -> void:
	var bow := _fighter(&"bow")
	bow.set_guard(true)
	_check(bow.action == &"ready" and not bow.request_parry() and not bow.request_attack(), "Bow melee")
	_check(bow.spend_draw(0.5) and bow.sheet.get_stat(&"stamina") == 940, "Draw stamina")
	var guard := _fighter(&"shortsword")
	guard.set_guard(true)
	_check(guard.receive_arrow(bow, Vector3.ZERO, Vector3.FORWARD, 280), "Lodge in shield")
	_check(guard.action == &"block" and guard.sheet.get_stat(&"stamina") == 920, "Shield impact")
	_check(guard.receive_arrow(bow, Vector3.ZERO, Vector3.BACK, 280), "Lodge in back")
	_check(guard.action == &"hit" and guard.sheet.get_stat(&"hp") == 720, "Rear vulnerability")
	var target := _fighter(&"battleaxe")
	target.request_dodge(Vector3.LEFT)
	target.advance(0.1)
	_check(not target.receive_arrow(bow, Vector3.ZERO, Vector3.FORWARD, 280), "Dodge")
	target.advance(0.4)
	target.sheet.effects.apply_effect(Combatant.BRACE, target.sheet)
	_check(not target.receive_arrow(bow, Vector3.ZERO, Vector3.FORWARD, 280), "Perfect ward")
	_check(bow.action == &"ready" and target.sheet.get_stat(&"hp") == 1000, "Distant recoil")
	bow.faction = &"knight"
	target.faction = &"knight"
	_check(not target.receive_arrow(bow, Vector3.ZERO, Vector3.FORWARD, 280), "Ally")
	target.faction = &"skeleton"
	_check(target.receive_arrow(bow, Vector3.ZERO, Vector3.FORWARD, 1100), "Lethal hit")
	_check(target.action == &"death", "Death")

func _check_blood() -> void:
	var attacker := _fighter(&"battleaxe")
	var victim := _fighter(&"longsword")
	var hits := []
	attacker.blade_blood.connect(func(): hits.append(true))
	var edge := Combatant.weapon_move(&"battleaxe", &"cut_left")
	victim.receive_arrow(attacker, Vector3.ZERO, Vector3.FORWARD, 20.0)
	victim.receive_strike(attacker, edge.haft_blow(), Vector3.BACK, Vector3.ZERO)
	victim.has_blood = false
	victim.receive_strike(attacker, edge, Vector3.BACK, Vector3.ZERO)
	_check(hits.is_empty(), "Blade stained by arrow, haft or skeleton")
	victim.has_blood = true
	victim.receive_strike(attacker, edge, Vector3.BACK, Vector3.ZERO)
	_check(hits.size() == 1, "Missing edge stain")
