extends Node3D
## The resident valley and the loaded reaches have different grid spacings.
## Modify the same world-space samples on both sides of a shared tile edge.

const Crater := preload("res://scripts/world/blast_crater.gd")
const Cut := preload("res://scripts/world/blast_cut.gd")
const Ground := preload("ground.gd")
const Valley := preload("valley.gd")
const Stream := preload("stream.gd")
const Meadow := preload("sward.gd")

var _land: Valley
var _stream: Stream
var _meadow: Meadow
var _pickup: FlowerPickup
var _cuts := {}
var _felled := {}


func setup(stream: Stream, meadow: Meadow, pickup: FlowerPickup, land: Valley) -> void:
	_land = land
	_stream = stream
	_meadow = meadow
	_pickup = pickup
	_stream.terrain_loaded.connect(_restore)
	add_to_group(&"blast_terrain")
	add_to_group(&"blast_forest")


func blast(point: Vector3, radius: float) -> bool:
	_clear_ledge(get_parent().get_node("Stone"), point, radius)
	var fallen: Dictionary = get_parent().get_node("Forest/Evergreens").fell(self, point, radius)
	var struck := not fallen.is_empty()
	for key: Vector2i in _land.neighbours:
		var area := Rect2(Valley.bounds(key))
		if area.grow(radius + 1).has_point(Vector2(point.x, point.z)):
			var tile := _stream._surfaces[key]
			_clear_ledge(tile.get_node("Stone"), point, radius)
			var groves := tile.get_node("Forest/Evergreens")
			for foot in groves.fell(self, point, radius):
				_felled.get_or_add(key, []).append(foot)
				struck = true
	return struck


## Solid rock is handled through its collision. Loose gravel and vegetation
## perched on ledges have no collider and still need to leave the blast area.
func _clear_ledge(stone: Node3D, point: Vector3, radius: float) -> void:
	_clear(stone, point, radius)
	for part in stone.get_children():
		if part is MeshInstance3D and part.name.begins_with("Scree"):
			Cut.cut(part, point, radius)


func blast_material(point: Vector3) -> StringName:
	if _land.bank(point.x, point.z) < 1 or _land.slope(point.x, point.z) > .8:
		return &"stone"
	return &"earth"


func excavate(point: Vector3, radius: float) -> bool:
	if radius <= 0:
		return false
	var ray := PhysicsRayQueryParameters3D.create(point + Vector3.UP * .32, point - Vector3.UP * .32, 1)
	var ground: Node = get_world_3d().direct_space_state.intersect_ray(ray).get("collider")
	if not ground or ground.name != &"AlpineGround":
		return false
	var scene := get_parent()
	var changed := false
	for patch: MeshInstance3D in scene.get_node("Ground").get_children():
		if patch.get_aabb().grow(radius).has_point(point):
			changed = _cut(patch, point, radius) or changed
	if changed:
		_clear(scene.get_node("Flowers"), point, radius)
	var start := Valley.tile_at(point.x - radius, point.z - radius)
	var end := Valley.tile_at(point.x + radius, point.z + radius)
	for z in range(start.y, end.y + 1):
		for x in range(start.x, end.x + 1):
			var key := Vector2i(x, z)
			if _stream._loaded.get(key) == 1:
				var tile := _stream._surfaces[key]
				if _cut(tile, point, radius):
					_cuts.get_or_add(key, []).append(Vector4(point.x, point.y, point.z, radius))
					_clear(tile.get_node("Flowers"), point, radius)
					changed = true
	if changed:
		_meadow.clear_blast(point, radius)
	return changed


func _restore(key: Vector2i, surface: MeshInstance3D) -> void:
	for foot: Vector3 in _felled.get(key, []):
		surface.get_node("Forest/Evergreens").fell(self, foot, 0.0, true)
	for mark: Vector4 in _cuts.get(key, []):
		var point := Vector3(mark.x, mark.y, mark.z)
		_cut(surface, point, mark.w)
		_clear(surface.get_node("Flowers"), point, mark.w)


static func _cut(surface: MeshInstance3D, point: Vector3, radius: float) -> bool:
	var data := surface.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
	# UV2.x stores the climate datum. UV2.y stores metres removed so repeated
	# and overlapping blasts cannot turn into bottomless shafts.
	var climate: PackedVector2Array = data[Mesh.ARRAY_TEX_UV2]
	var cols: int = data[Mesh.ARRAY_INDEX][2]
	var changed := false
	for start in range(0, vertices.size(), cols):
		if absf(vertices[start].z - point.z) >= radius:
			continue
		for i in range(start, start + cols):
			var p := vertices[i]
			p.y += climate[i].y
			if p.distance_squared_to(point) >= radius * radius:
				continue
			var depth := Crater.depth(Vector2(p.x - point.x, p.z - point.z), radius)
			if depth <= climate[i].y:
				continue
			vertices[i].y = p.y - depth
			climate[i].y = depth
			changed = true
	if not changed:
		return false
	for start in range(0, vertices.size(), cols):
		if absf(vertices[start].z - point.z) > radius + 2:
			continue
		for i in range(start, start + cols):
			if absf(vertices[i].x - point.x) > radius + 2:
				continue
			var east := vertices[mini(start + cols - 1, i + 1)] - vertices[maxi(start, i - 1)]
			var south := vertices[i + (cols if i + cols < vertices.size() else 0)] - vertices[i - (cols if i >= cols else 0)]
			normals[i] = south.cross(east).normalized()
	data[Mesh.ARRAY_VERTEX] = vertices
	data[Mesh.ARRAY_NORMAL] = normals
	data[Mesh.ARRAY_TEX_UV2] = climate
	var mesh := Ground._mesh(data)
	mesh.surface_set_material(0, surface.mesh.surface_get_material(0))
	surface.mesh = mesh
	var body: StaticBody3D = surface.get_node("AlpineGround")
	var shape: ConcavePolygonShape3D = body.get_child(0).shape
	shape.set_faces(mesh.get_faces())
	return true


func _clear(layer: Node3D, point: Vector3, radius: float) -> void:
	for batch: MultiMeshInstance3D in layer.find_children("*", "MultiMeshInstance3D", true, false):
		var local := batch.to_local(point)
		if not batch.get_aabb().grow(radius + .3).has_point(local):
			continue
		var mesh := batch.multimesh
		var harvest := batch.has_meta("flower_buffer")
		var buffer: PackedFloat32Array = batch.get_meta("flower_buffer") if harvest else mesh.buffer
		var stride := 12 + 4 * int(mesh.use_colors) + 4 * int(mesh.use_custom_data)
		var last := mesh.visible_instance_count if mesh.visible_instance_count >= 0 else mesh.instance_count
		var count := last
		for i in range(count - 1, -1, -1):
			if FlowerPickup._origin(buffer, i, stride).distance_squared_to(local) > radius * radius:
				continue
			last -= 1
			for j in stride:
				buffer[i * stride + j] = buffer[last * stride + j]
		if last != count:
			mesh.buffer = buffer
			mesh.visible_instance_count = last
			if harvest:
				batch.set_meta("flower_buffer", buffer)
				if _pickup._target == batch:
					_pickup._target = null
					_pickup.hide()
