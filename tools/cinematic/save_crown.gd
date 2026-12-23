extends SceneTree
## Pack the raw survey grids produced by bake_crown.cjs as native images.


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var width := int(args[0])
	var height := int(args[1])
	for grid: String in ["height", "cover"]:
		var path := "res://.godot/crown_" + grid + ".bin"
		var data := FileAccess.get_file_as_bytes(path)
		var format := Image.FORMAT_RG8 if grid == "height" else Image.FORMAT_RGB8
		var image := Image.create_from_data(width, height, false, format, data)
		var error := ResourceSaver.save(image, "res://data/crown/" + grid + ".res", ResourceSaver.FLAG_COMPRESS)
		if error != OK:
			push_error(error_string(error))
			quit(error)
			return
		DirAccess.remove_absolute(path)
	quit()
