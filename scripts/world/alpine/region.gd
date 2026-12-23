extends RefCounted
## One independent build. Workers own the surface, placement index and
## detached geometry. Only the main thread attaches nodes or arms gameplay.

const Valley := preload("valley.gd")
const Daylight := preload("daylight.gd")
const Ground := preload("ground.gd")
const Forest := preload("forest.gd")
const River := preload("river.gd")
const Stone := preload("stone.gd")
const Flowers := preload("flowers.gd")
const Woodland := preload("flowers_woodland.gd")
const Windfall := preload("windfall.gd")
const Pine := preload("pine.gd")
const Contact := preload("contact.gd")
const Collision := preload("collision.gd")
const Bears := preload("bears.gd")

var key: Vector2i
var step: int
var task := -1
var land := Valley.new()
var root: MeshInstance3D
var _channel: ArrayMesh
var _river: River
var _contact: Image
var _tiles := {}
var _flowers: Flowers
var _woodland: Woodland


func _init(coord: Vector2i, spacing: int) -> void:
	key = coord
	step = spacing


func generate(radii: PackedFloat32Array, rocks: Array[Mesh]) -> void:
	var area := Valley.bounds(key)
	root = MeshInstance3D.new()
	root.name = "SnowRange" if key == Vector2i(0, -4) else "Range_%d_%d" % [key.x, key.y]
	root.mesh = Ground.new().tile(land, area, step)
	if key.x * Valley.SIZE.x == Valley.basin(area.get_center().x) * Valley.DIVIDE:
		_river = River.new()
		_channel = _river.reach(land, key, step, rocks)
	if step > 4:
		return
	Stone.new().scatter(_layer("Stone"), land, key, step == 1)
	if step == 1:
		_old_pine(area)
	_tiles = Forest.new().scatter(land, radii, area)
	if step == 1:
		Windfall.new().scatter(_layer("Windfall"), land, area)
		_flowers = Flowers.new()
		_flowers.scatter(land, key)
		_woodland = Woodland.new()
		_woodland.scatter(land, key)
		_contact = Contact.new().paint(land, area)


func _old_pine(area: Rect2i) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = WorldGen.chunk_seed(key, land.seed + 321)
	if rng.randf() > .28:
		return
	for i in 32:
		var site := Vector2(area.position) + Vector2(area.size) * Vector2(rng.randf_range(.17, .83), rng.randf_range(.17, .83))
		var height := land.height(site.x, site.y) - Valley.datum(site.y)
		if height > 128 or land.bank(site.x, site.y) < 12 or land.blocked(site.x, site.y):
			continue
		if land.tree_cover(site.x, site.y) < .35 and land.slope(site.x, site.y) < .56:
			Pine.new().build(_layer("Pine"), land, site)
			return


func _layer(label: String) -> Node3D:
	var node := Node3D.new()
	node.name = label
	root.add_child(node)
	return node


func enter(parent: Node3D, soil: ShaderMaterial, trees: Dictionary, plants: Flowers) -> void:
	var close := step == 1
	if close:
		soil = soil.duplicate()
		var area := Valley.bounds(key)
		soil.set_shader_parameter("contact_map", ImageTexture.create_from_image(_contact))
		soil.set_shader_parameter("contact_region", Vector4(-area.position.x, -area.position.y, area.size.x, area.size.y))
	root.add_to_group(&"blast_ground_mesh")
	root.material_override = soil
	parent.add_child(root)
	if _river:
		_river.attach(_layer("River"), _channel, key.y, close)
	if step <= 4:
		Daylight.pocket(root, land, key)
		Forest.new().attach(_layer("Forest"), trees, _tiles, close)
	if close:
		var collision := Collision.new()
		collision._solid(root, 1)
		collision.props(root, land)
		var understory := _layer("Flowers")
		_flowers.attach(understory, plants.meshes, plants.pickup)
		_woodland.attach(understory, plants.meshes)
		if parent.get_tree().get_first_node_in_group("player"):
			Bears.new().build(_layer("Bears"), land, key)
