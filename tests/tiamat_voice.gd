extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/tiamat_voice.gd


class Witness extends CharacterBody3D:
	var creative_mode := false
	var combatant := Combatant.new()


var _stage := Node3D.new()
var _dragon := RedDragon.new()
var _voice := TiamatVoice.new()
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failed = true


func _actor(point: Vector3, hp: float, player := false) -> Witness:
	var body := Witness.new()
	body.position = point
	body.collision_layer = 4 if player else 8
	body.collision_mask = 1
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	shape.position.y = 1
	body.add_child(shape)
	var sheet := CharacterSheet.new()
	body.add_child(sheet)
	body.combatant.name = "Combatant"
	body.add_child(body.combatant)
	_stage.add_child(body)
	body.combatant.setup(sheet)
	sheet.stats.set_base_value(&"hp", hp)
	if player:
		body.add_to_group("player")
	return body


func _box(point: Vector3, size: Vector3) -> void:
	var wall := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	collider.shape = BoxShape3D.new()
	collider.shape.size = size
	wall.add_child(collider)
	wall.position = point
	_stage.add_child(wall)


func _call(action: StringName, phase: float) -> void:
	_voice.advance(1.0 / 60.0, action, phase, _dragon.pose.mouth)


func _run() -> void:
	root.add_child(_stage)
	_box(Vector3.DOWN, Vector3(160, 2, 160))
	_box(Vector3(-4, 3, 0), Vector3(1, 6, 3))
	_stage.add_child(_dragon)
	_dragon.set_physics_process(false)
	_dragon.add_child(_voice)
	_voice.setup(_dragon)
	var hidden := _actor(Vector3(-8, 0, 0), 100)
	var far := _actor(Vector3(74, 0, 0), 100)
	var brave := _actor(Vector3(15, 0, 0), 1000)
	brave.combatant.sheet.stats.set_base_value(&"insight", 30)
	var observer := _actor(Vector3(0, 0, 7), 100, true)
	observer.creative_mode = true
	var scared := _actor(Vector3(44, 0, 0), 100)
	await physics_frame
	await physics_frame
	_call(&"presence", .35)
	_check(_voice.visible and _voice.has_node("Gather"), "Missing windup")
	_call(&"idle", .0)
	_check(not _voice.visible and not _voice.has_node("Gather"), "Interruption leaked charge")
	_call(&"presence", .48)
	_check(not scared.has_node("Dread"), "Early delivery")
	_call(&"presence", .51)
	for body in [hidden, far, observer]:
		_check(not body.has_node("Dread"), "Cover, range or creative observer failed")
	_check(brave.combatant.sheet.tags.has_tag(&"tiamat.resolve"), "Passed save gives immunity")
	_check(scared.has_node("Dread"), "No fear on exposed target")
	scared.position.x -= .1
	await physics_frame
	_check(absf(scared.position.x - 44.0) < .001, "Fear allows inward travel")
	scared.position.x += .1
	await physics_frame
	_check(scared.position.x > 44.0, "Fear blocks retreat")
	scared.combatant.sheet.tick(61.0)
	_check(scared.combatant.sheet.tags.has_tag(&"tiamat.resolve"), "No immunity after expiry")
	_call(&"presence", .75)
	_call(&"idle", .0)
	var filters := AudioServer.get_bus_effect_count(0)
	var deaf := _actor(Vector3(4, 0, 0), 500, true)
	var blind := _actor(Vector3(4, 0, 2), 400)
	var stunned := _actor(Vector3(4, 0, 4), 300)
	var dead := _actor(Vector3(4, 0, 6), 200)
	var strong := _actor(Vector3(6, 0, 0), 501)
	var saved := _actor(Vector3(6, 0, 2), 100)
	saved.combatant.sheet.stats.set_base_value(&"command", 30)
	await physics_frame
	await physics_frame
	# Choose a repeatable stream with no natural saves for the threshold test.
	var rng := RandomNumberGenerator.new()
	for candidate in 100:
		rng.seed = candidate
		var misses := true
		for i in 5:
			if rng.randi_range(1, 20) >= 19:
				misses = false
		if misses:
			_voice._rng.seed = candidate
			break
	_call(&"word", .1)
	_call(&"word", .5)
	_check(deaf.combatant.sheet.tags.has_tag(&"state.deafened"), "Missing deafness")
	_check(AudioServer.get_bus_effect_count(0) == filters + 1, "Missing muffled hearing")
	_check(blind.combatant.sheet.tags.has_tag(&"state.blinded"), "Missing blindness")
	_check(OcoptonHold.held(stunned), "Missing stun")
	_check(dead.combatant.action == &"death", "Expected fatal Word")
	_check(not strong.has_node("DivineWord"), "Unaffected HP tier")
	for body in [hidden, observer, far, saved]:
		_check(body.combatant.action != &"death", "Cover, range, save or creative immunity failed")
	strong.combatant.sheet.stats.set_base_value(&"hp", 100)
	_call(&"word", .70)
	_check(strong.combatant.action != &"death", "Double pulse")
	_call(&"idle", .0)
	for body in [deaf, blind, stunned]:
		body.combatant.sheet.tick(9.0)
	await process_frame
	await process_frame
	_check(not OcoptonHold.held(stunned), "Stun not released on expiry")
	_check(not blind.has_node("DivineWord"), "Blindness did not expire")
	_check(AudioServer.get_bus_effect_count(0) == filters, "Hearing not restored")
	_stage.free()
	await process_frame
	if not _failed:
		print("Tiamat voice tests passed")
	quit(int(_failed))
