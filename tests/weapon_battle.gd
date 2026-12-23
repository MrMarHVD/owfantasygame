extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/weapon_battle.gd
## Append -- --balance to play every pairing across six starting distances.
## The controllers choose their own movements, defences and shots.

const PARTNER := preload("res://scenes/characters/sparring_partner.tscn")
const KITS := [&"longsword", &"shortsword", &"battleaxe", &"bow"]
const DISTANCES := [1.8, 3.5, 6.0, 10.0, 15.0, 21.0]

var _failed := false
var _hits := {}
var _trial := ""


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, why: String) -> void:
	if not ok:
		_failed = true
		push_error(_trial + " " + why)


func _run() -> void:
	var ground := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	# A prolonged chase must not end at the edge of the test floor.
	box.size = Vector3(512, 1, 512)
	collider.shape = box
	ground.add_child(collider)
	ground.position.y = -0.5
	root.add_child(ground)

	var balance := "--balance" in OS.get_cmdline_user_args()
	for i in KITS.size():
		for j in range(0 if balance else i, KITS.size()):
			var wins := {}
			var seconds := 0.0
			var distances := DISTANCES if balance else [15.0 if KITS[j] == &"bow" else 6.0]
			for n in distances.size():
				var number := 8100 + 100 * i + 10 * j + n
				var result := await _fight([KITS[i]], [KITS[j]], distances[n], number)
				wins[result.winner] = wins.get(result.winner, 0) + 1
				seconds += result.seconds
			print("Knight ", KITS[i], " vs skeleton ", KITS[j], " ", wins,
					", mean seconds ", snappedf(seconds / distances.size(), 0.01))

	for kit in KITS:
		_check(_hits.has(kit), "No damaging hits from " + String(kit))
	print("Duel hits ", _hits)
	# Put the archers behind allies. Use the live armoured rigs, including
	# the mage, and let survivors find new targets after their first kill.
	var mixed := await _fight(KITS, [&"battleaxe", &"shortsword", &"longsword", &"bow", &"mage"], 9.0, 9200)
	print("Mixed battle ", mixed)
	quit(int(_failed))


func _spawn(side: StringName, kit: StringName, number: int, where: Vector3) -> FactionFighter:
	var actor := PARTNER.instantiate() as CharacterBody3D
	actor.set_script(FactionFighter)
	actor.faction = side
	actor.fighter_seed = number
	actor.is_mage = kit == &"mage"
	if not actor.is_mage:
		actor.weapon_kind = kit
	actor.position = where
	current_scene.add_child(actor)
	actor.model.rotation.y = PI if where.z > 0.0 else 0.0
	ArmorLoadout.outfit(actor)
	if not actor.is_mage:
		_check(actor.combatant.weapon_kind == kit, "Incorrect weapon on " + String(side))
	actor.combatant.struck.connect(_struck.bind(side))
	return actor as FactionFighter


func _struck(attacker: Combatant, _point: Vector3, _direction: Vector3, _kind: StringName,
		damage: float, side: StringName) -> void:
	_check(attacker.faction != side, "Friendly hit on " + String(side))
	if damage > 0:
		var kit: StringName = attacker.weapon_kind
		_hits[kit] = _hits.get(kit, 0) + 1


func _fight(knights: Array, skeletons: Array, distance: float, number: int) -> Dictionary:
	_trial = "%s vs %s, %.1f m, seed %d" % [knights, skeletons, distance, number]
	var arena := Node3D.new()
	root.add_child(arena)
	current_scene = arena
	var fighters: Array[FactionFighter] = []
	for i in maxi(knights.size(), skeletons.size()):
		var z := distance * 0.5 + (3.0 if i >= 3 else 0.0)
		var x := 0.0 if knights.size() == 1 else (i % 3 - 1) * 2.4
		if i < knights.size():
			fighters.append(_spawn(&"knight", knights[i], number + i * 2, Vector3(x, 0.04, -z)))
		if i < skeletons.size():
			fighters.append(_spawn(&"skeleton", skeletons[i], number + i * 2 + 1, Vector3(x, 0.04, z)))

	var living := {}
	var ticks := 0
	while ticks < 45 * Engine.physics_ticks_per_second:
		await physics_frame
		ticks += 1
		living.clear()
		for actor in fighters:
			if actor.combatant.action != &"death":
				living[actor.faction] = true
		if living.size() < 2:
			break
	if living.size() > 1:
		for actor in fighters:
			if actor.combatant.action == &"death":
				continue
			var kit := &"mage" if actor.is_mage else actor.weapon_kind
			print(actor.faction, " ", kit, " ", actor.position, " HP ", actor.combatant.sheet.get_stat(&"hp"),
					" action ", actor.combatant.action, " target ", actor.target)
		_check(false, "Fight stalled")
	# Clear the whole arena, including arrows, between rounds.
	arena.queue_free()
	await process_frame
	return {"winner": living.keys()[0] if living.size() == 1 else &"draw",
			"seconds": float(ticks) / Engine.physics_ticks_per_second}
