extends SceneTree
## Measure time between centreline keys at fixed 60 fps with no target in reach.
var failed := false


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	for chain in [false, true]:
		change_scene_to_file("res://scenes/dev/longsword_duel.tscn")
		await scene_changed
		var player := current_scene.get_node("Player")
		current_scene.get_node("Partner").set_physics_process(false)
		for i in 12:
			await physics_frame
		var fighter: Combatant = player.combatant
		var attack := InputEventAction.new()
		attack.action = &"attack"
		attack.pressed = true
		var frames: Array[int] = []
		var clips := [&"cut_left", &"cut_right", &"thrust", &"cut_left"]
		var centers := [0.38, 0.36, 0.46, 0.38]
		for frame in 240:
			if fighter.action == &"ready" or (chain and frames.size() < 3):
				player._unhandled_input(attack)
			await physics_frame
			var index := frames.size()
			if fighter.action == clips[index] and fighter.elapsed + 0.00001 >= centers[index]:
				frames.append(frame)
				if frames.size() == 4:
					break
		print("Buffered " if chain else "Repeated ", frames)
		if frames.size() != 4:
			failed = true
			continue
		for i in 3:
			var gap := frames[i + 1] - frames[i]
			var expected := [32, 39, 33] if chain else [37, 44, 38]
			if abs(gap - expected[i]) > 1:
				push_error("Unexpected cadence")
				failed = true
			print("Gap ", gap, " ticks (", snappedf(gap / 60.0, 0.001), " s)")
		for i in 45:
			await physics_frame
	quit(1 if failed else 0)
