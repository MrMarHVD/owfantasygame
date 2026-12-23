class_name RallyFX
extends Node3D
## An expanding ground seal marks the cast. Smaller wreaths follow each
## recipient until the buff wears off, even after leaving the circle.

const LAUREL := preload("res://assets/shaders/magic/rally.gdshader")
const PULSE_TIME := 1.18

static var _mesh: ArrayMesh
static var _seal: Texture2D

var _age := 0.0
var _material: ShaderMaterial
var _light: OmniLight3D
var _ring: Decal
var _radius: float
var _target: CharacterSheet


static func hand() -> Node3D:
	var fx := RallyFX.new()
	fx.name = "RallyInHand"
	fx._laurel(true)
	fx._add_light(0.68, 0.0)
	return fx


static func wreath(body: CharacterBody3D, sheet: CharacterSheet) -> void:
	if body.has_node("RallyWreath"):
		return
	var fx := RallyFX.new()
	fx.name = "RallyWreath"
	fx._target = sheet
	fx._laurel(false)
	body.add_child(fx)


static func pulse(player: CharacterBody3D, radius: float) -> void:
	var fx := RallyFX.new()
	fx.name = "RallyPulse"
	fx.top_level = true
	fx.position = player.global_position
	if player.is_on_floor():
		fx.quaternion = Quaternion(Vector3.UP, player.get_floor_normal())
	fx._radius = radius / 0.95  # The outer stroke sits at 95% of the texture.
	fx._add_light(4.4, 0.95)
	if not _seal:
		_seal = _make_seal()
	fx._ring = Decal.new()
	fx._ring.texture_albedo = _seal
	fx._ring.texture_emission = _seal
	fx._ring.albedo_mix = 0.18
	fx._ring.normal_fade = 0.43
	fx._ring.upper_fade = 0.5
	fx._ring.lower_fade = 0.5
	fx.add_child(fx._ring)
	fx._process(0.0)
	player.get_parent().add_child(fx)


func _add_light(reach: float, height: float) -> void:
	_light = OmniLight3D.new()
	_light.light_color = Color("62ffc2")
	_light.position.y = height
	_light.omni_range = reach
	_light.shadow_enabled = false
	add_child(_light)


func _process(delta: float) -> void:
	_age += delta
	if _ring:
		var t := minf(1.0, _age / PULSE_TIME)
		var size := 2.0 * _radius * lerpf(0.04, 1.0, 1.0 - (1.0 - t) ** 3)
		_ring.size = Vector3(size, 3.0, size)
		_ring.modulate.a = 1.0 - smoothstep(0.44, 1.0, t)
		_ring.emission_energy = (1.6 + 1.5 * (1.0 - t)) * _ring.modulate.a
		_light.light_energy = 3.4 * (1.0 - t) ** 3
		if t >= 1.0:
			queue_free()
		return
	_material.set_shader_parameter("age", _age)
	if _light:
		_light.light_energy = (0.42 + 0.12 * cos(6.2 * _age)) * scale.x
	elif not is_instance_valid(_target) or _target.get_stat(&"hp") <= 0.0 or not _target.tags.has_tag(&"state.rallied"):
		queue_free()
	else:
		_material.set_shader_parameter("strength", 0.45 + 0.55 * (1.0 - smoothstep(0.12, 0.82, _age)))


func _laurel(held: bool) -> void:
	if not _mesh:
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		for layer in 38:
			var count := 56 if layer < 2 else 1
			for i in count:
				for corner in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ONE, Vector2.DOWN, Vector2.ZERO]:
					surface.set_uv(Vector2((i + corner.x) / float(count), corner.y))
					surface.add_vertex(Vector3(corner.x, corner.y, layer))
		_mesh = surface.commit()
	_material = ShaderMaterial.new()
	_material.shader = LAUREL
	_material.set_shader_parameter("held", held)
	var vine := MeshInstance3D.new()
	vine.mesh = _mesh
	vine.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vine.material_override = _material
	vine.custom_aabb = AABB(-Vector3.ONE, Vector3.ONE * 2.5)
	add_child(vine)


## Scalloped rays cross two fine rings. Project onto uneven ground and
## grass instead of hovering above the slope on a flat mesh.
static func _make_seal() -> Texture2D:
	const SIZE := 192
	var image := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	# Fourfold symmetry limits generation cost on the first release.
	for y in SIZE / 2:
		for x in SIZE / 2:
			var point := (Vector2(x, y) + Vector2.ONE * 0.5) * (2.0 / SIZE) - Vector2.ONE
			var radius := point.length()
			if radius < 0.32 or radius >= 1.0:
				continue
			var wave := cos(point.angle() * 12.0)
			var petal := 0.72 + wave * 0.20
			var ray := 1.0 - smoothstep(0.0, 0.036, absf(radius - petal))
			var echo := 1.0 - smoothstep(0.0, 0.041, absf(radius - 0.57 + wave * 0.16))
			var line := 1.0 - smoothstep(0.0, 0.024, minf(absf(radius - 0.95), absf(radius - 0.83)))
			var colour := Color("24cf83").lerp(Color("f7de77"), line)
			colour.a = maxf(line, maxf(ray * 0.88, echo * 0.51)) + 0.22 * (1.0 - smoothstep(0.0, 0.11, absf(radius - 0.89)))
			image.set_pixel(x, y, colour)
			image.set_pixel(SIZE - x - 1, y, colour)
	var half := image.get_region(Rect2i(0, 0, SIZE, SIZE / 2))
	half.flip_y()
	image.blit_rect(half, Rect2i(Vector2i.ZERO, half.get_size()), Vector2i(0, SIZE / 2))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
