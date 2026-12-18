extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/sparring_ai.gd
## Exercise the sparring partner through the live duel, terrain and blade sweep.

var failed := false
var player: CharacterBody3D
var partner: CharacterBody3D
var fighter: Combatant
var rival: Combatant


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failed = true


func _start() -> void:
	change_scene_to_file("res://scenes/dev/longsword_duel.tscn")
	await scene_changed
	player = current_scene.get_node("Player")
	partner = current_scene.get_node("Partner")
	fighter = player.get_node("Combatant")
	rival = partner.get_node("Combatant")
	player.target_locked = true


func _run() -> void:
	await _pressure()
	await _guard()
	await _evade()
	await _chill()
	print("Sparring AI ", "FAILED" if failed else "passed")
	quit(1 if failed else 0)


func _pressure() -> void:
	await _start()
	var hits: Array[StringName] = []
	rival.landed.connect(func(clip): hits.append(clip))
	var opening := 0
	var tell := 0
	for i in 420:
		await physics_frame
		if hits.size() == 2 and rival.action == &"ready":
			opening += 1
		if rival.action == &"heavy" and rival.winding_up():
			tell += 1
		if current_scene.finished:
			break
	_check(hits == [&"cut_left", &"spin", &"heavy"], "Passive target should take the linked sweep and overhead")
	_check(opening >= 45, "Two-hit string must leave an opportunity to retaliate")
	_check(tell >= 28, "Heavy must visibly load before release")
	print("After spin: ", opening, " ready ticks. Heavy: ", tell, " wind-up ticks.")


func _guard() -> void:
	await _start()
	Input.action_press("guard")
	var blocks := 0
	var last := &""
	for i in 480:
		await physics_frame
		if fighter.action == &"block" and last != &"block":
			blocks += 1
		last = fighter.action
		if last == &"guard_break":
			break
	Input.action_release("guard")
	_check(blocks == 2 and last == &"guard_break", "Sustained guard should draw pressure until exhausted")


func _evade() -> void:
	await _start()
	for i in 75:
		await physics_frame
	fighter.request_attack(&"heavy")
	for i in 10:
		await physics_frame
	_check(rival.action == &"ready", "Partner must wait for a visible wind-up")
	for i in 5:
		await physics_frame
	_check(rival.action == &"dodge" and rival.sheet.get_stat(&"stamina") == 750.0,
			"Answer a high wind-up with a paid sidestep")
	for i in 35:
		await physics_frame
	_check(absf(partner.position.x) > 2.0 and rival.sheet.get_stat(&"hp") == 1000.0, "Evade off the line")


func _chill() -> void:
	await _start()
	# Isolate the modifier from the terrain slope and trees.
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(30, 2, 30)
	shape.shape = box
	floor_body.add_child(shape)
	floor_body.position.y = 9.0
	current_scene.add_child(floor_body)
	player.position.y = 10.01
	partner.position.y = 10.01
	rival.sheet.stats.add_modifier(StatModifier.create(&"move_speed", StatModifier.Op.MUL, 0.5), self)
	Input.action_press("move_back")
	var peak := 0.0
	for i in 135:
		await physics_frame
		peak = maxf(peak, Vector2(partner.velocity.x, partner.velocity.z).length())
	Input.action_release("move_back")
	_check(absf(peak - 3.25) < 0.1, "Half-speed sprint should reach 3.25 m/s without compounding")
	var start := partner.position.x
	_check(rival.request_dodge(Vector3.RIGHT), "A chilled fighter may still dodge")
	for i in 27:
		await physics_frame
	print("Chilled sprint ", peak, " m/s, dodge ", partner.position.x - start, " m")
	_check(absf(partner.position.x - start - 2.5) < 0.1, "Chill must preserve the committed dodge distance")
