extends Node3D
## Dev stand-in for the World node (vegetation test scenes only): builds a
## plain ground mesh following `WorldGen.get_height` for a block of chunks and
## emits the same `chunk_loaded` signal the real terrain does.

signal chunk_loaded(coord: Vector2i, chunk_root: Node3D)
signal chunk_unloaded(coord: Vector2i)

## Chunks from -radius..radius in X and Z are loaded (2 -> 5x5 block).
@export var chunk_radius := 2
@export var ground_resolution := 64
@export var emit_signals := true
## Prints FPS (vsync off) every 2 s after a 6 s warm-up.
@export var report_fps := false

var _ground_material: StandardMaterial3D
var _frames := 0
var _worst_frame_ms := 0.0


func _ready() -> void:
	_ground_material = StandardMaterial3D.new()
	_ground_material.albedo_color = Color(0.29, 0.36, 0.15)
	_ground_material.roughness = 0.95
	# Wait one frame so siblings (Vegetation) have connected to our signals.
	await get_tree().process_frame
	if report_fps:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		_report_fps_loop()
	for z in range(-chunk_radius, chunk_radius + 1):
		for x in range(-chunk_radius, chunk_radius + 1):
			var coord := Vector2i(x, z)
			var chunk_root := Node3D.new()
			chunk_root.name = "Chunk_%d_%d" % [x, z]
			chunk_root.position = WorldGen.chunk_origin(coord)
			add_child(chunk_root)
			chunk_root.add_child(_build_ground(coord))
			if emit_signals:
				chunk_loaded.emit(coord, chunk_root)


func _build_ground(coord: Vector2i) -> MeshInstance3D:
	var origin := WorldGen.chunk_origin(coord)
	var step := WorldGen.CHUNK_SIZE / ground_resolution
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in ground_resolution + 1:
		for x in ground_resolution + 1:
			var world_x := origin.x + x * step
			var world_z := origin.z + z * step
			surface.set_normal(WorldGen.get_normal(world_x, world_z))
			surface.add_vertex(Vector3(x * step, WorldGen.get_height(world_x, world_z), z * step))
	for z in ground_resolution:
		for x in ground_resolution:
			var a := z * (ground_resolution + 1) + x
			var b := a + 1
			var c := a + ground_resolution + 1
			var d := c + 1
			surface.add_index(a); surface.add_index(b); surface.add_index(d)
			surface.add_index(a); surface.add_index(d); surface.add_index(c)
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.mesh = surface.commit()
	mesh_instance.material_override = _ground_material
	return mesh_instance


func _process(delta: float) -> void:
	# Track the worst frame while chunks are being populated (skip start-up frames).
	_frames += 1
	if report_fps and _frames > 20:
		_worst_frame_ms = maxf(_worst_frame_ms, delta * 1000.0)


func _report_fps_loop() -> void:
	await get_tree().create_timer(6.0).timeout
	print("vegetation test worst frame during population: %.1f ms" % _worst_frame_ms)
	while true:
		print("vegetation test FPS: ", Engine.get_frames_per_second(), "  draw calls: ",
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			"  primitives: ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
		await get_tree().create_timer(2.0).timeout
