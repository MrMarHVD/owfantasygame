extends SceneTree
## Full controllers on terrain. Run headless at fixed 60 fps.
var failed := false


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failed = true


func run() -> void:
	change_scene_to_file("res://scenes/dev/longsword_duel.tscn")
	await scene_changed
	for i in 12:
		await physics_frame
	var player := current_scene.get_node("Player") as CharacterBody3D
	var partner := current_scene.get_node("Partner") as CharacterBody3D
	var attacker := player.get_node("Combatant") as Combatant
	var defender := partner.get_node("Combatant") as Combatant
	var swings: Array[StringName] = []
	attacker.swing.connect(func(clip): swings.append(clip))
	var attack := InputEventAction.new()
	attack.action = &"attack"
	attack.pressed = true
	partner.global_position = player.global_position + Vector3(0, 0, 1.05)
	for i in 18:
		await physics_frame
	player._unhandled_input(attack)
	for i in 28:
		await physics_frame
	check(defender.action == &"block", "Visible approach should provoke a guard")
	check(attacker.action == &"deflected", "Contact must arrest the cut")
	check(defender.sheet.get_stat(&"hp") == 1000, "Guarded hit should not damage")
	partner.set_physics_process(false)
	defender.set_guard(false)
	defender.advance(1.0)
	Input.action_press("guard")
	for i in 20:
		await physics_frame
	Input.action_release("guard")
	player._unhandled_input(attack)
	for i in 30:
		await physics_frame
	check(defender.sheet.get_stat(&"hp") == 750, "Second cut lands")
	player._unhandled_input(attack)
	for i in 39:
		await physics_frame
	check(defender.sheet.get_stat(&"hp") == 450, "Linked thrust lands once")
	check(swings == [&"cut_left", &"cut_right", &"thrust"], "Expected three swing cues")
	check(attacker.sheet.get_stat(&"stamina") == 420, "One charge per attack")
	for i in 35:
		await physics_frame
	var wounds := partner.find_children("*", "MeshInstance3D", true, false).filter(func(n): return n is Wound)
	check(wounds.size() == 2 and wounds.all(func(w): return w.mesh != null),
			"Expected two wound meshes for the linked cut and thrust, none for the block")
	print("Sword exchange ", "FAILED" if failed else "passed")
	quit(1 if failed else 0)
