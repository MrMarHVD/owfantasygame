extends RefCounted
## Short-lived fragments in world coordinates. Surface chips inherit the
## struck finish, while loose structural pieces keep the original mesh.

const Fragments := preload("res://scripts/world/blast_fragments.gd")
const SURFACE := &"blast_surface_debris"
const HOUSE := &"blast_house_debris"
const SURFACE_LIMIT := 64
const HOUSE_LIMIT := 56
const SPRAY := &"blast_spray"
const SPRAY_LIMIT := 6

## Approximate bulk density per bounding volume (kg/m³), drag (/s),
## restitution, maximum fragment length (m), and ejection speed (m/s).
const PROFILES := {
	&"earth": {density = 780, drag = .56, bounce = .07, length = .43, speed = 10.0},
	&"sand": {density = 500, drag = 1.1, bounce = .04, length = .15, speed = 9.0},
	&"stone": {density = 1280, drag = .29, bounce = .25, length = .47, speed = 8.0},
	&"plaster": {density = 560, drag = .84, bounce = .09, length = .32, speed = 11.0},
	&"wood": {density = 380, drag = .57, bounce = .18, length = .49, speed = 10.0},
	&"ice": {density = 460, drag = .37, bounce = .32, length = .30, speed = 11.0},
	&"glass": {density = 1150, drag = .45, bounce = .27, length = .18, speed = 12.0},
	&"metal": {density = 2900, drag = .21, bounce = .40, length = .26, speed = 8.5},
	&"foliage": {density = 4, drag = 2.9, bounce = .01, length = .21, speed = 14.0},
	&"cloth": {density = 9, drag = 1.9, bounce = .01, length = .64, speed = 10.0},
}


## Return sRGB for the nearest painted vertex. Architectural batches often
## use a single shader tint. Read that directly without a large mesh readback.
static func sample_color(node: MeshInstance3D, point: Vector3, fallback := Color.TRANSPARENT) -> Color:
	if not node or not node.mesh or node.mesh.get_surface_count() == 0:
		return fallback
	var p := node.to_local(point)
	var nearest := INF
	var result := fallback
	for i in node.mesh.get_surface_count():
		var finish := node.get_active_material(i)
		var base := Color.WHITE
		if finish is ShaderMaterial:
			var tint: Variant = finish.get_shader_parameter(&"tint")
			if tint is Color and node.mesh.get_surface_count() == 1:
				return Color(tint, 1)
			if tint is Color:
				base = tint
		if finish is BaseMaterial3D:
			base = finish.albedo_color
			if node.mesh.get_surface_count() == 1 and not finish.vertex_color_use_as_albedo:
				return Color(base, 1) if base != Color.WHITE or not finish.albedo_texture else fallback
		if not node.mesh is ArrayMesh:
			return Color(base, 1) if base != Color.WHITE else fallback
		var colored: bool = (node.mesh.surface_get_format(i) & Mesh.ARRAY_FORMAT_COLOR) != 0
		if not colored and node.mesh.get_surface_count() == 1:
			return Color(base, 1) if base != Color.WHITE else fallback
		var arrays := node.mesh.surface_get_arrays(i)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if colored else PackedColorArray()
		# Cap the initial search on dense batches, then refine the nearest
		# neighborhood where procedural builders emit contiguous courses.
		var stride := maxi(1, points.size() / 4096)
		var best := -1
		for j in range(0, points.size(), stride):
			var distance := points[j].distance_squared_to(p)
			if distance < nearest:
				nearest = distance
				best = j
		if best < 0:
			continue
		if stride > 1:
			for j in range(maxi(0, best - stride), mini(points.size(), best + stride)):
				var distance := points[j].distance_squared_to(p)
				if distance < nearest:
					nearest = distance
					best = j
		# CityPaint stores the finish index in alpha, including zero.
		var sample := base * colors[best] if colored else base
		result = Color(sample, 1)
	return result


static func erupt(host: Node3D, point: Vector3, normal: Vector3, radius: float,
		material: StringName, tint := Color.TRANSPARENT, amount := -1) -> void:
	if radius <= 0.0 or normal.is_zero_approx() or not host.is_inside_tree() or amount == 0:
		return
	var axis := normal.normalized()
	var strength := clampf(sqrt(radius * .25), .35, 1.4)
	if material == &"water":
		_splash(host, point, axis, strength, tint)
		return
	if material == &"leaves":
		material = &"foliage"
	if not PROFILES.has(material):
		material = &"earth"
	var profile: Dictionary = PROFILES[material]
	var tangent := axis.cross(Vector3.RIGHT if absf(axis.y) > .8 else Vector3.UP).normalized()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([point, material, Engine.get_physics_frames()])
	var count := roundi(24 * strength) if amount < 0 else mini(32, amount)
	var phase := rng.randf() * TAU
	var pieces := Fragments.pieces(material)
	var coating := Fragments.tinted(pieces[0], tint, material)
	_reserve(host.get_tree(), SURFACE, SURFACE_LIMIT, count)
	for i in count:
		# The fracture plane sends lighter chips ahead of larger chunks.
		var radial := tangent.rotated(axis, phase + i * 2.4 + rng.randf_range(-.22, .22))
		var weight := pow(rng.randf(), 2.0)
		var size := lerpf(.24, 1.0, weight) * strength * float(profile.length)
		var mesh: Mesh = pieces[rng.randi_range(0, pieces.size() - 1)]
		var spin := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		var basis := Basis(spin, TAU * rng.randf()).scaled(Vector3.ONE * size)
		var clearance := mesh.get_aabb().size.length() * size * .5
		var start := point + radial * radius * rng.randf_range(.02, .28) + axis * clearance
		var pose := Transform3D(basis, start - basis * mesh.get_aabb().get_center())
		var direction := radial * rng.randf_range(.45, 1.35) + axis * rng.randf_range(.5, 1.3)
		var speed := float(profile.speed) * rng.randf_range(.85, 1.35) * strength * (1.0 - .42 * weight)
		_launch(host, mesh, pose, material, direction.normalized() * speed,
				spin * rng.randf_range(7.0, 24.0), rng.randf_range(2.7, 4.1), coating)


