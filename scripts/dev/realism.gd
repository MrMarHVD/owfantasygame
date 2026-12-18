extends Node3D
## Standalone woodland lighting study. Start at the same angle as the mesh proof.

const PLAYER := preload("res://scenes/player/player.tscn")
const COLLISION := "res://assets/models/realism/collision.json"
const START := Vector3(0, 0.3, 8)
const PORTAL := Vector3(-0.7, 2.24, 0)

var player: CharacterBody3D


func _ready() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(COLLISION))
	_build_collision(data.boxes)
	player = PLAYER.instantiate()
	player.creative_mode = true
	player.position = START
	var forward := PORTAL - START
	player.get_node("Model").rotation.y = atan2(forward.x, forward.z)
	player.get_node("CameraRig/Pitch/Eyes").fov = 57.22
	player.get_node("Inventory/Map").configure(GroveMap.new(data.boxes), "Grove", GroveMap.KEY,
			[0.035, 0.07, 0.14], 0.24)
	add_child(player)
	# The player rig starts with a downward pitch of twelve degrees.
	player.rotate_camera(0.0, deg_to_rad(16.0))
	player.set_first_person(true)


func _build_collision(boxes: Array) -> void:
	# Use the exported soil triangles directly, excluding litter and vegetation.
	var mesh: ArrayMesh = $Ruin.mesh
	var surface := mesh.surface_get_arrays(mesh.surface_find_by_name("soil"))
	var verts: PackedVector3Array = surface[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = surface[Mesh.ARRAY_INDEX]
	var points := PackedVector3Array()
	points.resize(indices.size())
	for i in indices.size():
		points[i] = verts[indices[i]]
	var terrain := ConcavePolygonShape3D.new()
	terrain.backface_collision = true
	terrain.set_faces(points)
	var floor_node := CollisionShape3D.new()
	floor_node.shape = terrain
	$Terrain.add_child(floor_node)
	for box: Array in boxes:
		var shape := BoxShape3D.new()
		shape.size = Vector3(box[3], box[4], box[5])
		var collider := CollisionShape3D.new()
		collider.shape = shape
		collider.position = Vector3(box[0], box[1], box[2])
		collider.rotation.y = box[6]
		$Scenery.add_child(collider)


func _physics_process(_delta: float) -> void:
	if Input.is_action_just_pressed("rematch"):
		get_tree().reload_current_scene()
	elif not player.flying and player.position.y < -5.0:
		player.velocity = Vector3.ZERO
		player.position = START
		player.reset_physics_interpolation()


## The grove is independent of the overworld seed. Mark the actual obstacles.
class GroveMap extends "res://scripts/ui/map/map_atlas.gd":
	const KEY := {"Grove": Color("365440"), "Obstacle": Color("ccb592"), "Shrine": Color("76def7")}
	var _obstacles: Array[Rect2] = []

	func _init(boxes: Array) -> void:
		for box: Array in boxes:
			var bounds := Vector2(box[3], box[5])
			_obstacles.append(Rect2(Vector2(box[0], box[2]) - bounds * 0.5, bounds))

	func request(_center: Vector2, _span: Vector2, _metres_per_pixel: float) -> void:
		pass

	func draw(control: Control, rect: Rect2, center: Vector2, span: Vector2, _resolution: float) -> void:
		var scale := rect.size / span
		var origin := rect.get_center() - center * scale
		control.draw_rect(rect, KEY.Grove)
		for obstacle in _obstacles:
			var mark := Rect2(origin + obstacle.position * scale, obstacle.size * scale)
			if mark.intersects(rect):
				control.draw_rect(mark.intersection(rect), KEY.Obstacle)
		var shrine := origin + Vector2(-0.8, -5.6) * scale
		if rect.grow(-4.0).has_point(shrine):
			control.draw_circle(shrine, 4.0, KEY.Shrine)
