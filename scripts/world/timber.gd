class_name Timber
extends RigidBody3D
## A bucked log. Records belong to the owning tree, not the physics nodes.
## The whole log yields a fixed number of units. Splitting never creates more.

const FIREWOOD_LENGTH := 3.2
const SIDES := 16
var record: Dictionary
var _tree: FellingTree
var _mesh := MeshInstance3D.new()
var _age := 0.0
var _done := false
var _player: Node3D


func setup(tree: FellingTree, data: Dictionary, moving: bool) -> void:
	_tree = tree
	record = data
	_player = get_tree().get_first_node_in_group("player")
	global_transform = data.pose
	mass = data.units * 8.0
	angular_damp = 2.4
	linear_damp = .56
	collision_layer = 2
	collision_mask = 3
	var collider := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.height = data.length
	shape.radius = data.radius
	collider.shape = shape
	add_child(collider)
	add_child(_mesh)
	_mesh.visibility_range_end = 145
	_mesh.mesh = _geometry()
	if data.firewood:
		add_to_group("inventory_pickups")
	else:
		collider.set_meta("chop", chop)
		add_to_group("logs")
	freeze = not moving
	set_physics_process(moving)


func _physics_process(dt: float) -> void:
	_age += dt
	record.pose = global_transform
	# Bound simulation to the collision neighbourhood. Sleeping sections
	# become static props until the next cut.
	if sleeping or _age > 5.0 or (_player and global_position.distance_squared_to(_player.global_position) > 2500):
		freeze = true
		set_physics_process(false)


func pickup_id() -> String:
	return "wood"


func pickup_count() -> int:
	return record.units


func collected() -> void:
	if _done or not record.firewood:
		return
	_done = true
	_tree.progress.timber.erase(record)
	queue_free()


func chop(point: Vector3, attacker: Vector3) -> void:
	if _done or record.firewood:
		return
	var local := to_local(point)
	var half: float = record.length * .5
	if record.hits == 0:
		# Keep both ends large enough to hold a stable collision shape.
		record.cut = clampf(local.y, -.65*half, .65*half)
		record.entry = atan2(local.z,local.x)
	record.hits += 1
	_tree.impact(point, (attacker - point).normalized())
	var firewood: bool = record.length <= FIREWOOD_LENGTH or record.units <= 1
	var required := 2 if firewood else 3
	if record.hits < required:
		_mesh.mesh = _geometry()
		return
	_done = true
	_tree.progress.timber.erase(record)
	collision_layer = 0
	collision_mask = 0
	var total: int = record.units
	var first: float = half + record.cut
	var first_units := 1 if total == 1 else clampi(roundi(total * first / record.length), 1, total - 1)
	for side in [-1, 1]:
		var units: int = first_units if side < 0 else total - first_units
		if units <= 0:
			continue
		var length: float = first if side < 0 else record.length - first
		var center: float = record.cut + side * length * .5
		var pose := global_transform.translated_local(Vector3.UP * center)
		pose.origin.y += .035
		if firewood:
			length = minf(.68, length)
		var radius: float = minf(.115, record.radius) if firewood else record.radius
		var child := _tree.add_timber(pose, length-.035, radius, units, firewood, true)
		child.linear_velocity = global_basis.y * (.58*side) + Vector3.UP*.43
		child.angular_velocity = (global_basis.x * .63 + global_basis.y * 1.1) * side
	queue_free()


## Depress successive rings toward the pith in the axe's local direction.
## The recessed faces and end grain are separate from the bark material.
func _geometry() -> ArrayMesh:
	var half: float = record.length * .5
	var radius: float = record.radius
	var depth: float = record.hits * .39
	var cut: float = record.cut
	var width := minf(half*.29, .065 + depth * .13)
	var stations := [-half, half]
	if depth > 0:
		stations = [-half, cut-width, cut, cut+width, half]
	var bark := TreeGenerator.SurfaceArrays.new()
	var wood := SurfaceTool.new()
	wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	wood.set_material(mat)
	for row in stations.size():
		for i in SIDES+1:
			var u := float(i) / SIDES
			var a := u*TAU
			var normal := Vector3(cos(a),0,sin(a))
			var compression := depth * maxf(0,cos(a-record.entry)) if row == 2 else 0.0
			var pos: Vector3 = normal * radius * (1.0-compression) + Vector3.UP * stations[row]
			bark.add_vertex(pos,normal,Vector3(-sin(a),0,cos(a)),Vector2(u*2,stations[row]*1.7),Vector2.ZERO,Color(0,0,0,1))
			bark.custom0.append_array([2.0,PI*radius])
			if i == 0:
				continue
			var k := bark.vertices.size()-1
			if row == 0 or row == stations.size()-1:
				var center: Vector3 = Vector3.UP * stations[row]
				for j in 9:
					var v := .63 + .16*sin(2.4*j)
					wood.set_color(Color(v,v*.62,v*.31))
					var left: Vector3 = bark.vertices[k-1]-center
					var right: Vector3 = pos-center
					var t := j/9.0
					var end := (j+1)/9.0
					for p in [left*t,left*end,right*end,left*t,right*end,right*t]:
						wood.set_normal(Vector3.DOWN if row == 0 else Vector3.UP)
						wood.add_vertex(center+p)
			if row > 0:
				var prev := k-SIDES-1
				var indices := [prev-1, prev, k, prev-1, k, k-1]
				if depth > 0 and row in [2,3] and cos(a - PI/SIDES - record.entry) > 0:
					wood.set_color(Color("dc9d58"))
					for idx in indices:
						wood.set_normal(bark.normals[idx])
						wood.add_vertex(bark.vertices[idx])
				else:
					bark.indices.append_array(indices)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, bark.to_mesh_arrays(), [], {}, CutTrunk.BARK_FORMAT)
	mesh.surface_set_material(0,_tree.bark_material())
	wood.commit(mesh)
	return mesh
