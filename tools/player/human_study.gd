extends "res://tools/player/fighter_sheet.gd"
## Export the dressed idle pose using the same skinning as the combat proofs.

const STUDY := "res://screenshots/humans/"
const MODEL := preload("res://scenes/player/player_model.tscn")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(STUDY))
	var model := MODEL.instantiate() as PlayerAppearance
	root.add_child(model)
	var player := AnimationPlayer.new()
	model.add_child(player)
	player.add_animation_library("", load("res://assets/models/player/player_animations.res"))
	player.play("idle")
	player.seek(0.3, true)
	player.pause()
	for frame in 12:
		await physics_frame
	# Shared by every preset. UV.y can start halfway into a strand atlas tile.
	# UV2.y gives the actual distance along each card for the shader's root fade.
	var scalp := model.skeleton.get_node("Hair") as MeshInstance3D
	var uv2: PackedVector2Array = scalp.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
	var lengths := FileAccess.open(STUDY + "hair.bin", FileAccess.WRITE)
	if not lengths:
		push_error(error_string(FileAccess.get_open_error()))
		model.free()
		quit(1)
		return
	lengths.store_buffer(uv2.to_byte_array())
	lengths.close()
	for preset in ["C", "A", "B"]:
		if preset != "C":
			var path := "lean" if preset == "A" else "stocky"
			var features := load("res://data/characters/" + path + ".tres") as HumanFeatures
			features.fit(model)
		if not _capture(model, preset):
			model.free()
			quit(1)
			return
	model.free()
	quit()


func _capture(model: PlayerAppearance, preset: String) -> bool:
	var file := FileAccess.open(STUDY + preset + ".bin", FileAccess.WRITE)
	if not file:
		push_error(error_string(FileAccess.get_open_error()))
		return false
	for node: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if node.mesh and node.is_visible_in_tree():
			_export_mesh(file, node, model.skeleton)
	file.close()
	return true
