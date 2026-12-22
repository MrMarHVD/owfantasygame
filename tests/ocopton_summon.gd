extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/ocopton_summon.gd

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, detail: String) -> void:
	if not ok:
		_failed = true
		push_error(detail)


func _run() -> void:
	var arena := Node3D.new()
	root.add_child(arena)
	arena.position.y = -17.5
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(shape)
	arena.add_child(floor_body)
	# Exercise the boss configuration on the shared caster without AI
	# selecting another spell between reservation and release.
	var caster := AptyneCaster.new()
	arena.add_child(caster)
	caster.set_physics_process(false)
	var intruder := AptyneSummon.BODY.instantiate() as CharacterBody3D
	intruder.position.z = 40.0
	arena.add_child(intruder)
	intruder.set_physics_process(false)
	caster.combatant.intruder = intruder.get_node("Combatant")
	var summon := caster._summon
	summon.configure_boss()
	var sheet := caster.combatant.sheet
	var rng := RandomNumberGenerator.new()
	rng.seed = 1776
	await physics_frame
	await physics_frame

	var children := caster.get_child_count()
	var points := summon.preview(caster, Vector3.BACK, 1.0)
	_check(points.size() == 4 and summon._seals.is_empty() and children == caster.get_child_count(),
			"Aiming previews all four positions without placing seals")
	_check(summon.begin(caster, Vector3.BACK, 1.0) and summon._seals.keys() == points,
			"Confirmation reserves the previewed positions")
	_check(summon.preview(caster, Vector3.BACK, 1.0).is_empty(), "No new preview during a summon")
	_check(summon._seals.size() == 4, "Four distinct seals open together")
	var seals := summon._seals.values()
	summon.charge(.75)
	for seal: AptyneSummonFX in seals:
		_check(seal._lamp.light_energy > 0.0, "Every seal lights during windup")
	summon.cancel()
	await process_frame
	for seal in seals:
		_check(not is_instance_valid(seal), "Interrupt removes all four seals")

	_check(summon.begin(caster, Vector3.BACK, 1.0), "Recast after interruption")
	var before := sheet.get_stat(&"mana")
	_check(summon.release(caster, null, rng), "Raise squad")
	_check(summon._allies.size() == 4, "One cast raises four skeletons")
	_check(before - sheet.get_stat(&"mana") == AptyneSummon.SPELL.costs[&"mana"], "Pay once per cast")
	for ally in summon._allies:
		_check(ally.combatant.can_harm(caster.combatant.intruder), "Inherit the caster's intruder")
		_check(ally.faction == &"skeleton" and ally.model.position.y < -1.5
				and not ally.is_physics_processing(), "All four start below ground together")
	_check(summon.preview(caster, Vector3.BACK, 1.0).is_empty()
			and not summon.begin(caster, Vector3.BACK, 1.0), "Cannot summon a fifth ally")
	for frame in 50:
		await physics_frame
	for ally in summon._allies:
		_check(ally.is_physics_processing(), "All four join combat after rising")

	# A blocker arrives during windup. The unoccupied seal still works.
	for i in 2:
		summon._allies[i].combatant.sheet.stats.set_base_value(&"hp", 0)
	points = summon.preview(caster, Vector3.BACK, -1.0)
	_check(points.size() == 2 and summon._allies.size() == 4, "Preview losses without changing the squad")
	_check(summon.begin(caster, Vector3.BACK, -1.0) and summon._seals.keys() == points,
			"Only replace lost skeletons")
	var blocker := StaticBody3D.new()
	var box := CollisionShape3D.new()
	box.shape = BoxShape3D.new()
	blocker.add_child(box)
	blocker.collision_layer = 2
	blocker.position = arena.to_local(summon._point) + Vector3.UP * .5
	arena.add_child(blocker)
	await physics_frame
	await physics_frame
	_check(summon.release(caster, null, rng) and summon._allies.size() == 3,
			"An occupied seal blocks only its own summon")
	_check(summon.begin(caster, Vector3.BACK, 1.0), "Last slot still available")
	floor_body.free()
	await physics_frame
	before = sheet.get_stat(&"mana")
	_check(not summon.release(caster, null, rng) and sheet.get_stat(&"mana") == before
			and summon._seals.is_empty(), "Missing floor cancels the cast without spending mana")
	summon.dismiss()
	for ally in summon._allies:
		_check(ally.combatant.action == &"death", "Dismiss every reinforcement")
	arena.free()
	await process_frame
	print("Ocopton summons ", "failed" if _failed else "passed")
	quit(int(_failed))
