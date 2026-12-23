extends Node3D
## Damage the occupied volume of Crown Isle. Repeated architectural modules
## stay batched until a blast intersects that particular copy.

const Cut := preload("res://scripts/world/blast_cut.gd")
const Collision := preload("res://scripts/world/blast_collision.gd")
const Debris := preload("res://scripts/world/blast_debris.gd")
const Finish := preload("res://scripts/world/crown_materials.gd")
const Plan := preload("res://scripts/world/crown_plan.gd")
const Ground := preload("res://scripts/world/crown_ground.gd")
const Crowd := preload("res://scripts/world/crown_crowd.gd")
const STRUCTURES := ["Tunnels", "Stands", "Arcades", "Promenade", "Landing", "Headlands"]
const KINDS := [&"stone", &"metal", &"wood", &"cloth"]

var _edges := []
var _cavities := PackedVector4Array()
var _gate: Transform3D
var _stairs: bool
var _point: Vector3
var _radius: float
var _nearest: float
var _kind: StringName
var _tint: Color
var last_blast_material: StringName:
	get: return _kind
var last_blast_tint: Color:
	get: return _tint


static func install(island: Node3D) -> void:
	var damage := new()
	damage.name = "CrownDestruction"
	island.add_child(damage)
	damage.add_to_group(&"blast_structure")
	damage.add_to_group(&"blast_managed")
	for branch: String in STRUCTURES:
		island.get_node(branch).add_to_group(&"blast_managed")


func blast(point: Vector3, radius: float, normal := Vector3.ZERO) -> bool:
	if radius <= 0.0:
		return false
	_point = point
	_radius = radius
	_edges.clear()
	_nearest = INF
	_kind = &"stone"
	_tint = Color("bdaa96")
	var r := Plan.offset(point.x, point.z)
	var arena := r >= -radius - 2 and r <= 134 + radius
	var hit := false
	if arena:
		if Vector4(point.x, point.y, point.z, radius) in _cavities:
			return false
		if point.y - radius <= 32:
			hit = _damage(get_node("../Tunnels"))
		if point.y + radius >= 25 and r <= 114 + radius:
			hit = _damage(get_node("../Stands")) or hit
		if r + radius >= 100 or point.y + radius >= 65:
			hit = _damage(get_node("../Arcades")) or hit
		for face in get_children():
			if not face is MeshInstance3D:
				continue
			hit = _damage(face) or hit
		if hit and point.y - radius < 71:
			_backfill()
			Debris.Fragments.broken_stone(self, point, radius, _edges, _tint)
		# The tunnel's walking surface is the survey itself. Use the blast's
		# horizontal section here, never the shadow of a hit high in the seats.
		var spread := radius * radius - pow(point.y - 20.0, 2)
		if spread > 0 and r >= -sqrt(spread) and r <= 129 + sqrt(spread):
			var survey := get_node("../Land/Survey") as Ground
			var reach := minf(sqrt(spread), (radius - absf(point.y - 20)) / .33)
			hit = survey.excavate(Vector3(point.x, 20, point.z), reach, true) or hit
	if r >= 112 - radius:
		if point.z + radius >= 607 and absf(point.x) <= 18 + radius:
			hit = _damage(get_node("../Landing"), &"wood") or hit
		hit = _damage(get_node("../Promenade")) or hit
		var bounds := Rect2(Vector2(point.x, point.z), Vector2.ZERO).grow(radius * 1.05)
		for rock in get_node("../Headlands/Outcrops").get_children():
			if rock.has_meta(&"rock_tile") and bounds.intersects(rock.get_meta(&"rock_tile")):
				hit = _damage(rock) or hit
	if hit:
		Debris.erupt(self, point, normal if normal else Vector3.UP, radius, _kind, _tint)
	return hit


func _damage(node: Node, fallback := &"stone") -> bool:
	if node is Crowd:
		node.clear_seats(_point, _radius)
		return false
	if node is OmniLight3D:
		if node.global_position.distance_to(_point) < _radius:
			node.queue_free()
		return false
	var changed := false
	for child in node.get_children():
		if not child is CollisionShape3D:
			changed = _damage(child, fallback) or changed
	if node is StaticBody3D:
		return Collision.cut(node, _point, _radius) or changed
	if node is MultiMeshInstance3D:
		return _instances(node, fallback) or changed
	if node is MeshInstance3D and node.mesh:
		return _surface(node, fallback) or changed
	return changed


func _surface(node: MeshInstance3D, fallback: StringName) -> bool:
	var before: Array[Material] = []
	for i in node.mesh.get_surface_count():
		before.append(node.get_active_material(i))
	var samples: Array = []
	var edges := []
	if not Cut.cut(node, _point, _radius, samples, edges):
		return false
	if node.has_meta(&"broken_edge"):
		return true
	if node.mesh and fallback == &"stone":
		for edge in edges:
			var p: Vector3 = edge.a
			if absf(Plan.offset(p.x, p.z)) < .48 and p.y <= 26.4:
				_edges.append(edge)
	for sample in samples:
		var distance := _point.distance_squared_to(sample.point)
		if distance >= _nearest:
			continue
		_nearest = distance
		var material := before[sample.surface]
		var swatch: Color = sample.color
		if material is ShaderMaterial and material.shader == Finish.FINISH:
			_kind = KINDS[material.get_shader_parameter(&"kind")]
			var base: Color = material.get_shader_parameter(&"tint")
			_tint = Color(base * swatch.linear_to_srgb(), 1)
		elif fallback == &"wood":
			_kind = &"wood"
			_tint = Color(swatch.linear_to_srgb(), 1)
		else:
			_kind = &"stone"
			_tint = Color("91887c")
	return true


