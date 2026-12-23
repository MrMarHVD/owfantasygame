extends SceneTree
## Standalone delivery checks on real Jolt shapes, independent of player controls.
## godot --headless --path . --fixed-fps 60 -s res://tests/spell_delivery.gd

const FIRE := preload("res://data/spells/fireball.tres")
const ICE := preload("res://data/spells/ice_storm.tres")

var _failed := false
var _world: Node3D
var _player: CharacterBody3D


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_failed = true


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _body(point: Vector3, layer := 8) -> CharacterBody3D:
	var body := CharacterBody3D.new()
	body.position = point
	body.collision_layer = layer
	# Two shapes on the same actor must only be damaged once per pulse.
	for height in [0.8, 1.4]:
		var part := CollisionShape3D.new()
		part.position.y = height
		var sphere := SphereShape3D.new()
		sphere.radius = 0.4
		part.shape = sphere
		body.add_child(part)
	var sheet := CharacterSheet.new()
	sheet.name = "CharacterSheet"
	body.add_child(sheet)
	var target := Combatant.new()
	target.name = "Combatant"
	body.add_child(target)
	_world.add_child(body)
	target.setup(sheet)
	return body


func _solid(point: Vector3, size: Vector3, layer := 2) -> StaticBody3D:
	var wall := StaticBody3D.new()
	wall.position = point
	wall.collision_layer = layer
	var part := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	part.shape = box
	wall.add_child(part)
	_world.add_child(wall)
	return wall


func _expect_hp(body: CharacterBody3D, expected: float, context: String) -> void:
	var hp: float = body.get_node("CharacterSheet").get_stat(&"hp")
	_check(is_equal_approx(hp, expected), "%s expected %s HP, got %s" % [context, expected, hp])


func _delivery() -> SpellDelivery:
	for child in _world.get_children():
		if child is SpellDelivery and not child.is_queued_for_deletion():
			return child
	return null


func _setup() -> void:
	if _world:
		_world.free()
	_world = Node3D.new()
	_world.position = Vector3(6, 8, 12)
	root.add_child(_world)
	_player = _body(Vector3.ZERO, 4)
	_solid(Vector3(0, -0.5, 0), Vector3(100, 1, 100), 1)


func _cast(spell: SpellDef, point: Vector3) -> void:
	SpellDelivery.launch(_player, spell, _player.global_position + Vector3(0, 1.25, 0.7), _world.to_global(point))


func _fireball() -> void:
	_setup()
	var direct := _body(Vector3(0, 0, 6))
	var near := _body(Vector3(1.6, 0, 6))
	var cover := _body(Vector3(-1.6, 0, 6))
	var far := _body(Vector3(3.2, 0, 6))
	_solid(Vector3(-0.75, 1.0, 6), Vector3(0.06, 2.0, 2.0))
	await _frames(2)
	_cast(FIRE, Vector3(0, 1.25, 6))
	await _frames(9)
	_expect_hp(direct, 1000, "Projectile must travel")
	var projectile := _delivery()
	_check(projectile and absf(projectile.global_position.z - _player.global_position.z - 3.7) < 0.01,
			"Fireball travels 20 metres per second from the hand")
	await _frames(10)
	_expect_hp(direct, 800, "Direct hit")
	_expect_hp(near, 800, "Splash")
	_expect_hp(cover, 1000, "Occluded splash")
	_expect_hp(far, 1000, "Out of range")
	_check(not _delivery(), "Projectile freed on contact")
	await _frames(250)
	_expect_hp(direct, 520, "Full burn")
	_expect_hp(near, 520, "Full splash burn")


func _glancing_hit() -> void:
	_setup()
	# The centre ray misses, but the projectile has finite width.
	var grazing := _body(Vector3(0.46, 0, 5))
	await _frames(2)
	_cast(FIRE, Vector3(0, 1.25, 7))
	await _frames(17)
	_expect_hp(grazing, 800, "Swept sphere clips a shoulder")


func _slope() -> void:
	_setup()
	var slope := _solid(Vector3(0, 0.85, 8), Vector3(8, 0.3, 5), 1)
	slope.rotation.x = deg_to_rad(-10)
	var body := _body(Vector3(0, 0.85 + 0.15 / cos(slope.rotation.x), 8))
	await _frames(2)
	_cast(ICE, body.position + Vector3.UP)
	var field := _delivery()
	_check(field and field.global_position.distance_to(body.global_position) < 0.01,
			"Storm projects onto raised terrain rather than the floor below")
	var effect := _world.get_node_or_null("IceStorm") as Node3D
	_check(effect and effect.global_basis.y.dot(slope.global_basis.y) > 0.999,
			"Storm visuals follow the actual terrain normal")
	_expect_hp(body, 935, "Raised storm pulse")


func _wall(depth: float) -> void:
	_setup()
	_solid(Vector3(0, 1.5, depth), Vector3(4, 3, 0.02))
	var hidden := _body(Vector3(0, 0, depth + 0.8))
	var exposed := _body(Vector3(1.2, 0, depth - 0.5))
	await _frames(2)
	_cast(FIRE, Vector3(0, 1, depth + 0.8))
	await _frames(16)
	_expect_hp(exposed, 800, "Fire on caster side of wall")
	_expect_hp(hidden, 1000, "No fire through a wall")
	_cast(ICE, Vector3(0, 1, depth + 0.8))
	_expect_hp(exposed, 735, "Ice on caster side of wall")
	_expect_hp(hidden, 1000, "No ice through a wall")
	_expect_hp(_player, 1000, "Caster excluded")


