extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/herd_previews.gd

var failed := false
var blocks := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		failed = true
		push_error(message)


func _run() -> void:
	for herd in ["horse_herd", "sheep_herd", "cattle_herd", "wolf_pack"]:
		change_scene_to_file("res://scenes/dev/" + herd + ".tscn")
		await scene_changed
		for i in 12:
			await physics_frame
		var members := current_scene.get_node("Herd").get_children()
		var player := current_scene.get_node("Player")
		var coats := {}
		for animal: HerdAnimal in members:
			coats[animal.model.coat_index] = true
			_check(player.camera.is_position_in_frustum(animal.global_position + Vector3.UP * 0.6), "Out of view " + animal.name)
		print(herd, " members ", members.size(), " coats ", coats.size())
		_check(coats.size() == members.size(), "Expected distinct preview coats")
		if herd != "wolf_pack":
			_check(members.size() == 4 and not player.opponent, "Passive herd setup")
			continue
		_check(members.size() == 2 and player.opponent != null, "Armed player and two wolves")
		player.combatant.impact.connect(func(kind):
			if kind == &"block":
				blocks += 1)
		Input.action_press("guard")
		for i in 330:
			await physics_frame
			if blocks > 0:
				break
		Input.action_release("guard")
		_check(blocks > 0 and player.combatant.sheet.get_stat(&"hp") == 1000, "Guard should stop a bite")
		for i in 220:
			await physics_frame
			if player.combatant.sheet.get_stat(&"hp") < 1000:
				break
		print("Blocks ", blocks, " HP ", player.combatant.sheet.get_stat(&"hp"))
		_check(player.combatant.sheet.get_stat(&"hp") < 1000, "Unblocked bites must damage the player")
		player.target_locked = true
		for i in 420:
			await physics_frame
			if player.combatant.action == &"ready":
				player.combatant.request_attack()
			if members.any(func(w): return w.state == &"death"):
				break
		for wolf: HerdAnimal in members:
			print(wolf.name, " HP ", wolf.combatant.sheet.get_stat(&"hp"), " ", wolf.position, " ", wolf.state)
		_check(members.any(func(w): return w.state == &"death"), "Sword must be able to kill a hostile wolf")
		_check(player.opponent.state != &"death", "Retarget the remaining wolf")
		for i in 600:
			await physics_frame
			if player.duel_over:
				break
			if player.combatant.action == &"ready":
				player.combatant.request_attack()
		_check(player.duel_over and members.all(func(w): return w.state == &"death"), "Defeating the whole pack must end combat")
		reload_current_scene()
		await scene_changed
		player = current_scene.get_node("Player")
		for i in 1200:
			await physics_frame
			if player.duel_over:
				break
		_check(player.duel_over and player.combatant.action == &"death", "Unopposed pack should defeat the player")
	print("Herd previews ", "FAILED" if failed else "passed")
	quit(1 if failed else 0)
