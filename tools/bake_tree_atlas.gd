extends SceneTree
## Run windowed with -s res://tools/bake_tree_atlas.gd after changing tree meshes.
## Eight 256 px cells, each covering 24 m with the trunk base 2 m above the bottom.

func _initialize() -> void:
	_bake.call_deferred()


func _bake() -> void:
	var library := VegetationLibrary.new()
	library.generate_now()
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1024, 512)
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.own_world_3d = true
	root.add_child(viewport)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 48.0
	camera.position = Vector3(36, 22, 40)
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.6
	camera.environment = env
	viewport.add_child(camera)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, -35, 0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	viewport.add_child(sun)
	for i in TreeSpecies.TREE_VARIANTS.size():
		var tree := MeshInstance3D.new()
		tree.mesh = library.trees[TreeSpecies.TREE_VARIANTS[i]["name"]]["far"]
		tree.position = Vector3((i % 4) * 24, 24 if i < 4 else 0, 0)
		viewport.add_child(tree)
	for frame in 8:
		await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	if image.get_used_rect().size == Vector2i.ZERO:
		push_error("Empty tree atlas")
		quit(1)
		return
	image.fix_alpha_edges()
	quit(image.save_png("res://assets/textures/vegetation/tree_atlas.png"))
