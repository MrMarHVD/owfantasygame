extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/ocopton_hold.gd

const Hold := preload("res://scripts/magic/ocopton_hold.gd")
const PARTNER := preload("res://scenes/characters/sparring_partner.tscn")
const PLAYER := preload("res://scenes/player/player.tscn")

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


func _slab(y: float) -> StaticBody3D:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(16, .4, 16)
	shape.shape = box
	wall.add_child(shape)
	wall.position.y = y
	_stage.add_child(wall)
	return wall


func _joint(rig: Skeleton3D, label: String) -> Transform3D:
	return rig.get_bone_global_pose(rig.find_bone(label))


func _run() -> void:
	root.add_child(_stage)
	_stage.position = Vector3(20, -18, 12)
	_slab(-.2)
	var victim := PARTNER.instantiate() as CharacterBody3D
	var fighter := victim.get_node("Combatant") as Combatant
	var rig := victim.get_node("Model/Skeleton3D") as Skeleton3D
	var caster := Node.new()
	_stage.add_child(caster)
	_stage.add_child(victim)
	victim.set_physics_process(false)
	await _frames(2)
	_check(fighter.request_attack(), "Start a swing before lightning")
	var hold := Hold.apply(victim, caster, &"shock", .52)
	_check(not fighter.active_move() and not fighter.request_attack(), "Interrupt the weapon and prevent retaliation")
	await _frames(22)
	var first := _joint(rig, "Head").basis
	var tremor := 0.0
	for i in 8:
		await physics_frame
		tremor = maxf(tremor, first.get_rotation_quaternion().angle_to(_joint(rig, "Head").basis.get_rotation_quaternion()))
	_check(tremor > .08, "Live electricity should jerk the neck")
	_check(Hold.apply(victim, caster, &"shock", .5) == hold, "Refresh on the existing node")
	await _frames(5)
	_check(Hold.held(victim), "Renewal lasts past the original expiry")
	Hold.apply(victim, caster, &"wither", 2)
	Hold.release(victim, caster, &"shock")
	await _frames(42)
	var width := _joint(rig, "LeftHand").origin.x - _joint(rig, "RightHand").origin.x
	var knee := _joint(rig, "RightLowerLeg").origin
	var ankle := _joint(rig, "RightFoot").origin
	_check(knee.z > ankle.z and _joint(rig, "Head").basis.z.y > .3, "Head arched, knees bent under suspension")
	_check(width > 1.12 and absf(victim.position.y - Hold.HEIGHT) < .06, "Raise victim and spread arms")
	Hold.apply(victim, _stage, &"bind", 1.1)
	caster.free()
	await _frames(43)
	_check(Hold.held(victim) and victim.position.y < .025, "Drop from a broken tether but stay bound")
	await _frames(26)
	_check(not Hold.held(victim) and not victim.is_physics_processing(), "Restore originally paused AI on timeout")
	_check(fighter.request_attack(), "An expired hold permits a fresh attack")
	victim.free()

	var ceiling := _slab(2.52)
	var player := PLAYER.instantiate() as CharacterBody3D
	_stage.add_child(player)
	await _frames(5)
	_check(player.equip_spell(&"fireball", true), "Equip a player spell")
	player.spells.press(true)
	await _frames(2)
	_check(player.spells.casting(), "Player is casting at capture time")
	Hold.apply(player, _stage, &"wither", 3)
	Input.action_press("move_forward")
	await _frames(44)
	_check(not player.spells.casting() and not player.is_physics_processing(), "Player movement and spell interrupted")
	_check(player.position.y > .42 and player.position.y < .55, "Ceiling limits lift")
	_check(player.position.slide(Vector3.UP).length() < .02, "Movement input cannot escape")
	Hold.release(player, _stage, &"wither")
	ceiling.free()
	await _frames(40)
	Input.action_release("move_forward")
	_check(player.is_physics_processing() and player.is_on_floor() and player.position.slide(Vector3.UP).length() > .2, "Drop and recover control")
	player.combatant.sheet.tags.add_tag(&"shocked")
	Hold.apply(player, _stage, &"shock", 2)
	player.combatant.sheet.tags.remove_tag(&"shocked")
	await _frames(2)
	_check(not Hold.held(player), "Cleansing electricity releases its grip")
	Hold.apply(player, _stage, &"bind", 2)
	player.combatant.sheet.stats.set_base_value(&"hp", 0)
	_check(not Hold.held(player) and player.is_physics_processing(), "Death hands the pose back immediately")
	_stage.free()
	await _frames(3)
	print("Ocopton holds ", "FAILED" if _failed else "passed")
	quit(int(_failed))
