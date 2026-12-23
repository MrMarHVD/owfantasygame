extends SceneTree
## godot --path . --position -20000,-20000 -s res://tools/tiamat_portrait.gd
## Render the same rig used in combat onto transparent film for the catalogue.

const OUT := "res://screenshots/tiamat/"


func _initialize() -> void:
	_capture.call_deferred()


func _capture() -> void:
	var studio := SubViewport.new()
	studio.size = Vector2i(2048, 1536)
	studio.transparent_bg = true
	studio.own_world_3d = true
	studio.msaa_3d = Viewport.MSAA_4X
	studio.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(studio)
	var environment := Environment.new()
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("ffe4d5")
	environment.ambient_light_energy = 0.42
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	studio.find_world_3d().environment = environment
	_light(studio, Vector3(6, 8, 7), Color("ffdfc0"), 2.55, true)
	_light(studio, Vector3(-7, 2, 6), Color("a6d0ff"), 1.25)
	_light(studio, Vector3(1, 4, -6), Color("ffc486"), 3.2)
	var camera := Camera3D.new()
	studio.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 40
	camera.look_at_from_position(Vector3(34, 14, 43), Vector3(0, 5, -1))

	var queen := Tiamat.new()
	studio.add_child(queen)
	queen.set_physics_process(false)
	var pose := queen.pose as TiamatPose
	pose.play(&"flight", 0.0)
	for i in 110:
		pose.advance(1.0 / 60.0, 0.0, -0.13)
		pose.perform(1.0 / 60.0, &"presence", 0.5 * (i + 1) / 110.0, &"red", Vector3(6, 0, 26))

	for i in 4:
		await process_frame
	RenderingServer.force_draw(false, 1.0 / 60.0)
	var image := studio.get_texture().get_image()
	var bounds := image.get_used_rect().grow(6)
	if not Rect2i(Vector2i.ZERO, studio.size).encloses(bounds) or bounds.size.x < 100:
		push_error("Tiamat silhouette outside studio frame: " + str(bounds))
		quit(1)
		return
	var portrait := image.get_region(bounds)
	portrait.fix_alpha_edges()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var path := OUT + "portrait.png"
	var err := portrait.save_png(path)
	if err:
		push_error(error_string(err))
	else:
		print("Captured ", path)
	quit(int(err != OK))


func _light(studio: SubViewport, source: Vector3, tint: Color, power: float, shadows := false) -> void:
	var light := DirectionalLight3D.new()
	studio.add_child(light)
	light.light_energy = power
	light.light_color = tint
	light.shadow_enabled = shadows
	light.look_at_from_position(source, Vector3.ZERO)
