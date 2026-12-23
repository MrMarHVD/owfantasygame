class_name CityPaint
extends RefCounted
## Shared opaque and cutout finishes. CityMesh writes each sRGB swatch
## and its zero-based palette index into vertex RGBA. Keep this order in sync
## with both city shaders and the city geometry export.


const COLORS: Dictionary[StringName, Color] = {
	&"limestone": Color("dec9ab"),
	&"cream": Color("ead7bb"),
	&"sand": Color("c8ac8a"),
	&"trim": Color("efdcbe"),
	&"marble": Color("f6e8d2"),
	&"mortar": Color("9b856b"),
	&"slate": Color("48505b"),
	&"slate_blue": Color("52657b"),
	&"slate_light": Color("727f8c"),
	&"cedar": Color("aa6b3d"),
	&"wood": Color("775031"),
	&"oak": Color("926038"),
	&"walnut": Color("523522"),
	&"blue": Color("477095"),
	&"navy": Color("153868"),
	&"gold": Color("edb149"),
	&"iron": Color("494546"),
	&"glass": Color("394b57"),
	&"shadow": Color("271e1a"),
	&"linen": Color("f7ead1"),
	&"terracotta": Color("bc6a43"),
	&"leaf": Color("54762c"),
	&"leaf_dark": Color("264422"),
	&"leaf_light": Color("91a637"),
	&"rose": Color("d23b58"),
	&"pink": Color("ff9b9b"),
	&"white": Color("fff8e4"),
	&"lavender": Color("a391cd"),
	&"water": Color("3b9290"),
	&"cobble": Color("ac9d8e"),
	&"cobble_light": Color("ccb9a3"),
	&"cobble_dark": Color("877c75"),
	&"curb": Color("d7c3a6"),
	&"grass": Color("738338"),
	&"soil": Color("564637"),
	&"hill": Color("72874a"),
	&"mountain": Color("7e8991"),
	&"bark": Color("61412f"),
	&"canopy": Color.WHITE,
	&"cypress": Color.WHITE,
	&"sprig": Color.WHITE,
	&"fern": Color.WHITE,
	&"sorrel": Color.WHITE,
	&"plantain": Color.WHITE,
	&"bramble": Color.WHITE,
	# Wheel-thrown vessels use the city palette without the timber, masonry
	# or cloth response of the same colours elsewhere in town.
	&"bisque": Color("b4603a"),
	&"celadon": Color("527865"),
	&"cobalt": Color("20447b"),
	&"azure": Color("4378a2"),
	&"porcelain": Color("f8e7ca"),
	&"umber": Color("704235"),
	&"ink": Color("272634"),
	# Woven wool has its own response even where the hue matches a glaze.
	&"indigo": Color("334c68"),
	&"madder": Color("974934"),
	&"sage": Color("596343"),
	&"heather": Color("765466"),
	&"woad": Color("487078"),
	&"ochre": Color("b18045"),
	&"plaster": Color("c39868"),
}


const WOOL := [&"indigo", &"madder", &"sage", &"heather", &"woad", &"ochre"]

static var _leaves: ShaderMaterial


static func material() -> ShaderMaterial:
	var finish := ShaderMaterial.new()
	finish.shader = preload("res://assets/shaders/city.gdshader")
	finish.set_shader_parameter(&"meadow", preload("res://assets/textures/terrain/leafy_grass_diff_2k.jpg"))
	finish.set_shader_parameter(&"stone", preload("res://assets/textures/terrain/mossy_rock_diff_2k.jpg"))
	finish.set_shader_parameter(&"grain", preload("res://assets/textures/terrain/mossy_rock_nor_gl_2k.jpg"))
	finish.set_shader_parameter(&"bark", preload("res://assets/textures/vegetation/Bark001_1K-JPG_Color.jpg"))
	finish.set_shader_parameter(&"bark_normal", preload("res://assets/textures/vegetation/Bark001_1K-JPG_NormalGL.jpg"))
	finish.set_shader_parameter(&"bark_roughness", preload("res://assets/textures/vegetation/Bark001_1K-JPG_Roughness.jpg"))
	finish.set_shader_parameter(&"stains", preload("res://assets/textures/highroad_village/worn_mossy_plasterwall_diff_1k.jpg"))
	bind_timber(finish)
	return finish


static func bind_timber(material: ShaderMaterial) -> void:
	material.set_shader_parameter(&"timber", preload("res://assets/textures/highroad_village/rough_wood_diff_1k.jpg"))
	material.set_shader_parameter(&"timber_normal", preload("res://assets/textures/highroad_village/rough_wood_nor_gl_1k.jpg"))
	material.set_shader_parameter(&"timber_rough", preload("res://assets/textures/highroad_village/rough_wood_rough_1k.jpg"))


static func leaves() -> ShaderMaterial:
	if not _leaves:
		_leaves = ShaderMaterial.new()
		_leaves.shader = preload("res://assets/shaders/city_leaves.gdshader")
		_leaves.set_shader_parameter(&"hazel", preload("res://assets/textures/vegetation/leaf_cluster_hazel.png"))
		_leaves.set_shader_parameter(&"hazel_normal", preload("res://assets/textures/vegetation/leaf_cluster_hazel_normal.png"))
		_leaves.set_shader_parameter(&"conifer", preload("res://assets/textures/vegetation/leaf_cluster_conifer.png"))
		_leaves.set_shader_parameter(&"conifer_normal", preload("res://assets/textures/vegetation/leaf_cluster_conifer_normal.png"))
		_leaves.set_shader_parameter(&"ash_leaf", preload("res://assets/textures/vegetation/leaf_cluster_ash.png"))
		_leaves.set_shader_parameter(&"ash_normal", preload("res://assets/textures/vegetation/leaf_cluster_ash_normal.png"))
		_leaves.set_shader_parameter(&"herbs", preload("res://assets/textures/vegetation/forest_flora.png"))
	return _leaves
