extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/dragon_cycle.gd

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, detail: String) -> void:
	if not ok:
		_failed = true
		push_error(detail)


func _run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var floor_body := StaticBody3D.new()
	var ground := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(260, 1, 260)
	ground.shape = box
	ground.position.y = -0.5
	floor_body.add_child(ground)
	stage.add_child(floor_body)
	var actor := RedDragon.new()
	stage.add_child(actor)
	if not actor.pose.player or not actor.pose.skeleton:
		_check(false, "Missing dragon animations")
		quit(1)
		return
	var seen := {}
	var burns := {}
	var highest := 0.0
	var max_step := 0.0
	var previous := actor.position
	var touchdown := false
	for frame in 35 * Engine.physics_ticks_per_second:
		await physics_frame
		var clip := actor.pose.player.current_animation
		if clip:
			seen[clip] = true
		highest = maxf(actor.position.y, highest)
		max_step = maxf(previous.distance_to(actor.position), max_step)
		previous = actor.position
		if actor.state == &"landing" and actor.state_time > 2.0:
			touchdown = actor.position.length() < 0.08
		if actor.fire_strength > 0.8:
			var forward := actor.pose.direction
			if not forward.is_normalized() or forward.y >= 0.0:
				_check(false, "Fire must point down from the jaw")
				break
			burns[clip] = maxf(burns.get(clip, 0.0), actor._fire._reach)
	for clip in DragonPose.CLIPS:
		_check(seen.has(clip), "Missing clip " + clip)
	_check(burns.has("breath") and burns.has("air_breath"), "Ground and airborne jets")
	for attack in ["breath", "air_breath"]:
		_check(burns.get(attack, 0.0) >= DragonFire.RANGE * 0.95, "Short fire sweep in " + attack)
	_check(highest > 18.0 and max_step < 24.0 / Engine.physics_ticks_per_second, "Continuous ascent")
	_check(touchdown and actor.state == &"idle", "Return to home and settle")
	stage.free()
	await process_frame
	print("Dragon cycle ", seen.keys(), "  altitude ", highest)
	quit(int(_failed))