func _instances(view: MultiMeshInstance3D, fallback: StringName) -> bool:
	# Keep the authored transforms on the CPU as the dummy rendering server
	# has no GPU instance buffer and reading it back stalls the real renderer.
	var frames: Array = view.get_meta(&"blast_frames")
	var batch := view.multimesh
	var box := batch.mesh.get_aabb()
	var changed := false
	for i in range(frames.size() - 1, -1, -1):
		var pose: Transform3D = frames[i]
		var bounds := (view.global_transform * pose) * box
		if not bounds.grow(_radius * 1.05).has_point(_point):
			continue
		var piece := MeshInstance3D.new()
		piece.transform = pose
		piece.mesh = batch.mesh
		piece.material_override = view.material_override
		piece.cast_shadow = view.cast_shadow
		piece.visibility_range_end = view.visibility_range_end
		view.add_child(piece)
		if not _surface(piece, fallback):
			piece.free()
			continue
		if not piece.mesh:
			piece.free()
		var last := frames.size() - 1
		if last != i:
			frames[i] = frames[last]
			batch.set_instance_transform(i, frames[i])
			if batch.use_colors:
				batch.set_instance_color(i, batch.get_instance_color(last))
			if batch.use_custom_data:
				batch.set_instance_custom_data(i, batch.get_instance_custom_data(last))
		frames.pop_back()
		batch.visible_instance_count = frames.size()
		changed = true
	return changed


## The stadium is drawn as a skin. Clip the inward faces of the same blast
## solid against its cross section, leaving the eight tunnel voids open.
func _backfill() -> void:
	var surface := CityMesh.new()
	var r := Plan.offset(_point.x, _point.z)
	var angle := atan2(_point.z / (192 + r), _point.x / (256 + r))
	var gate := posmod(roundi(angle * 8 / TAU), 8)
	_stairs = gate % 2 == 0
	_gate = (get_node("../Tunnels/Gate%d" % gate) as Node3D).global_transform.affine_inverse()
	var fracture := FastNoiseLite.new()
	fracture.frequency = 1.7
	for ring in Collision.cavity(_point, _radius):
		if ring.size() < 3:
			continue
		var center := Vector3.ZERO
		for vertex in ring:
			center += vertex
		center /= ring.size()
		for i in ring.size():
			var clipped := PackedVector3Array()
			var a := ring[i - 1]
			var da := _mass(a)
			for b: Vector3 in [ring[i], center, ring[i - 1]]:
				var db := _mass(b)
				if (da > 0.0) != (db > 0.0):
					clipped.append(a.lerp(b, da / (da - db)))
				if db > 0.0:
					clipped.append(b)
				a = b
				da = db
			for j in range(2, clipped.size()):
				_chip(surface, clipped[0], clipped[j], clipped[j - 1], fracture, 2)
	if surface.indices.is_empty():
		return
	for i in surface.vertices.size():
		var p := surface.vertices[i]
		var depth := smoothstep(0, .6, _mass(p))
		var shade := fracture.get_noise_3dv(p)
		surface.normals[i] = surface.normals[i].lerp(p.direction_to(_point), .37).normalized()
		surface.colors[i] = Color(.96 - depth * (.14 + shade * .34), .83, 1, 1)
	var bedrock: Material = get_node("../Headlands/Outcrops").get_meta(&"bedrock")
	var face := surface.instantiate(self, "Fracture", bedrock)
	for old in _cavities:
		var previous := Vector3(old.x, old.y, old.z)
		if previous.distance_to(_point) < 1.05 * (old.w + _radius):
			Cut.cut(face, previous, old.w)
			if not face.mesh:
				face.free()
				return
	_cavities.append(Vector4(_point.x, _point.y, _point.z, _radius))
	var body := StaticBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	face.add_child(body)
	var shape := CollisionShape3D.new()
	shape.shape = face.mesh.create_trimesh_shape()
	body.add_child(shape)


## Share displacement at coincident vertices to fracture the exposed stone.
func _chip(surface: CityMesh, a: Vector3, b: Vector3, c: Vector3, noise: FastNoiseLite, depth: int) -> void:
	if depth > 0:
		var ab := (a + b) * .5
		var bc := (b + c) * .5
		var ca := (c + a) * .5
		_chip(surface, a, ab, ca, noise, depth - 1)
		_chip(surface, ab, b, bc, noise, depth - 1)
		_chip(surface, ca, bc, c, noise, depth - 1)
		_chip(surface, ca, ab, bc, noise, depth - 1)
		return
	var v := PackedVector3Array([a, b, c])
	for i in 3:
		var delta := v[i] - _point
		var roughness := noise.get_noise_3dv(v[i])
		var fade := smoothstep(.06, .56, _mass(v[i]))
		v[i] += delta * lerpf(.008, roughness * .09, fade)
	surface.tri(v[0], v[1], v[2], &"limestone")


func _mass(p: Vector3) -> float:
	var r := Plan.offset(p.x, p.z)
	var top := 26.0
	for level in 3:
		top += 15.0 * clampf((r - 8.0 - level * 36.0) / 28.0, 0, 1)
	var mass := minf(minf(r + .04, 124 - r), minf(p.y - 19.5, top - p.y))
	var q := _gate * p
	var arch := 2.7 + 2.55 * sqrt(maxf(0, 1 - q.x * q.x / 25))
	mass = minf(mass, maxf(absf(q.x) - 5, q.y - arch))
	if _stairs:
		var stair := maxf(absf(q.z - 4) - 1.5, absf(q.x - 11) - 6)
		mass = minf(mass, maxf(stair, (q.x - 5) * .5 - q.y))
	return mass
