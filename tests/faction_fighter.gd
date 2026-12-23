extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/faction_fighter.gd

const PARTNER := preload("res://scenes/characters/sparring_partner.tscn")
const FIGHTER := preload("res://scripts/characters/faction_fighter.gd")

var failed := false
var arena := Node3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failed = true


func _box(where: Vector3, size: Vector3, layer: int) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.position = where
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.shape = box
	body.add_child(collider)
	arena.add_child(body)


func _fighter(side: StringName, where: Vector3, number: int) -> FactionFighter:
	var actor := PARTNER.instantiate() as CharacterBody3D
	actor.set_script(FIGHTER)
	actor.position = where + Vector3.UP * 0.03
	actor.faction = side
	actor.fighter_seed = number
	arena.add_child(actor)
	actor.model.unequip(PlayerAppearance.Slot.CHEST)
	actor.model.unequip(PlayerAppearance.Slot.CLOAK)
	return actor as FactionFighter


func _run() -> void:
	root.add_child(arena)
	_box(Vector3.DOWN, Vector3(36, 2, 36), 1)
	var knight := _fighter(&"knight", Vector3(0, 0, -4), 7)
	var ally := _fighter(&"knight", Vector3(0, 0, -2.5), 8)
	for frame in 20:
		await physics_frame
	_check(knight.target == null and ally.target == null, "Allies should wait without attacking")
	_check(knight.animator.blade_segment().size() == 2, "Longsword was not drawn")
	_check(knight.collision_mask & 8 != 0, "Fighters should collide")
	knight.combatant.request_attack(&"light")
	for frame in 45:
		await physics_frame
	_check(ally.combatant.sheet.get_stat(&"hp") == 1000.0, "Allied swing damaged teammate")
	ally.queue_free()
	await process_frame

	# A chest-high obstacle allows vision but blocks cuts and travel.
	_box(Vector3(0, 0.75, 0), Vector3(1.45, 1.50, 0.6), 2)
	var skeleton := _fighter(&"skeleton", Vector3(0, 0, 4), 9)
	skeleton.model.rotation.y = PI
	_check(not skeleton.combatant.has_blood, "Bone must not bleed")
	var acquired := false
	var clearance := 0.0
	for frame in 1800:
		await physics_frame
		if knight.target == skeleton and skeleton.target == knight:
			acquired = true
		for actor: FactionFighter in [knight, skeleton]:
			if absf(actor.position.z) < 0.3:
				clearance = maxf(clearance, absf(actor.position.x))
		if knight.combatant.action == &"death" or skeleton.combatant.action == &"death":
			break
	_check(acquired, "Opposing factions did not engage")
	_check(clearance >= 1.0, "Neither fighter skirted the barrier")
	var victim := knight if knight.combatant.action == &"death" else skeleton
	var survivor := skeleton if victim == knight else knight
	for frame in 75:
		await physics_frame
	_check(victim.combatant.action == &"death", "Opponents should fight to a conclusion")
	_check(victim.get_node("CollisionShape3D").disabled, "Dead fighter should release upright collision")
	var ragdoll := false
	for child in victim.get_children():
		if child is HumanoidRagdoll:
			ragdoll = true
	_check(ragdoll, "Defeated actor must use the articulated ragdoll")
	_check(survivor.target == null and survivor.combatant.action == &"ready", "Winner must stand down")
	_check(knight.get_node("BladeAudio/BladeTrace").layers == 1, "Observer camera must see NPC steel")
	await _shore()
	arena.queue_free()
	await process_frame
	arena = Node3D.new()
	root.add_child(arena)
	await _alcove()
	arena.queue_free()
	await process_frame
	print("Faction actors ", "FAILED" if failed else "passed")
	quit(1 if failed else 0)

## Brake a committed combat step even when its authored travel crosses a bank.
func _shore() -> void:
	var lake: Dictionary = WorldGen.lakes_in_rect(Rect2(-2048, -2048, 4096, 4096))[0]
	var bank := Vector3(lake.center.x, 0, lake.center.y)
	while WorldGen.get_water_depth(bank.x, bank.z) > 0:
		bank.x += 0.1
	_box(bank + Vector3.DOWN, Vector3(10, 2, 10), 1)
	var diver := _fighter(&"knight", bank + Vector3.RIGHT, 10)
	for frame in 5:
		await physics_frame
	diver.combatant.request_dodge(Vector3.LEFT)
	for frame in 30:
		await physics_frame
	_check(diver.position.x < bank.x + 0.6, "Actor never approached the bank")
	_check(WorldGen.get_water_depth(diver.position.x, diver.position.z) == 0, "Actor dodged into a lake")


## Looking over the closed end of a shallow U, back out before flanking.
func _alcove() -> void:
	_box(Vector3.DOWN, Vector3(36, 2, 36), 1)
	_box(Vector3(0, 0.75, 0), Vector3(4.6, 1.50, 0.4), 2)
	for side in [-1, 1]:
		_box(Vector3(side * 2.1, 0.75, -1.2), Vector3(0.4, 1.50, 2.4), 2)
	var knight := _fighter(&"knight", Vector3(0, 0, -1), 12)
	var skeleton := _fighter(&"skeleton", Vector3(0, 0, 2.25), 13)
	skeleton.set_physics_process(false)
	var escaped := false
	for frame in 600:
		await physics_frame
		if knight.position.z < -2.69:
			escaped = true
		if skeleton.combatant.sheet.get_stat(&"hp") < 1000.0:
			break
	_check(escaped, "Fighter must back out of shallow enclosure")
	_check(skeleton.combatant.sheet.get_stat(&"hp") < 1000.0, "Fighter failed to reach the opponent")
