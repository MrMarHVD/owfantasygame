extends SceneTree
## godot --headless --path . -s res://tests/fighter_tactics.gd

const DT := 1.0 / 60.0

class VisibleBow:
	const SPEED := 34.0
	var pull := 0.0

	func drawing() -> bool:
		return pull > 0.0

	func power() -> float:
		return pull


class Duelist extends CharacterBody3D:
	var model := Node3D.new()
	var combatant := Combatant.new()
	var faction: StringName
	var fighter_seed: int
	var target: Duelist
	var brain := FighterTactics.new()
	var bow := VisibleBow.new()

	func _ready() -> void:
		add_to_group(&"faction_fighters")
		model.name = "Model"
		add_child(model)
		var sheet := CharacterSheet.new()
		add_child(sheet)
		add_child(combatant)
		combatant.setup(sheet)

	func tick() -> Vector3:
		var velocity_request := brain.decide(self, target, DT)
		combatant.advance(DT)
		return velocity_request

var failed := false
var knight: Duelist
var skeleton: Duelist


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failed = true


func _pair(seed_value: int) -> void:
	if knight:
		knight.free()
		skeleton.free()
	knight = Duelist.new()
	skeleton = Duelist.new()
	knight.fighter_seed = seed_value
	knight.faction = &"knight"
	knight.target = skeleton
	skeleton.faction = &"skeleton"
	skeleton.target = knight
	skeleton.position = Vector3(0, 0, 1.55)
	root.add_child(knight)
	root.add_child(skeleton)
	skeleton.model.rotation.y = PI


func _run() -> void:
	_reactions()
	_charge()
	_recovery()
	_guard_pressure()
	_flanking()
	_punish_miss()
	_weapon_spacing()
	_shield_counter()
	_read_archer()
	print("Fighter tactics ", "FAILED" if failed else "passed")
	quit(1 if failed else 0)


func _reactions() -> void:
	var reactions := {}
	for sample in range(1, 33):
		_pair(sample)
		skeleton.combatant.request_attack(&"heavy")
		for tick in 26:
			knight.tick()
			skeleton.combatant.advance(DT)
			if knight.combatant.action != &"ready":
				_check(tick >= 9, "No frame-perfect reaction")
				break
		var action := knight.combatant.action
		reactions[action] = reactions.get(action, 0) + 1
	print("Overhead reads ", reactions)
	_check(reactions.has(&"guard") and reactions.has(&"dodge"), "Vary overhead responses")
	_check(reactions.get(&"guard", 0) + reactions.get(&"dodge", 0) < 32, "Allow missed reads")


func _charge() -> void:
	var dodges := 0
	for sample in range(1, 25):
		_pair(sample)
		skeleton.position.z = 4.5
		skeleton.velocity = Vector3.FORWARD * 6.5
		for tick in 12:
			skeleton.position += skeleton.velocity * DT
			knight.tick()
			if knight.combatant.action == &"dodge":
				_check(tick >= 9, "Wait for a sustained run before sidestepping")
				_check(absf(knight.combatant.dodge_direction.x) > 0.99, "Step off the line")
				dodges += 1
				break
	_check(dodges > 0 and dodges < 24, "Some charges should bait out a sidestep")


func _recovery() -> void:
	_pair(10)
	var sheet := knight.combatant.sheet
	sheet.stats.add_to_base_value(&"stamina", -790.0)
	for tick in 60:
		var movement := knight.tick()
		_check(knight.combatant.action == &"ready" and movement.z < 0.0,
				"Back off when tired even with stamina for a single cut")
	sheet.stats.add_to_base_value(&"stamina", 120.0)
	_check(knight.tick().z < 0.0, "Hold off while rebuilding reserve")
	sheet.stats.add_to_base_value(&"stamina", 180.0)
	knight.tick()
	_check(knight.combatant.winding_up(), "Re-engage after catching breath")


func _guard_pressure() -> void:
	_pair(22)
	skeleton.combatant.set_guard(true)
	for tick in 60:
		knight.tick()
		if knight.combatant.action != &"ready":
			break
	_check(knight.combatant.action == &"heavy", "Pressure a held guard")
	_check(knight.combatant.sheet.get_stat(&"stamina") == 690.0, "Pay normal overhead cost")


