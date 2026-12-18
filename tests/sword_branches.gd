extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/sword_branches.gd
## Drive the real player and posed blade against stationary sparring partners.
## Use level ground for reach measurements, then terrain for a locked exchange.

const PLAYER := preload("res://scenes/player/player.tscn")
const PARTNER := preload("res://scenes/characters/sparring_partner.tscn")

var _failed := false
var _arena: Node3D
var _player: CharacterBody3D
var _fighter: Combatant
var _target: Combatant
var _hits: Array[StringName] = []


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error("%s (action %s, stamina %.1f, hits %s, target HP %.1f)" % [
				message, _fighter.action, _fighter.sheet.get_stat(&"stamina"), _hits,
				_target.sheet.get_stat(&"hp")])
		_failed = true


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _light() -> void:
	var event := InputEventAction.new()
	event.action = &"attack"
	event.pressed = true
	_player._unhandled_input(event)


func _heavy() -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.physical_keycode = KEY_X
		key.pressed = pressed
		Input.parse_input_event(key)
		Input.flush_buffered_events()


func _partner(position: Vector3) -> Combatant:
	var partner := PARTNER.instantiate() as CharacterBody3D
	partner.position = position
	_arena.add_child(partner)
	partner.set_physics_process(false)
	partner.model.rotation.y = PI
	return partner.combatant


func _watch() -> void:
	_hits.clear()
	_fighter = _player.combatant
	_fighter.landed.connect(func(clip: StringName): _hits.append(clip))


func _solid(position: Vector3, size: Vector3, layer: int) -> void:
	var body := StaticBody3D.new()
	body.position = position
	body.collision_layer = layer
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	_arena.add_child(body)


func _start(distance: float) -> void:
	if _arena:
		_arena.free()
	_arena = Node3D.new()
	root.add_child(_arena)
	_solid(Vector3(0, -0.5, 0), Vector3(20, 1, 20), 1)
	_player = PLAYER.instantiate()
	_arena.add_child(_player)
	_player.equip_weapon(&"sword")
	_watch()
	_target = _partner(Vector3(0, 0, distance))
	await _frames(6)
	_check(_player.is_on_floor() and _player.position.length() < 0.01, "Player should start grounded at origin")


func _heavy_guard() -> void:
	await _start(1.9)
	_target.set_guard(true)
	_heavy()
	await _frames(28)
	_check(_fighter.action == &"heavy" and _target.action == &"guard", "Overhead must telegraph before impact")
	await _frames(18)
	_check(_fighter.action == &"deflected" and _target.action == &"block", "Fresh guard stops the heavy")
	_check(_hits.is_empty() and _target.sheet.get_stat(&"hp") == 1000, "Guard prevents damage feedback")
	_check(_target.sheet.get_stat(&"stamina") == 500, "Heavy drains more guard than a light cut")
	await _start(1.9)
	_target.set_guard(true)
	_target.sheet.stats.add_to_base_value(&"stamina", -600)
	_heavy()
	await _frames(52)
	_check(_target.action == &"guard_break" and _target.sheet.get_stat(&"stamina") == 0, "Break a tired guard")
	_check(_hits == [&"heavy"] and _target.sheet.get_stat(&"hp") == 565, "Heavy lands once through guard break")
	_check(_fighter.sheet.get_stat(&"stamina") == 690, "Heavy charged once")
	await _start(2.9)
	_heavy()
	await _frames(56)
	_check(_hits.is_empty() and _fighter.sheet.get_stat(&"stamina") == 690, "Miss still costs stamina")
	_check(absf(_player.position.z - 0.68) < 0.03, "Heavy step stops short of distant target")


func _running_cut(wall: bool) -> void:
	await _start(3.55 if wall else 4.4)
	if wall:
		_solid(Vector3(0, 1.5, 2.85), Vector3(4, 3, 0.1), 2)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _frames(30)
	var start := _player.position.z
	_check(_player.velocity.z > 6, "Run before striking")
	_light()
	await _frames(2)
	Input.action_release("move_forward")
	Input.action_release("sprint")
	_check(_fighter.action == &"running_cut" and _player.velocity.z > 4, "Running cut preserves momentum")
	await _frames(32)
	if wall:
		_check(absf(_player.position.z - 2.5) < 0.03, "Thin wall should arrest the lunge")
		_check(_hits.is_empty() and _target.sheet.get_stat(&"hp") == 1000, "Blade cannot hit through a wall")
	else:
		_check(_hits == [&"running_cut"] and _target.sheet.get_stat(&"hp") == 715, "Running cut closes a gap")
		_check(absf(_player.position.z - start - 1.6) < 0.03, "Running cut covers its lunge")
	_check(_fighter.sheet.get_stat(&"stamina") == 775, "One running cut with exploration sprint")


