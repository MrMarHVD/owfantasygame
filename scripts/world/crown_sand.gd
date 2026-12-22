extends RefCounted
## The arena floor shares the island's flat collision at Y = 20. The sand
## and all its marks are a single opaque surface, including from the bluff.

const TRAIL := preload("res://assets/textures/highroad_lane/rocky_trail_02_diff_2k.jpg")
const TRAIL_NORMAL := preload("res://assets/textures/highroad_lane/rocky_trail_02_nor_gl_2k.jpg")
const TRAIL_ARM := preload("res://assets/textures/highroad_lane/rocky_trail_02_arm_1k.jpg")
const GROUND := preload("res://assets/shaders/terrain_material.tres")
const RADII := Vector2(256.0, 192.0)
const GATES := 8
const SEGMENTS := 48 # Per gate, a chord error under one centimetre.


static func build(parent: Node3D) -> void:
	var sand := ShaderMaterial.new()
	sand.shader = preload("res://assets/shaders/crown_sand.gdshader")
	sand.set_shader_parameter(&"grit", TRAIL)
	sand.set_shader_parameter(&"grit_normal", TRAIL_NORMAL)
	sand.set_shader_parameter(&"grit_arm", TRAIL_ARM)
	sand.set_shader_parameter(&"grain", GROUND.get_shader_parameter(&"macro_noise"))

	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(sand)
	surface.set_normal(Vector3.UP)
	# Give each sector its own gate-relative coordinates in metres. Marks
	# fade before the sector edges. The continuous rake rings use local XZ.
	for i in GATES:
		var angle := TAU * i / GATES
		var gate := RADII * Vector2.from_angle(angle)
		var inward := -gate.normalized()
		var across := inward.orthogonal()
		surface.set_uv(Vector2(0.0, gate.length()))
		surface.set_uv2(Vector2(sin(angle * 3.0), cos(angle)))
		var centre := i * (SEGMENTS + 2)
		surface.add_vertex(Vector3.ZERO)
		for j in SEGMENTS + 1:
			var t := angle + (float(j) / SEGMENTS - 0.5) * TAU / GATES
			var p := RADII * Vector2.from_angle(t)
			surface.set_uv(Vector2((p - gate).dot(across), (p - gate).dot(inward)))
			surface.add_vertex(Vector3(p.x, 0.0, p.y))
			if j > 0:
				surface.add_index(centre)
				surface.add_index(centre + j)
				surface.add_index(centre + j + 1)

	var floor_mesh := MeshInstance3D.new()
	floor_mesh.name = "ArenaSand"
	floor_mesh.mesh = surface.commit()
	floor_mesh.position.y = 20.035
	floor_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(floor_mesh)