func _surface() -> void:
	_setup()
	_solid(Vector3(0, 1.5, 5), Vector3(4, 3, 0.02))
	var hidden := _body(Vector3(0, 0, 5.8))
	await _frames(2)
	# Free camera aim gives the exact point on the visible surface.
	_cast(ICE, Vector3(0, 1.2, 4.99))
	var storm := _delivery()
	_check(storm and absf(storm.global_position.y - _player.global_position.y) < 0.01,
			"Storm on the ground when clicking a vertical surface")
	_expect_hp(hidden, 1000, "Surface aim must not penetrate")


func _storm() -> void:
	_setup()
	var direct := _body(Vector3(0, 0, 7))
	var leaving := _body(Vector3(2, 0, 7))
	var entering := _body(Vector3(-6, 0, 7))
	await _frames(2)
	_cast(ICE, Vector3(0, 1.25, 7))
	var storm := _delivery()
	_check(storm and storm.global_position.distance_to(direct.global_position) < 0.01,
			"Storm lands at ground level")
	_expect_hp(direct, 935, "First pulse")
	await _frames(38)
	_expect_hp(direct, 870, "Second pulse")
	leaving.position.x = 6
	entering.position.x = -2
	await _frames(145)
	_expect_hp(direct, 675, "Five storm pulses")
	_expect_hp(leaving, 870, "Left after two pulses")
	_expect_hp(entering, 805, "Entered for last three pulses")
	_check(not _delivery(), "Storm damage source expired")
	var sheet := direct.get_node("CharacterSheet") as CharacterSheet
	_check(sheet.tags.has_tag(&"chilled"), "Final pulse refreshed chill")
	await _frames(120)
	_check(not sheet.tags.has_tag(&"chilled"), "Chill expired after final pulse")


func _range() -> void:
	_setup()
	var far := _body(Vector3(0, 0, 41))
	await _frames(2)
	_cast(FIRE, Vector3(0, 1.25, 41))
	await _frames(120)
	_check(not _delivery(), "Missed fireball expired")
	var edge := _body(Vector3(0, 0, 15.5))
	var outside := _body(Vector3(0, 0, 16.25))
	await _frames(2)
	_cast(ICE, Vector3(0, 1.25, 41))
	var storm := _delivery()
	_check(storm and absf(storm.global_position.z - _player.global_position.z - 12.0) < 0.01,
			"Storm capped at 12 m from the player, including the hand offset")
	_expect_hp(edge, 935, "Storm radius is preserved at maximum range")
	_expect_hp(outside, 1000, "Outside the storm at maximum range")
	_expect_hp(far, 1000, "Neither spell reaches beyond range")


func _range_on_slope(grade: float) -> void:
	_setup()
	_player.position.y = 8.0
	var slope := _solid(Vector3(0, 8, 0), Vector3(8, 0.3, 40), 1)
	slope.rotation.x = -atan(grade)
	slope.position.y -= 0.15 / cos(slope.rotation.x)
	await _frames(2)
	_cast(ICE, Vector3(0, 9.1 + 15.0 * grade, 15))
	var storm := _delivery()
	var expected := _player.global_position + Vector3(0, grade, 1).normalized() * 12.0
	_check(storm and storm.global_position.distance_to(expected) < 0.01
			and storm.global_position.distance_to(_player.global_position) <= 12.0,
			"Storm range follows the slope at grade %s" % grade)


func _cliff() -> void:
	_setup()
	_player.position.y = 20.0
	_solid(Vector3(0, 19.5, 0), Vector3(10, 1, 10), 1)
	var below := _body(Vector3(0, 0, 10))
	await _frames(2)
	_cast(ICE, Vector3(0, 21.25, 10))
	var storm := _delivery()
	var ledge := _player.global_position + Vector3(0, 0, 5)
	_check(storm and storm.global_position.distance_to(ledge) < 0.01,
			"Storm stops at the last reachable ledge")
	_expect_hp(below, 1000, "Storm cannot project down a distant cliff")


func _faction_fireball() -> void:
	_setup()
	_player.get_node("Combatant").faction = &"skeleton"
	var knight := _body(Vector3(0, 0, 6))
	knight.get_node("Combatant").faction = &"knight"
	var ally := _body(Vector3(-1.2, 0, 6))
	ally.get_node("Combatant").faction = &"skeleton"
	var spectator := _body(Vector3(1.2, 0, 6), 4)
	await _frames(2)
	_cast(FIRE, Vector3(0, 1.25, 6))
	await _frames(26)
	_expect_hp(knight, 800, "Mage fire hits the opposing faction")
	await _frames(72)
	_check(knight.get_node("CharacterSheet").get_stat(&"hp") < 800, "Knight continues burning")
	_expect_hp(ally, 1000, "Mage fire spares allied skeletons")
	_expect_hp(spectator, 1000, "Mage fire spares neutral observers")


func _caster_removed() -> void:
	_setup()
	var target := _body(Vector3(0, 0, 6))
	await _frames(2)
	_cast(ICE, Vector3(0, 1, 6))
	_cast(FIRE, Vector3(0, 1.25, 6))
	_player.queue_free()
	await _frames(40)
	_check(not _delivery(), "Removing the caster cleans up pending damage sources")
	_expect_hp(target, 935, "No later hits without a caster")


func _run() -> void:
	await _fireball()
	await _glancing_hit()
	await _slope()
	await _wall(3.25)
	await _wall(0.46)
	await _surface()
	await _storm()
	await _range()
	await _range_on_slope(0.5)
	await _range_on_slope(-0.5)
	await _cliff()
	await _faction_fireball()
	await _caster_removed()
	_world.free()
	print("Spell delivery ", "FAILED" if _failed else "passed")
	quit(1 if _failed else 0)
