extends RefCounted
## One grove per streamed square. Each oak carries its own climbing wood,
## pendant sprays, shelf fungi and a scattering of petals under the bough.
const Host := preload("res://scripts/world/groves/wisteria.gd")
const Caps := preload("res://scripts/world/groves/petalfall_caps.gd")
const Petals := preload("res://scripts/world/groves/petalfall.gd")
const BLOOM_FLOOR := 3.92  # Local metres before scaling or adapting to the bank.
const GRID := 5
const CELL := WorldGen.CHUNK_SIZE / GRID
const HUES := ["bd80f5", "d59ee9", "ad89ff", "df87cb"]


class Form:
	var oak: ArrayMesh
	var flowers: MultiMesh
	var stems := PackedVector3Array()
	var shelves: ArrayMesh
	var perch: Vector3
	var trunk := CylinderShape3D.new()


var _forms: Dictionary[int, Form] = {}
var _petal: ArrayMesh


func populate(root: Node3D, coord: Vector2i) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = WorldGen.chunk_seed(coord, 702319)
	var origin := WorldGen.chunk_origin(coord)
	var roads := WorldGen.atlas.roads
	var fungi := PackedVector3Array()
	var litter: Array[Transform3D] = []
	for z in GRID:
		for x in GRID:
			var cell := Vector2(origin.x, origin.z) + Vector2(x, z) * CELL
			var p := cell + Vector2(rng.randf_range(.2, .8), rng.randf_range(.2, .8)) * CELL
			var distance := roads.distance_to(p)
			if distance > 11.0 and rng.randf() < .22:
				continue
			var yaw := rng.randf() * TAU
			var index := rng.randi_range(0, HUES.size() - 1)
			# A roadside oak grows into the light above the path. Use the
			# gradient of the actual lane, including at curves and forks.
			if distance < 10.0:
				var inward := Vector2(roads.distance_to(p - Vector2.RIGHT) - roads.distance_to(p + Vector2.RIGHT),
						roads.distance_to(p - Vector2.DOWN) - roads.distance_to(p + Vector2.DOWN)).normalized()
				p = (p + inward * (distance - rng.randf_range(4.6, 6.0))).clamp(
						cell + Vector2.ONE * 2.2, cell + Vector2.ONE * (CELL - 2.2))
				yaw = -inward.angle() + rng.randf_range(-.29, .29)
				if rng.randf() < .72:
					index = 0
			if WorldGen.atlas.regions.region_at(p.x, p.y) != &"magic" or roads.reserved(p, 1.95):
				continue
			var y := WorldGen.get_height(p.x, p.y)
			if y < WorldGen.SEA_LEVEL + 1.8:
				continue
			var n := WorldGen.get_normal(p.x, p.y, 1.8)
			if n.y < .94:
				continue
			# Partly follow the bank so uphill branches also rise. Keep
			# mature, full-height arches wherever the crown can reach the lane.
			var verge := roads.distance_to(p) < 15.
			var upright := Vector3.UP.lerp(n, .55 if verge else .40).normalized()
			var tilt := Basis(Quaternion(Vector3.UP, upright))
			var frame := tilt * Basis(Vector3.UP, yaw)
			var size := rng.randf_range(1.0, 1.16) if verge else rng.randf_range(.8, 1.31)
			var pose := Transform3D(frame.scaled(Vector3.ONE * size), Vector3(p.x, y - .07, p.y) - origin)
			if not _forms.has(index):
				_forms[index] = _grow(index)
			var form := _forms[index]
			# Fungi favour sheltered trunks. Sample separately so their
			# distribution doesn't change the trees in the rest of the tile.
			var colony := WorldGen.get_moisture(p.x, p.y) + float(hash(p) & 255) / 510.0 > .59
			_plant(root, form, pose, colony)
			if colony:
				fungi.append(pose * form.perch)
			# Follow the real hanging stems so petals gather in windrows,
			# even where the parent leans over the trail from uphill.
			for i in 20:
				var spray := rng.randi_range(0, form.stems.size() - 1)
				var at := pose * form.stems[spray]
				at += Vector3(rng.randfn(0, .47), 0, rng.randfn(0, .43))
				at.y = WorldGen.get_height(at.x + origin.x, at.z + origin.z) + .013
				litter.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), at))
	if not litter.is_empty():
		var marks: Dictionary = root.get_meta(&"atlas_marks", {})
		marks[&"fungi"] = fungi
		root.set_meta(&"atlas_marks", marks)
		_scatter(root, litter)


