class_name OreicKeys
extends Node3D
## One interaction covers the key ring on the writing desk and the two
## locks across the hall. Only the side facing the passage has keyholes.

const DESK := Vector3(3.19, 0.78, -2.525)
const DESK_TARGET := 2
const NONE := -1

var _jail: Node3D
var _player: Node3D
var _bag: PlayerInventory
var _seed: int
var _ring: MeshInstance3D
var _prompt: Label3D


func setup(lab: Node3D, jail: Node3D, site_seed: int) -> void:
	_jail = jail
	_seed = site_seed
	_player = get_tree().get_first_node_in_group("player") as Node3D
	if not _player or not _player.has_node("Inventory"):
		set_physics_process(false)
		return
	_bag = _player.get_node("Inventory").bag
	global_transform = lab.global_transform.translated_local(DESK)
	if not _bag.has_cell_keys(_seed):
		_ring = _build_ring()
	_prompt = Label3D.new()
	_prompt.font_size = 25
	_prompt.outline_size = 7
	_prompt.modulate = Color("ffe1a2")
	_prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt.pixel_size = 0.00135
	_prompt.fixed_size = true
	_prompt.hide()
	add_child(_prompt)
	add_to_group("inventory_pickups")


func _nearest() -> int:
	if not is_instance_valid(_player) or not is_visible_in_tree():
		return NONE
	var feet := _player.global_position
	if _ring and global_position.distance_squared_to(feet) <= 2.25 * 2.25:
		return DESK_TARGET
	var local := _jail.to_local(feet)
	if local.z < -0.55 or local.z > 1.24 or absf(local.y) > 1.0 or absf(absf(local.x) - 2.2) > 1.35:
		return NONE
	var cell := 0 if local.x < 0.0 else 1
	return NONE if _jail.is_open(cell) else cell


func _physics_process(_delta: float) -> void:
	var target := _nearest()
	_prompt.visible = target != NONE
	if target == DESK_TARGET:
		_prompt.position = Vector3.UP * 0.22
		_prompt.text = "G   Take cell keys"
	elif target != NONE:
		_prompt.global_position = _jail.to_global(Vector3(-1.52 if target == 0 else 1.52, 1.38, -0.35))
		_prompt.text = "G   Unlock cell" if _bag.has_cell_keys(_seed) else "Locked  ·  Cell key required"


## Recheck on key-down to handle movement between physics updates.
func interact() -> String:
	var target := _nearest()
	if target == NONE:
		return ""
	if target == DESK_TARGET:
		if not _bag.take_cell_keys(_seed):
			return "Pack full"
		_ring.queue_free()
		_ring = null
		_prompt.hide()
		return "+ Oreic cell keys"
	if not _bag.has_cell_keys(_seed):
		return "Locked  ·  Cell key required"
	_jail.unlock(target)
	_prompt.hide()
	return "Cell unlocked"


## Two warded keys with different teeth, brass collars and a stone seal.
func _build_ring() -> MeshInstance3D:
	var m := CityMesh.new()
	var ring := Vector3(-0.104, 0.014, 0)
	_loop(m, ring, 0.052, 0.004, &"gold")
	var seal := ring + Vector3.LEFT * 0.052
	m.ball(seal, Vector3(0.018, 0.012, 0.018), &"gold")
	m.ball(seal + Vector3.UP * 0.007, Vector3(0.013, 0.009, 0.013), &"lavender", 6)
	for side: float in [-1.0, 1.0]:
		var finish := &"gold" if side > 0 else &"slate_light"
		var center := ring + Vector3(0.046, -0.004, side * 0.028)
		m.frame = Transform3D(Basis(Vector3.UP, -side * 0.32), center)
		_loop(m, Vector3.ZERO, 0.022, 0.004, finish)
		var length := 0.205 if side > 0 else 0.174
		m.cylinder(Vector3.RIGHT * 0.022, Vector3.RIGHT * length, 0.006, 0.005, finish)
		for x: float in [0.03, 0.048, length - 0.052]:
			m.cylinder(Vector3.RIGHT * x, Vector3.RIGHT * (x + 0.006), 0.009, 0.008, &"gold")
		for i in 4:
			var depth := 0.026 if (i % 2 == 0) == (side > 0) else 0.013
			m.box(Vector3(length - 0.011 - i * 0.009, 0, depth * 0.5 * side),
					Vector3(0.009, 0.008, depth), finish)
	var metal := StandardMaterial3D.new()
	metal.vertex_color_use_as_albedo = true
	metal.vertex_color_is_srgb = true
	metal.metallic = 0.62
	metal.roughness = 0.37
	return m.instantiate(self, "CellKeys", metal)


func _loop(m: CityMesh, center: Vector3, radius: float, gauge: float, finish: StringName) -> void:
	var previous := center + Vector3.RIGHT * radius
	for i in range(1, 25):
		var point := center + Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 24.0) * radius
		m.cylinder(previous, point, gauge, gauge, finish, 6)
		previous = point
