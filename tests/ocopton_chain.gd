extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/ocopton_chain.gd

var _stage := Node3D.new()
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)


func _actor(x: float, z: float, faction := &"knight") -> CharacterBody3D:
	var body := CharacterBody3D.new()
	body.position = Vector3(x, 0, z)
	body.collision_layer = 8
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	shape.position.y = 1.0
	body.add_child(shape)
	var sheet := CharacterSheet.new()
	sheet.name = "CharacterSheet"
	sheet.process_ticks = false
	body.add_child(sheet)
	var fighter := Combatant.new()
	fighter.faction = faction
	fighter.name = "Combatant"
	body.add_child(fighter)
	_stage.add_child(body)
	fighter.setup(sheet)
	return body


func _wall(point: Vector3) -> StaticBody3D:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.25, 3, .1)
	shape.shape = box
	wall.position = point
	wall.add_child(shape)
	_stage.add_child(wall)
	return wall


func _hp(body: CharacterBody3D) -> float:
	return body.get_node("CharacterSheet").get_stat(&"hp")


func _run() -> void:
	root.add_child(_stage)
	_stage.position = Vector3(13, -8, 31)
	var caster := _actor(0, 0, &"skeleton")
	var primary := _actor(0, 8)
	var outside := _actor(6, 8)
	var far := _actor(4.5, 8)
	var a := _actor(-2, 8)
	var b := _actor(2.5, 9)
	var c := _actor(-3, 7)
	var hidden := _actor(0, 10)
	var ally := _actor(1, 8, &"skeleton")
	var neutral := _actor(-1, 8, &"")
	var player := _actor(-1, 7)
	player.add_to_group("player")
	_wall(Vector3(0, 1, 9))
	var sheet := caster.get_node("CharacterSheet") as CharacterSheet
	var palm := caster.global_position + Vector3(0, 1.4, .5)
	await physics_frame
	await physics_frame
	_check(not SpellRules.granted(OcoptonChain.SPELL.id) and not OcoptonChain.begin(player, caster),
			"Chain Lightning is unavailable to the player")
	_check(not OcoptonChain.begin(caster, ally), "Do not channel through a friendly primary")
	var chain := OcoptonChain.begin(caster, primary)
	_check(chain.advance(0, palm), "Release Chain Lightning")
	for victim in [primary, a, b, c]:
		_check(_hp(victim) == 936 and OcoptonHold.held(victim) and victim.has_node("Electrocution"),
				"Each of the four victims takes shock damage and becomes immobilised")
	for other in [outside, far, hidden, ally, neutral, player]:
		_check(_hp(other) == 1000 and not OcoptonHold.held(other),
				"Exclude blocked, excess, allied, unaffiliated and player bystanders")
	_check(chain._beam.visible and chain._forks._mesh.get_surface_count() > 0 and caster.has_node("LightningArc"),
			"Channel should project a main arc, branches and sound")
	chain.advance(.51, palm)
	_check(sheet.get_stat(&"mana") == 73 and _hp(c) == 808, "Pay once per pulse across all four bodies")
	a.free()
	await physics_frame
	chain.advance(.25, palm)
	_check(_hp(far) == 936 and OcoptonHold.held(far), "A freed secondary opens one slot on the next pulse")
	var wall := _wall(Vector3(0, 1, 4))
	await physics_frame
	await physics_frame
	_check(not chain.advance(.01, palm) and not caster.has_node("LightningArc"), "A wall cuts a channel immediately")
	var flash := _stage.get_node_or_null("ReturnStroke") as LightningBoltFX
	_check(flash and flash.visible and flash._span < 4.0, "The final arc grounds on the near face of the wall")
	chain.stop()
	for victim in [primary, b, c, far]:
		_check(not OcoptonHold.held(victim), "Broken beam releases every hold before the next pulse")
	wall.free()
	await physics_frame
	chain = OcoptonChain.begin(caster, primary)
	_check(chain.advance(0, palm), "Can reconnect after losing cover")
	sheet.tags.add_tag(&"state.silenced")
	_check(not chain.advance(.01, palm) and not OcoptonHold.held(primary), "Silence releases the victims")
	sheet.tags.remove_tag(&"state.silenced")
	sheet.stats.set_base_value(&"mana", 10)
	chain = OcoptonChain.begin(caster, primary)
	var before := _hp(primary)
	_check(not chain.advance(.26, palm) and _hp(primary) == before - 64 and sheet.get_stat(&"mana") == 1,
			"Stop before an unpaid pulse")
	sheet.stats.set_base_value(&"mana", 100)
	chain = OcoptonChain.begin(caster, primary)
	_check(chain.advance(0, palm), "Begin another discharge")
	primary.free()
	_check(not chain.advance(.01, palm) and not OcoptonHold.held(b), "Removing primary releases surviving links")
	await physics_frame
	var isolated := _actor(-14, 8)
	await physics_frame
	sheet.stats.set_base_value(&"mana", 100)
	chain = OcoptonChain.begin(caster, isolated)
	_check(not chain.advance(3.0, palm) and _hp(isolated) == 360 and sheet.get_stat(&"mana") == 10
			and not OcoptonHold.held(isolated), "A long tick must stop at ten paid pulses and release the victim")
	_stage.free()
	print("Ocopton Chain Lightning ", "failed" if _failed else "passed")
	quit(int(_failed))
