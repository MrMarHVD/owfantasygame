extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/weapon_drops.gd
## Exercise release from both hands, a drawn bow and the shared axe grip.

var _failed := false
var _released: Array[Node3D] = []


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_failed = true


func _run() -> void:
	var ground := StaticBody3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(32, 1, 32)
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position.y = -0.5
	ground.add_child(shape)
	root.add_child(ground)
	_drop(-6, &"shortsword")
	_drop(-2, &"battleaxe")
	_drop(2, &"bow")
	_drop(6, &"axe")
	for i in 240:
		await physics_frame
	_check(_released.size() == 5, "Five independent drops expected")
	for item in _released:
		var body := item.get_parent() as RigidBody3D
		_check(body and body.linear_velocity.length() < 0.1, item.name + " did not settle")
		_check(absf(item.global_position.y) < 0.19, item.name + " grip did not come to rest on ground")
	if not _failed:
		print("Weapon drops passed")
	quit(int(_failed))


func _drop(x: float, kind: StringName) -> void:
	var actor := preload("res://scenes/characters/sparring_partner.tscn").instantiate() as CharacterBody3D
	actor.position.x = x
	actor.rotation.y = 0.72
	root.add_child(actor)
	actor.set_physics_process(false)
	var rig := actor.get_node("Model/Skeleton3D") as Skeleton3D
	var sword := rig.get_node("SwordHand/Longsword") as Node3D
	var held: Array[Node3D] = []
	match kind:
		&"axe":
			actor.animator.equip_longsword(true)
			held.append(sword)
		&"bow":
			actor.animator.sheathe_longsword()
			actor.animator.active = false
			var pose := BowPose.new(rig)
			pose.update(0.2, Vector3.ZERO, true, &"hold", 1, Vector3.BACK)
			_check(rig.get_node("Arrow").visible, "Start with an arrow nocked")
			held.append(rig.get_node("Bow"))
		&"battleaxe":
			actor.animator.equip_weapon(kind)
			held.append(rig.get_node("SwordHand/Battleaxe"))
		&"shortsword":
			actor.animator.equip_weapon(kind)
			held.append(rig.get_node("SwordHand/Shortsword"))
			held.append(rig.get_node("ShieldHand/Shield"))
	var poses: Dictionary[Node3D, Transform3D] = {}
	for item in held:
		var hand := item.get_parent() as BoneAttachment3D
		if hand:
			var bone := rig.find_bone(hand.bone_name)
			poses[item] = rig.global_transform * rig.get_bone_global_pose(bone) * item.transform
		else:
			poses[item] = item.global_transform
	var puppet := HumanoidRagdoll.new()
	actor.add_child(puppet)
	puppet.start(rig, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
	if kind != &"axe":
		_check(rig.is_ancestor_of(sword), "A stowed sword must stay hidden on the rig")
	if kind == &"bow":
		_check(not rig.get_node("Arrow").visible, "Arrow left suspended after bow release")
		var string := held[0].get_node("UpperCord") as MeshInstance3D
		_check(absf(string.basis.y.z) < 0.01, "Dropped bow still drawn")
	for item in held:
		var body := item.get_parent() as RigidBody3D
		_check(item.global_transform.is_equal_approx(poses[item]), item.name + " jumped during release")
		_check(body and puppet.is_ancestor_of(body), item.name + " was not released")
		if body:
			var outward := 1 if item.name in [&"Shield", &"Bow"] else -1
			_check(body.linear_velocity.dot(rig.global_basis.x) * outward > 0, item.name + " released inward")
			_released.append(item)
