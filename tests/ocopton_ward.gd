extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/ocopton_ward.gd

const Ward := preload("res://scripts/magic/ocopton_ward.gd")
const FIRE := preload("res://data/spells/fireball.tres")
const STORM := preload("res://data/spells/ice_storm.tres")
const BOLT := preload("res://data/spells/lightning_bolt.tres")
const HUSH := preload("res://data/spells/hush.tres")
const LANCE := preload("res://data/spells/spark_lance.tres")
var _failed := false
var _arena := Node3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_failed = true


func _body(z: float, faction: StringName) -> CharacterBody3D:
	var body := CharacterBody3D.new()
	body.position.z = z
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
	fighter.name = "Combatant"
	fighter.faction = faction
	fighter.has_blood = false
	body.add_child(fighter)
	_arena.add_child(body)
	fighter.setup(sheet)
	return body


func _run() -> void:
	root.add_child(_arena)
	_arena.position = Vector3(4, 2, -7)
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	floor_shape.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(floor_shape)
	_arena.add_child(floor_body)
	var enemy := _body(0, &"knight")
	var boss := _body(8, &"skeleton")
	var target := boss.get_node("Combatant") as Combatant
	var book := enemy.get_node("CharacterSheet") as CharacterSheet
	var palm := enemy.global_position + Vector3(0, 1.25, .7)
	var aim := boss.global_position + Vector3.UP * 1.25
	var ward := Ward.new()
	boss.add_child(ward)
	ward.setup(boss)
	var wall := StaticBody3D.new()
	var block := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3, 3, .15)
	block.shape = box
	wall.add_child(block)
	wall.position = Vector3(0, 1.5, 4)
	_arena.add_child(wall)
	await physics_frame
	await physics_frame
	SpellDelivery.launch(enemy, FIRE, palm, aim)
	_check(not ward.threatened(), "Ward triggered through solid cover")
	for frame in 14:
		await physics_frame
	wall.free()
	await physics_frame
	SpellDelivery.launch(enemy, FIRE, palm, palm + Vector3.RIGHT * 12.0)
	_check(not ward.threatened(), "An off-axis projectile wasted the ward")
	SpellDelivery.launch(enemy, FIRE, palm, aim)
	_check(ward.threatened(), "Missed incoming fireball")
	var hp := target.sheet.get_stat(&"hp")
	var mana := target.sheet.get_stat(&"mana")
	_check(ward.begin() and ward.visible and not ward.begin(), "Raise a single ward")
	_check(target.sheet.get_stat(&"mana") == mana - Ward.COST, "Pay for ward exactly once")
	for i in 28:
		await physics_frame
		ward.advance(1.0 / 60.0, aim)
	_check(target.sheet.get_stat(&"hp") == hp and not target.sheet.tags.has_tag(&"burning"), "Fire passed through ward")
	_check(boss.has_node("WardSplinters") and ward._light.light_energy > 1.0, "Impact missing sparks or light")
	SpellDelivery.launch(enemy, STORM, palm, aim - Vector3.UP)
	SpellDelivery.launch(enemy, HUSH, palm, aim)
	SpellDelivery.launch(enemy, LANCE, palm, aim)
	var bolt := LightningBolt.begin(enemy, BOLT)
	bolt.advance(.26, palm, aim)
	bolt.stop()
	_check(target.sheet.get_stat(&"hp") == hp and target.action == &"ready", "Spell interrupted or damaged through ward")
	for tag: StringName in [&"shocked", &"state.silenced", &"chilled"]:
		_check(not target.sheet.tags.has_tag(tag), "Blocked spell left " + tag)
	ward.advance(Ward.DURATION, aim)
	_check(not ward.active and not ward.visible, "Ward did not expire")
	_check(ward.threatened(), "Missed active ice storm")
	_check(SpellRules.hit(book, target, BOLT) and target.sheet.get_stat(&"hp") < hp, "Expired ward kept blocking")
	target.sheet.tags.add_tag(&"state.silenced")
	_check(not ward.begin(), "Ward cast while silenced")
	target.sheet.tags.remove_tag(&"state.silenced")
	_check(ward.begin(), "Ward could not be cast again")
	hp = target.sheet.get_stat(&"hp")
	target.receive_arrow(enemy.get_node("Combatant"), aim, Vector3.BACK, 80.0)
	_check(target.sheet.get_stat(&"hp") < hp, "Physical arrow was warded")
	ward.advance(.02, aim)
	_check(not ward.active and not ward.visible, "Stagger left ward active")
	target.action = &"ready"
	_check(not ward.begin(), "Cast ward without mana")
	_arena.free()
	await physics_frame
	print("Ocopton ward ", "FAILED" if _failed else "passed")
	quit(int(_failed))
