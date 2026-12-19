extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/fighter_senses.gd

class Fighter extends CharacterBody3D:
	var fighter_seed := 1
	var faction: StringName
	var model := Node3D.new()
	var combatant := Combatant.new()
	var target: CharacterBody3D
	var senses := FighterSenses.new()

	func _ready() -> void:
		add_child(model)
		add_child(combatant)
		senses.setup(self)


var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failed = true


func _fighter(faction: StringName, x: float, z: float) -> Fighter:
	var fighter := Fighter.new()
	fighter.faction = faction
	fighter.position = Vector3(x, 0, z)
	root.add_child(fighter)
	return fighter


func _run() -> void:
	var knight := _fighter(&"knight", 0, 0)
	var eyes := knight.senses
	var ally := _fighter(&"knight", 1, 0)
	var player := CharacterBody3D.new()
	root.add_child(player)
	player.add_to_group(&"player")
	eyes.hurt_by(player)
	eyes.hurt_by(ally)
	var foe := _fighter(&"skeleton", 0, -15)
	await physics_frame
	_check(eyes.update(0.4) == null and not eyes.searching, "Ignore allies, player and distant foes behind")
	knight.combatant.projectile_hit.emit(foe, Vector3.BACK)
	_check(eyes.update(0.01) == null and eyes.searching and eyes.last_known == Vector3.FORWARD * 6.0,
			"Investigate incoming fire without knowing the shooter's location")
	knight.model.rotation.y = PI
	_check(eyes.update(0.4) == foe, "Spot the mage once facing the incoming shot")
	knight.model.rotation.y = 0.0
	foe.position.z = 30
	_check(eyes.update(0.4) == null, "Limit visual range")
	foe.position = Vector3(15, 0, 0)
	_check(eyes.update(0.4) == null, "A distant foe at the flank starts outside the visual field")
	_check(eyes.update(0.4, 0.45) == foe, "Looking around can reveal an enemy at the flank")
	foe.position = Vector3(0, 0, -5)
	_check(eyes.update(0.4) == foe, "Sense a nearby foe approaching from behind")
	foe.position.z = 17
	_check(eyes.update(0.4) == foe, "Recognise a distant opponent ahead")
	var seen := foe.position

	var cover := StaticBody3D.new()
	cover.collision_layer = 2
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(8, 3, 0.5)
	shape.shape = box
	cover.add_child(shape)
	cover.position.z = 2.0
	root.add_child(cover)
	await physics_frame
	_check(eyes.update(0.07) == foe, "See an exposed head above low cover")
	cover.position.y = 1.0
	foe.position = Vector3(1, 0, 5)
	await physics_frame
	_check(eyes.update(0.07) == null and eyes.searching and eyes.last_known == seen,
			"Lose contact behind solid cover, pursue last sighting only")
	_check(eyes.update(0.4) == null and eyes.last_known == seen, "Proximity must not reveal hidden motion")
	_check(eyes.update(4.0) == null and not eyes.searching, "Give up after losing the trail")

	foe.velocity = Vector3.RIGHT * 3.0
	foe.move_and_slide()
	_check(eyes.update(0.4) == null and eyes.searching and eyes.last_known.distance_to(foe.position) < 1.5,
			"Investigate nearby footsteps behind a wall without attacking")
	cover.free()
	await physics_frame
	_check(eyes.update(0.4) == foe and not eyes.searching, "Resume pursuit on reacquisition")

	var second := _fighter(&"skeleton", -1, 4.8)
	_check(eyes.update(0.4) == foe, "Stay committed despite a marginally closer opponent")
	ally.target = foe
	_check(eyes.update(0.4) == second, "Pick the unengaged foe instead of crowding an ally")
	ally.target = null
	foe.position = Vector3(1, 0, 2.7)
	second.position.z = 2.4
	foe.velocity = Vector3.FORWARD * 3.0
	foe.model.rotation.y = PI
	foe.move_and_slide()
	_check(eyes.update(0.4) == foe, "A charging attacker can take priority")
	foe.position.z = 6
	_check(eyes.update(0.4) == second, "Turn back to a foe within striking distance")
	foe.position.z = 3.0
	eyes.hurt_by(foe)
	_check(eyes.update(0.01) == foe, "Respond promptly to a new attacker")
	foe.combatant.action = &"death"
	_check(eyes.update(0.01) == second, "Retarget promptly when the foe falls")
	second.free()
	_check(eyes.update(0.01) == null and not eyes.searching, "Discard a removed target")
	# The same wall leaves a standing head exposed but screens a cowering civilian.
	knight.free()
	ally.free()
	foe.free()
	var sentry := _fighter(&"skeleton", 0, -6)
	var villager := load("res://scenes/characters/villager.tscn").instantiate() as Villager
	root.add_child(villager)
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	floor_shape.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(floor_shape)
	root.add_child(floor_body)
	var wall := StaticBody3D.new()
	wall.collision_layer = 2
	var screen := CollisionShape3D.new()
	screen.shape = box
	wall.add_child(screen)
	wall.position.z = -1.0
	root.add_child(wall)
	await physics_frame
	await physics_frame
	_check(sentry.senses.update(.4) == villager, "Oreum sees a standing villager above low cover")
	villager.combatant.attacked.emit(sentry.position, sentry)
	for frame in 30:
		await physics_frame
	_check(villager.fear.state == Villager.Fear.State.COWER and sentry.senses.update(.4) == null
			and sentry.senses.searching, "A crouched villager should break sight behind the wall")
	wall.free()
	await physics_frame
	_check(sentry.senses.update(.4) == villager, "Oreum can see an exposed cowering villager")
	print("Fighter senses ", "FAILED" if failed else "passed")
	quit(1 if failed else 0)
