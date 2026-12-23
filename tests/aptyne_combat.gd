extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/aptyne_combat.gd
## Exercise the offensive rotation, interruption and the wounded decision.

const PARTNER := preload("res://scenes/characters/sparring_partner.tscn")

var _stage := Node3D.new()
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(value: bool, detail: String) -> void:
	if not value:
		_failed = true
		push_error(detail)


func _fighter(faction: StringName, distance: float) -> FactionFighter:
	var body := PARTNER.instantiate() as CharacterBody3D
	body.set_script(FactionFighter)
	body.position.z = distance
	body.faction = faction
	_stage.add_child(body)
	body.set_physics_process(false)
	return body


func _run() -> void:
	root.add_child(_stage)
	var floor_body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80, 1, 80)
	collider.shape = box
	collider.position.y = -0.5
	floor_body.add_child(collider)
	_stage.add_child(floor_body)

	await _test_lightning()
	var actor := AptyneCaster.new()
	# Test the other attacks without a random bolt replacing Fireball.
	actor._cooldowns[AptyneCaster.BOLT] = 10.0
	actor.appearance_seed = 52
	actor.position.y = 0.03
	_stage.add_child(actor)
	var ally := _fighter(&"skeleton", 7.0)
	var bystander := _fighter(&"", 15.0)
	bystander.remove_from_group(FighterSenses.GROUP)
	var knight := _fighter(&"knight", 21.0)
	var victim := knight.combatant.sheet
	var sheet := actor.combatant.sheet
	var mana := sheet.get_stat(&"mana")
	_check(sheet.get_stat(&"hp") == AptyneCaster.HEALTH, "Start at full health")
	_check(mana == 1000.0 and sheet.get_stat(&"max_mana") == mana, "Full Aptyne mana reserve")
	_check(victim.get_stat(&"max_mana") == 100.0, "Knights retain ordinary mana")

	await _charge(actor)
	_check(actor.target == knight, "Aptyne must pick the opposing knight")
	_check(sheet.get_stat(&"mana") == mana, "Wait for release to charge mana")
	var windup := actor.position
	await _release(actor)
	_check(actor.position.distance_to(windup) > 0.35, "Glide while aiming the lance")
	_check(sheet.get_stat(&"mana") >= mana - 24.0 and sheet.get_stat(&"mana") < mana - 23.0,
			"Pay normal lance cost from the larger reserve")
	_check(victim.get_stat(&"hp") == 640.0, "Pierce the line with Spark Lance")
	_check(ally.combatant.sheet.get_stat(&"hp") == 1000.0, "Exempt fellow Oreum")
	_check(bystander.combatant.sheet.get_stat(&"hp") == 1000.0, "Exempt unaffiliated bystanders")
	ally.queue_free()
	bystander.queue_free()

	knight.position = actor.position + Vector3.BACK * 11.0
	await _charge(actor)
	await _release(actor)
	for i in 60:
		await physics_frame
	_check(victim.tags.has_tag(&"burning"), "Apply Fireball at medium range")
	knight.position = actor.position + Vector3.BACK * 3.5
	await _charge(actor)
	await _release(actor)
	_check(victim.tags.has_tag(&"chilled"), "Chill an advancing enemy with Ice Storm")
	knight.queue_free()

	var next := _fighter(&"knight", 14.0)
	await _charge(actor)
	mana = sheet.get_stat(&"mana")
	SpellRules.hit(next.combatant.sheet, actor.combatant, sheet.database.get_spell(&"hush"))
	for i in 230:
		await physics_frame
	_check(actor.cast_charge == 0.0 and sheet.get_stat(&"mana") >= mana, "Silence interrupts payment")
	_check(sheet.get_stat(&"mana") == AptyneCaster.MANA, "Recover spent mana up to full capacity")
	# A wounded caster risks holding still instead of retreating. The
	# connection must break once the knight clears six metres.
	sheet.stats.set_base_value(&"hp", 350.0)
	next.position = actor.position + Vector3.BACK * 3.0
	for i in 320:
		await physics_frame
		if sheet.get_stat(&"hp") > 350.0:
			break
	_check(sheet.get_stat(&"hp") == 370.0, "Siphon must restore the first drain")
	_check(next.combatant.sheet.get_stat(&"hp") == 980.0, "Siphon must take the same amount")
	next.position = actor.position + Vector3.BACK * 8.0
	for i in 20:
		await physics_frame
	_check(sheet.get_stat(&"hp") == 370.0 and actor.cast_charge == 0.0, "Leaving range ends Siphon")
	actor.combatant.receive_arrow(next.combatant, actor.position + Vector3.UP, Vector3.FORWARD, 1000.0)
	await physics_frame
	await physics_frame
	_check(actor.death_progress > 0.0 and actor.collision_layer == 0, "Fatal hit starts dissolution")
	for i in 110:
		await physics_frame
	_check(not is_instance_valid(actor), "Remove body after dissolution")
	_stage.queue_free()
	await process_frame
	print("Aptyne combat ", "FAILED" if _failed else "passed")
	quit(int(_failed))


func _test_lightning() -> void:
	var actor := AptyneCaster.new()
	actor.appearance_seed = 174
	actor.position.y = 0.03
	_stage.add_child(actor)
	var knight := _fighter(&"knight", 12.0)
	var victim := knight.combatant.sheet
	actor.target = knight
	var bolts := 0
	for i in 200:
		if actor._select_spell(12.0).id == AptyneCaster.BOLT:
			bolts += 1
	_check(bolts > 100 and bolts < 160, "Lightning should be frequent and leave room for other spells")
	_check(actor._select_spell(26.0).id != AptyneCaster.BOLT, "Respect bolt range")
	for id in [AptyneCaster.STORM, AptyneCaster.FIRE, AptyneCaster.LANCE]:
		actor._cooldowns[id] = 9.0
	await _charge(actor)
	for i in 40:
		await physics_frame
		if actor._bolt:
			break
	_check(actor._bolt != null and victim.tags.has_tag(&"shocked"), "Begin the damaging channel")
	var initial_hp := victim.get_stat(&"hp")
	var elapsed := 0
	for i in 180:
		knight.position.x += 0.012
		await physics_frame
		elapsed += 1
		if not actor._bolt:
			break
	_check(elapsed >= 118 and elapsed <= 163, "Hold a finite bolt while tracking a moving foe")
	_check(victim.get_stat(&"hp") < initial_hp - 300.0, "Apply repeated shock damage")
	_check(actor._select_spell(12.0) == null, "Leave a recovery window")
	_check(victim.tags.has_tag(&"shocked"), "Keep shock after ending a channel")
	await _charge(actor)
	for i in 40:
		await physics_frame
		if actor._bolt:
			break
	_check(actor._bolt != null, "Channel again after recovery")
	actor.combatant.sheet.tags.add_tag(&"state.silenced")
	await physics_frame
	_check(not actor._bolt and actor.cast_charge == 0.0, "Silence breaks the active connection")
	actor.queue_free()
	knight.queue_free()
	await process_frame


func _charge(actor: AptyneCaster) -> void:
	for i in 240:
		await physics_frame
		if actor.cast_charge > 0.0:
			return
	_check(false, "No visible windup")


func _release(actor: AptyneCaster) -> void:
	for i in 55:
		await physics_frame
		if actor.cast_release > 0.0:
			return
	_check(false, "No release")
