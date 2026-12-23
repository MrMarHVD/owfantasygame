extends RefCounted
## Shared weathering across the separate bays, gatehouses and street furniture.

const FINISH := preload("res://assets/shaders/crown_finish.gdshader")
const LIMESTONE := [
	preload("res://assets/textures/highroad_village/sandstone_cracks_diff_1k.jpg"),
	preload("res://assets/textures/highroad_village/sandstone_cracks_nor_gl_1k.jpg"),
	preload("res://assets/textures/highroad_village/sandstone_cracks_rough_1k.jpg"),
]
const OAK := [
	preload("res://assets/textures/highroad_village/rough_wood_diff_1k.jpg"),
	preload("res://assets/textures/highroad_village/rough_wood_nor_gl_1k.jpg"),
	preload("res://assets/textures/highroad_village/rough_wood_rough_1k.jpg"),
]
const LINEN := [
	preload("res://assets/textures/clothing/linen_albedo.jpg"),
	preload("res://assets/textures/clothing/linen_normal.png"),
	preload("res://assets/textures/clothing/linen_roughness.jpg"),
]
static var _cache := {}


static func stone(tint: Color = Color.WHITE) -> Material:
	return _finish(LIMESTONE, Color("ffe4bd") * tint, 0)


static func gold() -> Material:
	return _finish(LIMESTONE, Color("e9a543"), 1)


static func timber() -> Material:
	return _finish(OAK, Color("b57d52"), 2)


static func red() -> Material:
	return _finish(LINEN, Color("992117"), 3)


static func shade() -> Material:
	return _finish(LINEN, Color("ffb642"), 3)


static func _finish(maps: Array, color: Color, kind: int) -> Material:
	var key := Vector2i(kind, color.to_rgba32())
	if not _cache.has(key):
		var material := ShaderMaterial.new()
		material.shader = FINISH
		material.set_shader_parameter("tint", color)
		material.set_shader_parameter("kind", kind)
		material.set_shader_parameter("pigment", maps[0])
		material.set_shader_parameter("relief", maps[1])
		material.set_shader_parameter("wear", maps[2])
		material.set_shader_parameter("stains", preload("res://assets/textures/highroad_village/worn_mossy_plasterwall_diff_1k.jpg"))
		_cache[key] = material
	return _cache[key]
