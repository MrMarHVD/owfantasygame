extends SceneTree
## Combines review images into one sheet (for side-by-side garment reviews).
##
##   godot --headless --path . --script res://tools/clothing/contact_sheet.gd -- \
##       --out=/abs/sheet.png --columns=4 --cell=480 /abs/a.png /abs/b.png ...
## Each image is scaled to `cell` pixels wide (aspect kept) and laid out row by row.


func _initialize() -> void:
	var out := "/tmp/sheet.png"
	var columns := 4
	var cell := 480
	var paths: Array[String] = []
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			out = argument.trim_prefix("--out=")
		elif argument.begins_with("--columns="):
			columns = int(argument.trim_prefix("--columns="))
		elif argument.begins_with("--cell="):
			cell = int(argument.trim_prefix("--cell="))
		else:
			paths.append(argument)
	var images: Array[Image] = []
	var cell_height := 0
	for path in paths:
		var image := Image.load_from_file(path)
		if image == null:
			push_error("cannot load " + path)
			continue
		image.convert(Image.FORMAT_RGB8)
		image.resize(cell, int(round(float(image.get_height()) * cell / image.get_width())), Image.INTERPOLATE_LANCZOS)
		cell_height = maxi(cell_height, image.get_height())
		images.append(image)
	var rows := int(ceil(float(images.size()) / columns))
	var sheet := Image.create(cell * mini(columns, images.size()), cell_height * rows, false, Image.FORMAT_RGB8)
	for i in images.size():
		sheet.blit_rect(images[i], Rect2i(Vector2i.ZERO, images[i].get_size()), Vector2i((i % columns) * cell, (i / columns) * cell_height))
	sheet.save_png(out)
	print("saved ", out)
	quit()
