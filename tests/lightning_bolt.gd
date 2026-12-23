extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/lightning_bolt.gd

const SPELL := preload("res://data/spells/lightning_bolt.tres")
const SHOCK := preload("res://data/effects/shocked.tres")
var _stage := Node3D.new()
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _body(z: float) -> CharacterBody3D:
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
	body.add_child(fighter)
	_stage.add_child(body)
	fighter.setup(sheet)
	return body


func _solid(size: Vector3, at: Vector3) -> StaticBody3D:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	wall.position = at
	wall.add_child(shape)
	_stage.add_child(wall)
	return wall


func _run() -> void:
	root.add_child(_stage)
	_stage.position = Vector3(17, -9, 12)
	var source := _body(0)
	var near := _body(5)
	var behind := _body(10)
	var far := _body(25.5)
	var victim := near.get_node("CharacterSheet") as CharacterSheet
	victim.stats.set_base_value(&"mana_regen", 10)
	var caster := source.get_node("CharacterSheet") as CharacterSheet
	var palm := source.global_position + Vector3(0, 1.3, 0.6)
	var aim := palm + Vector3.BACK * 35
	await _frames(2)
	_check(SpellRules.pay(caster, SPELL), "Pay first pulse")
	var bolt := LightningBolt.begin(source, SPELL)
	bolt.advance(0, palm, aim)
	var fx := near.get_node_or_null("Electrocution")
	_check(fx != null and victim.get_stat(&"hp") == 950, "Initial shock contact")
	_check(behind.get_node("CharacterSheet").get_stat(&"hp") == 1000, "Do not pierce a target")
	victim.tick(1.8)
	bolt.advance(0.51, palm, aim)
	_check(caster.get_stat(&"mana") == 82 and victim.get_stat(&"hp") == 850, "Fixed pulse cost and damage")
	_check(victim.get_stat(&"mana_regen") == 5 and near.get_node("Electrocution") == fx, "Refresh without stacking")
	var wall := _solid(Vector3(2, 3, .05), Vector3(0, 1.2, 3))
	await _frames(2)
	bolt.advance(.25, palm, aim)
	_check(victim.get_stat(&"hp") == 850 and bolt._fx._span < 2.5, "Cover cuts a live beam")
	wall.position.z = 0.3
	await _frames(2)
	bolt.advance(.25, palm, aim)
	_check(victim.get_stat(&"hp") == 850 and bolt._fx._span < .31, "Hand through cover")
	wall.free()
	near.position.x = 3
	behind.add_to_group("player_allies")
	await _frames(2)
	bolt.advance(.25, palm, aim)
	_check(behind.get_node("CharacterSheet").get_stat(&"hp") == 1000, "Do not shock an ally")
	behind.free()
	await _frames(2)
	bolt.advance(.25, palm, aim)
	_check(far.get_node("CharacterSheet").get_stat(&"hp") == 1000 and is_equal_approx(bolt._fx._span, 24), "Range limit")
	far.position.z = 19
	await _frames(2)
	bolt.advance(.25, palm, aim)
	_check(far.get_node("CharacterSheet").get_stat(&"hp") == 950, "New target enters live beam")
	caster.stats.set_base_value(&"mana", 5)
	_check(not bolt.advance(.25, palm, aim) and caster.get_stat(&"mana") == 5, "Stop before overdrawing mana")
	_check(far.get_node("CharacterSheet").get_stat(&"hp") == 950, "No unpaid hits")
	victim.tick(1.98)
	await _frames(2)
	_check(is_instance_valid(fx) and victim.tags.has_tag(&"shocked"), "Lingering shock")
	victim.tick(.03)
	far.get_node("CharacterSheet").effects.remove_effects_with_definition(SHOCK)
	await _frames(2)
	_check(not is_instance_valid(fx) and victim.get_stat(&"mana_regen") == 10, "Shock and arcs expire together")
	_check(not far.has_node("Electrocution"), "Cleansing removes visible shock")
	for body in [source, near, far]:
		body.free()
	await _player_channel()
	_stage.queue_free()
	await _frames(4)
	print("Lightning Bolt ", "failed" if _failed else "passed")
	quit(int(_failed))


func _button(action: StringName, down: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _player_channel() -> void:
	_solid(Vector3(40, 1, 40), Vector3.DOWN * 0.5)
	var player: CharacterBody3D = load("res://scenes/player/player.tscn").instantiate()
	_stage.add_child(player)
	var hands: SpellHands = player.spells
	var sheet: CharacterSheet = player.combatant.sheet
	await _frames(16)
	_check(player.equip_spell(SPELL.id, false), "Equip learned spell")
	_button(&"guard", true)
	await _frames(10)
	_button(&"guard", false)
	await _frames(2)
	_check(not hands.casting() and sheet.get_stat(&"mana") == 100, "Release during windup is free")
	_button(&"guard", true)
	await _frames(64)
	_check(hands.casting() and player.has_node("LightningBolt") and sheet.get_stat(&"mana") < 90, "Hold past normal recovery")
	_button(&"guard", false)
	await _frames(2)
	_check(not player.has_node("LightningBolt") and hands.cooldown(SPELL.id) > 1, "Release ends stream and starts cooldown")
	await _frames(78)
	_check(player.equip_spell(SPELL.id, true), "Equip opposite hand")
	_button(&"attack", true)
	await _frames(29)
	_check(player.has_node("LightningBolt"), "Left hand channels too")
	sheet.tags.add_tag(&"state.silenced")
	await _frames(2)
	_check(not hands.casting() and not player.has_node("LightningBolt"), "Silence stops sustained bolt")
	_button(&"attack", false)
