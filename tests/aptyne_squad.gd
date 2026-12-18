extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/aptyne_squad.gd -- 2
## One round tests both squad sizes at close and medium range. The optional
## argument controls how many rounds to play with different kits and seeds.
## First two rounds use lines, rounds three and four add a crescent and wedge.
## The regression floor is three victories per four battles overall.

const LIMIT_SECONDS := 45
const FORMATIONS := ["line", "line", "crescent", "wedge"]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var rounds := 2 if args.is_empty() else maxi(1, args[0].to_int())
	var wins := 0
	for round_index in rounds:
		for count in [5, 4]:
			for distance in [4, 12]:
				var trial_seed: int = 7301 + round_index * 100 + count * 10 + distance
				if await _fight(trial_seed, count, distance, FORMATIONS[round_index % FORMATIONS.size()]):
					wins += 1
	print("Aptyne squad wins %d/%d" % [wins, 4 * rounds])
	quit(int(wins < 3 * rounds))


func _fight(trial_seed: int, count: int, distance: int, formation: String) -> bool:
	seed(trial_seed)
	var arena := FighterSpawner.new()
	arena._kit_salt = trial_seed
	root.add_child(arena)
	arena.set_physics_process(false) # No player streaming radius in this flat arena.
	var floor_body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400, 1, 400)
	collider.shape = box
	collider.position.y = -0.5
	floor_body.add_child(collider)
	arena.add_child(floor_body)

	var caster := AptyneCaster.new()
	caster.appearance_seed = trial_seed
	caster.position.y = 0.08
	arena.add_child(caster)
	var knights: Array[FactionFighter] = []
	var kits := ""
	for i in count:
		var knight := arena._fighter(&"knight", trial_seed * 10 + i) as FactionFighter
		knight.faction = &"knight"
		var slot := i - (count - 1) * 0.5
		var angle := 0.0
		knight.position = Vector3(slot * 1.8, 0.08, distance)
		if formation == "crescent":
			angle = deg_to_rad(120.0) * slot / (count - 1)
			knight.position = Vector3(0, 0.08, distance).rotated(Vector3.UP, angle)
		elif formation == "wedge":
			knight.position.z += absf(slot) * 1.75
		knight.get_node("Model").rotation.y = PI + angle
		arena.add_child(knight)
		FighterSpawner.LOADOUT.outfit(knight)
		knights.append(knight)
		kits += String(knight.weapon_kind).left(1)

	var elapsed := 0.0
	var remaining := count
	var group_hp := 0.0
	var rate := Engine.physics_ticks_per_second
	for frame in LIMIT_SECONDS * rate:
		await physics_frame
		remaining = 0
		group_hp = 0.0
		for knight in knights:
			if is_instance_valid(knight) and knight.combatant.action != &"death":
				remaining += 1
				group_hp += knight.combatant.sheet.get_stat(&"hp")
		elapsed = float(frame + 1) / rate
		if remaining == 0 or caster.combatant.action == &"death":
			break
	var hp := caster.combatant.sheet.get_stat(&"hp")
	var won := remaining == 0 and hp > 0
	print("seed=%d squad=%s %s range=%dm %.1fs aptyne=%d knights=%d hp=%d %s" % [
			trial_seed, kits, formation, distance, elapsed, hp, remaining, group_hp, "WIN" if won else "LOSS"])
	arena.queue_free()
	await process_frame
	return won
