extends "res://tools/player/fighter_sheet.gd"
## Export the four inventory pieces, hand material and mantle on the live idle pose.
## godot --headless --fixed-fps 60 -s tools/player/knight_study.gd [-- seed]

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var model := load("res://scenes/player/player_model.tscn").instantiate() as PlayerAppearance
	root.add_child(model)
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		HumanFeatures.for_npc(int(args[0])).fit(model)
	var bag := PlayerInventory.new()
	for id in ItemCatalog.ITEMS:
		if ItemCatalog.ITEMS[id].get("armor_set") == "knight":
			bag.add(id)
			bag.toggle_armour(0)
	ArmorLoadout.watch(model, bag)
	var pose := AnimationPlayer.new()
	model.add_child(pose)
	pose.add_animation_library("", load("res://assets/models/player/player_animations.res"))
	pose.play("idle")
	pose.seek(0.3, true)
	pose.pause()
	for frame in 32:
		await physics_frame
	var file := FileAccess.open(OUT + "/knight_study.bin", FileAccess.WRITE)
	if not file:
		push_error(error_string(FileAccess.get_open_error()))
		model.free()
		quit(1)
		return
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if part.mesh and part.is_visible_in_tree():
			print(part.name, " ", part.get_active_material(0).resource_path)
			_export_mesh(file, part, model.skeleton)
	file.close()
	model.free()
	quit()
