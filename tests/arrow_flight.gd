extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/arrow_flight.gd
## Real Jolt collision and animated bone attachment in a translated arena.

const FIGHTER := preload("res://scenes/characters/sparring_partner.tscn")
var _failed := false
var _stage: Node3D
var _archer: CharacterBody3D


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, reason: String) -> void:
	if not condition:
		push_error(reason)
		_failed = true


func _frames(ticks: int) -> void:
	for i in ticks:
		await physics_frame


func _body(distance: float, faction: StringName) -> CharacterBody3D:
	var actor := FIGHTER.instantiate() as CharacterBody3D
	actor.position.z = distance
	actor.rotation.y = PI
	_stage.add_child(actor)
	actor.set_physics_process(false)
	actor.combatant.faction = faction
	actor.combatant.armored = true
	return actor


func _reset() -> void:
	if _stage:
		_stage.free()
	_stage = Node3D.new()
	_stage.position = Vector3(8, 4, -3)
	root.add_child(_stage)
	_archer = _body(0, &"knight")


func _shoot(speed := 34.0, rise := 0.0, damage := 240.0) -> ArrowFlight:
	var start := _archer.global_position + Vector3.UP * 1.3
	return ArrowFlight.launch(_archer, start, Vector3(0, rise, speed), damage)


func _ballistics() -> void:
	_reset()
	var shot := _shoot(34, 3)
	var origin := shot.global_position
	var elapsed := 0.0
	for steps in [12, 30]:
		await _frames(steps)
		elapsed += float(steps) / Engine.physics_ticks_per_second
		var position := origin + Vector3(0, (3.0 - 0.5 * ArrowFlight.GRAVITY * elapsed) * elapsed, 34 * elapsed)
		_check(shot.global_position.distance_to(position) < 0.001, "Free flight follows gravity")
		_check(shot.global_basis.z.dot(shot.velocity.normalized()) > 0.99999, "Arrow follows tangent")
	_check(shot.velocity.y < 0.0, "Arrow descends after apex")
	_archer.free()
	await _frames(3)
	_check(not is_instance_valid(shot), "Clear airborne arrows with shooter")


func _cover(distance: float) -> void:
	_reset()
	var wall := StaticBody3D.new()
	wall.position = Vector3(0, 1.3, distance)
	wall.collision_layer = 2
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1, 1, 0.02)
	collider.shape = box
	wall.add_child(collider)
	_stage.add_child(wall)
	var body := _body(5, &"skeleton")
	await _frames(2)
	var shot := _shoot(145)
	await _frames(5)
	_check(shot.lodged and shot.get_parent() == wall, "A thin obstruction must stop the arrow")
	var tip := shot.global_position + shot.global_basis.z * ArrowFlight.LENGTH
	_check(absf(tip.z - wall.global_position.z) < 0.06, "Only the point penetrates the obstacle")
	_check(body.combatant.sheet.get_stat(&"hp") == 1000, "Damage through cover")
	wall.free()
	_check(not is_instance_valid(shot), "Remove arrows with the chunk")


func _victim() -> void:
	_reset()
	var ally := _body(3, &"knight")
	var body := _body(7, &"skeleton")
	await _frames(2)
	_shoot()
	await _frames(20)
	_check(ally.combatant.sheet.get_stat(&"hp") == 1000, "Friendly fire")
	_check(body.combatant.sheet.get_stat(&"hp") == 1000, "Friendlies obstruct firing lines")
	ally.free()
	var shot := _shoot()
	await _frames(30)
	_check(body.combatant.sheet.get_stat(&"hp") == 760, "One damaging contact")
	var anchor := shot.get_parent() as BoneAttachment3D
	_check(shot.lodged and anchor != null, "Pin to the posed skeleton")
	if not anchor:
		return
	var rig := anchor.get_parent() as Skeleton3D
	var start := shot.global_position
	var relative := shot.transform
	rig.set_bone_pose_rotation(anchor.bone_idx, Quaternion(Vector3.RIGHT, 0.7))
	await _frames(3)
	_check(start.distance_to(shot.global_position) > 0.05 and relative.is_equal_approx(shot.transform),
			"Arrow must move with the struck joint")
	body.combatant.sheet.stats.set_base_value(&"hp", 0.0)
	body.set_physics_process(true)
	await _frames(9)
	_check(is_instance_valid(shot) and shot.transform.is_equal_approx(relative), "Lodged through ragdoll")
	body.free()
	_check(not is_instance_valid(shot), "Lodged arrow lifetime belongs to victim")


func _dodge() -> void:
	_reset()
	var dodger := _body(2.25, &"skeleton")
	var second := _body(3.55, &"skeleton")
	dodger.combatant.request_dodge(Vector3.RIGHT)
	dodger.combatant.advance(0.13)
	await _frames(2)
	var shot := _shoot(190)
	await _frames(4)
	_check(dodger.combatant.sheet.get_stat(&"hp") == 1000, "Dodge immunity")
	_check(shot.lodged and second.combatant.sheet.get_stat(&"hp") == 760,
			"After a dodge, sweep the rest of the tick")


func _shield() -> void:
	_reset()
	var target := _body(5, &"skeleton")
	var hand := Node3D.new()
	hand.name = "ShieldHand"
	target.get_node("Model/Skeleton3D").add_child(hand)
	var shield := Node3D.new()
	shield.name = "Shield"
	hand.add_child(shield)
	shield.position = Vector3(0, 1.2, 0.47)
	target.combatant.weapon_kind = &"shortsword"
	target.combatant.set_guard(true)
	await _frames(2)
	var shot := _shoot()
	await _frames(15)
	_check(shot.lodged and shot.get_parent() == shield, "Shield catches the shaft")
	_check(target.combatant.sheet.get_stat(&"hp") == 1000, "Shield prevented damage")


func _run() -> void:
	await physics_frame
	await _ballistics()
	await _cover(0.38)
	await _cover(3.05)
	await _victim()
	await _dodge()
	await _shield()
	_stage.free()
	await process_frame
	if not _failed:
		print("Arrow flight passed")
	quit(int(_failed))
