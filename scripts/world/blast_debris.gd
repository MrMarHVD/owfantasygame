extends RefCounted
## Short-lived fragments. Both the blast and any detached building parts
## use world coordinates even when the owner is a transformed chunk.

const SURFACE := &"blast_surface_debris"
const HOUSE := &"blast_house_debris"
const SURFACE_LIMIT := 64
const HOUSE_LIMIT := 56
const VARIANTS := 12

static var _meshes: Dictionary[StringName, Array] = {}
static var _hulls: Dictionary[Mesh, ConvexPolygonShape3D] = {}


static func erupt(host: Node3D, point: Vector3, normal: Vector3, radius: float, material: StringName) -> void:
	if radius <= 0.0 or normal.is_zero_approx() or not host.is_inside_tree():
		return
	var axis := normal.normalized()
	var tangent := axis.cross(Vector3.RIGHT if absf(axis.y) > .8 else Vector3.UP).normalized()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([point, material, Engine.get_physics_frames()])
	var strength := clampf(sqrt(radius * .25), .35, 1.4)
	var count := roundi(24 * strength)
	var phase := rng.randf() * TAU
	var pieces := _fragments(material)
	_reserve(host.get_tree(), SURFACE, SURFACE_LIMIT, count)
	for i in count:
		# Rotate each launch by roughly the golden angle. Smaller chips
		# outpace the heavy clods and clear the luminous core of the blast.
		var radial := tangent.rotated(axis, phase + i * 2.4 + rng.randf_range(-.22, .22))
		var weight := pow(rng.randf(), 2.0)
		var size := lerpf(.105, .48, weight) * strength
		if material == &"sand":
			size *= .6
		var mesh: Mesh = pieces[rng.randi_range(0, VARIANTS - 1)]
		var spin := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		var basis := Basis(spin, TAU * rng.randf()).scaled(Vector3.ONE * size)
		var clearance := mesh.get_aabb().size.length() * size * .5
		var start := point + radial * radius * rng.randf_range(.02, .28) + axis * clearance
		var pose := Transform3D(basis, start - basis * mesh.get_aabb().get_center())
		var direction := radial * rng.randf_range(.45, 1.35) + axis * rng.randf_range(.5, 1.3)
		var velocity := direction.normalized() * rng.randf_range(9.5, 14.0) * strength * (1.0 - .42 * weight)
		_launch(host, mesh, pose, material, velocity, spin * rng.randf_range(7.0, 24.0),
				rng.randf_range(2.7, 4.1), null)


## Keep the original material, scale and pose of each severed section.
## The impulse falls off from the impact and heavier stone carries less far.
static func launch_piece(host: Node3D, mesh: Mesh, world_transform: Transform3D, point: Vector3,
		radius: float, material: StringName, override_material: Material = null) -> void:
	if not mesh or radius <= 0.0 or not host.is_inside_tree():
		return
	var offset := world_transform * mesh.get_aabb().get_center() - point
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([offset, Engine.get_physics_frames()])
	var spin := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
	var direction := (offset.normalized() + spin * .36).normalized()
	var falloff := radius / (radius + offset.length())
	var speed := rng.randf_range(11.0, 16.0) * falloff * (.75 if material == &"stone" else 1.0)
	var velocity := direction * speed
	velocity.y = maxf(0.0, velocity.y) + speed * rng.randf_range(.41, .83)
	_reserve(host.get_tree(), HOUSE, HOUSE_LIMIT, 1)
	_launch(host, mesh, world_transform, material, velocity, spin * rng.randf_range(3.0, 9.0),
			rng.randf_range(4.6, 5.5), override_material)


static func _reserve(tree: SceneTree, group: StringName, limit: int, count: int) -> void:
	var excess := tree.get_node_count_in_group(group) + count - limit
	if excess <= 0:
		return
	var active := tree.get_nodes_in_group(group)
	for i in excess:
		var old := active[i] as RigidBody3D
		old.remove_from_group(group)
		old.remove_from_group(&"blast_debris")
		old.hide()
		old.queue_free()


static func _launch(host: Node3D, mesh: Mesh, pose: Transform3D, material: StringName,
		velocity: Vector3, spin: Vector3, lifetime: float, override: Material) -> void:
	var body := RigidBody3D.new()
	var bounds := mesh.get_aabb()
	var scale := pose.basis.get_scale()
	var size := bounds.size * scale.abs()
	var structural := not _hulls.has(mesh)
	body.name = "BlastDebris"
	body.top_level = true
	body.transform = Transform3D(Basis(pose.basis.get_rotation_quaternion()), pose * bounds.get_center())
	body.add_to_group(&"blast_debris")
	body.add_to_group(HOUSE if structural else SURFACE)
	body.collision_layer = 0
	body.collision_mask = 3 # Terrain and props only. Never block a shot or a character.
	body.continuous_cd = true
	body.mass = clampf(size.x * size.y * size.z * (460 if material == &"wood" else 950), .04, 150.0)
	body.physics_material_override = PhysicsMaterial.new()
	body.physics_material_override.friction = .86
	body.physics_material_override.bounce = .26 if material == &"stone" else .12
	body.linear_damp = .18 if structural else .39
	body.angular_damp = .88
	body.linear_velocity = velocity
	body.angular_velocity = spin
	var local := Transform3D(Basis.from_scale(scale), -bounds.get_center() * scale)
	var collider := CollisionShape3D.new()
	if structural:
		# Avoid cooking a detailed hull for every piece of architectural trim.
		var box := BoxShape3D.new()
		box.size = size.max(Vector3.ONE * .035)
		collider.shape = box
	else:
		collider.shape = _hulls[mesh]
		collider.transform = local
	body.add_child(collider)
	var model := MeshInstance3D.new()
	model.mesh = mesh
	model.material_override = override
	model.transform = local
	body.add_child(model)
	host.add_child(body)
	var fade := body.create_tween()
	fade.tween_interval(lifetime)
	fade.tween_property(model, "transparency", 1.0, .48)
	fade.tween_callback(body.queue_free)


