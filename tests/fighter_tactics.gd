extends SceneTree
## godot --headless --path . -s res://tests/fighter_tactics.gd

const DT := 1.0 / 60.0

class Duelist extends CharacterBody3D:
	var model := Node3D.new()
	var combatant := Combatant.new()
	var faction: StringName
	var fighter_seed: int
	var target: Duelist
	var brain := FighterTactics.new()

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
