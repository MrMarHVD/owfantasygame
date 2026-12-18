extends SceneTree
## godot --headless -s res://tests/longsword_finish.gd

const SWORD := preload("res://scenes/weapons/longsword.tscn")
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, reason: String) -> void:
	if not condition:
		push_error(reason)
		_failed = true


func _run() -> void:
	var sword := SWORD.instantiate()
	var other := SWORD.instantiate()
	root.add_child(sword)
	root.add_child(other)
	var blade := sword.get_node("Steel/blade") as MeshInstance3D
	var finish := blade.get_active_material(0) as ShaderMaterial
	_check(is_equal_approx(blade.get_aabb().end.y, sword.get_node("BladeTip").position.y),
			"Visible blade must reach the combat tip")
	_check(blade.get_aabb().has_point(sword.get_node("BladeBase").position), "Blade starts above base")
	_check(finish != null and not finish.shader.get_shader_uniform_list().is_empty(), "Missing steel shader")
	if finish:
		var mask := finish.get_shader_parameter("inlay") as Texture2D
		var image := mask.get_image()
		_check(image.has_mipmaps(), "Blade engraving needs mipmaps at combat distances")
		_check(image.get_pixel(128, 200).r > 0.9 and image.get_pixel(128, 250).g > 0.9,
				"Sun must retain its metal rays and engraved centre")
		_check(finish.get_shader_parameter("grain") is Texture2D, "Missing steel grain")
	sword.stain()
	_check(blade.material_overlay != null and blade.get_active_material(0) == finish,
			"Blood must layer over the steel")
	_check(other.get_node("Steel/blade").material_overlay == null, "Blood spread to another sword")
	sword._physics_process(601.0)
	_check(blade.material_overlay == null and blade.get_active_material(0) == finish,
			"Cleaning removed the finish")
	sword.free()
	other.free()
	quit(int(_failed))