## Cache a small set of broken silhouettes and their matching convex colliders.
## Project in object space so relief and grain rotate with every splinter.
static func _fragments(material: StringName) -> Array:
	if _meshes.has(material):
		return _meshes[material]
	var finish := StandardMaterial3D.new()
	finish.vertex_color_use_as_albedo = true
	finish.uv1_triplanar = true
	finish.uv1_scale = Vector3.ONE * .39
	finish.normal_enabled = true
	match material:
		&"wood":
			finish.albedo_texture = preload("res://assets/textures/highroad_village/rough_wood_diff_1k.jpg")
			finish.normal_texture = preload("res://assets/textures/highroad_village/rough_wood_nor_gl_1k.jpg")
			finish.roughness_texture = preload("res://assets/textures/highroad_village/rough_wood_rough_1k.jpg")
			finish.albedo_color = Color("ffcb92")
		&"stone":
			finish.albedo_texture = preload("res://assets/textures/terrain/mossy_rock_diff_2k.jpg")
			finish.normal_texture = preload("res://assets/textures/terrain/mossy_rock_nor_gl_2k.jpg")
			finish.roughness_texture = preload("res://assets/textures/terrain/mossy_rock_rough_2k.jpg")
		&"sand":
			finish.albedo_texture = preload("res://assets/textures/highroad_lane/rocky_trail_02_diff_2k.jpg")
			finish.normal_texture = preload("res://assets/textures/highroad_lane/rocky_trail_02_nor_gl_2k.jpg")
			finish.roughness_texture = preload("res://assets/textures/highroad_lane/rocky_trail_02_arm_1k.jpg")
			finish.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
			finish.albedo_color = Color(1.5, 1.3, 1.08)
		_:
			finish.albedo_texture = preload("res://assets/textures/terrain/forest_ground_04_diff_2k.jpg")
			finish.normal_texture = preload("res://assets/textures/terrain/forest_ground_04_nor_gl_2k.jpg")
			finish.roughness_texture = preload("res://assets/textures/terrain/forest_ground_04_rough_2k.jpg")
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(material)
	var pieces: Array[Mesh] = []
	for i in VARIANTS:
		var mesh := _chip(rng, material, finish)
		pieces.append(mesh)
		_hulls[mesh] = mesh.create_convex_shape()
	_meshes[material] = pieces
	return pieces


static func _chip(rng: RandomNumberGenerator, material: StringName, finish: Material) -> Mesh:
	var wood := material == &"wood"
	var sides := rng.randi_range(6, 10)
	var size := Vector3(.5, rng.randf_range(.25, .51), rng.randf_range(.23, .48))
	if wood:
		size = Vector3(rng.randf_range(.04, .13), .82, rng.randf_range(.03, .08))
	var points := PackedVector3Array()
	# Two broken ends around a wider waist. Long splits tear at different
	# heights along the grain, while rock fractures in shallower planes.
	for row in 3:
		for i in sides:
			var angle := TAU * (i + rng.randf_range(-.16, .16)) / sides
			var width := rng.randf_range(.77, 1.12)
			var height := rng.randf_range(-.18, .18)
			if row != 1:
				width *= .83 if wood else .68
				height = (row - 1) * rng.randf_range(.36 if wood else .58, 1.13)
			points.append(size * Vector3(cos(angle) * width, height, sin(angle) * width))
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(finish)
	# Make soil and compacted sand crumbly, with harder edges on fractures.
	surface.set_smooth_group(-1 if wood or material == &"stone" else 0)
	var value := rng.randf_range(.64, .95)
	for i in sides:
		var j := (i + 1) % sides
		for row in 2:
			var k := row * sides
			var tint := value * rng.randf_range(.77, 1.04)
			surface.set_color(Color(tint, tint, tint))
			for idx in [i, j, i + sides, i + sides, j, j + sides]:
				surface.add_vertex(points[k + idx])
		surface.set_color(Color.WHITE)
		for p in [Vector3.DOWN * size.y * .86, points[j], points[i],
				Vector3.UP * size.y * .92, points[2 * sides + i], points[2 * sides + j]]:
			surface.add_vertex(p)
	surface.generate_normals()
	return surface.commit()
