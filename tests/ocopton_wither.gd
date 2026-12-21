extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/ocopton_wither.gd

var _stage := Node3D.new()
var _failed := false


class Dummy extends CharacterBody3D:
	var sheet := CharacterSheet.new()
	var combatant := Combatant.new()

	func _physics_process(delta: float) -> void:
		velocity += get_gravity() * delta
		move_and_slide()


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		_failed = true
		push_error(reason)


func _actor(at: Vector3, faction: StringName = &"knight") -> Dummy:
	var body := Dummy.new()
	body.position = at
	body.collision_layer = 8
	body.collision_mask = 1 | 2
	var collider := CollisionShape3D.new()
	collider.name = "CollisionShape3D"
	collider.shape = CapsuleShape3D.new()
	collider.position.y = 1.0
	body.add_child(collider)
	var model := Node3D.new()
	model.name = "Model"
	var mesh := MeshInstance3D.new()
	mesh.mesh = CapsuleMesh.new()
	mesh.position.y = 1.0
	model.add_child(mesh)
	body.add_child(model)
	body.sheet.name = "CharacterSheet"
	body.sheet.process_ticks = false
	body.add_child(body.sheet)
	body.combatant.name = "Combatant"
	body.combatant.faction = faction
	body.add_child(body.combatant)
	_stage.add_child(body)
	body.combatant.setup(body.sheet)
	return body


func _box(at: Vector3, size: Vector3) -> void:
	var solid := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	collider.shape = BoxShape3D.new()
	collider.shape.size = size
	solid.position = at
	solid.add_child(collider)
	_stage.add_child(solid)


func _run() -> void:
	root.add_child(_stage)
	_stage.position = Vector3(13, -8, 26)
	_box(Vector3.DOWN, Vector3(60, 2, 60))
	_box(Vector3(2, 1.5, 8), Vector3(.2, 3, 3))
	var caster := _actor(Vector3.ZERO, &"skeleton")
	var victim := _actor(Vector3(0, 0, 8))
	var frail := _actor(Vector3(0, 0, 10))
	var ally := _actor(Vector3(-2, 0, 8), &"skeleton")
	var neutral := _actor(Vector3(-3, 0, 8), &"")
	var protected := _actor(Vector3(0, 0, 6))
	var ward := OcoptonWard.new()
	protected.add_child(ward)
	ward.setup(protected)
	ward.begin()
	var shielded := _actor(Vector3(3, 0, 8))
	var overhead := _actor(Vector3(1, 2.5, 9))
	overhead.set_physics_process(false)
	var late := _actor(Vector3(-5.1, 0, 8))
	var hp := victim.sheet.get_stat(&"hp")
	frail.sheet.stats.set_base_value(&"hp", 12)
	caster.sheet.stats.set_base_value(&"max_mana", 500)
	caster.sheet.stats.set_base_value(&"mana", 500)
	await physics_frame
	await physics_frame
	var center := victim.global_position
	var palm := caster.global_position + Vector3.UP * 1.5
	_check(not SpellRules.granted(&"mass_wither"), "Mass Wither is reserved for the boss")
	_check(not MassWither.begin(caster, center + Vector3.BACK * 15), "Reject a distant circle")
	var windup := MassWither.SPELL.cast_time
	var field := MassWither.begin(caster, center)
	var mark := field._fx.get_node("OreicSeal") as MeshInstance3D
	_check(mark.is_visible_in_tree(), "Mark the floor immediately")
	field.advance(windup * .5, palm)
	field.stop()
	_check(not mark.is_visible_in_tree() and not OcoptonHold.held(victim), "Cancel the warning without capture")
	field = MassWither.begin(caster, center)
	_check(field and field.advance(windup - .02, palm) and field.victims.is_empty(), "Windup signals before capture")
	_check(caster.sheet.get_stat(&"mana") == 500, "No cost before release")
	_check(field.advance(.02, palm) and field.victims.size() == 2 and OcoptonHold.held(victim)
			and OcoptonHold.held(frail), "Capture all exposed opponents at release")
	_check(field._fx._jets.size() == field.victims.size(), "One stream for each captive")
	_check(not OcoptonHold.held(ally) and not OcoptonHold.held(neutral) and not OcoptonHold.held(shielded)
			and not OcoptonHold.held(overhead) and not OcoptonHold.held(late), "Faction, cover, height and edge")
	_check(not OcoptonHold.held(protected), "An active ward blocks capture")
	ward.cancel()
	caster.position.x = -2
	for frame in 42:
		await physics_frame
		field.advance(1.0 / 60, palm)
	_check(field.center.distance_to(center) < .05 and victim.position.y > 1.2, "Fixed circle raises the victim")
	_check(OcoptonHold.held(protected), "Capture when the ward falls")
	protected.free()
	_check(victim.sheet.get_stat(&"hp") == hp - 36 and caster.sheet.get_stat(&"mana") == 432,
			"Pay once per pulse independently of target count")
	_check(frail.combatant.action == &"death" and get_node_count_in_group(&"wither_dust") == 1,
			"A lethal pulse dissolves its victim")
	late.position.x = -4.6
	await physics_frame
	field.advance(.09, palm)
	_check(OcoptonHold.held(late), "Newcomer caught inside active circle")
	late.sheet.stats.set_base_value(&"hp", 0)
	field.advance(.1, palm)
	_check(get_node_count_in_group(&"wither_dust") == 1 and not field.victims.has(late),
			"Unrelated deaths cannot trigger Wither dust")
	_check(field._fx._jets.size() == 1, "Only the surviving captive retains a stream")
	caster.sheet.tags.add_tag(&"state.silenced")
	_check(not field.advance(.1, palm) and not OcoptonHold.held(victim), "Silence immediately releases victims")
	caster.sheet.tags.remove_tag(&"state.silenced")
	for frame in 40:
		await physics_frame
	_check(victim.is_on_floor(), "Released survivor falls to the floor")
	field = MassWither.begin(caster, center)
	field.advance(windup, palm)
	caster.combatant.react_to_blast()
	_check(not field.advance(.5, palm) and not OcoptonHold.held(victim), "Stagger interrupts concentration")
	caster.combatant.cancel_action()
	caster.sheet.stats.set_base_value(&"mana", 60)
	field = MassWither.begin(caster, center)
	_check(not field.advance(windup + MassWither.INTERVAL, palm) and victim.sheet.get_stat(&"hp") == hp - 72
			and not OcoptonHold.held(victim), "No unpaid pulse after mana runs dry")
	caster.sheet.stats.set_base_value(&"mana", 500)
	field = MassWither.begin(caster, center)
	var duration := windup + MassWither.PULSES * MassWither.INTERVAL
	_check(not field.advance(duration, palm) and victim.sheet.get_stat(&"hp") == hp - 72 - 432
			and not OcoptonHold.held(victim), "Complete twelve pulses on a long frame")
	field = MassWither.begin(caster, center + Vector3.BACK * 8)
	_check(field.advance(windup + MassWither.INTERVAL, palm) and field.victims.is_empty(),
			"Empty seal still requires concentration")
	field.stop()
	field = MassWither.begin(caster, center)
	field.advance(windup, palm)
	_check(OcoptonHold.held(victim), "Last channel captured the survivor")
	caster.free()
	_check(not OcoptonHold.held(victim), "Removing the caster releases its victims")
	_stage.free()
	await process_frame
	print("Mass Wither ", "FAILED" if _failed else "passed")
	quit(int(_failed))
