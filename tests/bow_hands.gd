extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/bow_hands.gd
## Exercise a real camera, pose, combat sheet and arrow in one physics world.

const STEP := 1.0 / 60.0
var _failed := false
var _stage := Node3D.new()
var _player := preload("res://scenes/player/player.tscn").instantiate() as CharacterBody3D
var _target := preload("res://scenes/characters/sparring_partner.tscn").instantiate() as CharacterBody3D
var _hands: BowHands
var _shots := 0
var _speed := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, detail: String) -> void:
	if not condition:
		push_error(detail)
		_failed = true


func _on_added(node: Node) -> void:
	if node is ArrowFlight and not node.lodged:
		_shots += 1
		_speed = node.velocity.length()


func _frames(count: int) -> void:
	for i in count:
		await physics_frame
		_player.combatant.advance(STEP)
		_hands.advance(STEP)


func _run() -> void:
	root.add_child(_stage)
	_stage.add_child(_player)
	_player.set_physics_process(false)
	_stage.add_child(_target)
	_target.set_physics_process(false)
	_target.position.z = 23.0
	var camera := Camera3D.new()
	_player.add_child(camera)
	camera.position = Vector3(0.47, 1.68, -3.0)
	camera.look_at(_target.position + Vector3.UP * 1.2)
	_player.camera = camera
	_player.combatant.weapon_kind = &"bow"
	_hands = BowHands.new(_player)
	node_added.connect(_on_added)
	var sheet: CharacterSheet = _player.combatant.sheet
	var initial := sheet.get_stat(&"stamina")
	_hands.press()
	await _frames(26)
	_check(_hands.drawing() and _hands.power() == 0.0, "Nock before drawing")
	await _frames(26)
	_check(_hands.power() > 0.4 and _hands.power() < 0.7, "Partial draw")
	await _frames(107)
	_check(_hands.power() == 1.0 and _shots == 0, "Hold until release")
	_check(sheet.get_stat(&"stamina") < initial - 250.0, "A long hold costs stamina")
	_hands.cancel()
	_hands.press()
	_hands.release()
	await _frames(45)
	_check(not _hands.drawing() and _shots == 0, "Cannot shoot through cancellation")
	_hands.press()
	await _frames(70)
	_player.combatant.react_to_blast()
	_hands.release()
	await _frames(25)
	_check(not _hands.drawing() and _shots == 0, "Incoming hit breaks the draw")

	_hands.press()
	await _frames(70)
	_hands.release()
	await _frames(1)
	_check(_shots == 1 and is_equal_approx(_speed, BowHands.SPEED), "One full-speed shot")
	_hands.press()
	_check(not _hands.drawing(), "Allow the bow to recoil before another draw")
	await _frames(55)
	var victim: CharacterSheet = _target.combatant.sheet
	_check(is_equal_approx(victim.get_stat(&"hp"), 1000.0 - BowHands.DAMAGE),
			"Offset camera hits the target under the reticle")
	_hands.press()
	_hands.release()
	await _frames(37)
	_check(_shots == 1, "Tap cannot skip the quiver reach")
	await _frames(9)
	_check(_shots == 2 and _speed < 0.6 * BowHands.SPEED, "Short draw fires a slower shaft")
	await _frames(89)
	_hands.press()
	await _frames(34)
	sheet.stats.set_base_value(&"stamina", 0.0)
	await _frames(2)
	_check(not _hands.drawing() and _shots == 2, "Exhaustion lets the string down")
	await _archer()
	_hands.sheathe()
	await process_frame
	_check(_player.animator.active and not _player.has_node("BowDraw"), "Clean sheathe")
	_stage.queue_free()
	await process_frame
	print("Bow hands ", "FAILED" if _failed else "passed")
	quit(int(_failed))


## The same hands now receive NPC decisions. Put a friendly in the lane
## during the draw, then move the target across the second shot.
func _archer() -> void:
	_player.combatant.faction = &"knight"
	var archer: CharacterSheet = _player.combatant.sheet
	archer.stats.set_base_value(&"stamina", 110.0)
	_hands.press()
	_check(not _hands.drawing(), "NPC waits for stamina to complete a full shot")
	archer.stats.set_base_value(&"stamina", 1000.0)
	_target.combatant.faction = &"skeleton"
	_target.position.z = 15.0
	var victim: CharacterSheet = _target.combatant.sheet
	var hp := victim.get_stat(&"hp")
	var ally := preload("res://scenes/characters/sparring_partner.tscn").instantiate() as CharacterBody3D
	_stage.add_child(ally)
	ally.set_physics_process(false)
	ally.combatant.faction = &"knight"
	ally.position = Vector3(-3, 0, 6)
	await _frames(35)
	for tick in 110:
		if tick == 40:
			_check(_hands.drawing(), "NPC commits with a clear lane")
			ally.position.x = 0.0
		_hands.decide(_target, STEP)
		await _frames(1)
	_check(_shots == 2 and not _hands.drawing(), "Do not shoot through an ally")
	ally.queue_free()
	for tick in 190:
		if _hands.power() > 0.75 or _shots > 2:
			_target.velocity = Vector3.RIGHT * 3.8
			_target.move_and_slide()
		_hands.decide(_target, STEP)
		await _frames(1)
		if victim.get_stat(&"hp") < hp:
			break
	_check(_shots == 3 and victim.get_stat(&"hp") < hp, "Lead a running target")
