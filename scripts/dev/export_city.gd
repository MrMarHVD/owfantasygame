extends SceneTree
## godot --headless --path . -s res://scripts/dev/export_city.gd -- 7301
## Follow with tools/blender/city/render.py. This exports actual game batches.

const OUTPUT := "res://screenshots/city/"
var _chunks := []
var _triangles := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var layout := CityPlan.generate(int(args[0]) if args else City.DEFAULT_SEED)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	FileAccess.open(OUTPUT + ".gdignore", FileAccess.WRITE).close()
	City.build(layout, _store)
	var manifest := {"seed": layout.seed, "palette": {}, "chunks": _chunks}
	for key in CityPaint.COLORS:
		manifest.palette[key] = CityPaint.COLORS[key].to_html(false)
	for key in ["spawn", "look", "plaza", "tower"]:
		var point: Vector3 = layout[key]
		manifest[key] = [point.x, point.y, point.z]
	var file := FileAccess.open(OUTPUT + "scene.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(manifest, "", false))
	file.close()
	print("Seed %d, %d houses, %d triangles" % [layout.seed, layout.houses.size(), _triangles])
	quit()


func _store(mesh: CityMesh, label: String, _layer: int) -> void:
	var name := label + ".bin"
	var file := FileAccess.open(OUTPUT + name, FileAccess.WRITE)
	file.store_buffer(mesh.vertices.to_byte_array())
	var swatches := PackedInt32Array()
	swatches.resize(mesh.colors.size())
	for i in swatches.size():
		swatches[i] = mesh.colors[i].to_abgr32()
	file.store_buffer(swatches.to_byte_array())
	file.store_buffer(mesh.indices.to_byte_array())
	file.close()
	_chunks.append({"file": name, "count": mesh.vertices.size(), "indices": mesh.indices.size()})
	_triangles += mesh.indices.size() / 3
