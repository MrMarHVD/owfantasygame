class_name CityPaint
extends RefCounted
## One opaque material for the whole district. CityMesh writes each sRGB swatch
## and its zero-based palette index into vertex RGBA. Keep this order in sync
## with assets/shaders/city.gdshader and the city geometry export.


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
}


static func material() -> ShaderMaterial:
	var finish := ShaderMaterial.new()
	finish.shader = preload("res://assets/shaders/city.gdshader")
	finish.set_shader_parameter(&"stone", preload("res://assets/textures/terrain/mossy_rock_diff_2k.jpg"))
	finish.set_shader_parameter(&"grain", preload("res://assets/textures/terrain/mossy_rock_nor_gl_2k.jpg"))
	return finish
