extends SceneTree
## godot --headless --path . -s res://tests/atlas_wayposts.gd

const Wayposts := preload("res://scripts/world/atlas/wayposts.gd")
const Regions := preload("res://scripts/world/atlas/regions.gd")
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	WorldGen.atlas = WorldGen.AtlasLand.new()
	var stops: Dictionary[String, Vector2] = {
		"Amenge": Regions.world(Vector2(612, 844)), "Bloom Isle": Regions.world(Vector2(769, 824)),
		"Oak Isle": Regions.world(Vector2(879, 824)), "Twin Pines": Regions.world(Vector2(831, 905)),
		"Windscar Heath": Regions.world(Vector2(763, 153)),
	}
	var ferries: Dictionary[String, Array] = {"Bloom Isle": ["Amenge", "Oak Isle", "Twin Pines"]}
	var posts := Wayposts.new()
	posts.configure(stops, ferries, null)
	root.add_child(posts)
	_check(posts.positions.size() == stops.size(), "Missing stop")
	for name in stops:
		var p := posts.positions[name]
		var stop := stops[name]
		_check(absf(p.distance_to(stop) - 3.5) < .001, "Unexpected waypost offset")
		var post := posts.get_node(NodePath(name)) as MeshInstance3D
		var h := WorldGen.get_height(p.x, p.y)
		_check(post.position == Vector3(p.x, h, p.y) and h > WorldGen.SEA_LEVEL, "Post not grounded")
		var face := post.basis.z
		_check(Vector2(face.x, face.z).dot(p.direction_to(stop)) > .9999, "Post does not face the stop")
		var body := post.get_child(0) as StaticBody3D
		_check(body != null and body.collision_layer == 2, "Missing props collision")
		var rows := post.find_children("*", "Label3D", false, false)
		_check(rows.size() == (8 if name == "Bloom Isle" else 2), "Missing board lettering")
		for row: Label3D in rows:
			var width := row.font.get_string_size(row.text, HORIZONTAL_ALIGNMENT_LEFT, -1, row.font_size).x
			_check(width * row.pixel_size < 1.65 and not row.double_sided, "Invalid nameplate")
		if name == "Bloom Isle":
			_check(rows[2].text.begins_with("E   ·   Oak Isle"), "Wrong ferry bearing")
		var arrays := post.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i in range(0, indices.size(), 3):
			var a := indices[i]
			var b := indices[i + 1]
			var c := indices[i + 2]
			var n := (vertices[c] - vertices[a]).cross(vertices[b] - vertices[a])
			_check(n.dot(normals[a] + normals[b] + normals[c]) > 0, "Reversed or degenerate face")
	print("Wayposts checked at ", posts.positions.size(), " stops")
	posts.free()
	WorldGen.atlas = null
	quit(int(_failed))


func _check(ok: bool, message: String) -> void:
	if not ok and not _failed:
		_failed = true
		push_error(message)
