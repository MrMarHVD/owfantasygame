extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/tiamat_melee.gd
## Use the shared dragon skeleton and drive the attack clock independently
## of decisions, so the defender is always in the intended reaction window.

class Adventurer extends CharacterBody3D:
	var creative_mode := false

const DT := 1.0 / 60.0
const JAW := Vector3(0, 1, 9)
var _stage := Node3D.new()
var _dragon := RedDragon.new()
var _melee := TiamatMelee.new()
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)


func _opponent(point: Vector3) -> Combatant:
	var actor := Adventurer.new()
	actor.collision_layer = 8
	actor.position = point - Vector3.UP
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	shape.position.y = 1.0
	actor.add_child(shape)
	var sheet := CharacterSheet.new()
	actor.add_child(sheet)
	var model := Node3D.new()
	model.name = "Model"
	model.rotation.y = PI
	actor.add_child(model)
	var fighter := Combatant.new()
	fighter.name = "Combatant"
	fighter.faction = &"knight"
	fighter.has_blood = false
	actor.add_child(fighter)
	_stage.add_child(actor)
	fighter.setup(sheet)
	return fighter


func _bite(head: StringName, point := JAW) -> void:
	_melee.advance(DT, &"bite", .30, head, point + Vector3.LEFT * 2, Vector3.BACK)
	_melee.advance(DT, &"bite", .42, head, point + Vector3.LEFT * 2, Vector3.BACK)
	_melee.advance(DT, &"bite", .55, head, point + Vector3.RIGHT * 2, Vector3.BACK)
	_melee.advance(DT, &"bite", .64, head, point, Vector3.BACK)
	_melee.advance(DT, &"idle", 0.0, head, point, Vector3.BACK)


func _run() -> void:
	root.add_child(_stage)
	var pose := TiamatPose.new()
	_dragon.pose = pose
	_stage.add_child(_dragon)
	_dragon.set_physics_process(false)
	_dragon.add_child(_melee)
	_melee.setup(_dragon)
	var cases := [
		[&"claw_left", &"red", Vector3(-1.5, 1, 2.8), 240.0],
		[&"claw_right", &"red", Vector3(1.5, 1, 2.8), 240.0],
		[&"tail", &"red", Vector3(4, 1, -18), 280.0],
	]
	for head: StringName in [&"red", &"green", &"white", &"blue", &"black"]:
		cases.append([&"bite", head, JAW, 460.0])
	for trial in cases:
		var action: StringName = trial[0]
		var color: StringName = trial[1]
		var focus: Vector3 = trial[2]
		var target := _opponent(focus)
		await physics_frame
		var hp := target.sheet.get_stat(&"hp")
		var lights := _melee.find_children("*", "OmniLight3D", true, false).size()
		for tick in 61:
			var phase := tick / 60.0
			pose.advance(DT, 0.0, 0.0)
			pose.perform(DT, action, phase, color, focus)
			_melee.advance(DT, action, phase, color, pose.jaw_point(color), pose.jaw_direction(color))
			if phase < .4:
				_check(target.sheet.get_stat(&"hp") == hp, "Damaged in windup")
		var amount := hp - target.sheet.get_stat(&"hp")
		_check(is_equal_approx(amount, trial[3]), "%s %s damage %f" % [action, color, amount])
		if action == &"bite":
			var sparks := _melee.find_children("*", "OmniLight3D", true, false)
			_check(sparks.size() == lights + 1, "One elemental burst per bite")
			if sparks.size() > lights:
				_check(sparks[-1].light_color == TiamatMelee.TINT[color], "Burst matches active head")
		target.get_parent().free()

	var first := _opponent(JAW)
	var bystander := _opponent(JAW + Vector3.RIGHT * 1.6)
	await physics_frame
	var start_hp := first.sheet.get_stat(&"hp")
	_bite(&"red")
	_check(start_hp - first.sheet.get_stat(&"hp") == 460.0, "Sweep across target between samples")
	_check(bystander.sheet.get_stat(&"hp") == start_hp, "Bite only the first target")
	first.get_parent().free()
	bystander.get_parent().free()

	var defender := _opponent(JAW)
	var body := defender.get_parent() as Adventurer
	body.add_to_group(&"player")
	body.collision_layer = 4
	var wall := StaticBody3D.new()
	var cover := CollisionShape3D.new()
	cover.shape = BoxShape3D.new()
	cover.shape.size = Vector3(12, 8, .2)
	wall.add_child(cover)
	wall.position = Vector3(0, 3, 5)
	wall.collision_layer = 2
	_stage.add_child(wall)
	await physics_frame
	var health := defender.sheet.get_stat(&"hp")
	var debris := _melee.find_children("*", "CPUParticles3D", true, false).size()
	_bite(&"blue")
	_check(defender.sheet.get_stat(&"hp") == health, "No bite through cover")
	_check(_melee.find_children("*", "CPUParticles3D", true, false).size() == debris + 1, "Debris on cover")
	wall.free()
	body.creative_mode = true
	_bite(&"blue")
	_check(defender.sheet.get_stat(&"hp") == health, "Ignore creative observer")
	body.creative_mode = false
	_bite(&"blue", JAW + Vector3.BACK * 4)
	_check(defender.sheet.get_stat(&"hp") == health, "Out of reach")
	for reaction: StringName in [&"dodge", &"guard", &"parry"]:
		defender.action = reaction
		defender.elapsed = .14
		_bite(&"red")
		_check(defender.sheet.get_stat(&"hp") == health, "Avoid both parts with " + reaction)
		if reaction != &"dodge":
			_check(_dragon.combatant.action == (&"recoil" if reaction == &"parry" else &"deflected"), "Deflection")
			_dragon.combatant._change(&"ready")
	defender.action = &"ready"
	_dragon.combatant._change(&"recoil")
	_melee.advance(DT, &"bite", .36, &"blue", JAW, Vector3.BACK)
	_dragon.combatant._change(&"ready")
	_melee.advance(DT, &"bite", .55, &"blue", JAW, Vector3.BACK)
	_check(defender.sheet.get_stat(&"hp") == health, "Interrupted attack must not resume")
	_bite(&"red")
	_check(health - defender.sheet.get_stat(&"hp") == 460.0, "Rearm on next attack")
	await create_timer(1.5).timeout
	_check(_melee.get_child_count() == 0, "All one-shot particles, lights and sounds cleaned up")
	_stage.free()
	await process_frame
	print("Tiamat melee ", "failed" if _failed else "passed")
	quit(int(_failed))
