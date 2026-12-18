class_name BloodSpill
extends RefCounted
## The short spray expires independently. The decal and the sword deposit
## share the lifetime of the ground chunk under the wound.

static var _splat: Texture2D


static func create(chunk: Node3D, point: Vector3, direction: Vector3) -> void:
	if not _splat:
		_splat = _make_splat()
	var stain := Decal.new()
	stain.name = "BloodStain"
	stain.texture_albedo = _splat
	stain.size = Vector3(1.45, 0.62, 1.65)
	stain.normal_fade = 0.5
	stain.position = chunk.to_local(Vector3(point.x, WorldGen.get_height(point.x, point.z), point.z))
	stain.rotation.y = atan2(direction.x, direction.z) + fposmod(point.x * 47.0, 1.0)
	chunk.add_child(stain)

	var spray := CPUParticles3D.new()
	spray.amount = 32
	spray.lifetime = 0.56
	spray.one_shot = true
	spray.explosiveness = 0.92
	spray.direction = direction + Vector3.UP * 0.4
	spray.spread = 50
	spray.initial_velocity_min = 0.8
	spray.initial_velocity_max = 2.8
	spray.gravity = Vector3.DOWN * 9.8
	spray.scale_amount_min = 0.4
	var drop := SphereMesh.new()
	drop.radius = 0.017
	drop.height = 0.043
	drop.radial_segments = 6
	drop.rings = 3
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("980911")
	material.roughness = 0.3
	drop.material = material
	spray.mesh = drop
	spray.position = chunk.to_local(point)
	spray.finished.connect(spray.queue_free)
	chunk.add_child(spray)
	spray.emitting = true


static func _make_splat() -> Texture2D:
	var image := Image.create_empty(256, 256, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 711
	for i in 220:
		var offset := Vector2.from_angle(rng.randf() * TAU)
		var radius := rng.randf_range(1.0, 4.0)
		if i < 38:
			offset *= rng.randf_range(0, 36)
			radius = rng.randf_range(9, 29)
		else:
			offset *= rng.randf_range(33, 118)
		if i % 3 == 0:
			offset.y = absf(offset.y)
		offset.x *= 0.76
		var center := Vector2i(offset) + Vector2i(128, 128)
		var r := ceili(radius)
		var color := Color("810711ed").darkened(rng.randf() * 0.34)
		for y in range(-r, r + 1):
			for x in range(-r, r + 1):
				if x * x + y * y <= radius * radius:
					image.set_pixelv(center + Vector2i(x, y), color)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
