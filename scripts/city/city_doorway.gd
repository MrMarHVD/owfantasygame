class_name CityDoorway
extends Area3D
## Proximity works in both directions, including for other characters.
## Wait for everyone to clear the threshold before bringing the leaf back.

var breached := false
var _pivot := Node3D.new()
var _blocker: CollisionShape3D
var _angle: float
var _swing: Tween
var _rooms: MeshInstance3D
var _inside: AABB


func install(lot: Dictionary, material: Material, rooms: MeshInstance3D) -> void:
	var side := -1.0 if lot.style % 2 == 0 else 1.0
	transform = lot.frame.translated_local(Vector3(lot.width * 0.31 * side, 0, 0))
	_rooms = rooms
	_rooms.hide()
	# Include a small margin for the camera crossing the jamb in either view.
	_inside = AABB(Vector3(-lot.width * 0.5 - lot.width * 0.31 * side, 0, -lot.depth),
			Vector3(lot.width, lot.floors * CityHouse.STOREY, lot.depth)).grow(0.12)
	collision_layer = 0
	collision_mask = 4 | 8
	monitorable = false
	var zone := CollisionShape3D.new()
	var area := BoxShape3D.new()
	area.size = Vector3(1.36, 2.05, 4.0)
	zone.shape = area
	zone.position = Vector3(0, 1.13, -0.1)
	add_child(zone)
	_angle = -side * PI * 0.5
	_pivot.position = Vector3(side * 0.65, 0, -0.25)
	add_child(_pivot)
	var leaf := CityMesh.new()
	leaf.frame.origin = -_pivot.position
	CityDoors.leaf(leaf, lot.style)
	leaf.instantiate(_pivot, "Leaf", material)
	_blocker = _pivot.find_children("*", "CollisionShape3D", true, false)[0]
	body_entered.connect(_entered)
	body_exited.connect(_exited)


## With opaque windows a closed house needs no furniture or interior lights
## outside. Collision stays active, including for NPCs behind closed doors.
func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var visible_inside := breached or _blocker.disabled or (camera and _inside.has_point(to_local(camera.global_position)))
	if _rooms.visible != visible_inside:
		_rooms.visible = visible_inside


func _entered(_body: Node3D) -> void:
	set_open(true)


func _exited(_body: Node3D) -> void:
	if not has_overlapping_bodies():
		set_open(false)


func set_open(opened: bool, instant := false) -> void:
	if _swing:
		_swing.kill()
	var angle := _angle if opened else 0.0
	if instant:
		_pivot.rotation.y = angle
		_blocker.set_deferred("disabled", opened)
		return
	_blocker.set_deferred("disabled", true)
	_swing = create_tween().set_trans(Tween.TRANS_SINE)
	if not opened:
		_swing.tween_interval(0.65)
	_swing.tween_property(_pivot, "rotation:y", angle, 0.31 if opened else 0.45)
	if not opened:
		_swing.tween_callback(_blocker.set_deferred.bind("disabled", false))
