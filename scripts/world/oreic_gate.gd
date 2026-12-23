extends Area3D
## Counterweighted leaves slide into the rock. The threshold stays clear
## until the last traveller has passed, even if two patrols meet here.

const Tatters := preload("res://scripts/world/oreic_tatters.gd")
const SIDES := [-1.0, 1.0]
var _leaves: Array[MeshInstance3D] = []
var _blocker: CollisionShape3D
var _slide: Tween


func install(m: CityMesh, material: Material, rng: RandomNumberGenerator) -> void:
	name = "OreicGate"
	position.z = 5.0
	collision_layer = 0
	collision_mask = 4 | 8
	monitorable = false
	var area := CollisionShape3D.new()
	var zone := BoxShape3D.new()
	zone.size = Vector3(4.0, 2.8, 4.8)
	area.shape = zone
	area.position.y = 1.4
	add_child(area)
	var barrier := StaticBody3D.new()
	barrier.collision_layer = 2
	barrier.collision_mask = 0
	add_child(barrier)
	_blocker = CollisionShape3D.new()
	var size := BoxShape3D.new()
	size.size = Vector3(3.54, 2.9, 0.15)
	_blocker.shape = size
	_blocker.position.y = 1.45
	barrier.add_child(_blocker)
	m.frame = transform
	for side: float in SIDES:
		var post := Vector3(side * 1.99, 1.45, 0)
		m.box(post, Vector3(0.44, 2.9, 0.49), &"walnut")
		m.collider(post, Vector3(0.44, 2.9, 0.49))
		for height: float in [0.18, 2.71]:
			m.box(Vector3(side * 1.99, height, 0), Vector3(0.49, 0.31, 0.53), &"slate")
			m.box(Vector3(side * 1.99, height, 0), Vector3(0.50, 0.06, 0.55), &"iron")
		# Timber pockets cover the retracted boards where the surrounding
		# stone undulates across the plane of the door.
		var pocket := Vector3(side * 2.93, 1.46, -0.16)
		m.box(pocket, Vector3(1.55, 2.92, 0.25), &"walnut")
		m.collider(pocket, Vector3(1.55, 2.92, 0.25))
		for offset: float in [-0.69, 0.69]:
			m.box(pocket + Vector3(offset, 0, -0.153), Vector3(0.12, 2.92, 0.095), &"wood")
		for height: float in [0.24, 2.68]:
			m.box(Vector3(pocket.x, height, -0.341), Vector3(1.58, 0.089, 0.048), &"iron")
		m.frame = transform.translated_local(Vector3(pocket.x, 2.55, -0.28)).rotated_local(Vector3.UP, PI)
		Tatters.hanging(m, 0.46, rng)
		m.frame = transform
		var leaf := CityMesh.new()
		_leaf(leaf, side, rng)
		_leaves.append(leaf.instantiate(self, "Leaf", material))
	m.box(Vector3(0, 3.49, 0), Vector3(4.3, 1.22, 0.26), &"walnut")
	m.collider(Vector3(0, 3.49, 0), Vector3(4.3, 1.22, 0.26))
	m.box(Vector3(0, 3.02, 0), Vector3(4.52, 0.25, 0.52), &"wood")
	for face: float in SIDES:
		m.box(Vector3(0, 3.0, face * 0.274), Vector3(4.45, 0.06, 0.03), &"iron")
		for x in range(-3, 4):
			m.box(Vector3(x * 0.58, 3.0, face * 0.305), Vector3.ONE * 0.072, &"gold", Basis(Vector3.BACK, PI / 4))
	body_entered.connect(_approach)
	body_exited.connect(_depart)


func _leaf(m: CityMesh, side: float, rng: RandomNumberGenerator) -> void:
	var center := Vector3(side * 0.9, 1.46, 0.0)
	m.box(center, Vector3(1.79, 2.87, 0.11), &"shadow")
	for i in 9:
		var timber := &"wood" if i in [0, 3, 5, 8] else &"walnut"
		var cut := rng.randf_range(0.009, 0.135)
		var plank := center + Vector3((i - 4) * 0.2, cut * 0.5, 0)
		m.box(plank, Vector3(0.192, 2.87 - cut, rng.randf_range(0.129, 0.141)), timber)
		# Short broken toes expose the backing timber at the damp sill.
		var toe := Vector3(plank.x, plank.y - (2.87 - cut) * 0.5, 0)
		for face: float in SIDES:
			var edge := toe + Vector3.BACK * face * 0.064
			m.tri(edge + Vector3.LEFT * 0.093, edge + Vector3(rng.randf_range(-0.08, 0.08), -cut, 0),
					edge + Vector3.RIGHT * 0.093, timber)
	for face: float in SIDES:
		for height: float in [0.34, 2.56]:
			m.box(Vector3(center.x, height, face * 0.09), Vector3(1.79, 0.118, 0.044), &"iron")
			for i in 5:
				m.cylinder(Vector3(side * (0.125 + 0.38 * i), height, face * 0.112),
						Vector3(side * (0.125 + 0.38 * i), height, face * 0.132), 0.032, 0.017, &"gold", 6)
		var middle := Vector3(side * 0.235, 1.44, face * 0.09)
		m.box(middle, Vector3(0.27, 0.27, 0.044), &"iron", Basis(Vector3.BACK, PI / 4))
		m.cylinder(middle, middle + Vector3.BACK * face * 0.105, 0.075, 0.041, &"gold")
		var ring := middle + Vector3(0, -0.11, face * 0.087)
		for i in 12:
			var a := Vector2.from_angle(TAU * i / 12) * 0.11
			var b := a.rotated(TAU / 12)
			m.beam(ring + Vector3(a.x, a.y, 0), ring + Vector3(b.x, b.y, 0), 0.026, 0.026, &"gold")
		for sign_y: float in SIDES:
			var point := Vector3(side * 1.49, 1.45, face * 0.09)
			m.beam(point, Vector3(side * 0.23, 1.45 + sign_y * 1.1, face * 0.09), 0.073, 0.033, &"iron")


func _approach(_actor: Node3D) -> void:
	if _slide:
		_slide.kill()
	_blocker.set_deferred("disabled", true)
	_slide = create_tween().set_trans(Tween.TRANS_SINE).set_parallel()
	for i in 2:
		_slide.tween_property(_leaves[i], "position:x", SIDES[i] * 1.83, 0.38)


func _depart(_actor: Node3D) -> void:
	if has_overlapping_bodies():
		return
	if _slide:
		_slide.kill()
	_slide = create_tween().set_trans(Tween.TRANS_SINE)
	_slide.tween_interval(0.8)
	_slide.tween_property(_leaves[0], "position:x", 0.0, 0.62)
	_slide.parallel().tween_property(_leaves[1], "position:x", 0.0, 0.62)
	_slide.tween_callback(_blocker.set_deferred.bind("disabled", false))
