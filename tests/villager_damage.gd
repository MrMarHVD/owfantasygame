extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/villager_damage.gd
## Exercise collision-based delivery, not just the villager's reaction signal.

const VILLAGER := preload("res://scenes/characters/villager.tscn")
const FIRE := preload("res://data/spells/fireball.tres")
const ICE := preload("res://data/spells/ice_storm.tres")

var _failed := false
var _alarms := 0
var _source: CharacterBody3D


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_failed = true


func _alarm(origin: Vector3, attacker: Node3D) -> void:
	_check(attacker == _source and origin.is_equal_approx(_source.global_position), "Wrong threat origin")
	_alarms += 1


func _run() -> void:
	var arena := Node3D.new()
	arena.position = Vector3(23, 4, -18)
	root.add_child(arena)
	var ground := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	collider.shape = WorldBoundaryShape3D.new()
	ground.add_child(collider)
	arena.add_child(ground)
	_source = load("res://scenes/characters/sparring_partner.tscn").instantiate()
	arena.add_child(_source)
	_source.set_physics_process(false)
	var attacker: Combatant = _source.get_node("Combatant")
	var civilian := VILLAGER.instantiate() as Villager
	civilian.position.z = 1.5
	arena.add_child(civilian)
	for frame in 24:
		await physics_frame
	_check(attacker.faction == &"" and civilian.fear.state == Villager.Fear.State.CALM,
			"An unaffiliated bystander should not trigger flight")
	# Freeze locomotion while the three delivery methods share one target.
	civilian.set_physics_process(false)
	var target := civilian.combatant
	target.attacked.connect(_alarm)
	target.set_guard(true)
	_check(target.action == &"ready" and not target.request_parry(), "Civilian can block or parry")
	_check(not target.can_harm(attacker) and not target.request_attack(), "Civilian can retaliate")
	_check(target.faction == &"knight" and civilian.is_in_group(FighterGrid.GROUP), "Missing knight allegiance")

	var hp := target.sheet.get_stat(&"hp")
	var origin := _source.global_position + Vector3.UP * 1.2
	_check(attacker.request_attack(), "Could not begin swing")
	var move := attacker.active_move()
	attacker.advance(move.wind_up + 0.01)
	attacker.sample_blade(PackedVector3Array([origin + Vector3.BACK * 0.55, origin + Vector3.BACK * 1.55]))
	hp -= move.damage
	_check(target.sheet.get_stat(&"hp") == hp and _alarms == 1, "Blade contact failed to alarm villager")

	_check(civilian.fear.state == Villager.Fear.State.RUN, "Blade did not trigger flight")
	var arrow := ArrowFlight.launch(_source, origin, Vector3.BACK * 30.0, 105.0)
	for i in 5:
		await physics_frame
	hp -= 105.0
	_check(arrow.lodged and target.sheet.get_stat(&"hp") == hp and _alarms == 2, "Arrow did not hit villager")
	SpellDelivery.launch(_source, FIRE, origin, origin + Vector3.BACK * 3.0)
	for i in 6:
		await physics_frame
	_check(target.sheet.get_stat(&"hp") < hp and _alarms == 3, "Fireball missed or double alarmed")
	SpellRules.hit(attacker.sheet, target, ICE)
	_check(target.sheet.get_stat(&"move_speed") < 1.0 and _alarms == 4, "Area damage did not alarm or slow")

	civilian.set_physics_process(true)
	target.receive_arrow(attacker, origin + Vector3.BACK * 1.3, Vector3.BACK, 1000)
	for i in 3:
		await physics_frame
	_check(target.action == &"death" and not civilian.is_physics_processing(), "Fatal hit did not stop movement")
	_check(civilian.get_node("CollisionShape3D").disabled and civilian.find_children("*", "RigidBody3D", true, false).size() > 0,
			"Death did not hand the body to physics")
	arena.free()
	print("Villager damage ", "FAILED" if _failed else "passed")
	quit(int(_failed))