func _plant(root: Node3D, form: Form, pose: Transform3D, colony: bool) -> void:
	var host := MeshInstance3D.new()
	host.name = "Wisteria"
	host.set_meta(&"atlas_kind", &"wisteria")
	host.mesh = form.oak
	host.transform = pose
	# Match the distance dither already used by the surrounding canopy.
	# Leave room for the offset between the trunk and crown bounds.
	host.set_instance_shader_parameter(&"lod_fade_range", Vector4(-2, -1, 61, 76))
	host.visibility_range_end = 84
	host.visibility_range_end_margin = 2
	root.add_child(host)

	var body := StaticBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	shape.shape = form.trunk
	shape.position = Vector3(-.08, 1.72, .11)
	body.add_child(shape)
	host.add_child(body)

	var blooms := MultiMeshInstance3D.new()
	blooms.name = "Racemes"
	blooms.multimesh = form.flowers
	blooms.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	blooms.visibility_range_end = 59
	blooms.visibility_range_end_margin = 4
	host.add_child(blooms)

	if not colony:
		return
	var mushrooms := MeshInstance3D.new()
	mushrooms.name = "OysterFans"
	mushrooms.mesh = form.shelves
	mushrooms.visibility_range_end = 38
	mushrooms.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(mushrooms)


## Grow only once per form. Gills are placed on the sculpted bark rings
## rather than on an assumed cylinder, including on leaning trunks.
func _grow(index: int) -> Form:
	var seed_value := 702319 + index * 83
	var source := Host.new()
	var form := Form.new()
	form.oak = source.specimen(seed_value, index == 0)
	form.trunk.radius = 1.03
	form.trunk.height = 4.5
	var flower := source._flowers
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/world/groves/wisteria_blooms.gdshader")
	flower._rng.seed = seed_value
	var mesh := flower._raceme(Color(HUES[index]).srgb_to_linear(), mat)
	# Leave room for the uphill bank and motion at the pendant tips.
	# Shorten low sprays at the stem once per form, before batching.
	var drop := -mesh.get_aabb().position.y + .072
	var sprays: Array[Transform3D] = []
	for group in flower._groups:
		for pose: Transform3D in group:
			pose.basis = pose.basis.scaled(Vector3(1.21, 1.12, 1.21))
			var max_length := (pose.origin.y - BLOOM_FLOOR) / drop
			if max_length < .42:
				continue
			pose.basis.y.y = minf(pose.basis.y.y, max_length)
			sprays.append(pose)
			form.stems.append(pose.origin)
	form.flowers = _batch(mesh, sprays)
	var caps := Caps.new()
	var stride := source.near_trunk_segments + 1
	for group in 3:
		for j in 5:
			var ring := 5 + group + j / 2
			var column := (group * source.near_trunk_segments / 3 + j + 2) % source.near_trunk_segments
			var v := ring * stride + column
			var p := source._wood.vertices[v]
			var out := source._wood.normals[v].slide(Vector3.UP).normalized()
			var size := .24 if j == 2 else flower._rng.randf_range(.092, .177)
			var top := caps.oyster(p - out * .018, out, size, .19 * j, j * 1.27, j == 2)
			if group == 0 and j == 2:
				form.perch = top
	var glow := ShaderMaterial.new()
	glow.shader = preload("res://assets/groves/petalfall_gills.gdshader")
	glow.set_shader_parameter("age", 1.4 + index * .29)
	form.shelves = ArrayMesh.new()
	form.shelves.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, caps.tissue.to_mesh_arrays())
	form.shelves.surface_set_material(0, glow)
	return form


func _scatter(root: Node3D, poses: Array[Transform3D]) -> void:
	if not _petal:
		var source := Petals.new()
		source._petal(source._fallen, Vector3.ZERO, 0.0, .088)
		_petal = source._mesh(source._fallen)
		var material := ShaderMaterial.new()
		material.shader = preload("res://scripts/world/atlas/magic_petals.gdshader")
		_petal.surface_set_material(0, material)
	var petals := MultiMeshInstance3D.new()
	petals.name = "ShedPetals"
	petals.multimesh = _batch(_petal, poses)
	petals.extra_cull_margin = 4.0
	petals.visibility_range_end = 69
	petals.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(petals)


func _batch(mesh: Mesh, poses: Array[Transform3D]) -> MultiMesh:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = poses.size()
	for i in poses.size():
		batch.set_instance_transform(i, poses[i])
	return batch
