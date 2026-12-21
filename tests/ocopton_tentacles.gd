extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/ocopton_tentacles.gd

const Tentacles := preload("res://scripts/characters/ocopton_tentacles.gd")
const PARTNER := preload("res://scenes/characters/sparring_partner.tscn")
var stage := Node3D.new()
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		failed = true


func _fighter(x: float, z: float, faction := &"knight") -> FactionFighter:
	var body := PARTNER.instantiate() as CharacterBody3D
	body.set_script(FactionFighter)
	body.faction = faction
	body.position = Vector3(x, 0, z)
	stage.add_child(body)
	body.set_physics_process(false)
	return body


func _block(at: Vector3, size: Vector3) -> StaticBody3D:
	var wall := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.shape = box
	wall.add_child(collider)
	wall.position = at
	stage.add_child(wall)
	return wall


func _hp(body: FactionFighter) -> float:
	return body.combatant.sheet.get_stat(&"hp")


func _run() -> void:
	root.add_child(stage)
	_block(Vector3.DOWN, Vector3(40, 2, 40))
	var boss := _fighter(0, 0, &"skeleton")
	var lashes := Tentacles.new()
	boss.add_child(lashes)
	lashes.setup(boss)
	_check(not Tentacles.Trail.SHADOW.get_shader_uniform_list().is_empty(), "Compile tendril shader")
	_check(not Tentacles.Trail.MARK.get_shader_uniform_list().is_empty(), "Compile warning shader")
	var foe := _fighter(0, 5.0)
	var flank := _fighter(1.8, 5.0)
	var behind := _fighter(0, 7.9)
	var ally := _fighter(-1.5, 5.0, &"skeleton")
	var cover := _block(Vector3(.95, 1.0, 2.5), Vector3(.66, 2.0, .18))
	await physics_frame
	await physics_frame
	_check(not lashes.begin(ally, &"bind") and not lashes.begin(flank, &"impale"), "Reject allies and cover")
	_check(lashes.begin(foe, &"cleave"), "Begin a broadside")
	lashes.advance(Tentacles.WINDUP - .01)
	_check(_hp(foe) == 1000 and lashes._stroke._mark.visible, "Warn before cutting")
	lashes.advance(.26)
	_check(_hp(foe) == 675 and _hp(flank) == 1000 and _hp(behind) == 1000 and _hp(ally) == 1000,
			"Only opponents on the exposed stripe take damage")
	lashes.advance(.45)
	_check(not lashes.active and not lashes._stroke.visible, "Finish recovery")
	cover.free()
	await physics_frame
	_check(lashes.begin(foe, &"cleave"), "Repeat a cleave")
	for i in 96:
		lashes.advance(1.0 / 60.0)
	_check(_hp(foe) == 350 and _hp(flank) == 675, "Exactly one hit on each exposed target")
	_check(lashes.begin(behind, &"bind"), "Begin a snare")
	lashes.advance(Tentacles.WINDUP + .01)
	_check(OcoptonHold.held(behind) and _hp(behind) == 885, "Attach the victim to the coil")
	lashes.cancel()
	_check(not OcoptonHold.held(behind), "Interrupting the attack releases the victim")
	_check(lashes.begin(behind, &"bind"), "Repeat after interruption")
	for i in 230:
		lashes.advance(1.0 / 60.0)
	_check(not OcoptonHold.held(behind) and _hp(behind) == 770, "Release after a finite grip")
	_check(lashes.begin(behind, &"bind"), "The mark commits before impact")
	behind.position.x = -2.0
	lashes.advance(1.5)
	_check(not OcoptonHold.held(behind) and _hp(behind) == 770, "Side-stepping evades a bind")
	behind.position.x = 0.0
	await physics_frame
	_check(lashes.begin(behind, &"bind"), "Target in clear sight")
	cover = _block(Vector3(0, 1.0, 2.0), Vector3(2.0, 2.0, .25))
	await physics_frame
	lashes.advance(1.5)
	_check(not OcoptonHold.held(behind) and _hp(behind) == 770, "Late cover stops the coil")
	cover.free()
	await physics_frame
	flank.model.rotation.y = PI
	flank.combatant.advance(1.0, true)
	flank.combatant.set_guard(true)
	_check(lashes.begin(flank, &"bind"), "Aim at raised guard")
	lashes.advance(Tentacles.WINDUP + .01)
	_check(not OcoptonHold.held(flank) and _hp(flank) == 675 and not lashes.active,
			"A guarded snare glances away")
	boss.combatant.advance(1.0, true)
	_check(lashes.begin(foe, &"impale"), "Begin a line thrust")
	lashes.advance(1.5)
	_check(_hp(foe) == 0 and _hp(behind) == 360 and _hp(flank) == 675, "Pierce the line without hitting flanks")
	stage.free()
	await process_frame
	print("Ocopton tentacles ", "FAILED" if failed else "passed")
	quit(int(failed))