func _plunge() -> void:
	await _start(1.3)
	Input.action_press("jump")
	await _frames(6)
	Input.action_release("jump")
	_light()
	await _frames(18)
	_light()
	await _frames(12)
	_check(not _player.is_on_floor() and _fighter.action == &"plunge", "Jump attack commits in the air")
	_check(_fighter.elapsed <= 0.201 and _hits.is_empty(), "Hold above the target until landing")
	await _frames(40)
	_check(_player.is_on_floor() and _hits == [&"plunge"], "Plunge lands once after touchdown")
	_check(_fighter.sheet.get_stat(&"stamina") == 720 and _target.sheet.get_stat(&"hp") == 610,
			"Second airborne click cannot double charge or double hit")


func _dodge_branch(heavy: bool) -> void:
	await _start(4.0)
	var flank := _partner(Vector3(1.25, 0, 3.05))
	Input.action_press("move_forward")
	Input.action_press("dodge")
	await _frames(21)
	Input.action_release("move_forward")
	Input.action_release("dodge")
	_check(_fighter.action == &"dodge", "Start a forward evade")
	if heavy:
		_heavy()
	else:
		_light()
	await _frames(54 if heavy else 39)
	var move := Combatant.SPIN if heavy else Combatant.MOVES[2]
	_check(_hits.count(move.clip) == (2 if heavy else 1), "Each target hit at most once")
	_check(flank.sheet.get_stat(&"hp") == (640 if heavy else 1000), "Spin reaches the flank, thrust misses")
	_check(_target.sheet.get_stat(&"hp") == 1000 - move.damage,
			"Evade should link into " + move.clip)
	_check(_fighter.sheet.get_stat(&"stamina") == 750 - move.stamina_cost, "Pay once for both actions")


func _rising_chain() -> void:
	await _start(1.65)
	_light()
	await _frames(27)
	_light()
	await _frames(34)
	_heavy()
	await _frames(58)
	_check(_hits == [&"cut_left", &"cut_right", &"spin"], "Rising return can link to a close spin")
	_check(_target.sheet.get_stat(&"hp") == 140 and _fighter.sheet.get_stat(&"stamina") == 370,
			"Three attacks resolve once each despite contact stopping the lunge")
	_check(_target.get_parent().position.z - _player.position.z >= 0.59, "Fighters cannot pass through each other")


func _locked_spin() -> void:
	_arena.queue_free()
	change_scene_to_file("res://scenes/dev/longsword_duel.tscn")
	await scene_changed
	await _frames(12)
	_arena = current_scene
	_player = _arena.get_node("Player")
	_watch()
	var partner: CharacterBody3D = _arena.get_node("Partner")
	partner.set_physics_process(false)
	partner.global_position = _player.global_position + Vector3(0, 0, 1.65)
	_target = partner.combatant
	Input.action_press("lock_target")
	await _frames(6)
	Input.action_release("lock_target")
	_check(_player.target_locked, "Acquire target")
	_light()
	await _frames(27)
	_heavy()
	var view: Vector3 = _player.camera.global_basis.z
	var tracked := true
	for i in 67:
		await physics_frame
		if (_player.camera.global_basis.z.dot(view) < 0.98
				or not _player.camera.is_position_in_frustum(partner.global_position + Vector3.UP)):
			tracked = false
	_check(tracked, "Camera must hold target through body turn")
	_check(_hits == [&"cut_left", &"spin"] and _target.sheet.get_stat(&"hp") == 390, "Light into spin lands both edges")
	_check(_fighter.sheet.get_stat(&"stamina") == 550, "Pay once for cut and spin")


func _run() -> void:
	await _heavy_guard()
	await _running_cut(false)
	await _running_cut(true)
	await _plunge()
	await _dodge_branch(false)
	await _dodge_branch(true)
	await _rising_chain()
	await _locked_spin()
	print("Sword branches ", "FAILED" if _failed else "passed")
	quit(1 if _failed else 0)
