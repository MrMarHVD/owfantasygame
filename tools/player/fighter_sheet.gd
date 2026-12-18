extends SceneTree
## Capture the game's fully dressed, posed geometry for a headless fit check.
## godot --headless -s tools/player/fighter_sheet.gd [-- 19 ready 24]
## Then run tools/blender/player/fighter_sheet.py as documented there.

const OUT := "res://screenshots/creative"
const ACTOR := preload("res://scenes/characters/sparring_partner.tscn")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var args := OS.get_cmdline_user_args()
	var seed_value := int(args[0]) if args.size() > 0 else 19
	var action := StringName(args[1]) if args.size() > 1 else &"ready"
	var frames := maxi(1, int(args[2])) if args.size() > 2 else 24
	for side in [&"knight", &"skeleton"]:
		var actor := ACTOR.instantiate() as CharacterBody3D
		actor.set_script(FactionFighter)
		actor.fighter_seed = seed_value
		actor.faction = side
		root.add_child(actor)
		actor.set_physics_process(false)
		ArmorLoadout.outfit(actor)
		for frame in frames:
			actor.animator.update_combat(action, frame / 60.0, Vector3.ZERO, true, 1.0 / 60.0)
		await process_frame
		await process_frame
		var file := FileAccess.open(OUT + "/" + side + ".bin", FileAccess.WRITE)
		if not file:
			push_error(error_string(FileAccess.get_open_error()))
			actor.free()
			quit(1)
			return
		for node: MeshInstance3D in actor.model.find_children("*", "MeshInstance3D", true, false):
			if node.mesh and node.is_visible_in_tree():
				_export_mesh(file, node, actor.model.skeleton)
		print(file.get_path(), "  seed ", seed_value, "  ", action, "  frame ", frames)
		file.close()
		actor.free()
	quit()


## Resolve name-based skin bindings and body scaling in the same space as the
## attached sword. The headless renderer cannot read deformed mesh buffers.
func _export_mesh(file: FileAccess, node: MeshInstance3D, rig: Skeleton3D) -> void:
	var transforms: Array[Transform3D] = []
	if node.skin:
		for i in node.skin.get_bind_count():
			var bone := node.skin.get_bind_bone(i)
			if bone == -1:
				bone = rig.find_bone(node.skin.get_bind_name(i))
			var pose := rig.get_bone_global_pose(bone)
			pose.basis = pose.basis.scaled_local(rig.get_bone_skin_scale(bone))
			transforms.append(rig.global_transform * pose * node.skin.get_bind_pose(i))
	for s in node.mesh.get_surface_count():
		var data := node.mesh.surface_get_arrays(s)
		var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
		if not transforms.is_empty() and data[Mesh.ARRAY_BONES] != null:
			var bones: PackedInt32Array = data[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = data[Mesh.ARRAY_WEIGHTS]
			var stride := bones.size() / points.size()
			for i in points.size():
				var p := Vector3.ZERO
				var n := Vector3.ZERO
				for j in stride:
					var k := i * stride + j
					if weights[k] > 0.0:
						var t := transforms[bones[k]]
						p += (t * points[i]) * weights[k]
						n += (t.basis * normals[i]) * weights[k]
				points[i] = p
				normals[i] = n.normalized()
		else:
			points = node.global_transform * points
			normals = Transform3D(node.global_basis, Vector3.ZERO) * normals
		var mat := node.get_active_material(s)
		var info := {"node": node.name, "material": mat.resource_name if mat else ""}
		if mat is BaseMaterial3D:
			info.albedo = _rgb(mat.albedo_color)
			info.metal = mat.metallic
			info.rough = mat.roughness
		elif mat is ShaderMaterial:
			info.shader = mat.shader.resource_path.get_file()
			for key in ["tint", "hair_color"]:
				var color: Variant = mat.get_shader_parameter(key)
				if color is Color:
					info[key] = _rgb(color)
		file.store_pascal_string(JSON.stringify(info))
		for a in [points, normals, data[Mesh.ARRAY_INDEX], data[Mesh.ARRAY_COLOR], data[Mesh.ARRAY_TEX_UV]]:
			if a == null:
				file.store_32(0)
			else:
				var bytes: PackedByteArray = a.to_byte_array()
				file.store_32(bytes.size())
				file.store_buffer(bytes)


func _rgb(color: Color) -> Array:
	var c := color.srgb_to_linear()
	return [c.r, c.g, c.b]