func _flanking() -> void:
	_pair(11)
	var ally := Duelist.new()
	ally.faction = &"knight"
	ally.target = skeleton
	ally.position = Vector3(0.36, 0, 0.5)
	root.add_child(ally)
	ally.combatant.request_attack(&"light")
	for tick in 60:
		var movement := knight.tick()
		_check(movement.x < 0.0 and knight.combatant.action == &"ready",
				"Go around an ally already pressing the same line")
	ally.position = Vector3(1.5, 0, 1.55)
	for tick in 12:
		knight.tick()
	_check(knight.combatant.winding_up(), "Attack when an angle opens")
	ally.free()


func _punish_miss() -> void:
	_pair(28)
	# Watch an overhead outside its reach, then close in during recovery.
	skeleton.position.z = 3.1
	skeleton.combatant.request_attack(&"heavy")
	for tick in 48:
		knight.tick()
		skeleton.combatant.advance(DT)
	skeleton.position.z = 1.95
	knight.tick()
	_check(knight.combatant.action == &"thrust", "Punish a miss at the edge of reach")


func _weapon_spacing() -> void:
	_pair(14)
	knight.combatant.weapon_kind = &"shortsword"
	for tick in 60:
		knight.tick()
	_check(knight.combatant.action == &"ready" and knight.tick().z > 0.0,
			"Close to shortsword range before cutting")
	skeleton.position.z = 1.30
	knight.tick()
	_check(knight.combatant.winding_up(), "Engage inside shortsword range")

	_pair(22)
	knight.combatant.weapon_kind = &"battleaxe"
	skeleton.combatant.set_guard(true)
	for tick in 60:
		knight.tick()
		if knight.combatant.winding_up():
			break
	_check(knight.combatant.active_move() == Combatant.weapon_move(&"battleaxe", &"heavy"),
			"Commit the axe overhead against a held shield")

	_pair(22)
	knight.combatant.weapon_kind = &"battleaxe"
	skeleton.position.z = 0.8
	for tick in 60:
		knight.tick()
	_check(knight.tick().z < 0.0, "Back off when the foe is inside the axe head")
	skeleton.position.z = 1.85
	knight.tick()
	_check(knight.combatant.winding_up(), "Start the long axe windup outside sword range")


func _shield_counter() -> void:
	_pair(11)
	skeleton.position.z = 1.3
	knight.combatant.weapon_kind = &"shortsword"
	knight.combatant.set_guard(true)
	skeleton.combatant.request_attack(&"light")
	knight.combatant.receive_strike(skeleton.combatant, skeleton.combatant.active_move(),
			Vector3.BACK, Vector3.UP)
	for tick in 14:
		knight.tick()
		skeleton.combatant.advance(DT)
	_check(knight.combatant.action == &"thrust" and skeleton.combatant.action == &"deflected",
			"Counter during recovery after catching a close strike")


func _read_archer() -> void:
	_pair(11)
	knight.combatant.weapon_kind = &"shortsword"
	skeleton.combatant.weapon_kind = &"bow"
	skeleton.position.z = 12.0
	skeleton.model.rotation.y = PI * 0.5
	skeleton.bow.pull = 0.85
	for tick in 30:
		knight.tick()
		_check(knight.combatant.action == &"ready", "Ignore a bow aimed elsewhere")
	skeleton.model.rotation.y = PI
	for tick in 24:
		knight.tick()
		if tick < 9:
			_check(knight.combatant.action == &"ready", "Allow time to read the bow")
	_check(knight.combatant.action == &"guard" and knight.tick().z > 0.0, "Close under shield cover")
	skeleton.bow.pull = 0.0
	for tick in 20:
		knight.tick()
	_check(knight.combatant.action == &"guard", "Cover the incoming arrow after release")
	knight.combatant.receive_arrow(skeleton.combatant, Vector3.UP, Vector3.FORWARD, 235.0)
	_check(knight.combatant.action == &"block" and knight.combatant.sheet.get_stat(&"hp") == 1000.0,
			"The shield must stop a frontal arrow")
	for tick in 24:
		knight.tick()
	_check(knight.combatant.action == &"ready", "Let down the shield after the shot")
