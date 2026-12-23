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
	# Manual aim has no target lead or impact until the second press.
	var point := Vector3(0, 0, 4)
	var line := lashes.footprint(point, &"cleave")
	_check(line.size() == 2 and not lashes.active and not lashes._stroke.is_visible_in_tree(),
			"Preview an empty patch of ground without beginning a strike")
	_check(lashes.begin_at(point, &"cleave") and lashes._start == line[0] and lashes._end == line[1]
			and lashes.width(&"cleave") == lashes._width, "Cleave matches the preview")
	lashes.cancel()
	_check(not lashes.begin_at(foe.position, &"bind") and not lashes.begin_at(ally.position, &"bind", ally),
			"A bind requires one hostile target")
	_check(lashes.begin_at(foe.position, &"bind", foe) and lashes._victim == foe, "Bind the selected foe")
	lashes.cancel()
	_check(lashes.footprint(flank.position, &"impale").is_empty()
			and not lashes.begin_at(flank.position, &"impale"), "Reject a point behind cover")
	_check(not lashes.begin_at(Vector3.BACK * 9, &"cleave"), "Reject a distant cleave")
	var aim := flank.position * .25
	var thrust := lashes.footprint(aim, &"impale")
	_check(lashes.begin_at(aim, &"impale") and lashes._end == thrust[1] and lashes._end.z < 2.5,
			"Impale stops at the same obstacle as its preview")
	lashes.cancel()
	_check(lashes.begin(foe, &"cleave"), "Begin a broadside")
	lashes.advance(Tentacles.WINDUP - .01)
	_check(_hp(foe) == 1000 and lashes._stroke._mark.visible, "Warn before cutting")
	lashes.advance(lashes._move.active + .01)
	_check(_hp(foe) == 675 and _hp(flank) == 1000 and _hp(behind) == 1000 and _hp(ally) == 1000,
			"Only opponents on the exposed stripe take damage")
	lashes.advance(Tentacles.RECOVERY + .01)
	_check(not lashes.active and not lashes._stroke.visible, "Finish recovery")
	for frame in 22:
		await physics_frame
	var start := Vector3(0, 0, 5)
	_check(foe.position.x < -.7 and foe.position.z > 6.8 and is_equal_approx(foe.position.distance_to(start), 2.25),
			"Cleave carries the target diagonally across the arc")
	_check(flank.position.is_equal_approx(Vector3(1.8, 0, 5)), "Cover prevents displacement")
	foe.position = start
	cover.free()
	var wall := _block(Vector3(1.8, 1, 6.2), Vector3(1.8, 2, .18))
	await physics_frame
	_check(lashes.begin(foe, &"cleave"), "Repeat a cleave")
	for i in 132:
		lashes.advance(1.0 / 60.0)
	_check(_hp(foe) == 350 and _hp(flank) == 675, "Exactly one hit on each exposed target")
	for frame in 22:
		await physics_frame
	_check(is_equal_approx(foe.position.distance_to(start), 2.25) and flank.position.z > 5.4
			and flank.position.z < 6.1, "Apply one impulse per target and stop at walls")
	wall.free()
	foe.position = start
	flank.position = Vector3(1.8, 0, 5)
	await physics_frame
	_check(lashes.begin(behind, &"bind"), "Begin a snare")
	lashes.advance(Tentacles.WINDUP + .01)
	_check(OcoptonHold.held(behind) and _hp(behind) == 885, "Attach the victim to the coil")
	lashes.cancel()
	_check(not OcoptonHold.held(behind), "Interrupting the attack releases the victim")
	_check(lashes.begin(behind, &"bind"), "Repeat after interruption")
	for i in 255:
		lashes.advance(1.0 / 60.0)
	_check(not OcoptonHold.held(behind) and _hp(behind) == 770, "Release after a finite grip")
	_check(lashes.begin(behind, &"bind"), "The mark commits before impact")
	behind.position.x = -2.0
	lashes.advance(2.2)
	_check(not OcoptonHold.held(behind) and _hp(behind) == 770, "Side-stepping evades a bind")
	behind.position.x = 0.0
	await physics_frame
	_check(lashes.begin(behind, &"bind"), "Target in clear sight")
	cover = _block(Vector3(0, 1.0, 2.0), Vector3(2.0, 2.0, .25))
	await physics_frame
	lashes.advance(2.2)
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
	_check(lashes.begin(flank, &"impale"), "Thrust into the raised guard")
	lashes.advance(2.2)
	_check(_hp(flank) == 675 and not flank.has_node(^"ShadowImpulse"), "A blocked thrust cannot push")
	boss.combatant.advance(1.0, true)
	_check(lashes.begin(foe, &"impale"), "Begin a line thrust")
	lashes.advance(2.2)
	_check(_hp(foe) == 0 and _hp(behind) == 360 and _hp(flank) == 675, "Pierce the line without hitting flanks")
	for frame in 22:
		await physics_frame
	_check(behind.position.is_equal_approx(Vector3(0, 0, 11.05)), "Impale drives a surviving victim straight back")
	stage.free()
	await process_frame
	print("Ocopton tentacles ", "FAILED" if failed else "passed")
	quit(int(failed))