## Loose structures fall at rest instead of receiving a second blast impulse.
static func drop_piece(host: Node3D, mesh: Mesh, world_transform: Transform3D,
		material: StringName, override_material: Material = null) -> void:
	if not mesh or not host.is_inside_tree():
		return
	_reserve(host.get_tree(), HOUSE, HOUSE_LIMIT, 1)
	_launch(host, mesh, world_transform, material, Vector3.ZERO, Vector3.ZERO, 5.4, override_material)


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
		# Unregister from Jolt immediately. Several simultaneous impacts
		# otherwise leave every queued fragment active for one more step.
		old.queue_free()
		old.get_parent().remove_child(old)


static func _launch(host: Node3D, mesh: Mesh, pose: Transform3D, material: StringName,
		velocity: Vector3, spin: Vector3, lifetime: float, override: Material) -> void:
	var body := RigidBody3D.new()
	var bounds := mesh.get_aabb()
	var scale := pose.basis.get_scale()
	var size := bounds.size * scale.abs()
	var hull := Fragments.hull(mesh)
	var structural := not hull
	var profile: Dictionary = PROFILES.get(material, PROFILES[&"stone"])
	body.name = "BlastDebris"
	body.top_level = true
	body.transform = Transform3D(Basis(pose.basis.get_rotation_quaternion()), pose * bounds.get_center())
	body.add_to_group(&"blast_debris")
	body.add_to_group(HOUSE if structural else SURFACE)
	body.collision_layer = 0
	body.collision_mask = 3 # Terrain and props only. Never block a shot or a character.
	body.continuous_cd = true
	body.mass = clampf(size.x * size.y * size.z * profile.density, .015, 240.0)
	body.physics_material_override = PhysicsMaterial.new()
	body.physics_material_override.friction = .16 if material == &"ice" else .86
	body.physics_material_override.bounce = profile.bounce
	body.linear_damp = .18 if structural else profile.drag
	body.angular_damp = .88
	if material in [&"foliage", &"cloth"]:
		body.gravity_scale = .34 if material == &"foliage" else .56
		body.angular_damp = .48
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
		collider.shape = hull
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


## Thin luminous droplets streak along their velocity. No phantom solids are
## added to the water column and the spray expires before sinking below it.
static func _splash(host: Node3D, point: Vector3, axis: Vector3, strength: float, tint: Color) -> void:
	var live := host.get_tree().get_nodes_in_group(SPRAY)
	if live.size() >= SPRAY_LIMIT:
		live[0].remove_from_group(SPRAY)
		live[0].queue_free()
	var mist := CPUParticles3D.new()
	mist.top_level = true
	mist.position = point
	mist.add_to_group(SPRAY)
	mist.amount = roundi(132 * strength)
	mist.lifetime = 1.38
	mist.lifetime_randomness = .57
	mist.explosiveness = .94
	mist.one_shot = true
	mist.direction = axis
	mist.spread = 73
	mist.gravity = Vector3.DOWN * 9.8
	mist.initial_velocity_min = 5.0 * strength
	mist.initial_velocity_max = 12.0 * strength
	mist.scale_amount_min = .007
	mist.scale_amount_max = .034
	mist.particle_flag_align_y = true
	mist.color_ramp = Gradient.new()
	mist.color_ramp.colors = PackedColorArray([Color.WHITE, Color("cbebff00")])
	var droplet := SphereMesh.new()
	droplet.radius = .8
	droplet.height = 5.0
	droplet.radial_segments = 5
	droplet.rings = 2
	var finish := StandardMaterial3D.new()
	finish.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	finish.vertex_color_use_as_albedo = true
	finish.albedo_color = tint.lerp(Color.WHITE, .68) if tint.a > 0 else Color("ceecf7")
	finish.roughness = .08
	droplet.material = finish
	mist.mesh = droplet
	mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(mist)
	mist.create_tween().tween_callback(mist.queue_free).set_delay(1.65)
